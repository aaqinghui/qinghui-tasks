// HTTP client for the server's read-only external-calendar API (docs/API.md): subscription CRUD,
// child-calendar toggles and windowed event fetches. Responses are size-capped, and every payload
// is mapped through ExternalCalendarLogic, which drops invalid rows rather than failing a view.
// Authentication reuses the session token; callers load ExternalCalendarSession first. Counterpart:
// app/src/main/java/com/qinghui/tasks/sync/ExternalCalendarSyncClient.kt.
import { http } from '@kit.NetworkKit';
import { util } from '@kit.ArkTS';
import { BusinessError } from '@kit.BasicServicesKit';
import { apiBaseUrl } from './AuthFormLogic';
import { ApiErrorEnvelopeJson } from './HttpSyncModels';
import { HttpSettingsStore } from './HttpSettingsStore';
import { SecureSessionStore } from './SecureSessionStore';
import {
  ExternalCalendarEvent,
  ExternalCalendarInfo,
  ExternalCalendarSessionState,
  ExternalCalendarSubscription,
  ExternalCalendarEnvelopeJson,
  ExternalCalendarPatchJson,
  ExternalEventListJson,
  ExternalEventWindow,
  ExternalSubscriptionEnvelopeJson,
  ExternalSubscriptionListJson,
  ExternalSubscriptionPatchJson,
  ExternalSubscriptionWriteJson
} from './ExternalCalendarModels';
import {
  externalErrorCategory,
  externalErrorMessage,
  ExternalErrorKind,
  mapExternalCalendarEvent,
  mapExternalCalendarInfo,
  mapExternalCalendarSubscription,
  mapExternalSubscriptions,
  externalEventRows, mapExternalCalendarEvents,
  sanitizeExternalServerText
} from './ExternalCalendarLogic';
import { QhControlPolicy } from '../interaction/QhControlPolicy';

const MAX_RESPONSE_LENGTH: number = 16 * 1024 * 1024;
const CONNECT_TIMEOUT_MS: number = QhControlPolicy.externalCalendarConnectTimeoutSeconds * 1000;
const READ_TIMEOUT_MS: number = QhControlPolicy.externalCalendarReadTimeoutSeconds * 1000;

class ExternalHttpResponse {
  status: number = 0;
  body: string = '';

  constructor(status: number = 0, body: string = '') {
    this.status = status;
    this.body = body;
  }
}

export class ExternalCalendarHttpError extends Error {
  kind: string;
  status: number;
  code: string;
  userMessage: string;

  constructor(
    kind: string,
    message: string,
    status: number = 0,
    code: string = '',
    action: string = '读取外部日历'
  ) {
    super(message);
    this.name = 'ExternalCalendarHttpError';
    this.kind = kind;
    this.status = status;
    this.code = code;
    this.userMessage = externalErrorMessage(kind, action);
  }
}

export class ExternalCalendarSession {
  static async load(): Promise<ExternalCalendarSessionState> {
    const settings = HttpSettingsStore.shared();
    const account = await settings.getAccount();
    const authenticated = await settings.isAuthenticated();
    if (account === undefined || !authenticated) {
      return new ExternalCalendarSessionState(
        await settings.getServerUrl(),
        await settings.getDeviceId(),
        '',
        '',
        false,
        '请先在“同步与备份”登录清辉服务器。'
      );
    }
    if (account.workspaceId.length === 0) {
      return new ExternalCalendarSessionState(
        await settings.getServerUrl(),
        await settings.getDeviceId(),
        '',
        '',
        false,
        '账号信息缺少工作区，请重新登录。'
      );
    }
    const secure = await SecureSessionStore.shared().read();
    if (secure.error.length > 0) {
      return new ExternalCalendarSessionState(
        await settings.getServerUrl(),
        await settings.getDeviceId(),
        account.workspaceId,
        '',
        false,
        secure.error
      );
    }
    if (!secure.found) {
      return new ExternalCalendarSessionState(
        await settings.getServerUrl(),
        await settings.getDeviceId(),
        account.workspaceId,
        '',
        false,
        '登录已失效，请到“同步与备份”重新登录。'
      );
    }
    return new ExternalCalendarSessionState(
      await settings.getServerUrl(),
      await settings.getDeviceId(),
      account.workspaceId,
      secure.token,
      true,
      ''
    );
  }
}

function responseText(result: string | Object | ArrayBuffer): string {
  if (typeof result === 'string') {
    if (result.length > MAX_RESPONSE_LENGTH) {
      throw new ExternalCalendarHttpError(
        ExternalErrorKind.protocol,
        'External calendar response is too large',
        0,
        '',
        '读取外部日历'
      );
    }
    return result;
  }
  if (result instanceof ArrayBuffer) {
    if (result.byteLength > MAX_RESPONSE_LENGTH) {
      throw new ExternalCalendarHttpError(
        ExternalErrorKind.protocol,
        'External calendar response is too large',
        0,
        '',
        '读取外部日历'
      );
    }
    return new util.TextDecoder('utf-8').decodeToString(new Uint8Array(result));
  }
  return JSON.stringify(result);
}

function parseApiCode(body: string): string {
  try {
    const decoded = JSON.parse(body) as ApiErrorEnvelopeJson;
    return decoded.error !== undefined && typeof decoded.error.code === 'string'
      ? decoded.error.code
      : '';
  } catch (error) {
    return '';
  }
}

function parseJsonEnvelope<T>(body: string, label: string): T {
  try {
    return JSON.parse(body) as T;
  } catch (error) {
    throw new ExternalCalendarHttpError(
      ExternalErrorKind.protocol,
      `${label} response is not valid JSON`,
      0,
      '',
      '读取外部日历'
    );
  }
}

function encodePath(value: string): string {
  return encodeURIComponent(value);
}

export class ExternalCalendarHttpClient {
  private baseUrl: string;
  private deviceId: string;

  constructor(serverUrl: string, deviceId: string) {
    this.baseUrl = apiBaseUrl(serverUrl);
    this.deviceId = deviceId;
  }

  private headers(token: string): Record<string, string> {
    const headers: Record<string, string> = {
      'Accept': 'application/json',
      'Content-Type': 'application/json',
      'X-Device-Id': this.deviceId
    };
    if (token.length > 0) {
      headers['Authorization'] = `Bearer ${token}`;
    }
    return headers;
  }

  private async request(
    method: http.RequestMethod,
    path: string,
    token: string,
    action: string,
    body: Object | undefined = undefined
  ): Promise<ExternalHttpResponse> {
    if (this.baseUrl.length === 0) {
      throw new ExternalCalendarHttpError(
        ExternalErrorKind.validation,
        'Server URL is empty',
        0,
        '',
        action
      );
    }
    const request = http.createHttp();
    try {
      const options: http.HttpRequestOptions = {
        method: method,
        header: this.headers(token),
        connectTimeout: CONNECT_TIMEOUT_MS,
        readTimeout: READ_TIMEOUT_MS,
        expectDataType: http.HttpDataType.STRING,
        usingCache: false
      };
      if (body !== undefined) {
        options.extraData = JSON.stringify(body);
      }
      const response = await request.request(`${this.baseUrl}${path}`, options);
      const text = response.result === undefined ? '' : responseText(response.result);
      return new ExternalHttpResponse(response.responseCode, text);
    } catch (error) {
      if (error instanceof ExternalCalendarHttpError) {
        throw error;
      }
      // Transport failures are normalized to an actionable network error; the BusinessError text
      // is kept for diagnostics only.
      const businessError = error as BusinessError;
      throw new ExternalCalendarHttpError(
        ExternalErrorKind.network,
        `External calendar network request failed: ${businessError.message}`,
        0,
        '',
        action
      );
    } finally {
      request.destroy();
    }
  }

  private ensureStatus(response: ExternalHttpResponse, accepted: number[], action: string): void {
    if (accepted.indexOf(response.status) >= 0) {
      return;
    }
    const code = parseApiCode(response.body);
    const kind = externalErrorCategory(response.status, code);
    throw new ExternalCalendarHttpError(
      kind,
      `External calendar request returned HTTP ${response.status}`,
      response.status,
      code,
      action
    );
  }

  async listSubscriptions(token: string): Promise<ExternalCalendarSubscription[]> {
    const response = await this.request(
      http.RequestMethod.GET,
      '/external-calendars',
      token,
      '读取订阅'
    );
    this.ensureStatus(response, [200], '读取订阅');
    const decoded = parseJsonEnvelope<ExternalSubscriptionListJson>(
      response.body,
      'external calendars'
    );
    if (!Array.isArray(decoded.subscriptions)) {
      throw new ExternalCalendarHttpError(
        ExternalErrorKind.protocol,
        'External calendar list is missing subscriptions',
        0,
        '',
        '读取订阅'
      );
    }
    return mapExternalSubscriptions(decoded.subscriptions);
  }

  async createSubscription(
    token: string,
    payload: ExternalSubscriptionWriteJson
  ): Promise<ExternalCalendarSubscription> {
    const response = await this.request(
      http.RequestMethod.POST,
      '/external-calendars',
      token,
      '新增订阅',
      payload
    );
    this.ensureStatus(response, [200, 201], '新增订阅');
    const decoded = parseJsonEnvelope<ExternalSubscriptionEnvelopeJson>(
      response.body,
      'external calendar create'
    );
    const mapped = mapExternalCalendarSubscription(decoded.subscription);
    if (mapped === undefined) {
      throw new ExternalCalendarHttpError(
        ExternalErrorKind.protocol,
        'External calendar create response is incomplete',
        0,
        '',
        '新增订阅'
      );
    }
    return mapped;
  }

  async patchSubscription(
    token: string,
    subscriptionId: string,
    payload: ExternalSubscriptionPatchJson
  ): Promise<ExternalCalendarSubscription> {
    const response = await this.request(
      http.RequestMethod.PATCH,
      `/external-calendars/${encodePath(subscriptionId)}`,
      token,
      '更新订阅',
      payload
    );
    this.ensureStatus(response, [200], '更新订阅');
    const decoded = parseJsonEnvelope<ExternalSubscriptionEnvelopeJson>(
      response.body,
      'external calendar patch'
    );
    const mapped = mapExternalCalendarSubscription(decoded.subscription);
    if (mapped === undefined) {
      throw new ExternalCalendarHttpError(
        ExternalErrorKind.protocol,
        'External calendar patch response is incomplete',
        0,
        '',
        '更新订阅'
      );
    }
    return mapped;
  }

  async deleteSubscription(token: string, subscriptionId: string): Promise<void> {
    const response = await this.request(
      http.RequestMethod.DELETE,
      `/external-calendars/${encodePath(subscriptionId)}`,
      token,
      '删除订阅'
    );
    this.ensureStatus(response, [200, 204], '删除订阅');
  }

  async refreshSubscription(
    token: string,
    subscriptionId: string
  ): Promise<ExternalCalendarSubscription> {
    const response = await this.request(
      http.RequestMethod.POST,
      `/external-calendars/${encodePath(subscriptionId)}/refresh`,
      token,
      '刷新订阅'
    );
    this.ensureStatus(response, [200], '刷新订阅');
    const decoded = parseJsonEnvelope<ExternalSubscriptionEnvelopeJson>(
      response.body,
      'external calendar refresh'
    );
    const mapped = mapExternalCalendarSubscription(decoded.subscription);
    if (mapped === undefined) {
      throw new ExternalCalendarHttpError(
        ExternalErrorKind.protocol,
        'External calendar refresh response is incomplete',
        0,
        '',
        '刷新订阅'
      );
    }
    return mapped;
  }

  async patchCalendar(
    token: string,
    subscriptionId: string,
    calendarId: string,
    payload: ExternalCalendarPatchJson
  ): Promise<ExternalCalendarInfo> {
    const response = await this.request(
      http.RequestMethod.PATCH,
      `/external-calendars/${encodePath(subscriptionId)}/calendars/${encodePath(calendarId)}`,
      token,
      '更新子日历',
      payload
    );
    this.ensureStatus(response, [200], '更新子日历');
    const decoded = parseJsonEnvelope<ExternalCalendarEnvelopeJson>(
      response.body,
      'external calendar child patch'
    );
    const mapped = mapExternalCalendarInfo(decoded.calendar);
    if (mapped === undefined) {
      throw new ExternalCalendarHttpError(
        ExternalErrorKind.protocol,
        'External child calendar patch response is incomplete',
        0,
        '',
        '更新子日历'
      );
    }
    return mapped;
  }

  async listEvents(
    token: string,
    window: ExternalEventWindow
  ): Promise<ExternalCalendarEvent[]> {
    // The server expands recurring events only inside this bounded request window.
    if (!window.isValid()) {
      throw new ExternalCalendarHttpError(
        ExternalErrorKind.validation,
        'External event window is invalid',
        0,
        '',
        '读取外部日程'
      );
    }
    const path = `/external-events?from=${encodeURIComponent(window.from)}` +
      `&to=${encodeURIComponent(window.to)}`;
    const response = await this.request(
      http.RequestMethod.GET,
      path,
      token,
      '读取外部日程'
    );
    this.ensureStatus(response, [200], '读取外部日程');
    const decoded = parseJsonEnvelope<ExternalEventListJson>(
      response.body,
      'external events'
    );
    const rows = externalEventRows(decoded);
    if (rows === undefined) {
      throw new ExternalCalendarHttpError(
        ExternalErrorKind.protocol,
        'External event list is missing events',
        0,
        '',
        '读取外部日程'
      );
    }
    return mapExternalCalendarEvents(rows);
  }
}

export function externalHttpErrorUserMessage(error: Object, action: string): string {
  if (error instanceof ExternalCalendarHttpError) {
    const httpError = error as ExternalCalendarHttpError;
    return httpError.userMessage.length > 0
      ? httpError.userMessage
      : externalErrorMessage(httpError.kind, action);
  }
  return `${action}失败，请稍后重试；旧缓存仍会保留。`;
}

export function externalHttpErrorKind(error: Object): string {
  return error instanceof ExternalCalendarHttpError
    ? (error as ExternalCalendarHttpError).kind
    : ExternalErrorKind.protocol;
}

export function safeExternalHttpDetail(error: Object): string {
  if (error instanceof ExternalCalendarHttpError) {
    return sanitizeExternalServerText((error as ExternalCalendarHttpError).userMessage);
  }
  return '';
}

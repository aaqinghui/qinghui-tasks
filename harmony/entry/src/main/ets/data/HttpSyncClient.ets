// Minimal HTTP transport for auth, metadata, organizer, pull/push and filters. It performs no
// retries or conflict decisions; SyncEngine.ets owns ordering and retry policy. Every response is
// parsed defensively, and HTTP 409 on push/organizer is a first-class conflict result, not an
// error. pullLimit comes from the shared control policy; timeouts and the response cap are local
// constants mirrored in Android HttpSyncClient.kt. Protocol: docs/API.md; counterpart
// app/src/main/java/com/qinghui/tasks/sync/HttpSyncClient.kt.
import {
  OrganizerChange, OrganizerCommand, OrganizerKind, OrganizerPage, OrganizerReceipt,
  ProjectOrganizerData, validOrganizerChange
} from './OrganizerModels';
import { http } from '@kit.NetworkKit';
import { QhControlPolicy } from '../interaction/QhControlPolicy';
import { util } from '@kit.ArkTS';
import { BusinessError } from '@kit.BasicServicesKit';
import {
  ApiErrorEnvelopeJson,
  AuthResponseJson,
  FiltersRequestJson,
  FiltersResponseJson,
  MeResponseJson,
  MetadataResponseJson,
  PullRequestJson,
  PullResponseJson,
  PushConflictEnvelopeJson,
  PushRequestJson,
  PushResponseJson,
  SyncAccount,
  SyncSession
} from './HttpSyncModels';
import { apiBaseUrl, authErrorText } from './AuthFormLogic';

const MAX_RESPONSE_LENGTH: number = 8 * 1024 * 1024;
const CONNECT_TIMEOUT_MS: number = 15000;
const READ_TIMEOUT_MS: number = 30000;

interface LoginRequestJson {
  email: string;
  password: string;
  deviceName: string;
}

interface RegisterRequestJson {
  email: string;
  password: string;
  displayName: string;
  deviceName: string;
}

export class HttpErrorKind {
  static readonly unauthorized: string = 'unauthorized';
  static readonly conflict: string = 'conflict';
  static readonly notFound: string = 'notFound';
  static readonly validation: string = 'validation';
  static readonly rateLimited: string = 'rateLimited';
  static readonly server: string = 'server';
  static readonly network: string = 'network';
  static readonly protocol: string = 'protocol';
}

export class HttpSyncError extends Error {
  kind: string;
  status: number;
  code: string;
  userMessage: string;

  constructor(
    kind: string,
    message: string,
    status: number = 0,
    code: string = '',
    userMessage: string = ''
  ) {
    super(message);
    this.name = 'HttpSyncError';
    this.kind = kind;
    this.status = status;
    this.code = code;
    this.userMessage = userMessage.length > 0 ? userMessage : authErrorText(status, code);
  }
}

class ApiResponse {
  status: number = 0;
  body: string = '';

  constructor(status: number = 0, body: string = '') {
    this.status = status;
    this.body = body;
  }
}

export class PushHttpResult {
  conflict: boolean = false;
  revision: number = 0;
  response: PushResponseJson | undefined = undefined;
  conflictEnvelope: PushConflictEnvelopeJson | undefined = undefined;
}

export class OrganizerHttpResult {
  readonly conflict: boolean;
  readonly change: OrganizerChange;

  constructor(conflict: boolean, change: OrganizerChange) {
    this.conflict = conflict;
    this.change = change;
  }
}

interface OrganizerWriteBody {
  mutationId: string;
  baseVersion: number;
  updatedAt: number;
  updatedBy: string;
  data: Object;
}

interface ProjectWriteBody {
  id?: string;
  name: string;
  color?: string;
  archived?: boolean;
  mutationId: string;
  baseVersion: number;
  updatedAt: number;
  updatedBy: string;
}

function isSuccess(status: number): boolean {
  return status >= 200 && status < 300;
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

function categoryForStatus(status: number, code: string): string {
  if (status === 401) {
    return HttpErrorKind.unauthorized;
  }
  if (status === 409) {
    return HttpErrorKind.conflict;
  }
  if (status === 404) {
    return HttpErrorKind.notFound;
  }
  if (status === 429 || code === 'RATE_LIMITED') {
    return HttpErrorKind.rateLimited;
  }
  if (status >= 500) {
    return HttpErrorKind.server;
  }
  if (status >= 400) {
    return HttpErrorKind.validation;
  }
  return HttpErrorKind.protocol;
}

function responseText(result: string | Object | ArrayBuffer): string {
  if (typeof result === 'string') {
    if (result.length > MAX_RESPONSE_LENGTH) {
      throw new HttpSyncError(
        HttpErrorKind.protocol,
        'Response is too large',
        0,
        '',
        '服务器响应过大，已停止本次同步。'
      );
    }
    return result;
  }
  if (result instanceof ArrayBuffer) {
    if (result.byteLength > MAX_RESPONSE_LENGTH) {
      throw new HttpSyncError(
        HttpErrorKind.protocol,
        'Response is too large',
        0,
        '',
        '服务器响应过大，已停止本次同步。'
      );
    }
    return new util.TextDecoder('utf-8').decodeToString(new Uint8Array(result));
  }
  return JSON.stringify(result);
}

function ensureObject<T>(body: string, label: string): T {
  try {
    return JSON.parse(body) as T;
  } catch (error) {
    throw new HttpSyncError(
      HttpErrorKind.protocol,
      `${label} response is not valid JSON`,
      0,
      '',
      '服务器返回了无法解析的数据，本次同步已停止，任务仍保留在本机。'
    );
  }
}

function sessionFrom(response: AuthResponseJson): SyncSession {
  const token = typeof response.token === 'string' ? response.token : '';
  const user = response.user;
  const workspace = response.workspace;
  if (token.length === 0 || user === undefined || workspace === undefined) {
    throw new HttpSyncError(
      HttpErrorKind.protocol,
      'Auth response misses required fields',
      0,
      '',
      '登录响应不完整，请检查服务器版本。'
    );
  }
  const account = new SyncAccount(
    typeof user.id === 'string' ? user.id : '',
    typeof user.email === 'string' ? user.email : '',
    typeof user.displayName === 'string' ? user.displayName : '',
    typeof workspace.id === 'string' ? workspace.id : '',
    typeof workspace.name === 'string' ? workspace.name : '',
    typeof workspace.revision === 'number' ? workspace.revision : 0
  );
  if (!account.isValid()) {
    throw new HttpSyncError(
      HttpErrorKind.protocol,
      'Auth response account is incomplete',
      0,
      '',
      '登录响应缺少账号或工作区信息。'
    );
  }
  return new SyncSession(
    token,
    typeof response.expiresAt === 'string' ? response.expiresAt : '',
    account
  );
}

export class HttpSyncClient {
  private baseUrl: string;
  private deviceId: string;

  constructor(serverUrl: string, deviceId: string) {
    this.baseUrl = apiBaseUrl(serverUrl);
    this.deviceId = deviceId;
  }

  setServerUrl(serverUrl: string): void {
    this.baseUrl = apiBaseUrl(serverUrl);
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
    body: Object | undefined = undefined
  ): Promise<ApiResponse> {
    if (this.baseUrl.length === 0) {
      throw new HttpSyncError(
        HttpErrorKind.validation,
        'Server URL is empty',
        0,
        '',
        '请先填写清辉服务器地址。'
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
      return new ApiResponse(response.responseCode, text);
    } catch (error) {
      if (error instanceof HttpSyncError) {
        throw error;
      }
      const businessError = error as BusinessError;
      throw new HttpSyncError(
        HttpErrorKind.network,
        `Network request failed: ${businessError.message}`,
        0,
        '',
        '网络请求失败，任务仍保存在本机，可稍后重试。'
      );
    } finally {
      request.destroy();
    }
  }

  private ensureStatus(response: ApiResponse, accepted: number[]): void {
    if (accepted.indexOf(response.status) >= 0) {
      return;
    }
    const code = parseApiCode(response.body);
    throw new HttpSyncError(
      categoryForStatus(response.status, code),
      `Unexpected HTTP status ${response.status}`,
      response.status,
      code,
      authErrorText(response.status, code)
    );
  }

  async login(email: string, password: string, deviceName: string): Promise<SyncSession> {
    const payload: LoginRequestJson = {
      email: email.trim(),
      password: password,
      deviceName: deviceName
    };
    const response = await this.request(http.RequestMethod.POST, '/auth/login', '', payload);
    this.ensureStatus(response, [200]);
    return sessionFrom(ensureObject<AuthResponseJson>(response.body, 'login'));
  }

  async register(
    email: string,
    password: string,
    displayName: string,
    deviceName: string
  ): Promise<SyncSession> {
    const payload: RegisterRequestJson = {
      email: email.trim(),
      password: password,
      displayName: displayName.trim(),
      deviceName: deviceName
    };
    const response = await this.request(http.RequestMethod.POST, '/auth/register', '', payload);
    this.ensureStatus(response, [200, 201]);
    return sessionFrom(ensureObject<AuthResponseJson>(response.body, 'register'));
  }

  async me(token: string): Promise<MeResponseJson> {
    const response = await this.request(http.RequestMethod.GET, '/me', token);
    this.ensureStatus(response, [200]);
    return ensureObject<MeResponseJson>(response.body, 'me');
  }

  async logout(token: string): Promise<void> {
    const response = await this.request(http.RequestMethod.POST, '/auth/logout', token);
    this.ensureStatus(response, [204]);
  }

  async metadata(token: string): Promise<MetadataResponseJson> {
    const response = await this.request(http.RequestMethod.GET, '/metadata', token);
    this.ensureStatus(response, [200]);
    return ensureObject<MetadataResponseJson>(response.body, 'metadata');
  }

  async pullOrganizer(token: string, cursor: number): Promise<OrganizerPage | undefined> {
    const result = await this.request(http.RequestMethod.GET, `/organizer/changes?since=${cursor}&limit=200`, token);
    if (result.status === 404) {
      // Older servers do not expose organizer changes; treat it as "nothing to pull".
      return undefined;
    }
    this.ensureStatus(result, [200]);
    const page = ensureObject<OrganizerPage>(result.body, 'organizer changes');
    if (page === null || !Array.isArray(page.changes) || !Number.isSafeInteger(page.nextCursor) ||
      page.nextCursor < cursor || typeof page.hasMore !== 'boolean' ||
      (page.hasMore && page.nextCursor === cursor) ||
      page.changes.some((change: OrganizerChange) => !validOrganizerChange(change) ||
        change.revision <= cursor || change.revision > page.nextCursor)) {
      throw new HttpSyncError(HttpErrorKind.protocol, 'Invalid organizer changes page', 0, '',
        '计划与清单同步响应不完整，请检查服务器版本。');
    }
    return page;
  }

  async writeOrganizer(token: string, command: OrganizerCommand): Promise<OrganizerHttpResult> {
    const id = encodeURIComponent(command.id);
    const isProject = command.kind === OrganizerKind.project;
    const createProject = isProject && command.baseVersion === 0;
    let result: ApiResponse;
    if (isProject) {
      const projectData = command.data as ProjectOrganizerData;
      const body: ProjectWriteBody = {
        id: createProject ? command.id : undefined,
        name: projectData.name,
        color: projectData.color,
        archived: projectData.archived,
        mutationId: command.mutationId, baseVersion: command.baseVersion,
        updatedAt: command.updatedAt, updatedBy: this.deviceId
      };
      result = await this.request(createProject ? http.RequestMethod.POST : http.RequestMethod.PATCH,
        createProject ? '/projects' : `/projects/${id}`, token, body);
    } else {
      const body: OrganizerWriteBody = {
        mutationId: command.mutationId, baseVersion: command.baseVersion,
        updatedAt: command.updatedAt, updatedBy: this.deviceId, data: command.data
      };
      result = await this.request(http.RequestMethod.PUT, `/organizer/${command.kind}/${id}`, token, body);
    }
    const conflict = result.status === 409 && parseApiCode(result.body) === 'CONFLICT';
    // A 409 CONFLICT is a successful exchange of versions: return the server entity so the
    // organizer store can record the remote side.
    if (!conflict) {
      this.ensureStatus(result, [createProject ? 201 : 200]);
    }
    const receipt = ensureObject<OrganizerReceipt>(result.body, 'organizer write');
    let entity = receipt?.entity;
    const project = receipt?.project;
    if (isProject && project !== undefined && project !== null) {
      const data: ProjectOrganizerData = {
        name: project.name,
        color: project.color,
        archived: project.archived
      };
      entity = {
        kind: OrganizerKind.project, id: project.id, version: project.version, modifiedAt: project.modifiedAt, data: data
      };
    }
    if (entity === undefined || entity === null || entity.kind !== command.kind || entity.id !== command.id) {
      throw new HttpSyncError(HttpErrorKind.protocol, 'Missing organizer write entity', 0, '',
        '组织数据写入回执缺少实体，待重试确认。');
    }
    const change: OrganizerChange = { revision: receipt.revision, entity: entity };
    if (!validOrganizerChange(change) || (!conflict && entity.version < Math.max(1, command.baseVersion))) {
      throw new HttpSyncError(HttpErrorKind.protocol, 'Invalid organizer write receipt', 0, '',
        '组织数据写入回执不完整，待重试确认。');
    }
    return new OrganizerHttpResult(conflict, change);
  }

  async pull(token: string, sinceRevision: number): Promise<PullResponseJson> {
    const payload: PullRequestJson = {
      sinceRevision: Math.max(0, sinceRevision),
      deviceId: this.deviceId,
      limit: QhControlPolicy.syncPullLimit
    };
    const response = await this.request(http.RequestMethod.POST, '/sync/pull', token, payload);
    this.ensureStatus(response, [200]);
    return ensureObject<PullResponseJson>(response.body, 'pull');
  }

  async push(token: string, payload: PushRequestJson): Promise<PushHttpResult> {
    const response = await this.request(http.RequestMethod.POST, '/sync/push', token, payload);
    if (response.status === 409) {
      // Conflicts arrive as HTTP 409 with the server entities; convert them into a result so the
      // caller can store a conflict snapshot instead of failing the run.
      const result = new PushHttpResult();
      result.conflict = true;
      result.conflictEnvelope =
        ensureObject<PushConflictEnvelopeJson>(response.body, 'push conflict');
      result.revision = result.conflictEnvelope.revision === undefined
        ? 0
        : result.conflictEnvelope.revision;
      return result;
    }
    this.ensureStatus(response, [200]);
    const result = new PushHttpResult();
    result.response = ensureObject<PushResponseJson>(response.body, 'push');
    result.revision = result.response.revision === undefined ? 0 : result.response.revision;
    return result;
  }

  async syncFilters(token: string, payload: FiltersRequestJson): Promise<FiltersResponseJson> {
    const response = await this.request(http.RequestMethod.POST, '/filters/sync', token, payload);
    this.ensureStatus(response, [200]);
    return ensureObject<FiltersResponseJson>(response.body, 'filters');
  }
}

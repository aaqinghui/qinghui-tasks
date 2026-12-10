// Pure mapping and window rules for read-only external calendars (ICS/WebDAV subscriptions).
// External events never enter task tables or the sync oplog; they are cached separately by
// ExternalCalendarCache.ets and merged only at render time. Identity is subscriptionId +
// calendarId + (event id or uid/start), the same key Android uses. Server payloads are untrusted:
// lengths are capped, invalid rows are dropped and error text is sanitized before display.
import {
  CalendarViewMode,
  calendarRangeDates,
  monthEnd,
  monthStart,
  parseClockMinutes
} from './CalendarViewLogic';
import { addDaysIso, daysBetweenIso, isValidIsoDate } from './RepeatProjection';
import { QhControlPolicy } from '../interaction/QhControlPolicy';
import {
  ExternalAgendaData,
  ExternalAgendaDay,
  ExternalCalendarEvent,
  ExternalCalendarInfo,
  ExternalCalendarInfoJson,
  ExternalCalendarSubscription,
  ExternalEventJson,
  ExternalEventListJson,
  ExternalEventWindow,
  ExternalSubscriptionForm,
  ExternalSubscriptionFormErrors,
  ExternalSubscriptionJson,
  ExternalTimedOccurrence
} from './ExternalCalendarModels';

export const EXTERNAL_CALENDAR_DEFAULT_COLOR: string = '#5479D4';
export const EXTERNAL_CALENDAR_MAX_WINDOW_DAYS: number = QhControlPolicy.externalCalendarMaxWindowDays;
export const EXTERNAL_CALENDAR_MAX_EVENTS: number = QhControlPolicy.externalCalendarMaxEvents;
export const EXTERNAL_CALENDAR_MAX_CALENDARS: number = QhControlPolicy.externalCalendarMaxCalendars;
export const EXTERNAL_CALENDAR_CACHE_TTL_MS: number = QhControlPolicy.externalCalendarTtlMinutes * 60 * 1000;

export class ExternalSubscriptionStatus {
  static readonly ok: string = 'ok';
  static readonly pending: string = 'pending';
  static readonly error: string = 'error';
  static readonly disabled: string = 'disabled';
  static readonly unknown: string = 'unknown';
}

export class ExternalErrorKind {
  static readonly unauthorized: string = 'unauthorized';
  static readonly notFound: string = 'notFound';
  static readonly validation: string = 'validation';
  static readonly rateLimited: string = 'rateLimited';
  static readonly upstream: string = 'upstream';
  static readonly server: string = 'server';
  static readonly network: string = 'network';
  static readonly protocol: string = 'protocol';
}

function stringValue(value: string | undefined, maxLength: number): string {
  if (typeof value !== 'string') {
    return '';
  }
  const text = value.trim();
  return text.length > maxLength ? text.substring(0, maxLength) : text;
}

function booleanValue(value: boolean | undefined, fallback: boolean): boolean {
  return typeof value === 'boolean' ? value : fallback;
}

function normalizedKind(value: string | undefined): string {
  const kind = stringValue(value, 16).toLowerCase();
  return kind === 'caldav' ? 'caldav' : 'ics';
}

function normalizedStatus(value: string | undefined): string {
  const status = stringValue(value, 24).toLowerCase();
  if (status === 'ok' || status === 'error' || status === 'pending') {
    return status;
  }
  return 'pending';
}

export function isValidExternalColor(value: string): boolean {
  return /^#[0-9a-fA-F]{6}$/.test(value.trim());
}

export function normalizeExternalColor(value: string): string {
  const color = value.trim().toUpperCase();
  return isValidExternalColor(color) ? color : EXTERNAL_CALENDAR_DEFAULT_COLOR;
}

export function sanitizeExternalServerText(value: string, maxLength: number = 180): string {
  // Server error text can echo subscription URLs or credentials; strip them before display/logging.
  let text = value.replace(/\r?\n/g, ' ').trim();
  text = text.replace(/https?:\/\/[^\s]+/gi, '[地址已隐藏]');
  text = text.replace(/webcal:\/\/[^\s]+/gi, '[地址已隐藏]');
  text = text.replace(/Bearer\s+[^\s]+/gi, '[凭据已隐藏]');
  text = text.replace(/(password|secret|token|authorization)\s*[:=]\s*[^\s]+/gi, '[凭据已隐藏]');
  return text.length > maxLength ? `${text.substring(0, maxLength)}…` : text;
}

export function externalSubscriptionErrorText(value: string): string {
  const raw = value.trim();
  if (raw.length === 0) {
    return '';
  }
  const lower = raw.toLowerCase();
  if (lower.indexOf('connection refused') >= 0 ||
    lower.indexOf('dial tcp') >= 0 ||
    lower.indexOf('no such host') >= 0 ||
    lower.indexOf('i/o timeout') >= 0 ||
    lower.indexOf('timeout') >= 0) {
    return '无法连接订阅地址，请检查地址、网络或服务器访问权限。';
  }
  if (lower.indexOf('401') >= 0 ||
    lower.indexOf('unauthorized') >= 0 ||
    lower.indexOf('authentication') >= 0) {
    return '订阅账号验证失败，请检查用户名或应用专用密码。';
  }
  if (lower.indexOf('403') >= 0 || lower.indexOf('forbidden') >= 0) {
    return '没有读取该日历的权限，请检查账号授权。';
  }
  if (lower.indexOf('404') >= 0 || lower.indexOf('not found') >= 0) {
    return '日历地址不存在或已失效，请检查订阅地址。';
  }
  if (lower.indexOf('caldav') >= 0 || lower.indexOf('report returned') >= 0) {
    return 'CalDAV 服务返回错误，请检查地址、账号权限或稍后重试。';
  }
  return '外部日历服务返回错误，请检查订阅配置后重试。';
}

export function mapExternalCalendarInfo(
  json: ExternalCalendarInfoJson | undefined
): ExternalCalendarInfo | undefined {
  if (json === undefined) {
    return undefined;
  }
  const id = stringValue(json.id, 96);
  if (id.length === 0) {
    return undefined;
  }
  return new ExternalCalendarInfo(
    id,
    stringValue(json.name, 200),
    stringValue(json.description, 2000),
    normalizeExternalColor(typeof json.color === 'string' ? json.color : ''),
    booleanValue(json.enabled, true),
    booleanValue(json.readOnly, true),
    stringValue(json.updatedAt, 64)
  );
}

export function mapExternalCalendarSubscription(
  json: ExternalSubscriptionJson | undefined
): ExternalCalendarSubscription | undefined {
  if (json === undefined) {
    return undefined;
  }
  const id = stringValue(json.id, 64);
  if (id.length === 0) {
    return undefined;
  }
  const calendars: ExternalCalendarInfo[] = [];
  const rawCalendars = Array.isArray(json.calendars) ? json.calendars : [];
  for (let index = 0; index < rawCalendars.length &&
    calendars.length < EXTERNAL_CALENDAR_MAX_CALENDARS; index += 1) {
    const calendar = mapExternalCalendarInfo(rawCalendars[index]);
    if (calendar !== undefined &&
      !calendars.some((item: ExternalCalendarInfo) => item.id === calendar.id)) {
      calendars.push(calendar);
    }
  }
  calendars.sort((left: ExternalCalendarInfo, right: ExternalCalendarInfo) =>
    left.name.localeCompare(right.name));
  return new ExternalCalendarSubscription(
    id,
    normalizedKind(json.kind),
    stringValue(json.name, 120),
    stringValue(json.url, 2048),
    stringValue(json.username, 255),
    normalizeExternalColor(typeof json.color === 'string' ? json.color : ''),
    booleanValue(json.enabled, true),
    normalizedStatus(json.status),
    externalSubscriptionErrorText(typeof json.lastError === 'string' ? json.lastError : ''),
    stringValue(typeof json.lastSyncedAt === 'string' ? json.lastSyncedAt : '', 64),
    stringValue(json.createdAt, 64),
    stringValue(json.updatedAt, 64),
    calendars
  );
}

export function mapExternalSubscriptions(
  rows: ExternalSubscriptionJson[]
): ExternalCalendarSubscription[] {
  const result: ExternalCalendarSubscription[] = [];
  for (let index = 0; index < rows.length; index += 1) {
    const mapped = mapExternalCalendarSubscription(rows[index]);
    if (mapped !== undefined &&
      !result.some((item: ExternalCalendarSubscription) => item.id === mapped.id)) {
      result.push(mapped);
    }
  }
  result.sort((left: ExternalCalendarSubscription, right: ExternalCalendarSubscription) => {
    if (left.createdAt.length > 0 && right.createdAt.length > 0 &&
      left.createdAt !== right.createdAt) {
      return left.createdAt < right.createdAt ? -1 : 1;
    }
    return left.name.localeCompare(right.name);
  });
  return result;
}

function validClock(value: string): boolean {
  return value.length === 0 || parseClockMinutes(value) >= 0;
}

export function externalEventIdentity(event: ExternalCalendarEvent): string {
  // Some servers omit the event id; fall back to uid + start so one event keeps a single cache key.
  const eventId = event.id.length > 0
    ? event.id
    : `${event.uid}:${event.startDate}:${event.startTime}`;
  return `${event.subscriptionId}\u001f${event.calendarId}\u001f${eventId}`;
}

export function mapExternalCalendarEvent(
  json: ExternalEventJson | undefined
): ExternalCalendarEvent | undefined {
  if (json === undefined) {
    return undefined;
  }
  const id = stringValue(json.id, 160);
  const uid = stringValue(json.uid, 512);
  if (id.length === 0 && uid.length === 0) {
    return undefined;
  }
  const startDate = stringValue(json.startDate, 10);
  const rawEndDate = stringValue(json.endDate, 10);
  if (!isValidIsoDate(startDate)) {
    return undefined;
  }
  const endDate = isValidIsoDate(rawEndDate) && rawEndDate >= startDate
    ? rawEndDate
    : startDate;
  const allDay = json.allDay === true;
  const startTime = allDay ? '' : stringValue(json.startTime, 5);
  const endTime = allDay ? '' : stringValue(json.endTime, 5);
  if (!validClock(startTime) || !validClock(endTime)) {
    return undefined;
  }
  const subscriptionId = stringValue(json.subscriptionId, 64);
  const calendarId = stringValue(json.calendarId, 96);
  if (subscriptionId.length === 0 && calendarId.length === 0 && id.length === 0) {
    return undefined;
  }
  return new ExternalCalendarEvent(
    id,
    subscriptionId,
    calendarId,
    stringValue(json.calendarName, 200),
    normalizeExternalColor(typeof json.calendarColor === 'string' ? json.calendarColor : ''),
    uid,
    stringValue(json.title, 1000).length > 0 ? stringValue(json.title, 1000) : '未命名日程',
    stringValue(json.description, 20000),
    stringValue(json.location, 2000),
    startDate,
    endDate,
    startTime,
    endTime,
    allDay || startTime.length === 0,
    stringValue(json.timezone, 64),
    stringValue(json.status, 32).length > 0 ? stringValue(json.status, 32) : 'confirmed',
    stringValue(json.sourceName, 200).length > 0
      ? stringValue(json.sourceName, 200)
      : stringValue(json.calendarName, 200),
    json.recurring === true,
    stringValue(json.url, 2048)
  );
}

// Older servers serialize an empty results slice as JSON null. A missing envelope is a protocol error.
export function externalEventRows(envelope?: ExternalEventListJson): ExternalEventJson[] | undefined {
  if (envelope?.events === null) { return []; }
  return Array.isArray(envelope?.events) ? envelope?.events ?? [] : undefined;
}

export function mapExternalCalendarEvents(
  rows: ExternalEventJson[]
): ExternalCalendarEvent[] {
  const result: ExternalCalendarEvent[] = [];
  const seen: Record<string, boolean> = {};
  for (let index = 0; index < rows.length; index += 1) {
    if (result.length >= EXTERNAL_CALENDAR_MAX_EVENTS) {
      break;
    }
    const mapped = mapExternalCalendarEvent(rows[index]);
    if (mapped === undefined) {
      continue;
    }
    const key = externalEventIdentity(mapped);
    if (seen[key] === true) {
      continue;
    }
    seen[key] = true;
    result.push(mapped);
  }
  return result;
}

function normalizedUrl(value: string): string {
  return value.trim();
}

function validSubscriptionUrl(value: string, kind: string): boolean {
  const url = normalizedUrl(value).toLowerCase();
  if (url.length === 0 || url.length > 2048) {
    return false;
  }
  if (kind === 'caldav') {
    return url.startsWith('https://') || url.startsWith('http://');
  }
  return url.startsWith('https://') ||
    url.startsWith('http://') ||
    url.startsWith('webcal://');
}

export function validateExternalSubscriptionForm(
  form: ExternalSubscriptionForm,
  isEdit: boolean
): ExternalSubscriptionFormErrors {
  const errors = new ExternalSubscriptionFormErrors();
  const kind = form.kind === 'caldav' ? 'caldav' : 'ics';
  const name = form.name.trim();
  if (isEdit && name.length === 0) {
    errors.name = '请填写订阅名称。';
  } else if (name.length > 120) {
    errors.name = '订阅名称不能超过 120 个字符。';
  }
  if ((!isEdit && form.url.trim().length === 0) ||
    (form.url.trim().length > 0 && !validSubscriptionUrl(form.url, kind))) {
    errors.url = kind === 'caldav'
      ? '请填写 http:// 或 https:// 开头的 CalDAV 地址。'
      : '请填写 http://、https:// 或 webcal:// 开头的日历地址。';
  }
  if (form.username.trim().length > 255) {
    errors.username = '用户名不能超过 255 个字符。';
  }
  if (form.password.length > 512) {
    errors.password = '密码不能超过 512 个字符。';
  }
  if (!isEdit && kind === 'caldav') {
    if (form.username.trim().length === 0) {
      errors.username = 'CalDAV 订阅需要用户名。';
    }
  }
  if (!isValidExternalColor(form.color)) {
    errors.color = '请选择有效颜色。';
  }
  return errors;
}

export function externalSubscriptionActionPayload(
  form: ExternalSubscriptionForm,
  isEdit: boolean
): ExternalSubscriptionForm {
  return new ExternalSubscriptionForm(
    form.kind === 'caldav' ? 'caldav' : 'ics',
    form.name.trim(),
    form.url.trim(),
    form.username.trim(),
    form.password,
    normalizeExternalColor(form.color),
    form.enabled
  );
}

export function externalCalendarWindow(
  mode: string,
  selectedDate: string,
  month: string
): ExternalEventWindow {
  // The fetch window always matches the visible view; the year view requests a full year, which is
  // the largest window the UI asks for and stays well under the 3660-day policy cap.
  if (mode === CalendarViewMode.year && isValidIsoDate(selectedDate)) {
    const year = selectedDate.substring(0, 4);
    return new ExternalEventWindow(year + '-01-01', year + '-12-31');
  }
  if (mode === CalendarViewMode.month) {
    const from = monthStart(month);
    const to = monthEnd(month);
    return new ExternalEventWindow(from, to);
  }
  if (mode === CalendarViewMode.list ||
    mode === CalendarViewMode.day ||
    mode === CalendarViewMode.threeDay ||
    mode === CalendarViewMode.week) {
    const dates = calendarRangeDates(selectedDate, mode);
    if (dates.length === 0) {
      return new ExternalEventWindow();
    }
    return new ExternalEventWindow(dates[0], dates[dates.length - 1]);
  }
  return new ExternalEventWindow();
}

export function externalWindowIsBounded(window: ExternalEventWindow): boolean {
  if (!window.isValid()) {
    return false;
  }
  const days = daysBetweenIso(window.from, window.to);
  return days >= 0 && days <= EXTERNAL_CALENDAR_MAX_WINDOW_DAYS;
}

export function externalCacheWindowCovers(
  cachedFrom: string,
  cachedTo: string,
  requestedFrom: string,
  requestedTo: string
): boolean {
  return isValidIsoDate(cachedFrom) &&
    isValidIsoDate(cachedTo) &&
    isValidIsoDate(requestedFrom) &&
    isValidIsoDate(requestedTo) &&
    cachedFrom <= requestedFrom &&
    cachedTo >= requestedTo;
}

export function externalCacheShouldClear(ownerWorkspaceId: string, workspaceId: string): boolean {
  // Cache rows are namespaced by workspace; a different workspace invalidates the whole cache.
  return ownerWorkspaceId.length > 0 &&
    workspaceId.length > 0 &&
    ownerWorkspaceId !== workspaceId;
}

export function externalSubscriptionIdsToPrune(
  previousIds: string[],
  nextIds: string[]
): string[] {
  const keep: Record<string, boolean> = {};
  nextIds.forEach((id: string) => {
    if (id.length > 0) {
      keep[id] = true;
    }
  });
  const seen: Record<string, boolean> = {};
  return previousIds.filter((id: string) => {
    if (id.length === 0 || keep[id] === true || seen[id] === true) {
      return false;
    }
    seen[id] = true;
    return true;
  });
}

export function filterExternalEventsToWindow(
  events: ExternalCalendarEvent[],
  window: ExternalEventWindow
): ExternalCalendarEvent[] {
  if (!window.isValid()) {
    return [];
  }
  return events.filter((event: ExternalCalendarEvent) =>
    event.startDate <= window.to && event.endDate >= window.from);
}

export function externalEventOnDate(event: ExternalCalendarEvent, date: string): boolean {
  return isValidIsoDate(date) && event.startDate <= date && event.endDate >= date;
}

export function externalEventsForDate(
  events: ExternalCalendarEvent[],
  date: string
): ExternalCalendarEvent[] {
  const result = events.filter((event: ExternalCalendarEvent) =>
    externalEventOnDate(event, date));
  result.sort(compareExternalEvents);
  return result;
}

function compareExternalEvents(left: ExternalCalendarEvent, right: ExternalCalendarEvent): number {
  if (left.allDay !== right.allDay) {
    return left.allDay ? -1 : 1;
  }
  const leftTime = left.startTime.length > 0 ? left.startTime : '00:00';
  const rightTime = right.startTime.length > 0 ? right.startTime : '00:00';
  if (leftTime !== rightTime) {
    return leftTime < rightTime ? -1 : 1;
  }
  return left.title.localeCompare(right.title);
}

export function externalEventCountForDates(
  events: ExternalCalendarEvent[],
  dates: string[]
): number {
  let count = 0;
  for (let index = 0; index < dates.length; index += 1) {
    count += externalEventsForDate(events, dates[index]).length;
  }
  return count;
}

export function externalEventCountForMonth(
  events: ExternalCalendarEvent[],
  month: string
): number {
  const start = monthStart(month);
  const end = monthEnd(month);
  if (start.length === 0 || end.length === 0) {
    return 0;
  }
  let count = 0;
  let cursor = start;
  while (cursor <= end) {
    count += externalEventsForDate(events, cursor).length;
    cursor = addDaysIso(cursor, 1);
  }
  return count;
}

export function buildExternalAgenda(
  events: ExternalCalendarEvent[],
  dates: string[]
): ExternalAgendaData {
  const result = new ExternalAgendaData();
  for (let dateIndex = 0; dateIndex < dates.length; dateIndex += 1) {
    const date = dates[dateIndex];
    const day = new ExternalAgendaDay(date);
    const dayEvents = externalEventsForDate(events, date);
    for (let eventIndex = 0; eventIndex < dayEvents.length; eventIndex += 1) {
      const event = dayEvents[eventIndex];
      if (event.allDay) {
        day.allDayEvents.push(event);
        continue;
      }
      // Clamp to the rendered day: a multi-day event occupies 00:00–24:00 on middle days and a
      // partial range on its first/last day.
      let startMinutes = date === event.startDate ? parseClockMinutes(event.startTime) : 0;
      let endMinutes = date === event.endDate ? parseClockMinutes(event.endTime) : 24 * 60;
      if (startMinutes < 0) {
        startMinutes = 0;
      }
      if (endMinutes < 0 || endMinutes <= startMinutes) {
        endMinutes = Math.min(24 * 60, startMinutes + 60);
      }
      day.timedEvents.push(new ExternalTimedOccurrence(event, startMinutes, endMinutes));
    }
    day.timedEvents.sort((left: ExternalTimedOccurrence, right: ExternalTimedOccurrence) => {
      if (left.startMinutes !== right.startMinutes) {
        return left.startMinutes - right.startMinutes;
      }
      return left.event.title.localeCompare(right.event.title);
    });
    result.totalEvents += day.allDayEvents.length + day.timedEvents.length;
    result.days.push(day);
  }
  return result;
}

export function upsertExternalSubscription(
  subscriptions: ExternalCalendarSubscription[],
  updated: ExternalCalendarSubscription
): ExternalCalendarSubscription[] {
  const result: ExternalCalendarSubscription[] = [];
  let replaced = false;
  for (let index = 0; index < subscriptions.length; index += 1) {
    if (subscriptions[index].id === updated.id) {
      result.push(updated);
      replaced = true;
    } else {
      result.push(subscriptions[index]);
    }
  }
  if (!replaced) {
    result.push(updated);
  }
  result.sort((left: ExternalCalendarSubscription, right: ExternalCalendarSubscription) =>
    left.name.localeCompare(right.name));
  return result;
}

export function removeExternalSubscription(
  subscriptions: ExternalCalendarSubscription[],
  id: string
): ExternalCalendarSubscription[] {
  return subscriptions.filter((item: ExternalCalendarSubscription) => item.id !== id);
}

export function externalSubscriptionStatus(subscription: ExternalCalendarSubscription): string {
  if (!subscription.enabled) {
    return ExternalSubscriptionStatus.disabled;
  }
  if (subscription.status === ExternalSubscriptionStatus.error ||
    subscription.lastError.length > 0) {
    return ExternalSubscriptionStatus.error;
  }
  if (subscription.status === ExternalSubscriptionStatus.pending) {
    return ExternalSubscriptionStatus.pending;
  }
  if (subscription.status === ExternalSubscriptionStatus.ok) {
    return ExternalSubscriptionStatus.ok;
  }
  return ExternalSubscriptionStatus.unknown;
}

export function externalSubscriptionStatusLabel(
  subscription: ExternalCalendarSubscription
): string {
  const status = externalSubscriptionStatus(subscription);
  if (status === ExternalSubscriptionStatus.disabled) {
    return '已停用';
  }
  if (status === ExternalSubscriptionStatus.error) {
    return '同步失败';
  }
  if (status === ExternalSubscriptionStatus.pending) {
    return '等待首次同步';
  }
  if (status === ExternalSubscriptionStatus.ok) {
    return subscription.lastSyncedAt.length > 0 ? '同步正常' : '已连接';
  }
  return '状态未知';
}

export function externalSubscriptionTypeLabel(subscription: ExternalCalendarSubscription): string {
  if (subscription.kind === 'caldav') {
    return 'CalDAV';
  }
  return subscription.url.toLowerCase().startsWith('webcal://')
    ? 'WebCal'
    : 'ICS / WebCal';
}

export function formatExternalTimestamp(value: string): string {
  if (value.length === 0) {
    return '';
  }
  const epoch = Date.parse(value);
  if (!Number.isFinite(epoch)) {
    return '';
  }
  const date = new Date(epoch);
  const pad = (number: number): string => number < 10 ? `0${number}` : `${number}`;
  return `${date.getMonth() + 1}月${date.getDate()}日 ${pad(date.getHours())}:${pad(date.getMinutes())}`;
}

export function externalSubscriptionLastSyncLabel(
  subscription: ExternalCalendarSubscription
): string {
  const formatted = formatExternalTimestamp(subscription.lastSyncedAt);
  if (formatted.length > 0) {
    return `最近成功 ${formatted}`;
  }
  if (!subscription.enabled) {
    return '停用后不会自动刷新';
  }
  return '尚未成功同步';
}

export function externalEventTimeLabel(event: ExternalCalendarEvent): string {
  if (event.allDay) {
    return event.endDate > event.startDate ? '全天 · 跨日' : '全天';
  }
  if (event.startTime.length === 0) {
    return '未指定时间';
  }
  const suffix = event.endDate > event.startDate ? ' · 跨日' : '';
  if (event.endTime.length === 0) {
    return `${event.startTime}${suffix}`;
  }
  return `${event.startTime}–${event.endTime}${suffix}`;
}

export function externalEventDateLabel(event: ExternalCalendarEvent): string {
  if (event.startDate === event.endDate) {
    return event.startDate;
  }
  return `${event.startDate} 至 ${event.endDate}`;
}

export function externalEventStatusLabel(value: string): string {
  if (value === 'confirmed') {
    return '已确认';
  }
  if (value === 'tentative') {
    return '暂定';
  }
  if (value === 'cancelled' || value === 'canceled') {
    return '已取消';
  }
  return value.length > 0 ? value : '未知';
}

export function externalErrorCategory(status: number, code: string): string {
  if (status === 401) {
    return ExternalErrorKind.unauthorized;
  }
  if (status === 404) {
    return ExternalErrorKind.notFound;
  }
  if (status === 429 || code === 'RATE_LIMITED') {
    return ExternalErrorKind.rateLimited;
  }
  if (status === 502 || code === 'UPSTREAM') {
    return ExternalErrorKind.upstream;
  }
  if (status >= 500) {
    return ExternalErrorKind.server;
  }
  if (status >= 400) {
    return ExternalErrorKind.validation;
  }
  return ExternalErrorKind.protocol;
}

export function externalErrorMessage(kind: string, action: string): string {
  if (kind === ExternalErrorKind.unauthorized) {
    return '登录已失效，请到“同步与备份”重新登录。';
  }
  if (kind === ExternalErrorKind.notFound) {
    return '订阅或日历已不存在，请刷新列表后重试。';
  }
  if (kind === ExternalErrorKind.network) {
    return `${action}时无法连接服务器，旧缓存仍会保留；请检查网络后重试。`;
  }
  if (kind === ExternalErrorKind.upstream) {
    return '日历服务暂时无法读取，请检查订阅地址、账号权限或稍后重试。';
  }
  if (kind === ExternalErrorKind.rateLimited) {
    return '刷新过于频繁，请稍后再试；已保存的外部日程不会丢失。';
  }
  if (kind === ExternalErrorKind.validation) {
    return `${action}失败，请检查订阅地址和凭据后重试。`;
  }
  if (kind === ExternalErrorKind.server) {
    return '服务器暂时不可用，旧缓存仍会保留，请稍后重试。';
  }
  return '服务器返回了无法识别的外部日历数据，本次刷新未覆盖旧缓存。';
}

export function externalEventsMissingFromCache(
  cached: ExternalCalendarEvent[],
  remote: ExternalCalendarEvent[]
): ExternalCalendarEvent[] {
  const seen: Record<string, boolean> = {};
  remote.forEach((event: ExternalCalendarEvent) => {
    seen[externalEventIdentity(event)] = true;
  });
  return cached.filter((event: ExternalCalendarEvent) => seen[externalEventIdentity(event)] !== true);
}

// Read-only external calendar wire and view models shared with Android data/ExternalCalendar.kt.
// JSON interfaces mirror the server payloads (optional because servers evolve independently);
// dates are ISO date-only strings and times HH:mm, empty when absent. The UI never writes these.
export interface ExternalCalendarInfoJson {
  id?: string;
  name?: string;
  description?: string;
  color?: string;
  enabled?: boolean;
  readOnly?: boolean;
  updatedAt?: string;
}

export interface ExternalSubscriptionJson {
  id?: string;
  kind?: string;
  name?: string;
  url?: string;
  username?: string;
  color?: string;
  enabled?: boolean;
  status?: string;
  lastError?: string;
  lastSyncedAt?: string | null;
  createdAt?: string;
  updatedAt?: string;
  calendars?: ExternalCalendarInfoJson[];
}

export interface ExternalSubscriptionListJson {
  subscriptions?: ExternalSubscriptionJson[];
}

export interface ExternalSubscriptionEnvelopeJson {
  subscription?: ExternalSubscriptionJson;
}

export interface ExternalCalendarEnvelopeJson {
  calendar?: ExternalCalendarInfoJson;
}

export interface ExternalEventJson {
  id?: string;
  subscriptionId?: string;
  calendarId?: string;
  calendarName?: string;
  calendarColor?: string;
  uid?: string;
  title?: string;
  description?: string;
  location?: string;
  startDate?: string;
  endDate?: string;
  startTime?: string;
  endTime?: string;
  allDay?: boolean;
  timezone?: string;
  status?: string;
  sourceName?: string;
  recurring?: boolean;
  url?: string;
}

export interface ExternalEventListJson {
  events?: ExternalEventJson[] | null;
  from?: string;
  to?: string;
}

export interface ExternalSubscriptionWriteJson {
  kind: string;
  name: string;
  url: string;
  username: string;
  password: string;
  color: string;
  enabled: boolean;
}

export interface ExternalSubscriptionPatchJson {
  name?: string;
  url?: string;
  username?: string;
  password?: string;
  color?: string;
  enabled?: boolean;
}

export interface ExternalCalendarPatchJson {
  name?: string;
  color?: string;
  enabled?: boolean;
}

export class ExternalCalendarInfo {
  id: string;
  name: string;
  description: string;
  color: string;
  enabled: boolean;
  readOnly: boolean;
  updatedAt: string;

  constructor(
    id: string = '',
    name: string = '',
    description: string = '',
    color: string = '#5479D4',
    enabled: boolean = true,
    readOnly: boolean = true,
    updatedAt: string = ''
  ) {
    this.id = id;
    this.name = name;
    this.description = description;
    this.color = color;
    this.enabled = enabled;
    this.readOnly = readOnly;
    this.updatedAt = updatedAt;
  }
}

export class ExternalCalendarSubscription {
  id: string;
  kind: string;
  name: string;
  url: string;
  username: string;
  color: string;
  enabled: boolean;
  status: string;
  lastError: string;
  lastSyncedAt: string;
  createdAt: string;
  updatedAt: string;
  calendars: ExternalCalendarInfo[];

  constructor(
    id: string = '',
    kind: string = 'ics',
    name: string = '',
    url: string = '',
    username: string = '',
    color: string = '#5479D4',
    enabled: boolean = true,
    status: string = 'pending',
    lastError: string = '',
    lastSyncedAt: string = '',
    createdAt: string = '',
    updatedAt: string = '',
    calendars: ExternalCalendarInfo[] = []
  ) {
    this.id = id;
    this.kind = kind;
    this.name = name;
    this.url = url;
    this.username = username;
    this.color = color;
    this.enabled = enabled;
    this.status = status;
    this.lastError = lastError;
    this.lastSyncedAt = lastSyncedAt;
    this.createdAt = createdAt;
    this.updatedAt = updatedAt;
    this.calendars = calendars;
  }

  clone(): ExternalCalendarSubscription {
    return new ExternalCalendarSubscription(
      this.id,
      this.kind,
      this.name,
      this.url,
      this.username,
      this.color,
      this.enabled,
      this.status,
      this.lastError,
      this.lastSyncedAt,
      this.createdAt,
      this.updatedAt,
      this.calendars.slice()
    );
  }
}

export class ExternalCalendarEvent {
  id: string;
  subscriptionId: string;
  calendarId: string;
  calendarName: string;
  calendarColor: string;
  uid: string;
  title: string;
  description: string;
  location: string;
  startDate: string;
  endDate: string;
  startTime: string;
  endTime: string;
  allDay: boolean;
  timezone: string;
  status: string;
  sourceName: string;
  url: string;
  recurring: boolean;

  constructor(
    id: string = '',
    subscriptionId: string = '',
    calendarId: string = '',
    calendarName: string = '',
    calendarColor: string = '#5479D4',
    uid: string = '',
    title: string = '',
    description: string = '',
    location: string = '',
    startDate: string = '',
    endDate: string = '',
    startTime: string = '',
    endTime: string = '',
    allDay: boolean = false,
    timezone: string = '',
    status: string = 'confirmed',
    sourceName: string = '',
    recurring: boolean = false,
    url: string = ''
  ) {
    this.id = id;
    this.subscriptionId = subscriptionId;
    this.calendarId = calendarId;
    this.calendarName = calendarName;
    this.calendarColor = calendarColor;
    this.uid = uid;
    this.title = title;
    this.description = description;
    this.location = location;
    this.startDate = startDate;
    this.endDate = endDate;
    this.startTime = startTime;
    this.endTime = endTime;
    this.allDay = allDay;
    this.timezone = timezone;
    this.status = status;
    this.sourceName = sourceName;
    this.recurring = recurring;
    this.url = url;
  }
}

export class ExternalTimedOccurrence {
  event: ExternalCalendarEvent;
  startMinutes: number;
  endMinutes: number;

  constructor(
    event: ExternalCalendarEvent = new ExternalCalendarEvent(),
    startMinutes: number = 0,
    endMinutes: number = 60
  ) {
    this.event = event;
    this.startMinutes = startMinutes;
    this.endMinutes = endMinutes;
  }
}

export class ExternalAgendaDay {
  date: string;
  allDayEvents: ExternalCalendarEvent[] = [];
  timedEvents: ExternalTimedOccurrence[] = [];

  constructor(date: string) {
    this.date = date;
  }
}

export class ExternalAgendaData {
  days: ExternalAgendaDay[] = [];
  totalEvents: number = 0;
}

export class ExternalEventWindow {
  from: string;
  to: string;

  constructor(from: string = '', to: string = '') {
    this.from = from;
    this.to = to;
  }

  key(): string {
    return `${this.from}:${this.to}`;
  }

  isValid(): boolean {
    return this.from.length === 10 && this.to.length === 10 && this.from <= this.to;
  }
}

export class ExternalSubscriptionForm {
  kind: string = 'ics';
  name: string = '';
  url: string = '';
  username: string = '';
  password: string = '';
  color: string = '#5479D4';
  enabled: boolean = true;

  constructor(
    kind: string = 'ics',
    name: string = '',
    url: string = '',
    username: string = '',
    password: string = '',
    color: string = '#5479D4',
    enabled: boolean = true
  ) {
    this.kind = kind;
    this.name = name;
    this.url = url;
    this.username = username;
    this.password = password;
    this.color = color;
    this.enabled = enabled;
  }
}

export class ExternalSubscriptionFormErrors {
  name: string = '';
  url: string = '';
  username: string = '';
  password: string = '';
  color: string = '';

  hasError(): boolean {
    return this.name.length > 0 ||
      this.url.length > 0 ||
      this.username.length > 0 ||
      this.password.length > 0 ||
      this.color.length > 0;
  }
}

export class ExternalCalendarSessionState {
  serverUrl: string = '';
  deviceId: string = '';
  workspaceId: string = '';
  token: string = '';
  authenticated: boolean = false;
  error: string = '';

  constructor(
    serverUrl: string = '',
    deviceId: string = '',
    workspaceId: string = '',
    token: string = '',
    authenticated: boolean = false,
    error: string = ''
  ) {
    this.serverUrl = serverUrl;
    this.deviceId = deviceId;
    this.workspaceId = workspaceId;
    this.token = token;
    this.authenticated = authenticated;
    this.error = error;
  }
}

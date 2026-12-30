import { common, Want } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { systemDateTime } from '@kit.BasicServicesKit';
import { reminderAgentManager } from '@kit.BackgroundTasksKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { fileIo, picker } from '@kit.CoreFileKit';
import { desktopRequest, readDesktopAction, migrateLegacyForms } from './DesktopHosts';
import { notificationManager } from '@kit.NotificationKit';
import { util } from '@kit.ArkTS';
import {
  BinaryMessenger,
  MethodCall,
  MethodChannel,
  MethodResult
} from '@ohos/flutter_ohos';

const BUNDLE_NAME = 'com.qinghui.tasks';
const ABILITY_NAME = 'EntryAbility';
const PREFS_NAME = 'qinghui_native_surfaces';
const BINDINGS_KEY = 'reminder_bindings';
const PERMISSION_ASKED_KEY = 'permission_asked';
const LAUNCH_SEQUENCE_KEY = 'launch_action_sequence';
const WIDGET_SNAPSHOT_KEY = 'widget_snapshot';
const MAX_REMINDERS = 64;
const MAX_FILE_BYTES = 25 * 1024 * 1024;
const ALLOWED_CALENDAR_VIEWS: string[] = [
  'month',
  'week',
  'three_day',
  'day',
  'year',
  'agenda'
];
const DOMAIN = 0x0000;
const TAG = 'QinghuiNativeSurfaces';

interface ReminderPlan {
  id: string;
  habitId?: string;
  taskId: string;
  taskVersion: number;
  triggerAtUtcMs: number;
  title: string;
  body: string;
  dataSpaceId: string;
  writerGeneration: number;
  occurrenceDate?: string;
  definitionKey?: string;
}

interface ReminderTaskState {
  taskId: string;
  definitionKey: string;
  dataSpaceId: string;
  occurrenceDate?: string;
  writerGeneration: number;
}

interface ReminderReceipt {
  logicalId: string;
  bindingId: number;
  result: string;
}

interface ReminderBinding {
  logicalId?: string;
  habitId?: string;
  snoozed?: boolean;
  reminderId: number;
  notificationId: number;
  taskId: string;
  taskVersion: number;
  title: string;
  body: string;
  dataSpaceId: string;
  writerGeneration: number;
  triggerAtMs: number;
  occurrenceDate?: string;
  definitionKey: string;
}

interface ExportArguments {
  suggestedName: string;
  content: string;
}

function stableNotificationId(key: string): number {
  let hash = 17;
  for (let index = 0; index < key.length; index += 1) {
    hash = (hash * 31 + key.charCodeAt(index)) % 2147483647;
  }
  return hash <= 0 ? 1 : hash;
}

function errorMessage(error: BusinessError): string {
  return error.message.length > 0 ? error.message : 'operation failed';
}

function stringParameter(
  parameters: Record<string, Object> | undefined,
  key: string
): string {
  if (parameters === undefined) return '';
  const value = parameters[key];
  return typeof value === 'string' ? value : '';
}

function boundedText(value: string): string {
  if (value.length <= 4000) return value;
  let end = 4000;
  const last = value.charCodeAt(end - 1);
  if (last >= 0xD800 && last <= 0xDBFF) end -= 1;
  return value.substring(0, end);
}

function isValidTaskId(value: string): boolean {
  if (value.length === 0 || value.length > 200) return false;
  for (let index = 0; index < value.length; index += 1) {
    const code = value.charCodeAt(index);
    const char = value.charAt(index);
    if (code <= 32 || char === '/' || char === '\\') return false;
  }
  return true;
}

function isIsoDate(value: string): boolean {
  if (!/^\d{4}-\d{2}-\d{2}$/.test(value)) return false;
  const parts = value.split('-');
  if (parts.length !== 3) return false;
  const year = Number(parts[0]);
  const month = Number(parts[1]);
  const day = Number(parts[2]);
  if (!Number.isInteger(year) || !Number.isInteger(month) ||
    !Number.isInteger(day)) {
    return false;
  }
  const date = new Date(Date.UTC(year, month - 1, day));
  return date.getUTCFullYear() === year &&
    date.getUTCMonth() + 1 === month &&
    date.getUTCDate() === day;
}

function queryParameter(raw: string, key: string): string {
  const queryStart = raw.indexOf('?');
  if (queryStart < 0) return '';
  let queryEnd = raw.indexOf('#', queryStart);
  if (queryEnd < 0) queryEnd = raw.length;
  const query = raw.substring(queryStart + 1, queryEnd);
  const pairs = query.split('&');
  for (let index = 0; index < pairs.length; index += 1) {
    const pair = pairs[index];
    if (pair.length === 0) continue;
    const equals = pair.indexOf('=');
    const rawKey = equals >= 0 ? pair.substring(0, equals) : pair;
    const rawValue = equals >= 0 ? pair.substring(equals + 1) : '';
    try {
      const name = decodeURIComponent(rawKey);
      if (name !== key) continue;
      const value = decodeURIComponent(rawValue);
      if (value.length > 2000) return '';
      return value;
    } catch (error) {
      continue;
    }
  }
  return '';
}

function parseLaunchUri(raw: string): Record<string, Object> | undefined {
  if (!raw.toLowerCase().startsWith('qinghui://')) return undefined;
  const body = raw.substring('qinghui://'.length);
  let hostEnd = body.length;
  for (let index = 0; index < body.length; index += 1) {
    const char = body.charAt(index);
    if (char === '/' || char === '?' || char === '#') {
      hostEnd = index;
      break;
    }
  }
  const host = body.substring(0, hostEnd).toLowerCase();
  const launch: Record<string, Object> = {};
  if (host === 'today') {
    launch['action'] = 'today';
    return launch;
  }
  if (host === 'quick-add' || host === 'quick_add') {
    launch['action'] = 'quick_add';
    const rawText = queryParameter(raw, 'text');
    const text = boundedText(rawText.length > 2000
      ? rawText.substring(0, 2000)
      : rawText);
    if (text.length > 0) launch['text'] = text;
    const view = queryParameter(raw, 'view').toLowerCase();
    if (ALLOWED_CALENDAR_VIEWS.includes(view)) launch['view'] = view;
    return launch;
  }
  if (host === 'calendar') {
    launch['action'] = 'calendar';
    const date = queryParameter(raw, 'date');
    if (isIsoDate(date)) launch['date'] = date;
    const view = queryParameter(raw, 'view').toLowerCase();
    if (ALLOWED_CALENDAR_VIEWS.includes(view)) launch['view'] = view;
    return launch;
  }
  if (host === 'task') {
    const pathStart = body.charAt(hostEnd) === '/' ? hostEnd + 1 : hostEnd;
    let pathEnd = body.length;
    for (let index = pathStart; index < body.length; index += 1) {
      const char = body.charAt(index);
      if (char === '?' || char === '#') {
        pathEnd = index;
        break;
      }
    }
    let rawTaskId = body.substring(pathStart, pathEnd);
    while (rawTaskId.endsWith('/')) {
      rawTaskId = rawTaskId.substring(0, rawTaskId.length - 1);
    }
    let taskId = '';
    try {
      taskId = decodeURIComponent(rawTaskId);
    } catch (error) {
      return undefined;
    }
    if (!isValidTaskId(taskId)) return undefined;
    launch['action'] = 'task';
    launch['taskId'] = taskId;
    const occurrence = queryParameter(raw, 'occurrence');
    if (isIsoDate(occurrence)) launch['occurrenceDate'] = occurrence;
    const space = queryParameter(raw, 'space');
    if (space.length > 0 && space.length <= 200) {
      launch['dataSpaceId'] = space;
    }
    const rawGeneration = queryParameter(raw, 'generation');
    if (/^\d+$/.test(rawGeneration)) {
      const generation = Number(rawGeneration);
      if (Number.isSafeInteger(generation)) {
        launch['writerGeneration'] = generation;
      }
    }
    return launch;
  }
  return undefined;
}

function sequencePrefix(value: number): string {
  let text = `${value}`;
  while (text.length < 20) {
    text = `0${text}`;
  }
  return text;
}

export class NativeSurfacesHandler {
  private readonly context: common.Context;
  readonly channel: MethodChannel;
  private store: preferences.Preferences | undefined = undefined;
  private subscribed = false;
  private operationChain: Promise<void> = Promise.resolve();

  constructor(context: common.Context, engine: BinaryMessenger, background:boolean=false) {
    this.context = context;
    this.channel = new MethodChannel(engine, 'qinghui/native_surfaces');
    if (background) return;
    this.channel.setMethodCallHandler({
      onMethodCall: (call: MethodCall, result: MethodResult): void => {
        this.onMethodCall(call, result);
      }
    });
    this.initialize().catch((error: BusinessError) => {
      console.error(`${TAG} initialize failed: ${errorMessage(error)}`);
    });
  }

  private async initialize(): Promise<void> {
    if (this.store === undefined) {
      this.store = await preferences.getPreferences(this.context, PREFS_NAME);
    }
    if (this.subscribed) return;
    if (await this.store.has(WIDGET_SNAPSHOT_KEY)) {
      const value = await this.store.get(WIDGET_SNAPSHOT_KEY,'');
      if(typeof value==='string')await migrateLegacyForms(this.context.filesDir,value).catch(()=>{});
      await this.store.delete(WIDGET_SNAPSHOT_KEY);
      await this.store.flush();
    }
    this.subscribed = true;
    try {
      await reminderAgentManager.subscribeReminderState(
        (states: reminderAgentManager.ReminderState[]): void => {
          this.serialized(() => this.handleReminderStates(states))
            .catch((error: BusinessError) => {
              console.error(`${TAG} reminder state failed: ${errorMessage(error)}`);
            });
        }
      );
    } catch (error) {
      const businessError = error as BusinessError;
      console.warn(`${TAG} state subscription unavailable: ${errorMessage(businessError)}`);
    }
  }

  private onMethodCall(call: MethodCall, result: MethodResult): void {
    switch (call.method) {
      case 'nativeUpgradePaths': {
        // Never call getRdbStore here: it could create a missing legacy file.
        const root: string = this.context.databaseDir;
        const paths: string[] = [
          root + '/native-upgrade',
          root + '/rdb/qinghui_tasks.db',
          root + '/qinghui_tasks.db'
        ];
        result.success(paths);
        return;
      }
      case 'supportsHabitReminders': {
        result.success(true);
        return;
      }
      case 'syncReminders': {
        const planArg: ESObject = call.argument('plan');
        const permissionArg: ESObject = call.argument('requestPermission');
        const plan: string = typeof planArg === 'string' ? planArg : '[]';
        const requestPermission: boolean =
          typeof permissionArg === 'boolean' ? permissionArg : false;
        const stateArg: ESObject = call.argument('taskStates');
        const stateJson: string = typeof stateArg === 'string' ? stateArg : '[]';
        this.serialized(() => this.syncReminders(plan, requestPermission, stateJson))
          .then((value: string) => result.success(value))
          .catch((error: BusinessError) => {
            console.error(`${TAG} syncReminders failed: ${errorMessage(error)}`);
            result.success('{"scheduled":0,"error":"native_failed"}');
          });
        return;
      }
      case 'consumeTaskCommands':
        this.consumeTaskCommands()
          .then((value: string) => result.success(value))
          .catch((error: BusinessError) => {
            console.error(`${TAG} consumeTaskCommands failed: ${errorMessage(error)}`);
            result.success('[]');
          });
        return;
      case 'systemTimezone':
        systemDateTime.getTimezone()
          .then((value: string) => result.success(value))
          .catch(() => result.success(''));
        return;
      case 'ackTaskCommand': {
        const commandArg: ESObject = call.argument('commandId');
        const commandId: string =
          typeof commandArg === 'string' ? commandArg : '';
        this.ackTaskCommand(commandId)
          .then(() => result.success(null))
          .catch((error: BusinessError) => {
            console.error(`${TAG} ackTaskCommand failed: ${errorMessage(error)}`);
            result.success(null);
          });
        return;
      }
      case 'desktopWidgets': {
        const payload: ESObject = call.argument('payload');
        if (typeof payload !== 'string') {
          result.error('bad_desktop', 'invalid request', null);
          return;
        }
        desktopRequest(this.context.filesDir,payload,(this.context as common.UIAbilityContext).config.fontSizeScale ?? 1)
          .then((value: string) => result.success(value))
          .catch(() => result.error('desktop_failed','桌面操作失败',null));
        return;
      }
      case 'syncWidgetSnapshot':
        result.success(false);
        return;
      case 'consumeLaunchAction':
        result.success(this.peekLaunchAction());
        return;
      case 'ackLaunchAction': {
        const launchArg: ESObject = call.argument('launchId');
        const launchId: string = typeof launchArg === 'string' ? launchArg : '';
        this.ackLaunchAction(launchId);
        result.success(null);
        return;
      }
      case 'openUrl': {
        const urlArg: ESObject = call.argument('url');
        const url: string = typeof urlArg === 'string' ? urlArg.trim() : '';
        const validWeb = /^https?:\/\/[^/?#\s]+(?:[/?#]\S*)?$/i.test(url);
        const validMail = /^mailto:[^@\s]+@[^@\s]+$/i.test(url);
        if (!validWeb && !validMail) {
          result.success(false);
          return;
        }
        const want: Want = {
          action: 'ohos.want.action.viewData',
          uri: url
        };
        (this.context as common.UIAbilityContext).startAbility(want)
          .then(() => result.success(true))
          .catch((error: BusinessError) => {
            console.error(`${TAG} openUrl failed: ${errorMessage(error)}`);
            result.success(false);
          });
        return;
      }
      case 'systemAccentColor':
        result.success(null);
        return;
      default:
        result.notImplemented();
    }
  }

  private serialized<T>(operation: () => Promise<T>): Promise<T> {
    const next = this.operationChain.then(operation);
    this.operationChain = next.then((): void => {}, (): void => {});
    return next;
  }

  handleLaunchWant(want: Want): void {
    const parameters = want.parameters;
    const desk = stringParameter(parameters, 'qh_desktop');
    if (desk.length > 0) {
      try {
        const action = readDesktopAction(this.context.filesDir,desk);
        if (action && action['target'] !== 'check') {
          const id = String(Date.now()).padStart(20,'0') + '-' + util.generateRandomUUID(false);
          action['launchId'] = id;
          this.writeTextAtomic(this.launchDirectory()+'/'+id+'.json',JSON.stringify(action));
          this.channel.invokeMethod('launchActionAvailable',null);
        }
      } catch (e) {
        // Ignore malformed or revoked external wants.
      }
      return;
    }
    const uri = typeof want.uri === 'string' ? want.uri : '';
    if (uri.toLowerCase().startsWith('qinghui://')) {
      const parsed = parseLaunchUri(uri);
      if (parsed !== undefined) {
        this.deliverLaunchAction(parsed);
      }
      return;
    }
    let action = stringParameter(parameters, 'qh_form_action');
    const taskId = stringParameter(parameters, 'qh_form_task_id').length > 0
      ? stringParameter(parameters, 'qh_form_task_id')
      : stringParameter(parameters, 'qh_task_id');
    if (action.length === 0 && taskId.length > 0) {
      action = 'task';
    }
    if (action !== 'today' && action !== 'quick_add' &&
      action !== 'task' && action !== 'calendar' && action !== 'habit') {
      return;
    }
    const source = stringParameter(parameters, 'qh_form_source');
    const launch: Record<string, Object> = { 'action': action };
    if (action === 'habit') {
      const habitId = stringParameter(parameters, 'qh_habit_id');
      if (!isValidTaskId(habitId)) return;
      launch['habitId'] = habitId;
      launch['definitionKey'] = stringParameter(parameters, 'qh_definition_key');
    }
    if (taskId.length > 0) {
      if (!isValidTaskId(taskId)) return;
      launch['taskId'] = taskId;
    }
    if (action === 'task' && taskId.length === 0) return;
    const occurrenceDate = stringParameter(parameters, 'qh_form_occurrence_date').length > 0
      ? stringParameter(parameters, 'qh_form_occurrence_date')
      : stringParameter(parameters, 'qh_occurrence_date');
    if (occurrenceDate.length > 0 && isIsoDate(occurrenceDate)) {
      launch['occurrenceDate'] = occurrenceDate;
    }
    const date = stringParameter(parameters, 'qh_form_date');
    if (date.length > 0 && isIsoDate(date)) {
      launch['date'] = date;
    }
    if (action === 'calendar') {
      launch['view'] = date.length > 0 ? 'day' : 'week';
    } else if (action === 'quick_add' && source === 'week') {
      launch['view'] = 'week';
    }
    const dataSpaceId = stringParameter(parameters, 'qh_data_space_id');
    if (dataSpaceId.length > 0 && dataSpaceId.length <= 200) {
      launch['dataSpaceId'] = dataSpaceId;
      const generationValue = parameters?.['qh_writer_generation'];
      if (typeof generationValue === 'number' && generationValue >= 0) {
        launch['writerGeneration'] = generationValue;
      }
    }
    if (action === 'quick_add') {
      const text = boundedText(stringParameter(parameters, 'qh_launch_text'));
      if (text.length > 0) launch['text'] = text;
    }
    this.deliverLaunchAction(launch);
  }

  private deliverLaunchAction(launch: Record<string, Object>): void {
    this.enqueueLaunchAction(launch).then((): void => {
      this.channel.invokeMethod('launchActionAvailable', null);
    }).catch((error: BusinessError): void => {
      console.error(`${TAG} launch action failed: ${errorMessage(error)}`);
    });
  }

  private launchDirectory(): string {
    const directory = `${this.context.filesDir}/qinghui_launch_actions`;
    if (!fileIo.accessSync(directory)) {
      fileIo.mkdirSync(directory, true);
    }
    return directory;
  }

  private async enqueueLaunchAction(
    payload: Record<string, Object>
  ): Promise<void> {
    const store = await this.ensureStore();
    const rawSequence = await store.get(LAUNCH_SEQUENCE_KEY, 0);
    const next = typeof rawSequence === 'number' ? rawSequence + 1 : 1;
    await store.put(LAUNCH_SEQUENCE_KEY, next);
    await store.flush();
    const launchId =
      `${sequencePrefix(next)}-${util.generateRandomUUID(false)}`;
    payload['launchId'] = launchId;
    this.writeTextAtomic(
      `${this.launchDirectory()}/${launchId}.json`,
      JSON.stringify(payload)
    );
  }

  private peekLaunchAction(): string | null {
    const directory = this.launchDirectory();
    const files = fileIo.listFileSync(directory)
      .filter((name: string) => name.endsWith('.json'))
      .sort();
    for (let index = 0; index < files.length; index += 1) {
      const path = `${directory}/${files[index]}`;
      try {
        const raw = this.readText(path);
        const parsed = JSON.parse(raw) as Record<string, Object>;
        const launchId = parsed['launchId'];
        if (typeof launchId === 'string' && launchId.length > 0) {
          return raw;
        }
      } catch (error) {
        // Corrupt launch intent is quarantined below.
      }
      fileIo.unlinkSync(path);
    }
    return null;
  }

  private ackLaunchAction(launchId: string): void {
    if (!/^[A-Za-z0-9-]{8,80}$/.test(launchId)) return;
    const path = `${this.launchDirectory()}/${launchId}.json`;
    if (fileIo.accessSync(path)) {
      fileIo.unlinkSync(path);
    }
  }

  private async ensureStore(): Promise<preferences.Preferences> {
    if (this.store === undefined) {
      this.store = await preferences.getPreferences(this.context, PREFS_NAME);
    }
    return this.store;
  }

  private async loadBindings(): Promise<ReminderBinding[]> {
    try {
      const store = await this.ensureStore();
      const raw = await store.get(BINDINGS_KEY, '[]');
      if (typeof raw !== 'string' || raw.length === 0) return [];
      const decoded = JSON.parse(raw) as ReminderBinding[];
      if (!Array.isArray(decoded)) throw new Error('invalid bindings');
      return decoded;
    } catch (error) {
      // Never interpret an unreadable registry as permission to publish again.
      throw new Error('reminder bindings unavailable');
    }
  }

  private async saveBindings(bindings: ReminderBinding[]): Promise<void> {
    const store = await this.ensureStore();
    await store.put(BINDINGS_KEY, JSON.stringify(bindings));
    await store.flush();
  }

  private async notificationsAllowed(): Promise<boolean> {
    try {
      return await notificationManager.isNotificationEnabled();
    } catch (error) {
      return false;
    }
  }

  async syncReminders(
    planJson: string,
    requestPermission: boolean,
    stateJson: string
  ): Promise<string> {
    let plans: ReminderPlan[] = [];
    let states: ReminderTaskState[] = [];
    try {
      const parsed = JSON.parse(planJson) as ReminderPlan[];
      if (!Array.isArray(parsed)) throw new Error('invalid plan');
      plans = parsed;
      states = JSON.parse(stateJson) as ReminderTaskState[];
      if (!Array.isArray(states)) throw new Error('invalid task states');
    } catch (error) {
      return JSON.stringify({ scheduled: 0, error: 'invalid_plan' });
    }

    let allowed = await this.notificationsAllowed();
    const store = await this.ensureStore();
    if (!allowed && requestPermission &&
      await store.get(PERMISSION_ASKED_KEY, false) !== true) {
      try {
        await store.put(PERMISSION_ASKED_KEY, true);
        await store.flush();
        await notificationManager.requestEnableNotification(this.context as common.UIAbilityContext);
        allowed = await this.notificationsAllowed();
      } catch (error) {
        allowed = false;
      }
    }
    const previous = await this.loadBindings();
    // A reservation is durable before calling publishReminder. A crash between
    // publication and acknowledgement must not cause a duplicate notification.
    let valid: reminderAgentManager.ReminderInfo[] = [];
    if (previous.some((b: ReminderBinding) => b.reminderId < 0)) {
      try {
        valid = await reminderAgentManager.getAllValidReminders();
      } catch (error) {
        return JSON.stringify({ scheduled: 0, unknown: 1, error: 'reconcile_pending' });
      }
    }
    const now = Date.now();
    const pending = plans.filter((p: ReminderPlan) => p.triggerAtUtcMs > now)
      .sort((a: ReminderPlan, b: ReminderPlan) => {
        const rank = (a.habitId === undefined ? 0 : 1) - (b.habitId === undefined ? 0 : 1);
        if (rank !== 0) return rank;
        if (a.triggerAtUtcMs !== b.triggerAtUtcMs) return a.triggerAtUtcMs - b.triggerAtUtcMs;
        return a.id.localeCompare(b.id);
      });
    const receipts: ReminderReceipt[] = [];
    const bindings: ReminderBinding[] = [];
    const blocked = new Set<string>();
    const kept = new Set<string>();
    let cancelFailed = 0;
    let failed = 0;
    let deferred = 0;
    let firstDeferredAt = 0;
    // Do not clear the old binding before cancellation is confirmed.
    // Uncertain bindings reserve both their ID and a system slot.
    for (const item of previous) {
      const key = item.logicalId ?? item.reminderId.toString();
      if (item.reminderId < 0) {
        const matches = valid.filter((info: reminderAgentManager.ReminderInfo) =>
          info.reminderReq.notificationId === item.notificationId &&
          info.reminderReq.groupId === 'qinghui_task_reminders');
        if (matches.length === 0) continue;
        if (matches.length > 1) return JSON.stringify({ scheduled: 0, unknown: 1, error: 'ambiguous_binding' });
        item.reminderId = matches[0].reminderId;
      }
      const stillOpen = states.some((st: ReminderTaskState) =>
        st.taskId === item.taskId && (st.occurrenceDate ?? '') === (item.occurrenceDate ?? '') &&
        st.definitionKey === item.definitionKey && st.dataSpaceId === item.dataSpaceId &&
        st.writerGeneration === item.writerGeneration);
      if (item.snoozed === true && stillOpen && allowed && item.triggerAtMs > now) {
        bindings.push(item);
        receipts.push({logicalId: key, bindingId: item.reminderId, result: 'retained'});
        continue;
      }
      const match = pending.findIndex((p: ReminderPlan) => p.id === key &&
        p.dataSpaceId === item.dataSpaceId && p.writerGeneration === item.writerGeneration &&
        p.triggerAtUtcMs === item.triggerAtMs && (p.definitionKey ?? '') === item.definitionKey);
      if (item.snoozed !== true && allowed && match >= 0 && match < MAX_REMINDERS && !kept.has(key)) {
        bindings.push(item);
        kept.add(key);
        continue;
      }
      if (!await this.cancelBinding(item)) {
        bindings.push(item);
        blocked.add(key);
        cancelFailed++;
        receipts.push({logicalId: key, bindingId: item.reminderId, result: 'cancelFailed'});
      } else {
        receipts.push({logicalId: key, bindingId: item.reminderId, result: 'cancelled'});
      }
    }
    // A newly retained failed cancellation can displace the last ranked item.
    let capacity = allowed ? Math.max(0, MAX_REMINDERS - (bindings.length - kept.size)) : 0;
    for (let i = 0; i < pending.length; i++) {
      const plan = pending[i];
      if (blocked.has(plan.id)) continue;
      if (i >= capacity && kept.has(plan.id)) {
        const index = bindings.findIndex((b: ReminderBinding) => b.logicalId === plan.id);
        if (index >= 0) {
          const item = bindings[index];
          if (await this.cancelBinding(item)) {
            bindings.splice(index, 1);
            receipts.push({logicalId: plan.id, bindingId: item.reminderId, result: 'cancelled'});
          } else {
            cancelFailed++;
            blocked.add(plan.id);
            receipts.push({logicalId: plan.id, bindingId: item.reminderId, result: 'cancelFailed'});
          }
          kept.delete(plan.id);
        }
      }
    }
    await this.saveBindings(bindings);
    for (const plan of pending) {
      if (kept.has(plan.id)) {
        const prior = bindings.find((b: ReminderBinding) => b.logicalId === plan.id);
        if (prior !== undefined) receipts.push({logicalId: plan.id, bindingId: prior.reminderId, result: 'retained'});
        continue;
      }
      if (!allowed || bindings.length >= MAX_REMINDERS || blocked.has(plan.id)) {
        if (allowed) {
          deferred++;
          if (firstDeferredAt === 0 || firstDeferredAt > plan.triggerAtUtcMs) firstDeferredAt = plan.triggerAtUtcMs;
        }
        receipts.push({logicalId: plan.id, bindingId: -1, result: allowed ? 'deferred' : 'denied'});
        continue;
      }
      try {
        const request = this.reminderRequest(plan);
        let nid = stableNotificationId(plan.id);
        while (bindings.some((b: ReminderBinding) => b.notificationId === nid)) {
          nid = (nid + 1) % 2147483647;
        }
        request.notificationId = nid;
        const reserved: ReminderBinding = {
          logicalId: plan.id, habitId: plan.habitId, reminderId: -1, notificationId: nid,
          taskId: plan.taskId ?? '', taskVersion: plan.taskVersion ?? 0, title: plan.title,
          body: plan.body, dataSpaceId: plan.dataSpaceId, writerGeneration: plan.writerGeneration,
          occurrenceDate: plan.occurrenceDate, definitionKey: plan.definitionKey ?? '',
          triggerAtMs: plan.triggerAtUtcMs
        };
        bindings.push(reserved);
        await this.saveBindings(bindings);
        reserved.reminderId = await reminderAgentManager.publishReminder(request);
        await this.saveBindings(bindings);
        receipts.push({logicalId: plan.id, bindingId: reserved.reminderId, result: 'scheduled'});
      } catch (error) {
        failed++;
        blocked.add(plan.id);
        receipts.push({logicalId: plan.id, bindingId: -1, result: 'unknown'});
      }
    }
    await this.saveBindings(bindings);
    return JSON.stringify({
      scheduled: Math.max(0, bindings.length - cancelFailed - failed),
      unknown: failed, failed: failed, cancelFailed: cancelFailed,
      notificationsAllowed: allowed, deferred: deferred, firstDeferredAt: firstDeferredAt, receipts: receipts
    });
  }

  private reminderRequest(
    plan: ReminderPlan
  ): reminderAgentManager.ReminderRequestCalendar {
    const trigger = new Date(plan.triggerAtUtcMs);
    const parameters: Record<string, Object> = {};
    if (plan.habitId !== undefined) {
      parameters['qh_form_action'] = 'habit';
      parameters['qh_habit_id'] = plan.habitId;
      parameters['qh_definition_key'] = plan.definitionKey ?? '';
    } else {
      parameters['qh_task_id'] = plan.taskId;
    }
    if (plan.occurrenceDate !== undefined && plan.occurrenceDate.length > 0) {
      parameters['qh_occurrence_date'] = plan.occurrenceDate;
    }
    parameters['qh_data_space_id'] = plan.dataSpaceId;
    parameters['qh_writer_generation'] = plan.writerGeneration;
    return {
      reminderType: reminderAgentManager.ReminderType.REMINDER_TYPE_CALENDAR,
      dateTime: {
        year: trigger.getFullYear(),
        month: trigger.getMonth() + 1,
        day: trigger.getDate(),
        hour: trigger.getHours(),
        minute: trigger.getMinutes(),
        second: 0
      },
      wantAgent: {
        pkgName: BUNDLE_NAME,
        abilityName: ABILITY_NAME,
        parameters: parameters
      },
      title: plan.title,
      content: plan.body.length > 0 ? plan.body : '任务提醒',
      expiredContent: '任务提醒已过期',
      notificationId: stableNotificationId(plan.id),
      groupId: 'qinghui_task_reminders',
      slotType: notificationManager.SlotType.SERVICE_INFORMATION,
      tapDismissed: true,
      fixedTimeZone: reminderAgentManager.TimeZoneType.SYSTEM_TIME_ZONE
    };
  }

  private async cancelBinding(binding: ReminderBinding): Promise<boolean> {
    try {
      await reminderAgentManager.cancelReminder(binding.reminderId);
    } catch (error) {
      try {
        const valid = await reminderAgentManager.getAllValidReminders();
        let stillPresent = false;
        for (let index = 0; index < valid.length; index += 1) {
          if (valid[index].reminderId === binding.reminderId) {
            stillPresent = true;
            break;
          }
        }
        if (stillPresent) return false;
      } catch (queryError) {
        return false;
      }
    }
    try {
      await notificationManager.cancel(binding.notificationId);
    } catch (error) {
      // Notification may already be dismissed.
    }
    return true;
  }

  private async handleReminderStates(
    states: reminderAgentManager.ReminderState[]
  ): Promise<void> {
    if (states.length === 0) return;
    const bindings = await this.loadBindings();
    let changed = false;
    for (let index = 0; index < states.length; index += 1) {
      const state = states[index];
      if (state.isMessageResent) continue;
      let matched: ReminderBinding | undefined = undefined;
      for (let bindingIndex = 0; bindingIndex < bindings.length; bindingIndex += 1) {
        if (bindings[bindingIndex].reminderId === state.reminderId) {
          matched = bindings[bindingIndex];
          break;
        }
      }
      if (matched === undefined || matched.habitId !== undefined) continue;
      if (state.buttonType ===
        reminderAgentManager.ActionButtonType.ACTION_BUTTON_TYPE_CLOSE) {
        if (this.appendCommand('complete', matched)) {
          if (await this.cancelBinding(matched)) {
            const remaining = bindings.filter(
              (item: ReminderBinding) => item.reminderId !== matched?.reminderId);
            bindings.splice(0, bindings.length, ...remaining);
            changed = true;
          }
        }
      } else if (state.buttonType ===
        reminderAgentManager.ActionButtonType.ACTION_BUTTON_TYPE_SNOOZE) {
        if (this.appendCommand('snooze', matched)) {
          matched.snoozed = true;
          matched.triggerAtMs = Date.now() + 600000;
          changed = true;
        }
      }
    }
    if (changed) {
      await this.saveBindings(bindings);
    }
  }

  private commandDirectory(): string {
    return `${this.context.filesDir}/qinghui_native_commands`;
  }

  private ensureCommandDirectory(): string {
    const directory = this.commandDirectory();
    if (!fileIo.accessSync(directory)) {
      fileIo.mkdirSync(directory, true);
    }
    return directory;
  }

  private appendCommand(
    type: string,
    binding: ReminderBinding
  ): boolean {
    try {
      const directory = this.ensureCommandDirectory();
      const commandId = util.generateRandomUUID(false);
      const command: Record<string, Object> = {
        'commandId': commandId,
        'type': type,
        'taskId': binding.taskId,
        'expectedVersion': binding.taskVersion,
        'issuedAtMs': Date.now(),
        'dataSpaceId': binding.dataSpaceId,
        'writerGeneration': binding.writerGeneration
      };
      if (binding.occurrenceDate !== undefined && binding.occurrenceDate.length > 0) {
        command['occurrenceDate'] = binding.occurrenceDate;
      }
      if (binding.definitionKey.length > 0) {
        command['definitionKey'] = binding.definitionKey;
      }
      this.writeTextAtomic(
        `${directory}/${commandId}.json`,
        JSON.stringify(command)
      );
      return true;
    } catch (error) {
      console.error(`${TAG} command persistence failed`);
      return false;
    }
  }

  private async consumeTaskCommands(): Promise<string> {
    const directory = this.ensureCommandDirectory();
    const files = fileIo.listFileSync(directory)
      .filter((name: string) => name.endsWith('.json'))
      .sort();
    const commands: Record<string, Object>[] = [];
    for (let index = 0; index < files.length; index += 1) {
      try {
        const decoded = JSON.parse(
          this.readText(`${directory}/${files[index]}`)
        ) as Record<string, Object>;
        commands.push(decoded);
      } catch (error) {
        // Ignore a partially written or malformed command file.
      }
    }
    return JSON.stringify(commands);
  }

  private async ackTaskCommand(commandId: string): Promise<void> {
    if (!/^[A-Za-z0-9-]{8,80}$/.test(commandId)) return;
    const directory = this.ensureCommandDirectory();
    const path = `${directory}/${commandId}.json`;
    if (fileIo.accessSync(path)) {
      fileIo.unlinkSync(path);
    }
  }

  private writeTextAtomic(path: string, content: string): void {
    const temporary = `${path}.tmp`;
    const bytes = util.TextEncoder.create('utf-8').encodeInto(content);
    const file = fileIo.openSync(
      temporary,
      fileIo.OpenMode.WRITE_ONLY |
        fileIo.OpenMode.CREATE |
        fileIo.OpenMode.TRUNC
    );
    try {
      const written = fileIo.writeSync(file.fd, bytes.buffer, { length: bytes.length });
      if (written !== bytes.length) throw new Error('文件未完整写入');
      fileIo.fsyncSync(file.fd);
    } finally {
      fileIo.closeSync(file);
    }
    fileIo.renameSync(temporary, path);
  }

  private readText(path: string): string {
    const file = fileIo.openSync(path, fileIo.OpenMode.READ_ONLY);
    try {
      const size = fileIo.statSync(file.fd).size;
      if (size > MAX_FILE_BYTES) {
        throw new Error('file too large');
      }
      const buffer = new ArrayBuffer(size);
      const read = fileIo.readSync(file.fd, buffer, { offset: 0, length: size });
      if (read !== size) throw new Error('未能读取完整文件');
      return util.TextDecoder.create('utf-8')
        .decodeToString(new Uint8Array(buffer, 0, read));
    } finally {
      fileIo.closeSync(file);
    }
  }
}

export class DocumentChannelHandler {
  private readonly context: common.UIAbilityContext;
  private readonly channel: MethodChannel;

  constructor(context: common.UIAbilityContext, engine: BinaryMessenger) {
    this.context = context;
    this.channel = new MethodChannel(engine, 'qinghui/documents');
    this.channel.setMethodCallHandler({
      onMethodCall: (call: MethodCall, result: MethodResult): void => {
        this.onMethodCall(call, result);
      }
    });
  }

  private onMethodCall(call: MethodCall, result: MethodResult): void {
    if (call.method === 'exportText') {
      const nameArg: ESObject = call.argument('suggestedName');
      const contentArg: ESObject = call.argument('content');
      const suggestedName: string =
        typeof nameArg === 'string' ? nameArg : '';
      const content: string =
        typeof contentArg === 'string' ? contentArg : '';
      this.exportText(suggestedName, content)
        .then((uri: string | null) => result.success(uri))
        .catch((error: BusinessError) => {
          result.error('export_failed', errorMessage(error), null);
        });
    } else if (call.method === 'pickText') {
      this.pickText()
        .then((text: string | null) => result.success(text))
        .catch((error: BusinessError) => {
          result.error('read_failed', errorMessage(error), null);
        });
    } else {
      result.notImplemented();
    }
  }

  private async exportText(
    suggestedName: string,
    content: string
  ): Promise<string | null> {
    const documentPicker = new picker.DocumentViewPicker(this.context);
    const options = new picker.DocumentSaveOptions();
    options.newFileNames = [suggestedName];
    options.fileSuffixChoices = suggestedName.endsWith('.ics') ? ['日历|.ics'] :
      suggestedName.endsWith('.csv') ? ['任务表格|.csv'] : ['清辉清单备份|.json'];
    const uris = await documentPicker.save(options);
    if (uris.length === 0) return null;
    const bytes = util.TextEncoder.create('utf-8').encodeInto(content);
    if (bytes.length > MAX_FILE_BYTES) {
      throw new Error('备份文件超过 25 MB');
    }
    const file = fileIo.openSync(
      uris[0],
      fileIo.OpenMode.WRITE_ONLY | fileIo.OpenMode.TRUNC
    );
    try {
      const written = fileIo.writeSync(file.fd, bytes.buffer, { length: bytes.length });
      if (written !== bytes.length) throw new Error('文件未完整写入');
    } finally {
      fileIo.closeSync(file);
    }
    return uris[0];
  }

  private async pickText(): Promise<string | null> {
    const documentPicker = new picker.DocumentViewPicker(this.context);
    const options = new picker.DocumentSelectOptions();
    options.maxSelectNumber = 1;
    options.fileSuffixFilters = ['JSON|.json', '文本|.txt', '任务表格|.csv', '日历|.ics'];
    const uris = await documentPicker.select(options);
    if (uris.length === 0) return null;
    const file = fileIo.openSync(uris[0], fileIo.OpenMode.READ_ONLY);
    try {
      const size = fileIo.statSync(file.fd).size;
      if (size > MAX_FILE_BYTES) {
        throw new Error('备份文件超过 25 MB');
      }
      const buffer = new ArrayBuffer(size);
      const read = fileIo.readSync(file.fd, buffer, { offset: 0, length: size });
      if (read !== size) throw new Error('未能读取完整文件');
      return util.TextDecoder.create('utf-8')
        .decodeToString(new Uint8Array(buffer, 0, read));
    } finally {
      fileIo.closeSync(file);
    }
  }
}

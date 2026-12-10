// Pure projection from persisted tasks to the today-widget snapshot. It does no
// I/O and is shared by Form Kit publishing, the loading payload and the card
// decoder, so schema and limits here are a cross-process contract. Widget
// windows and large-font behavior come from design/parity/control-policy.json;
// the Android counterpart is WidgetTaskData.kt.
import { TaskFormAppearance } from './TaskFormAppearance';
import { Task } from '../data/TaskModels';
import {
  addDaysIso,
  daysBetweenIso,
  isValidIsoDate,
  repeatOccurrences,
  supportsRepeatExpansion
} from '../data/RepeatProjection';
import { QhControlPolicy } from '../interaction/QhControlPolicy';

export const TASK_FORM_NAME: string = 'today_tasks';
export const TASK_FORM_DIMENSION_2X2: string = '2*2';
export const TASK_FORM_DIMENSION_4X4: string = '4*4';
export const TASK_FORM_ACTION_TODAY: string = 'today';
export const TASK_FORM_ACTION_TASK: string = 'task';
export const TASK_FORM_ACTION_QUICK_ADD: string = 'quick_add';
export const TASK_FORM_ACTION_CALENDAR: string = 'calendar';
export const TASK_FORM_ACCOUNT_LOCAL: string = 'local';
export const TASK_FORM_PARAM_ACTION: string = 'qh_form_action';
export const TASK_FORM_PARAM_TASK_ID: string = 'qh_form_task_id';
export const TASK_FORM_PARAM_OCCURRENCE_DATE: string = 'qh_form_occurrence_date';
export const TASK_FORM_PARAM_SOURCE: string = 'qh_form_source';
export const TASK_FORM_SOURCE_TODAY_TASKS: string = 'today_tasks_card';
export const TASK_FORM_SOURCE_WEEK_CALENDAR: string = 'week_calendar_card';

// Bump the schema only together with a decoder that still accepts older
// bindings; Form Kit can retain stale payloads across app upgrades.
const TASK_FORM_SCHEMA_VERSION: number = 1;
// Card layouts fix how many rows fit; keep these in sync with the ArkUI card
// and the Android widget layouts when changing the grid.
const TASK_FORM_2X2_ITEM_LIMIT: number = 2;
const TASK_FORM_4X4_ITEM_LIMIT: number = 8;
const TASK_FORM_2X2_TITLE_LIMIT: number = 28;
const TASK_FORM_4X4_TITLE_LIMIT: number = 48;
const MAX_PROJECTION_SPAN_DAYS: number = QhControlPolicy.repeatMaxScannedDays;
const TASK_FORM_LARGE_FONT_SCALE: number = QhControlPolicy.largeFontScale;

export class TaskFormLayout {
  static isSupported(dimension: string): boolean {
    return dimension === TASK_FORM_DIMENSION_2X2 || dimension === TASK_FORM_DIMENSION_4X4;
  }

  static normalize(dimension: string): string {
    return dimension === TASK_FORM_DIMENSION_4X4
      ? TASK_FORM_DIMENSION_4X4
      : TASK_FORM_DIMENSION_2X2;
  }

  static fromDimensionNumber(value: number): string {
    return value === 4 ? TASK_FORM_DIMENSION_4X4 : TASK_FORM_DIMENSION_2X2;
  }

  static itemLimit(dimension: string): number {
    return dimension === TASK_FORM_DIMENSION_4X4
      ? TASK_FORM_4X4_ITEM_LIMIT
      : TASK_FORM_2X2_ITEM_LIMIT;
  }

  static titleLimit(dimension: string): number {
    return dimension === TASK_FORM_DIMENSION_4X4
      ? TASK_FORM_4X4_TITLE_LIMIT
      : TASK_FORM_2X2_TITLE_LIMIT;
  }
}

export class TaskFormItem {
  key: string = '';
  taskId: string = '';
  occurrenceDate: string = '';
  title: string = '';
  meta: string = '';
  overdue: boolean = false;
  scheduleDate: string = '';
  scheduleTime: string = '';

  constructor(
    key: string = '',
    taskId: string = '',
    occurrenceDate: string = '',
    title: string = '',
    meta: string = '',
    overdue: boolean = false,
    scheduleDate: string = '',
    scheduleTime: string = ''
  ) {
    this.key = key;
    this.taskId = taskId;
    this.occurrenceDate = occurrenceDate;
    this.title = title;
    this.meta = meta;
    this.overdue = overdue;
    this.scheduleDate = scheduleDate;
    this.scheduleTime = scheduleTime;
  }

  taskKey(): string {
    return this.occurrenceDate.length > 0
      ? `${this.taskId}::${this.occurrenceDate}`
      : this.taskId;
  }
}

export class TaskFormSnapshot {
  schemaVersion: number = TASK_FORM_SCHEMA_VERSION;
  accountScope: string = TASK_FORM_ACCOUNT_LOCAL;
  dimension: string = TASK_FORM_DIMENSION_2X2;
  mode: string = 'empty';
  title: string = '今天';
  countLabel: string = '今天没有待办';
  emptyTitle: string = '今天没有待办';
  emptyBody: string = '轻触 + 记下一件要做的事';
  totalCount: number = 0;
  visibleLimit: number = TASK_FORM_2X2_ITEM_LIMIT;
  items: TaskFormItem[] = [];
  appearance: TaskFormAppearance = new TaskFormAppearance();

  constructor(
    accountScope: string = TASK_FORM_ACCOUNT_LOCAL,
    dimension: string = TASK_FORM_DIMENSION_2X2,
    mode: string = 'empty',
    title: string = '今天',
    countLabel: string = '今天没有待办',
    emptyTitle: string = '今天没有待办',
    emptyBody: string = '轻触 + 记下一件要做的事',
    totalCount: number = 0,
    items: TaskFormItem[] = [],
    visibleLimit: number = 0
  ) {
    this.accountScope = accountScope;
    this.dimension = TaskFormLayout.normalize(dimension);
    this.mode = mode;
    this.title = title;
    this.countLabel = countLabel;
    this.emptyTitle = emptyTitle;
    this.emptyBody = emptyBody;
    this.totalCount = totalCount;
    this.visibleLimit = visibleLimit > 0
      ? visibleLimit
      : TaskFormLayout.itemLimit(this.dimension);
    this.items = items;
  }

  isEmpty(): boolean {
    return this.items.length === 0;
  }

  toJson(): string {
    return JSON.stringify(this);
  }

  bindingData(): TaskFormBindingData {
    return {
      schemaVersion: this.schemaVersion,
      title: this.title,
      countLabel: this.countLabel,
      dimension: this.dimension,
      appearanceJson: JSON.stringify(this.appearance),
      snapshotJson: this.toJson()
    };
  }
}

interface TaskFormBindingData {
  schemaVersion: number;
  title: string;
  countLabel: string;
  dimension: string;
  snapshotJson: string;
  appearanceJson: string;
}

interface TaskFormSnapshotJson {
  schemaVersion?: number;
  accountScope?: string;
  dimension?: string;
  mode?: string;
  title?: string;
  countLabel?: string;
  emptyTitle?: string;
  emptyBody?: string;
  totalCount?: number;
  visibleLimit?: number;
  items?: TaskFormItemJson[];
}

interface TaskFormItemJson {
  key?: string;
  taskId?: string;
  occurrenceDate?: string;
  title?: string;
  meta?: string;
  overdue?: boolean;
  scheduleDate?: string;
  scheduleTime?: string;
}

function safeString(value: string | undefined, fallback: string): string {
  return typeof value === 'string' ? value : fallback;
}

function safeCount(value: number | undefined): number {
  return typeof value === 'number' && Number.isFinite(value)
    ? Math.max(0, Math.floor(value))
    : 0;
}

export function taskFormAccountScope(workspaceId: string): string {
  // Hash the workspace id so the binding can detect a stale account without
  // exposing the raw id to Form Kit; "local" is the signed-out scope.
  const value = workspaceId.trim();
  if (value.length === 0) {
    return TASK_FORM_ACCOUNT_LOCAL;
  }
  let hash = 0;
  for (let index = 0; index < value.length; index += 1) {
    hash = ((hash << 5) - hash + value.charCodeAt(index)) | 0;
  }
  return `workspace-${(hash >>> 0).toString(16)}`;
}

export function truncateTaskFormTitle(title: string, limit: number): string {
  const normalized = title.replace(/[\r\n\t]+/g, ' ').trim();
  const value = normalized.length > 0 ? normalized : '未命名任务';
  const boundedLimit = Math.max(1, Math.floor(limit));
  if (value.length <= boundedLimit) {
    return value;
  }
  let end = Math.max(0, boundedLimit - 1);
  // Never split a surrogate pair: the truncated string is serialized to Form
  // Kit as UTF-8 JSON, where a dangling high surrogate is invalid text.
  const last = value.charCodeAt(end - 1);
  if (last >= 0xD800 && last <= 0xDBFF) {
    end -= 1;
  }
  return `${value.substring(0, end)}…`;
}

export function taskFormDateLabel(today: string): string {
  const parts = today.split('-');
  if (parts.length !== 3) {
    return '今天';
  }
  const year = Number(parts[0]);
  const month = Number(parts[1]);
  const day = Number(parts[2]);
  if (!Number.isFinite(year) || !Number.isFinite(month) || !Number.isFinite(day) ||
    month < 1 || month > 12 || day < 1 || day > 31) {
    return '今天';
  }
  const weekday = ['星期日', '星期一', '星期二', '星期三', '星期四', '星期五', '星期六'][
    new Date(Date.UTC(year, month - 1, day)).getUTCDay()
  ];
  return `${month}月${day}日 ${weekday}`;
}

function monthDayIso(isoDate: string): string {
  const parts = isoDate.split('-');
  if (parts.length !== 3) {
    return isoDate;
  }
  return `${Number(parts[1])}月${Number(parts[2])}日`;
}

export function taskFormMeta(task: Task, today: string): string {
  const time = task.scheduleTime.length > 0 ? ` ${task.scheduleTime}` : '';
  const end = taskEndDate(task);
  if (end < today) {
    return `逾期 · ${monthDayIso(task.scheduleDate)}${time}`;
  }
  if (task.scheduleDate < today) {
    return `进行中 · 至 ${monthDayIso(end)}${time}`;
  }
  if (task.scheduleDate === today) {
    return `今天${time}`;
  }
  return `${monthDayIso(task.scheduleDate)}${time}`;
}

function taskEndDate(task: Task): string {
  return isValidIsoDate(task.endDate) && task.endDate >= task.scheduleDate
    ? task.endDate
    : task.scheduleDate;
}

function coversDate(task: Task, date: string): boolean {
  return isValidIsoDate(task.scheduleDate) &&
    task.scheduleDate <= date &&
    taskEndDate(task) >= date;
}

function isOverdueOn(task: Task, today: string): boolean {
  return isValidIsoDate(task.scheduleDate) && taskEndDate(task) < today;
}

function isEligible(task: Task): boolean {
  return !task.completed &&
    !task.deleted &&
    task.kanbanStatus !== 'abandoned' &&
    isValidIsoDate(task.scheduleDate);
}

function taskSpanDays(task: Task): number {
  if (!isValidIsoDate(task.scheduleDate) || !isValidIsoDate(task.endDate) ||
    task.endDate < task.scheduleDate) {
    return 0;
  }
  return Math.min(MAX_PROJECTION_SPAN_DAYS, daysBetweenIso(task.scheduleDate, task.endDate));
}

function coveringToday(task: Task, today: string): Task[] {
  // Already projected repeat instances carry repeatSeriesId; only a series root
  // is expanded, and the span is capped so card refresh stays bounded.
  if (!isValidIsoDate(task.scheduleDate)) {
    return [];
  }
  if (task.repeatSeriesId.length > 0 || !supportsRepeatExpansion(task)) {
    return coversDate(task, today) ? [task] : [];
  }
  const span = taskSpanDays(task);
  const start = addDaysIso(today, -span);
  return repeatOccurrences(task, start, today, span + 1)
    .filter((occurrence: Task) => coversDate(occurrence, today));
}

function latestOverdue(task: Task, today: string): Task[] {
  // Surface only the newest overdue occurrence so one long-running repeat
  // series cannot fill the card; the fallback window covers rare repeats.
  const rangeEnd = addDaysIso(today, -1);
  let candidates: Task[] = [];
  if (task.repeatSeriesId.length > 0 || !supportsRepeatExpansion(task)) {
    candidates = [task];
  } else {
    candidates = repeatOccurrences(task, addDaysIso(today, -QhControlPolicy.widgetOverdueRecentDays), rangeEnd,
      QhControlPolicy.widgetOverdueRecentMaxInstances)
      .filter((occurrence: Task) => isOverdueOn(occurrence, today));
    if (candidates.length === 0) {
      candidates = repeatOccurrences(task, addDaysIso(today, -QhControlPolicy.widgetOverdueFallbackDays), rangeEnd,
        QhControlPolicy.widgetOverdueFallbackMaxInstances)
        .filter((occurrence: Task) => isOverdueOn(occurrence, today));
    }
  }
  candidates = candidates.filter((occurrence: Task) => isOverdueOn(occurrence, today));
  if (candidates.length === 0) {
    return [];
  }
  let latest = candidates[0];
  for (let index = 1; index < candidates.length; index += 1) {
    const candidate = candidates[index];
    if (candidate.scheduleDate > latest.scheduleDate ||
      (candidate.scheduleDate === latest.scheduleDate &&
        candidate.scheduleTime > latest.scheduleTime)) {
      latest = candidate;
    }
  }
  return [latest];
}

function upcomingOccurrences(task: Task, today: string): Task[] {
  const start = addDaysIso(today, 1);
  const end = addDaysIso(today, QhControlPolicy.widgetUpcomingDays);
  if (task.repeatSeriesId.length > 0) {
    return task.scheduleDate > today && task.scheduleDate <= end ? [task] : [];
  }
  if (!supportsRepeatExpansion(task)) {
    return task.scheduleDate > today && task.scheduleDate <= end ? [task] : [];
  }
  // Extra candidates are capped here; the visible item limit is applied when
  // the snapshot is assembled.
  return repeatOccurrences(task, start, end, 8);
}

function compareFormTasks(left: Task, right: Task): number {
  if (left.scheduleDate !== right.scheduleDate) {
    return left.scheduleDate < right.scheduleDate ? -1 : 1;
  }
  if (left.scheduleTime !== right.scheduleTime) {
    return left.scheduleTime < right.scheduleTime ? -1 : 1;
  }
  if (left.title !== right.title) {
    return left.title < right.title ? -1 : 1;
  }
  return left.id < right.id ? -1 : (left.id > right.id ? 1 : 0);
}

function uniqueSorted(tasks: Task[]): Task[] {
  const seen: Record<string, boolean> = {};
  const result: Task[] = [];
  tasks.forEach((task: Task) => {
    if (seen[task.id] !== true) {
      seen[task.id] = true;
      result.push(task);
    }
  });
  result.sort(compareFormTasks);
  return result;
}

function toFormItem(task: Task, today: string, titleLimit: number): TaskFormItem {
  const taskId = task.repeatSeriesId.length > 0 ? task.repeatSeriesId : task.id;
  const occurrenceDate = task.repeatInstanceDate;
  return new TaskFormItem(
    task.id,
    taskId,
    occurrenceDate,
    truncateTaskFormTitle(task.title, titleLimit),
    taskFormMeta(task, today),
    isOverdueOn(task, today),
    task.scheduleDate,
    task.scheduleTime
  );
}

export function emptyTaskFormSnapshot(
  dimension: string = TASK_FORM_DIMENSION_2X2,
  accountScope: string = TASK_FORM_ACCOUNT_LOCAL
): TaskFormSnapshot {
  return new TaskFormSnapshot(accountScope, dimension);
}

export function loadingTaskFormSnapshot(
  dimension: string = TASK_FORM_DIMENSION_2X2,
  accountScope: string = TASK_FORM_ACCOUNT_LOCAL
): TaskFormSnapshot {
  return new TaskFormSnapshot(
    accountScope,
    dimension,
    'loading',
    '今天',
    '正在读取…',
    '正在读取任务…',
    '请稍候，卡片会自动更新',
    0,
    []
  );
}

export function buildTaskFormSnapshot(
  tasks: Task[],
  today: string,
  accountScope: string = TASK_FORM_ACCOUNT_LOCAL,
  dimension: string = TASK_FORM_DIMENSION_2X2,
  fontScale: number = 1
): TaskFormSnapshot {
  const normalizedDimension = TaskFormLayout.normalize(dimension);
  if (!isValidIsoDate(today)) {
    return emptyTaskFormSnapshot(normalizedDimension, accountScope);
  }
  const todayCandidates: Task[] = [];
  const upcomingCandidates: Task[] = [];
  tasks.forEach((task: Task) => {
    if (task.deleted || task.kanbanStatus === 'abandoned') {
      return;
    }
    coveringToday(task, today).forEach((occurrence: Task) => {
      todayCandidates.push(occurrence);
    });
    latestOverdue(task, today).forEach((occurrence: Task) => {
      todayCandidates.push(occurrence);
    });
    upcomingOccurrences(task, today).forEach((occurrence: Task) => {
      upcomingCandidates.push(occurrence);
    });
  });
  const todayTasks = uniqueSorted(
    todayCandidates.filter((task: Task) => isEligible(task))
  );
  const upcomingTasks = uniqueSorted(
    upcomingCandidates.filter((task: Task) =>
      isEligible(task) && task.scheduleDate > today)
  );
  // Match Android: when today has no eligible task, show the next seven days
  // instead of an empty card. The upcoming mode drives different copy.
  const isUpcoming = todayTasks.length === 0 && upcomingTasks.length > 0;
  const selected = isUpcoming ? upcomingTasks : todayTasks;
  const titleLimit = TaskFormLayout.titleLimit(normalizedDimension);
  const visibleLimit = normalizedDimension === TASK_FORM_DIMENSION_2X2 &&
    fontScale >= TASK_FORM_LARGE_FONT_SCALE
    ? 1
    : TaskFormLayout.itemLimit(normalizedDimension);
  const items = selected
    .slice(0, visibleLimit)
    .map((task: Task) => toFormItem(task, today, titleLimit));

  if (selected.length === 0) {
    return new TaskFormSnapshot(
      accountScope,
      normalizedDimension,
      'empty',
      taskFormDateLabel(today),
      '今天没有待办',
      '今天没有待办',
      '轻触 + 记下一件要做的事',
      0,
      [],
      visibleLimit
    );
  }
  if (isUpcoming) {
    return new TaskFormSnapshot(
      accountScope,
      normalizedDimension,
      'upcoming',
      taskFormDateLabel(today),
      `接下来 ${selected.length} 项安排`,
      '接下来没有安排',
      '今天没有待办，未来 7 天暂时空着',
      selected.length,
      items,
      visibleLimit
    );
  }
  return new TaskFormSnapshot(
    accountScope,
    normalizedDimension,
    'today',
    taskFormDateLabel(today),
    `${selected.length} 项待办`,
    '今天没有待办',
    '轻触 + 记下一件要做的事',
    selected.length,
    items,
    visibleLimit
  );
}

export function isTaskFormSnapshotForAccount(
  snapshot: TaskFormSnapshot,
  accountScope: string
): boolean {
  return snapshot.accountScope === accountScope;
}

export function decodeTaskFormSnapshot(
  raw: string,
  fallbackDimension: string = TASK_FORM_DIMENSION_2X2
): TaskFormSnapshot {
  if (raw.length === 0) {
    return emptyTaskFormSnapshot(fallbackDimension);
  }
  try {
    const decoded = JSON.parse(raw) as TaskFormSnapshotJson;
    // Binding data can be stale or written by another build; clamp counts and
    // drop rows without a task id instead of trusting the payload shape.
    const dimension = TaskFormLayout.normalize(
      safeString(decoded.dimension, fallbackDimension)
    );
    const items: TaskFormItem[] = [];
    const rawItems = Array.isArray(decoded.items) ? decoded.items : [];
    rawItems.slice(0, TaskFormLayout.itemLimit(dimension)).forEach((item: TaskFormItemJson) => {
      const taskId = safeString(item.taskId, '');
      if (taskId.length === 0) {
        return;
      }
      items.push(new TaskFormItem(
        safeString(item.key, taskId),
        taskId,
        safeString(item.occurrenceDate, ''),
        safeString(item.title, '未命名任务'),
        safeString(item.meta, ''),
        item.overdue === true,
        safeString(item.scheduleDate, ''),
        safeString(item.scheduleTime, '')
      ));
    });
    return new TaskFormSnapshot(
      safeString(decoded.accountScope, TASK_FORM_ACCOUNT_LOCAL),
      dimension,
      safeString(decoded.mode, items.length > 0 ? 'today' : 'empty'),
      safeString(decoded.title, '今天'),
      safeString(decoded.countLabel, items.length > 0 ? `${items.length} 项待办` : '今天没有待办'),
      safeString(decoded.emptyTitle, '今天没有待办'),
      safeString(decoded.emptyBody, '轻触 + 记下一件要做的事'),
      safeCount(decoded.totalCount),
      items
    );
  } catch (error) {
    return emptyTaskFormSnapshot(fallbackDimension);
  }
}

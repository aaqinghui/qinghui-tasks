// Pure projection for the five-day week card. The window starts at today rather
// than a calendar week, matching the Android widget; day count and visible rows
// come from design/parity/control-policy.json. The snapshot is serialized into
// Form Kit binding data and decoded defensively by the card.
// Android counterpart: WeekCalendarWidgetData.kt.
import { Task } from '../data/TaskModels';
import { addDaysIso, isValidIsoDate } from '../data/RepeatProjection';
import { buildCalendarTaskBuckets } from '../data/CalendarMatrixLogic';
import { TaskFormAppearance, decodeTaskFormAppearance } from './TaskFormAppearance';
import { QhControlPolicy } from '../interaction/QhControlPolicy';

export const WEEK_FORM_NAME: string = 'week_calendar';
export const WEEK_FORM_DIMENSION_4X4: string = '4*4';
// Five rolling days from today, not Monday-Sunday; Android uses the same window
// so both widgets show the same columns on the same date.
export const WEEK_FORM_DAY_COUNT: number = QhControlPolicy.widgetWeekDays;
export const WEEK_FORM_VISIBLE_TASKS: number = QhControlPolicy.widgetWeekVisibleTasks;
export const WEEK_FORM_ACTION_CALENDAR: string = 'calendar';
export const WEEK_FORM_PARAM_DATE: string = 'qh_form_date';

const WEEK_FORM_SCHEMA_VERSION: number = 1;
const WEEKDAY_LABELS: string[] = ['周日', '周一', '周二', '周三', '周四', '周五', '周六'];

export class WeekFormTask {
  key: string = '';
  taskId: string = '';
  occurrenceDate: string = '';
  title: string = '';
  timeLabel: string = '';
  overlapping: boolean = false;

  constructor(
    key: string = '',
    taskId: string = '',
    occurrenceDate: string = '',
    title: string = '',
    timeLabel: string = '',
    overlapping: boolean = false
  ) {
    this.key = key;
    this.taskId = taskId;
    this.occurrenceDate = occurrenceDate;
    this.title = title;
    this.timeLabel = timeLabel;
    this.overlapping = overlapping;
  }
}

export class WeekFormDay {
  date: string = '';
  label: string = '';
  dateLabel: string = '';
  isToday: boolean = false;
  tasks: WeekFormTask[] = [];
  overflowCount: number = 0;

  constructor(
    date: string = '',
    label: string = '',
    dateLabel: string = '',
    isToday: boolean = false,
    tasks: WeekFormTask[] = [],
    overflowCount: number = 0
  ) {
    this.date = date;
    this.label = label;
    this.dateLabel = dateLabel;
    this.isToday = isToday;
    this.tasks = tasks;
    this.overflowCount = overflowCount;
  }
}

export class WeekFormSnapshot {
  schemaVersion: number = WEEK_FORM_SCHEMA_VERSION;
  accountScope: string = 'local';
  dimension: string = WEEK_FORM_DIMENSION_4X4;
  days: WeekFormDay[] = [];
  appearance: TaskFormAppearance = new TaskFormAppearance();

  constructor(
    accountScope: string = 'local',
    dimension: string = WEEK_FORM_DIMENSION_4X4,
    days: WeekFormDay[] = []
  ) {
    this.accountScope = accountScope;
    this.dimension = dimension;
    this.days = days;
  }

  toJson(): string {
    return JSON.stringify(this);
  }

  bindingData(): WeekFormBindingData {
    return {
      schemaVersion: this.schemaVersion,
      dimension: this.dimension,
      appearanceJson: JSON.stringify(this.appearance),
      snapshotJson: this.toJson()
    };
  }
}

interface WeekFormBindingData {
  schemaVersion: number;
  dimension: string;
  snapshotJson: string;
  appearanceJson: string;
}

interface WeekFormSnapshotJson {
  schemaVersion?: number;
  accountScope?: string;
  dimension?: string;
  days?: WeekFormDayJson[];
}

interface WeekFormDayJson {
  date?: string;
  label?: string;
  dateLabel?: string;
  isToday?: boolean;
  tasks?: WeekFormTaskJson[];
  overflowCount?: number;
}

interface WeekFormTaskJson {
  key?: string;
  taskId?: string;
  occurrenceDate?: string;
  title?: string;
  timeLabel?: string;
  overlapping?: boolean;
}

function safeString(value: string | undefined, fallback: string): string {
  return typeof value === 'string' ? value : fallback;
}

function safeCount(value: number | undefined): number {
  return typeof value === 'number' && Number.isFinite(value)
    ? Math.max(0, Math.floor(value))
    : 0;
}

function dateParts(value: string): number[] {
  if (!isValidIsoDate(value)) {
    return [];
  }
  const parts = value.split('-');
  return [Number(parts[0]), Number(parts[1]), Number(parts[2])];
}

export function weekFormDayLabel(date: string, today: string): string {
  if (date === today) {
    return '今天';
  }
  const parts = dateParts(date);
  if (parts.length !== 3) {
    return '';
  }
  return WEEKDAY_LABELS[new Date(Date.UTC(parts[0], parts[1] - 1, parts[2])).getUTCDay()];
}

export function weekFormDateLabel(date: string, today: string): string {
  const parts = dateParts(date);
  const todayParts = dateParts(today);
  if (parts.length !== 3) {
    return '';
  }
  if (todayParts.length === 3 && parts[0] === todayParts[0] && parts[1] === todayParts[1]) {
    return `${parts[2]}`;
  }
  return `${parts[1]}/${parts[2]}`;
}

export function weekFormTimeLabel(task: Task, date: string): string {
  // A multi-day task only shows a clock on its start date; other covering days
  // read as all-day so the slot does not imply a separate start.
  return task.scheduleDate === date && task.scheduleTime.length > 0 ? task.scheduleTime : '全天';
}

function clockMinutes(value: string): number {
  const parts = value.split(':');
  if (parts.length !== 2) {
    return -1;
  }
  const hour = Number(parts[0]);
  const minute = Number(parts[1]);
  return hour >= 0 && hour <= 23 && minute >= 0 && minute <= 59 ? hour * 60 + minute : -1;
}

export function weekFormOverlaps(task: Task, dayTasks: Task[]): boolean {
  if (task.scheduleTime.length === 0) {
    return false;
  }
  const start = clockMinutes(task.scheduleTime);
  if (start < 0) {
    return false;
  }
  const parsedEnd = clockMinutes(task.endTime);
  // Without an end time, treat a timed task as 30 minutes so overlap detection
  // does not depend on the optional end field.
  const end = parsedEnd > start ? parsedEnd : start + 30;
  return dayTasks.some((other: Task) => {
    if (other.id === task.id || other.scheduleDate !== task.scheduleDate || other.scheduleTime.length === 0) {
      return false;
    }
    const otherStart = clockMinutes(other.scheduleTime);
    if (otherStart < 0) {
      return false;
    }
    const otherParsedEnd = clockMinutes(other.endTime);
    const otherEnd = otherParsedEnd > otherStart ? otherParsedEnd : otherStart + 30;
    return start < otherEnd && otherStart < end;
  });
}

function weekTask(task: Task): WeekFormTask {
  // Repeat instances keep the series id plus occurrence date so completing from
  // the card can target exactly one occurrence.
  return new WeekFormTask(
    task.id,
    task.repeatSeriesId.length > 0 ? task.repeatSeriesId : task.id,
    task.repeatInstanceDate,
    task.title,
    ''
  );
}

function compareWeekTasks(left: Task, right: Task): number {
  const leftTime = left.scheduleTime.length > 0 ? left.scheduleTime : '00:00';
  const rightTime = right.scheduleTime.length > 0 ? right.scheduleTime : '00:00';
  if (leftTime !== rightTime) {
    return leftTime < rightTime ? -1 : 1;
  }
  return left.title < right.title ? -1 : (left.title > right.title ? 1 : 0);
}

export function buildWeekFormSnapshot(
  tasks: Task[],
  today: string,
  accountScope: string = 'local',
  dimension: string = WEEK_FORM_DIMENSION_4X4
): WeekFormSnapshot {
  const end = addDaysIso(today, WEEK_FORM_DAY_COUNT - 1);
  const buckets = buildCalendarTaskBuckets(tasks, today, end, true);
  const days: WeekFormDay[] = [];
  for (let index = 0; index < WEEK_FORM_DAY_COUNT; index += 1) {
    const date = addDaysIso(today, index);
    const candidates = (buckets[date] ?? [])
      .filter((task: Task) => !task.completed && !task.deleted && task.kanbanStatus !== 'abandoned')
      .sort(compareWeekTasks);
    const visible = candidates.slice(0, WEEK_FORM_VISIBLE_TASKS).map((task: Task): WeekFormTask => {
      const item = weekTask(task);
      item.timeLabel = weekFormTimeLabel(task, date);
      item.overlapping = weekFormOverlaps(task, candidates);
      return item;
    });
    days.push(new WeekFormDay(
      date,
      weekFormDayLabel(date, today),
      weekFormDateLabel(date, today),
      date === today,
      visible,
      Math.max(0, candidates.length - visible.length)
    ));
  }
  return new WeekFormSnapshot(accountScope, dimension, days);
}

export function loadingWeekFormSnapshot(): WeekFormSnapshot {
  return new WeekFormSnapshot('local', WEEK_FORM_DIMENSION_4X4, []);
}

export function decodeWeekFormSnapshot(raw: string): WeekFormSnapshot {
  if (raw.length === 0) {
    return new WeekFormSnapshot();
  }
  try {
    const decoded = JSON.parse(raw) as WeekFormSnapshotJson;
    // Form binding data is untrusted after upgrades; cap days/tasks and drop
    // entries without ids rather than rendering an oversized or broken card.
    const days: WeekFormDay[] = [];
    const rawDays = Array.isArray(decoded.days) ? decoded.days : [];
    rawDays.slice(0, WEEK_FORM_DAY_COUNT).forEach((day: WeekFormDayJson) => {
      const tasks: WeekFormTask[] = [];
      const rawTasks = Array.isArray(day.tasks) ? day.tasks : [];
      rawTasks.slice(0, WEEK_FORM_VISIBLE_TASKS).forEach((task: WeekFormTaskJson) => {
        const taskId = safeString(task.taskId, '');
        if (taskId.length === 0) {
          return;
        }
        tasks.push(new WeekFormTask(
          safeString(task.key, taskId),
          taskId,
          safeString(task.occurrenceDate, ''),
          safeString(task.title, '未命名任务'),
          safeString(task.timeLabel, '全天'),
          task.overlapping === true
        ));
      });
      days.push(new WeekFormDay(
        safeString(day.date, ''),
        safeString(day.label, ''),
        safeString(day.dateLabel, ''),
        day.isToday === true,
        tasks,
        safeCount(day.overflowCount)
      ));
    });
    return new WeekFormSnapshot(
      safeString(decoded.accountScope, 'local'),
      safeString(decoded.dimension, WEEK_FORM_DIMENSION_4X4),
      days
    );
  } catch (error) {
    return new WeekFormSnapshot();
  }
}

export function weekFormAppearance(raw: string): TaskFormAppearance {
  return decodeTaskFormAppearance(raw);
}

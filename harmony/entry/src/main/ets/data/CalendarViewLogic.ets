// Calendar view-model builders (list/day/3-day/week/month/year) consumed by the ArkUI pages.
// Dates are date-only ISO strings; multi-day tasks appear on every covered day, and read-only
// external events are merged at render time. Sorting, truncation and title limits come from
// QhInteractionRules so both platforms show the same order. Counterparts:
// app/src/main/java/com/qinghui/tasks/CalendarProjection.kt and CalendarMonthView.kt.
import { ExternalCalendarEvent } from './ExternalCalendarModels';
import { Task } from './TaskModels';
import { formatLongDate } from './TaskLogic';
import {
  shiftSelectedDateMonth,
  weekdayMondayFirst
} from './CalendarMatrixLogic';
import {
  buildCalendarTaskBuckets,
  calendarTasksForRange
} from './CalendarMatrixLogic';
import { addDaysIso, daysInMonth, isValidIsoDate } from './RepeatProjection';
import { QhInteractionRules } from '../interaction/QhInteractionRules';

export class CalendarViewMode {
  static readonly list: string = 'list';
  static readonly day: string = 'day';
  static readonly threeDay: string = 'threeDay';
  static readonly week: string = 'week';
  static readonly month: string = 'month';
  static readonly year: string = 'year';

  static label(mode: string): string {
    if (mode === CalendarViewMode.day) {
      return '日';
    }
    if (mode === CalendarViewMode.threeDay) {
      return '3日';
    }
    if (mode === CalendarViewMode.week) {
      return '周';
    }
    if (mode === CalendarViewMode.month) {
      return '月';
    }
    if (mode === CalendarViewMode.year) {
      return '年';
    }
    return '列表';
  }

  static dayCount(mode: string): number {
    if (mode === CalendarViewMode.day) {
      return 1;
    }
    if (mode === CalendarViewMode.threeDay) {
      return 3;
    }
    if (mode === CalendarViewMode.week) {
      return 7;
    }
    return 0;
  }
}

export class CalendarMonthStyle {
  static readonly schedule: string = 'schedule';
  static readonly simple: string = 'simple';
}

export function calendarViewMenuModes(): string[] {
  return [
    CalendarViewMode.list,
    CalendarViewMode.year,
    CalendarViewMode.month,
    CalendarViewMode.week,
    CalendarViewMode.threeDay,
    CalendarViewMode.day
  ];
}

export function isCalendarViewMode(value: string): boolean {
  return value === CalendarViewMode.list ||
    value === CalendarViewMode.day ||
    value === CalendarViewMode.threeDay ||
    value === CalendarViewMode.week ||
    value === CalendarViewMode.month ||
    value === CalendarViewMode.year;
}

export function isCalendarMonthStyle(value: string): boolean {
  return value === CalendarMonthStyle.schedule || value === CalendarMonthStyle.simple;
}

function pad2(value: number): string {
  return value < 10 ? `0${value}` : `${value}`;
}

export function monthStart(month: string): string {
  return /^\d{4}-\d{2}$/.test(month) ? `${month}-01` : '';
}

export function monthEnd(month: string): string {
  if (!/^\d{4}-\d{2}$/.test(month)) {
    return '';
  }
  const year = Number(month.substring(0, 4));
  const monthNumber = Number(month.substring(5, 7));
  return `${month}-${pad2(daysInMonth(year, monthNumber))}`;
}

export function weekStart(isoDate: string): string {
  return addDaysIso(isoDate, -weekdayMondayFirst(isoDate));
}

export function shiftSelectedDateYear(isoDate: string, delta: number): string {
  if (!isValidIsoDate(isoDate)) {
    return isoDate;
  }
  const parts = isoDate.split('-');
  const year = Number(parts[0]) + delta;
  const month = Number(parts[1]);
  const day = Math.min(Number(parts[2]), daysInMonth(year, month));
  return `${year}-${pad2(month)}-${pad2(day)}`;
}

export function shiftCalendarViewDate(isoDate: string, mode: string, delta: number): string {
  if (mode === CalendarViewMode.month) {
    return shiftSelectedDateMonth(isoDate, delta);
  }
  if (mode === CalendarViewMode.list || mode === CalendarViewMode.day) {
    return addDaysIso(isoDate, delta);
  }
  if (mode === CalendarViewMode.threeDay) {
    return addDaysIso(isoDate, delta * 3);
  }
  if (mode === CalendarViewMode.week) {
    return addDaysIso(isoDate, delta * 7);
  }
  if (mode === CalendarViewMode.year) {
    return shiftSelectedDateYear(isoDate, delta);
  }
  return isoDate;
}

export function calendarRangeDates(isoDate: string, mode: string): string[] {
  if (!isValidIsoDate(isoDate)) {
    return [];
  }
  if (mode === CalendarViewMode.list) {
    // List mode is a rolling seven-day agenda starting at the selected date, not a calendar week.
    const dates: string[] = [];
    for (let index = 0; index < 7; index += 1) {
      dates.push(addDaysIso(isoDate, index));
    }
    return dates;
  }
  if (mode === CalendarViewMode.day) {
    return [isoDate];
  }
  if (mode === CalendarViewMode.threeDay) {
    return [isoDate, addDaysIso(isoDate, 1), addDaysIso(isoDate, 2)];
  }
  if (mode === CalendarViewMode.week) {
    const start = weekStart(isoDate);
    const dates: string[] = [];
    for (let index = 0; index < 7; index += 1) {
      dates.push(addDaysIso(start, index));
    }
    return dates;
  }
  return [];
}

function shortDate(isoDate: string): string {
  if (!isValidIsoDate(isoDate)) {
    return isoDate;
  }
  return `${Number(isoDate.substring(5, 7))}月${Number(isoDate.substring(8, 10))}日`;
}

export function calendarRangeLabel(dates: string[]): string {
  if (dates.length === 0) {
    return '';
  }
  if (dates.length === 1) {
    return formatLongDate(dates[0]);
  }
  const first = dates[0];
  const last = dates[dates.length - 1];
  if (first.substring(0, 4) === last.substring(0, 4) &&
    first.substring(5, 7) === last.substring(5, 7)) {
    return `${Number(first.substring(5, 7))}月${Number(first.substring(8, 10))}日–` +
      `${Number(last.substring(8, 10))}日`;
  }
  return `${shortDate(first)}–${shortDate(last)}`;
}

export function calendarAgendaDateLabel(isoDate: string, baseDate: string): string {
  if (!isValidIsoDate(isoDate) || !isValidIsoDate(baseDate)) {
    return isoDate;
  }
  if (isoDate === baseDate) {
    return '今天';
  }
  if (isoDate === addDaysIso(baseDate, 1)) {
    return '明天';
  }
  return formatLongDate(isoDate);
}

export function todayDisplay(isoDate: string): string {
  return formatLongDate(isoDate);
}

export function calendarViewSubtitle(
  mode: string,
  selectedDate: string,
  month: string
): string {
  if (mode === CalendarViewMode.list) {
    return calendarRangeLabel(calendarRangeDates(selectedDate, mode));
  }
  if (mode === CalendarViewMode.month) {
    return `${month.substring(0, 4)}年${Number(month.substring(5, 7))}月`;
  }
  if (mode === CalendarViewMode.year) {
    return `${selectedDate.substring(0, 4)}年`;
  }
  return calendarRangeLabel(calendarRangeDates(selectedDate, mode));
}

function calendarMonthNumber(isoDate: string): number {
  return Number(isoDate.substring(5, 7));
}

function calendarDayNumber(isoDate: string): number {
  return Number(isoDate.substring(8, 10));
}

export function calendarPageTitle(
  selectedDate: string,
  mode: string,
  compact: boolean = false
): string {
  if (!isValidIsoDate(selectedDate)) {
    return selectedDate;
  }
  if (mode === CalendarViewMode.month) {
    const year = selectedDate.substring(0, 4);
    const month = calendarMonthNumber(selectedDate);
    return compact ? `${year}.${pad2(month)}` : `${year}年${month}月`;
  }
  if (mode === CalendarViewMode.year) {
    return `${selectedDate.substring(0, 4)}年`;
  }
  if (mode === CalendarViewMode.week) {
    const start = weekStart(selectedDate);
    const end = addDaysIso(start, 6);
    if (compact) {
      return `${calendarMonthNumber(start)}.${calendarDayNumber(start)}–` +
        `${calendarMonthNumber(end)}.${calendarDayNumber(end)}`;
    }
    return `${calendarMonthNumber(start)}月${calendarDayNumber(start)}日 – ` +
      `${calendarMonthNumber(end)}月${calendarDayNumber(end)}日`;
  }
  if (mode === CalendarViewMode.threeDay) {
    return compact
      ? `${calendarMonthNumber(selectedDate)}.${calendarDayNumber(selectedDate)} · 3日`
      : `${calendarMonthNumber(selectedDate)}月${calendarDayNumber(selectedDate)}日 · 三日`;
  }
  if (mode === CalendarViewMode.day) {
    return compact
      ? `${calendarMonthNumber(selectedDate)}月${calendarDayNumber(selectedDate)}日`
      : formatLongDate(selectedDate);
  }
  return `${calendarMonthNumber(selectedDate)}月${calendarDayNumber(selectedDate)}日 起`;
}

export function calendarPageSubtitle(
  mode: string,
  pendingCount: number,
  compact: boolean = false
): string {
  const label = CalendarViewMode.label(mode);
  const safeCount = Math.max(0, Math.floor(pendingCount));
  return compact
    ? `${label}视图 · ${safeCount} 项`
    : `${label}视图 · ${safeCount} 项待完成`;
}

export function filterCalendarTasksByQuery(tasks: Task[], query: string): Task[] {
  const normalized = query.trim().toLocaleLowerCase();
  if (normalized.length === 0) {
    return tasks;
  }
  return tasks.filter((task: Task) =>
    task.title.toLocaleLowerCase().includes(normalized) ||
    task.note.toLocaleLowerCase().includes(normalized));
}

export function calendarMonthTaskTitle(
  title: string,
  maxChars: number = QhInteractionRules.calendarTitleCharsLong
): string {
  const normalized = title.trim();
  const limit = QhInteractionRules.calendarMonthTitleChars(maxChars);
  return normalized.length <= limit ? normalized : normalized.substring(0, limit).trimEnd();
}

export class CalendarMonthCellEntry {
  readonly id: string;
  readonly task: Task | undefined;
  readonly external: ExternalCalendarEvent | undefined;
  readonly key: string;

  constructor(task: Task | undefined, external: ExternalCalendarEvent | undefined) {
    this.task = task;
    this.external = external;
    if (task !== undefined) {
      this.id = `task-${task.id}`;
      this.key = QhInteractionRules.calendarMonthEntrySortKey(
        task.completed,
        task.scheduleTime,
        task.title
      );
    } else if (external !== undefined) {
      // External events never complete, so they sort in the timed slot like an open task.
      this.id = `external-${external.subscriptionId}-${external.calendarId}-${external.id}`;
      this.key = QhInteractionRules.calendarMonthEntrySortKey(
        false,
        external.startTime,
        external.title.length > 0 ? external.title : '未命名日程'
      );
    } else {
      this.id = '';
      this.key = '';
    }
  }
}

export function calendarMonthCellEntries(
  tasks: Task[],
  events: ExternalCalendarEvent[]
): CalendarMonthCellEntry[] {
  const entries: CalendarMonthCellEntry[] = [];
  tasks.forEach((task: Task) => {
    entries.push(new CalendarMonthCellEntry(task, undefined));
  });
  events.forEach((event: ExternalCalendarEvent) => {
    entries.push(new CalendarMonthCellEntry(undefined, event));
  });
  return entries.sort((left: CalendarMonthCellEntry, right: CalendarMonthCellEntry) => {
    if (left.key < right.key) {
      return -1;
    }
    if (left.key > right.key) {
      return 1;
    }
    return 0;
  });
}

function filterCategory(tasks: Task[], categoryId: string): Task[] {
  if (categoryId.length === 0 || categoryId === 'all') {
    return tasks;
  }
  return tasks.filter((task: Task) => task.categoryId === categoryId);
}

function countBuckets(buckets: Record<string, Task[]>, startDate: string, endDate: string): number {
  let count = 0;
  let cursor = startDate;
  while (cursor <= endDate) {
    const tasks = buckets[cursor];
    if (tasks !== undefined) {
      count += tasks.length;
    }
    cursor = addDaysIso(cursor, 1);
  }
  return count;
}

export function calendarViewTaskCount(
  tasks: Task[],
  mode: string,
  selectedDate: string,
  month: string,
  categoryId: string = 'all',
  hideCompleted: boolean = false
): number {
  const scoped = filterCategory(tasks, categoryId);
  if (mode === CalendarViewMode.month) {
    const start = monthStart(month);
    const end = monthEnd(month);
    const buckets = buildCalendarTaskBuckets(scoped, start, end, hideCompleted);
    return countBuckets(buckets, start, end);
  }
  if (mode === CalendarViewMode.year) {
    const year = selectedDate.substring(0, 4);
    const start = `${year}-01-01`;
    const end = `${year}-12-31`;
    const buckets = buildCalendarTaskBuckets(scoped, start, end, hideCompleted);
    return countBuckets(buckets, start, end);
  }
  const dates = calendarRangeDates(selectedDate, mode);
  if (dates.length === 0) {
    return 0;
  }
  const buckets = buildCalendarTaskBuckets(scoped, dates[0], dates[dates.length - 1], hideCompleted);
  return countBuckets(buckets, dates[0], dates[dates.length - 1]);
}

export function calendarHeaderCountDates(mode: string, selectedDate: string): string[] {
  if (!isValidIsoDate(selectedDate)) {
    return [];
  }
  if (mode === CalendarViewMode.list) {
    const dates: string[] = [];
    for (let index = 0; index < 7; index += 1) {
      dates.push(addDaysIso(selectedDate, index));
    }
    return dates;
  }
  if (mode === CalendarViewMode.day ||
    mode === CalendarViewMode.threeDay ||
    mode === CalendarViewMode.week) {
    return calendarRangeDates(selectedDate, mode);
  }
  return [selectedDate];
}

export function calendarHeaderPendingCount(
  tasks: Task[],
  mode: string,
  selectedDate: string,
  categoryId: string = 'all',
  externalEvents: ExternalCalendarEvent[] = []
): number {
  const dates = calendarHeaderCountDates(mode, selectedDate);
  if (dates.length === 0) {
    return 0;
  }
  const scoped = filterCategory(tasks, categoryId);
  const start = dates[0];
  const end = dates[dates.length - 1];
  const buckets = buildCalendarTaskBuckets(scoped, start, end, true);
  let count = countBuckets(buckets, start, end);
  const seen: Set<string> = new Set<string>();
  for (const event of externalEvents) {
    if (event.startDate > end || event.endDate < start) {
      continue;
    }
    const key = `${event.subscriptionId}|${event.calendarId}|${event.id}|${event.startDate}|${event.startTime}`;
    if (!seen.has(key)) {
      seen.add(key);
      count += 1;
    }
  }
  return count;
}

export function parseClockMinutes(value: string): number {
  if (!/^\d{2}:\d{2}$/.test(value)) {
    return -1;
  }
  const hour = Number(value.substring(0, 2));
  const minute = Number(value.substring(3, 5));
  if (hour < 0 || hour > 23 || minute < 0 || minute > 59) {
    return -1;
  }
  return hour * 60 + minute;
}

export function clockFromMinutes(minutes: number): string {
  const clamped = Math.max(0, Math.min(23 * 60 + 59, Math.floor(minutes)));
  return `${pad2(Math.floor(clamped / 60))}:${pad2(clamped % 60)}`;
}

export class CalendarAgendaTask {
  task: Task;
  startMinutes: number;
  endMinutes: number;

  constructor(task: Task, startMinutes: number, endMinutes: number) {
    this.task = task;
    this.startMinutes = startMinutes;
    this.endMinutes = endMinutes;
  }
}

export class CalendarAgendaDay {
  date: string = '';
  label: string = '';
  weekdayLabel: string = '';
  isToday: boolean = false;
  allDayTasks: Task[] = [];
  timedTasks: CalendarAgendaTask[] = [];
}

export class CalendarAgendaData {
  days: CalendarAgendaDay[] = [];
  totalTasks: number = 0;
}

function weekdayShort(isoDate: string): string {
  const labels: string[] = ['日', '一', '二', '三', '四', '五', '六'];
  const date = new Date(`${isoDate}T12:00:00Z`);
  return labels[date.getUTCDay()];
}

function validEndDate(task: Task): string {
  return isValidIsoDate(task.endDate) && task.endDate >= task.scheduleDate
    ? task.endDate
    : task.scheduleDate;
}

function sortAgendaTasks(left: Task, right: Task): number {
  if (left.completed !== right.completed) {
    return left.completed ? 1 : -1;
  }
  const leftTime = left.scheduleTime.length === 0 ? '00:00' : left.scheduleTime;
  const rightTime = right.scheduleTime.length === 0 ? '00:00' : right.scheduleTime;
  if (leftTime !== rightTime) {
    return leftTime < rightTime ? -1 : 1;
  }
  return left.title.localeCompare(right.title);
}

export function buildCalendarAgenda(
  tasks: Task[],
  dates: string[],
  today: string,
  categoryId: string = 'all',
  hideCompleted: boolean = false
): CalendarAgendaData {
  const result = new CalendarAgendaData();
  if (dates.length === 0) {
    return result;
  }
  const buckets = buildCalendarTaskBuckets(
    filterCategory(tasks, categoryId),
    dates[0],
    dates[dates.length - 1],
    hideCompleted
  );
  dates.forEach((date: string) => {
    const day = new CalendarAgendaDay();
    day.date = date;
    day.label = `${Number(date.substring(8, 10))}`;
    day.weekdayLabel = weekdayShort(date);
    day.isToday = date === today;
    const dayTasks = (buckets[date] === undefined ? [] : buckets[date]).slice();
    dayTasks.sort(sortAgendaTasks);
    dayTasks.forEach((task: Task) => {
      const endDate = validEndDate(task);
      const multiDay = endDate > task.scheduleDate;
      // Multi-day tasks stay in the all-day lane; missing or invalid clocks also fall back to
      // all-day instead of inventing a time.
      if (multiDay || task.scheduleTime.length === 0) {
        day.allDayTasks.push(task);
        return;
      }
      const start = parseClockMinutes(task.scheduleTime);
      if (start < 0) {
        day.allDayTasks.push(task);
        return;
      }
      let end = parseClockMinutes(task.endTime);
      if (end <= start) {
        end = Math.min(24 * 60, start + 30);
      }
      day.timedTasks.push(new CalendarAgendaTask(task, start, end));
    });
    result.totalTasks += dayTasks.length;
    result.days.push(day);
  });
  return result;
}

export class CalendarListGroup {
  date: string = '';
  label: string = '';
  tasks: Task[] = [];
}

export function buildCalendarListGroups(
  tasks: Task[],
  month: string,
  categoryId: string = 'all',
  hideCompleted: boolean = false
): CalendarListGroup[] {
  const start = monthStart(month);
  const end = monthEnd(month);
  if (start.length === 0 || end.length === 0) {
    return [];
  }
  const buckets = buildCalendarTaskBuckets(
    filterCategory(tasks, categoryId),
    start,
    end,
    hideCompleted
  );
  const groups: CalendarListGroup[] = [];
  let cursor = start;
  while (cursor <= end) {
    const scoped = buckets[cursor] === undefined ? [] : buckets[cursor];
    if (scoped.length > 0) {
      const group = new CalendarListGroup();
      group.date = cursor;
      group.label = formatLongDate(cursor);
      group.tasks = scoped.slice();
      groups.push(group);
    }
    cursor = addDaysIso(cursor, 1);
  }
  return groups;
}

export class CalendarListData {
  groups: CalendarListGroup[] = [];
  completed: Task[] = [];
  taskDates: string[] = [];
  totalActive: number = 0;
}

export function buildCalendarListData(
  tasks: Task[],
  startDate: string,
  endDate: string,
  categoryId: string = 'all',
  hideCompleted: boolean = false
): CalendarListData {
  const result = new CalendarListData();
  if (!isValidIsoDate(startDate) || !isValidIsoDate(endDate) || startDate > endDate) {
    return result;
  }
  const groups: Record<string, CalendarListGroup> = {};
  calendarTasksForRange(
    filterCategory(tasks, categoryId),
    startDate,
    endDate,
    false
  ).forEach((task: Task) => {
    if (isValidIsoDate(task.scheduleDate)) {
      // Clamp multi-day tasks to the requested range so the list never shows out-of-range headers;
      // taskDates feeds the mini month markers.
      const first = task.scheduleDate < startDate ? startDate : task.scheduleDate;
      const last = isValidIsoDate(task.endDate) && task.endDate >= task.scheduleDate
        ? (task.endDate > endDate ? endDate : task.endDate)
        : (first > endDate ? endDate : first);
      let cursor = first;
      while (cursor <= last) {
        if (result.taskDates.indexOf(cursor) < 0) {
          result.taskDates.push(cursor);
        }
        cursor = addDaysIso(cursor, 1);
      }
    }
    if (task.completed) {
      if (!hideCompleted) {
        result.completed.push(task);
      }
      return;
    }
    const start = task.scheduleDate;
    if (!isValidIsoDate(start)) {
      return;
    }
    const groupDate = start < startDate ? startDate : start;
    if (groups[groupDate] === undefined) {
      const group = new CalendarListGroup();
      group.date = groupDate;
      group.label = formatLongDate(groupDate);
      groups[groupDate] = group;
      result.groups.push(group);
    }
    groups[groupDate].tasks.push(task);
    result.totalActive += 1;
  });
  result.groups.sort((left: CalendarListGroup, right: CalendarListGroup): number =>
    left.date < right.date ? -1 : (left.date > right.date ? 1 : 0));
  result.groups.forEach((group: CalendarListGroup) => {
    group.tasks.sort((left: Task, right: Task): number => {
      const leftTime = left.scheduleTime.length === 0 ? '00:00' : left.scheduleTime;
      const rightTime = right.scheduleTime.length === 0 ? '00:00' : right.scheduleTime;
      if (leftTime !== rightTime) {
        return leftTime < rightTime ? -1 : 1;
      }
      return left.title.localeCompare(right.title);
    });
  });
  result.completed.sort((left: Task, right: Task): number => {
    if (left.scheduleDate !== right.scheduleDate) {
      return left.scheduleDate < right.scheduleDate ? -1 : 1;
    }
    const leftTime = left.scheduleTime.length === 0 ? '00:00' : left.scheduleTime;
    const rightTime = right.scheduleTime.length === 0 ? '00:00' : right.scheduleTime;
    if (leftTime !== rightTime) {
      return leftTime < rightTime ? -1 : 1;
    }
    return left.title.localeCompare(right.title);
  });
  return result;
}

export class CalendarYearMonth {
  month: string = '';
  title: string = '';
  taskCount: number = 0;
  taskDays: boolean[] = [];
  taskColors: string[] = [];
}

export class CalendarYearData {
  year: number = 0;
  months: CalendarYearMonth[] = [];
  totalTasks: number = 0;
}

export function buildCalendarYear(
  tasks: Task[],
  year: number,
  categoryId: string = 'all',
  hideCompleted: boolean = false,
  externalEvents: ExternalCalendarEvent[] = []
): CalendarYearData {
  const result = new CalendarYearData();
  result.year = year;
  if (year < 1 || year > 9999) {
    return result;
  }
  const yearText = `${year}`;
  const buckets = buildCalendarTaskBuckets(
    filterCategory(tasks, categoryId),
    `${yearText}-01-01`,
    `${yearText}-12-31`,
    hideCompleted
  );
  for (let monthNumber = 1; monthNumber <= 12; monthNumber += 1) {
    const month = new CalendarYearMonth();
    month.month = `${yearText}-${pad2(monthNumber)}`;
    month.title = `${monthNumber}月`;
    const length = daysInMonth(year, monthNumber);
    const occurrences = new Set<Task>();
    for (let day = 1; day <= length; day += 1) {
      const rows = buckets[`${month.month}-${pad2(day)}`] ?? [];
      rows.forEach((task: Task) => { occurrences.add(task); });
      month.taskDays.push(rows.length > 0);
      month.taskColors.push('');
    }
    month.taskCount = occurrences.size;
    // A multi-day event counts once for the month but lights every covered day.
    const first = month.month + '-01';
    const last = month.month + '-' + pad2(length);
    for (const event of externalEvents) {
      if (event.startDate > last || event.endDate < first) { continue; }
      month.taskCount++;
      const from = event.startDate < first ? 1 : Number(event.startDate.slice(8, 10));
      const to = event.endDate > last ? length : Number(event.endDate.slice(8, 10));
      for (let day = from; day <= to; day++) {
        month.taskDays[day - 1] = true;
        if (month.taskColors[day - 1].length === 0) {
          month.taskColors[day - 1] = event.calendarColor;
        }
      }
    }
    result.totalTasks += month.taskCount;
    result.months.push(month);
  }
  return result;
}

export function normalizeCalendarSelection(isoDate: string, month: string): string {
  // Keep the selected day when switching months; clamp it to the shorter month's last day.
  if (!isValidIsoDate(isoDate)) {
    return monthStart(month);
  }
  if (isoDate.substring(0, 7) === month) {
    return isoDate;
  }
  const day = Number(isoDate.substring(8, 10));
  const year = Number(month.substring(0, 4));
  const monthNumber = Number(month.substring(5, 7));
  return `${month}-${pad2(Math.min(day, daysInMonth(year, monthNumber)))}`;
}

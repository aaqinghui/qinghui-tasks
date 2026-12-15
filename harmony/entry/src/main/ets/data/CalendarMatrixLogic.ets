// Month-grid, agenda and matrix projections shared with Android CalendarProjection.kt and
// MatrixBoard.kt. Recurring tasks are expanded through RepeatProjection over the visible window;
// multi-day tasks occupy every covered day in buckets. The month projection cache is keyed by the
// input tasks array identity plus view flags and drops the oldest month beyond seven entries.
import { Task, TaskPriority } from './TaskModels';
import {
  addDaysIso,
  daysBetweenIso,
  daysInMonth,
  isCountLimitedRepeat,
  isValidIsoDate,
  repeatOccurrences,
  supportsRepeatExpansion
} from './RepeatProjection';
import { LunarCalendar, LunarDayAnnotation } from './LunarCalendar';
import { QhControlPolicy } from '../interaction/QhControlPolicy';

export class CalendarCellData {
  date: string;
  dayOfMonth: number;
  inMonth: boolean;
  isToday: boolean;
  isSelected: boolean;
  tasks: Task[] = [];
  visibleTasks: Task[] = [];
  overflowCount: number = 0;
  lunarText: string = '';
  holidayName: string = '';
  dayBadge: string = '';
  statutoryHoliday: boolean = false;

  constructor(date: string, dayOfMonth: number, inMonth: boolean, isToday: boolean, isSelected: boolean) {
    this.date = date;
    this.dayOfMonth = dayOfMonth;
    this.inMonth = inMonth;
    this.isToday = isToday;
    this.isSelected = isSelected;
  }
}

export class CalendarWeekData {
  cells: CalendarCellData[] = [];

  constructor(cells: CalendarCellData[]) {
    this.cells = cells;
  }
}

export class CalendarMonthData {
  month: string = '';
  title: string = '';
  subtitle: string = '';
  weeks: CalendarWeekData[] = [];
  selectedTasks: Task[] = [];
  totalTasks: number = 0;
}

export class CalendarMonthProjectionCache {
  private tasks: Task[] = [];
  private today: string = '';
  private hideCompleted: boolean = false;
  private showLunar: boolean = false;
  private showHolidays: boolean = false;
  private showObservances: boolean = false;
  private revision: number = -1;
  private entries: Map<string, CalendarMonthData> = new Map();

  get(
    tasks: Task[],
    month: string,
    today: string,
    hideCompleted: boolean = false,
    revision: number = 0,
    showLunar: boolean = false,
    showHolidays: boolean = false,
    showObservances: boolean = false
  ): CalendarMonthData {
    // Any change to the inputs invalidates all cached months; otherwise reuse the seven most
    // recent projections (LRU via insertion order).
    if (this.tasks !== tasks || this.today !== today || this.hideCompleted !== hideCompleted ||
      this.revision !== revision || this.showLunar !== showLunar ||
      this.showHolidays !== showHolidays || this.showObservances !== showObservances) {
      this.tasks = tasks;
      this.today = today;
      this.hideCompleted = hideCompleted;
      this.showLunar = showLunar;
      this.showHolidays = showHolidays;
      this.showObservances = showObservances;
      this.revision = revision;
      this.entries.clear();
    }
    const cached = this.entries.get(month);
    if (cached !== undefined) {
      this.entries.delete(month);
      this.entries.set(month, cached);
      return cached;
    }
    const projection = buildCalendarMonth(tasks, month, '', today, hideCompleted,
      showLunar, showHolidays, showObservances);
    this.entries.set(month, projection);
    if (this.entries.size > 7) {
      const oldest = this.entries.keys().next();
      if (!oldest.done) { this.entries.delete(oldest.value); }
    }
    return projection;
  }

  clear(): void {
    this.tasks = [];
    this.today = '';
    this.hideCompleted = false;
    this.showLunar = false;
    this.showHolidays = false;
    this.showObservances = false;
    this.revision = -1;
    this.entries.clear();
  }
}

export function calendarMonthTasksOnDate(month: CalendarMonthData, date: string): Task[] {
  for (const week of month.weeks) {
    for (const cell of week.cells) {
      if (cell.date === date) {
        return cell.tasks;
      }
    }
  }
  return [];
}

export class MatrixGroupData {
  id: string;
  title: string;
  subtitle: string;
  tasks: Task[] = [];

  constructor(id: string, title: string, subtitle: string, tasks: Task[]) {
    this.id = id;
    this.title = title;
    this.subtitle = subtitle;
    this.tasks = tasks;
  }
}

export class MatrixBoardData {
  groups: MatrixGroupData[] = [];
  totalTasks: number = 0;
}

function pad2(value: number): string {
  return value < 10 ? `0${value}` : `${value}`;
}

function parseMonth(month: string): number[] | undefined {
  if (!/^\d{4}-\d{2}$/.test(month)) {
    return undefined;
  }
  const year = Number(month.substring(0, 4));
  const monthNumber = Number(month.substring(5, 7));
  if (year < 1 || monthNumber < 1 || monthNumber > 12) {
    return undefined;
  }
  return [year, monthNumber];
}

export function monthFromIso(isoDate: string): string {
  return isValidIsoDate(isoDate) ? isoDate.substring(0, 7) : '';
}

export function shiftMonth(month: string, delta: number): string {
  const parts = parseMonth(month);
  if (parts === undefined) {
    return month;
  }
  const monthIndex = parts[0] * 12 + parts[1] - 1 + delta;
  const year = Math.floor(monthIndex / 12);
  const monthNumber = monthIndex - year * 12 + 1;
  return `${year}-${pad2(monthNumber)}`;
}

export function monthLabel(month: string): string {
  const parts = parseMonth(month);
  return parts === undefined ? month : `${parts[0]}年${parts[1]}月`;
}

export function shiftSelectedDateMonth(isoDate: string, delta: number): string {
  if (!isValidIsoDate(isoDate)) {
    return isoDate;
  }
  const parts = isoDate.split('-');
  const year = Number(parts[0]);
  const month = Number(parts[1]);
  const day = Number(parts[2]);
  const targetMonth = shiftMonth(`${year}-${pad2(month)}`, delta);
  const targetParts = parseMonth(targetMonth);
  if (targetParts === undefined) {
    return isoDate;
  }
  const targetDay = Math.min(day, daysInMonth(targetParts[0], targetParts[1]));
  return `${targetMonth}-${pad2(targetDay)}`;
}

export function weekdayMondayFirst(isoDate: string): number {
  const date = new Date(`${isoDate}T12:00:00Z`);
  const sundayFirst = date.getUTCDay();
  return (sundayFirst + 6) % 7;
}

export const CALENDAR_MONTH_PAGE_COUNT: number = 9999 * 12;

export function calendarMonthPageIndex(month: string): number {
  const parts = parseMonth(month);
  return parts === undefined ? 0 : (parts[0] - 1) * 12 + parts[1] - 1;
}

export function calendarMonthForPage(index: number): string {
  const year = Math.floor(index / 12) + 1;
  return `${year.toString().padStart(4, '0')}-${pad2(index % 12 + 1)}`;
}

export function buildMonthGridDates(month: string): string[] {
  const parts = parseMonth(month);
  if (parts === undefined) {
    return [];
  }
  const firstDate = `${month}-01`;
  const offset = weekdayMondayFirst(firstDate);
  const monthLength = daysInMonth(parts[0], parts[1]);
  const cellCount = Math.ceil((offset + monthLength) / 7) * 7;
  const dates: string[] = [];
  for (let index = 0; index < cellCount; index += 1) {
    dates.push(addDaysIso(firstDate, index - offset));
  }
  return dates;
}

function taskStart(task: Task): string {
  return isValidIsoDate(task.scheduleDate) ? task.scheduleDate : '';
}

function taskEnd(task: Task, startDate: string): string {
  return isValidIsoDate(task.endDate) && task.endDate >= startDate ? task.endDate : startDate;
}

function taskSpanDays(task: Task): number {
  const startDate = taskStart(task);
  if (startDate.length === 0) {
    return 0;
  }
  return Math.max(0, daysBetweenIso(startDate, taskEnd(task, startDate)));
}

function calendarOccurrences(task: Task, startDate: string, endDate: string): Task[] {
  if (!supportsRepeatExpansion(task)) {
    return [task];
  }
  // Expand from before the window so multi-day occurrences that started earlier still overlap it;
  // both the scan length and instance count are bounded by the shared repeat policy.
  const expansionStart = addDaysIso(startDate, -Math.min(taskSpanDays(task), QhControlPolicy.repeatMaxScannedDays));
  const maxInstances = Math.max(1, Math.min(QhControlPolicy.repeatCalendarLimit, daysBetweenIso(expansionStart, endDate) + 1));
  return repeatOccurrences(task, expansionStart, endDate, maxInstances);
}

function compareCalendarTasks(left: Task, right: Task): number {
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

export function buildCalendarTaskBuckets(
  tasks: Task[],
  startDate: string,
  endDate: string,
  hideCompleted: boolean = false
): Record<string, Task[]> {
  const byDate: Record<string, Task[]> = {};
  if (!isValidIsoDate(startDate) || !isValidIsoDate(endDate) || startDate > endDate) {
    return byDate;
  }
  let cursor = startDate;
  while (cursor <= endDate) {
    byDate[cursor] = [];
    cursor = addDaysIso(cursor, 1);
  }
  tasks.forEach((task: Task) => {
    if (task.deleted) {
      return;
    }
    const occurrences = calendarOccurrences(task, startDate, endDate);
    occurrences.forEach((occurrence: Task) => {
      if (occurrence.deleted || (hideCompleted && occurrence.completed)) {
        return;
      }
      const first = taskStart(occurrence);
      if (first.length === 0) {
        return;
      }
      const last = taskEnd(occurrence, first);
      const visibleFirst = first < startDate ? startDate : first;
      const visibleLast = last > endDate ? endDate : last;
      let day = visibleFirst;
      while (day <= visibleLast) {
        if (byDate[day] !== undefined) {
          byDate[day].push(occurrence);
        }
        day = addDaysIso(day, 1);
      }
    });
  });
  Object.keys(byDate).forEach((date: string) => {
    // Buckets stay pre-sorted by time so every view renders the same order without re-sorting.
    byDate[date].sort(compareCalendarTasks);
  });
  return byDate;
}

export function calendarTasksForRange(
  tasks: Task[],
  startDate: string,
  endDate: string,
  hideCompleted: boolean = false
): Task[] {
  if (!isValidIsoDate(startDate) || !isValidIsoDate(endDate) || startDate > endDate) {
    return [];
  }
  const result: Task[] = [];
  tasks.forEach((task: Task) => {
    if (task.deleted) {
      return;
    }
    calendarOccurrences(task, startDate, endDate).forEach((occurrence: Task) => {
      if (occurrence.deleted || (hideCompleted && occurrence.completed)) {
        return;
      }
      const first = taskStart(occurrence);
      if (first.length === 0) {
        return;
      }
      const last = taskEnd(occurrence, first);
      if (last < startDate || first > endDate) {
        return;
      }
      result.push(occurrence);
    });
  });
  result.sort((left: Task, right: Task) => {
    const leftDate = taskStart(left);
    const rightDate = taskStart(right);
    if (leftDate !== rightDate) {
      return leftDate < rightDate ? -1 : 1;
    }
    return compareCalendarTasks(left, right);
  });
  return result;
}

export function calendarTaskCoversDate(task: Task, date: string): boolean {
  const first = taskStart(task);
  if (first.length === 0 || !isValidIsoDate(date)) {
    return false;
  }
  return first <= date && taskEnd(task, first) >= date;
}

export function buildCalendarMonth(
  tasks: Task[],
  month: string,
  selectedDate: string,
  today: string,
  hideCompleted: boolean = false,
  showLunar: boolean = false,
  showHolidays: boolean = false,
  showObservances: boolean = false
): CalendarMonthData {
  const result = new CalendarMonthData();
  result.month = month;
  result.title = monthLabel(month);
  const dates = buildMonthGridDates(month);
  if (dates.length === 0) {
    return result;
  }
  const windowStart = dates[0];
  const windowEnd = dates[dates.length - 1];
  const byDate = buildCalendarTaskBuckets(tasks, windowStart, windowEnd, hideCompleted);
  const annotations: Map<string, LunarDayAnnotation> =
    LunarCalendar.annotations(dates, showLunar, showHolidays, showObservances);
  const weeks: CalendarWeekData[] = [];
  for (let index = 0; index < dates.length; index += 7) {
    const cells: CalendarCellData[] = [];
    for (let cellIndex = index; cellIndex < index + 7; cellIndex += 1) {
      const date = dates[cellIndex];
      const parts = date.split('-');
      const cell = new CalendarCellData(
        date,
        Number(parts[2]),
        date.substring(0, 7) === month,
        date === today,
        date === selectedDate
      );
      const annotation = annotations.get(date);
      if (annotation !== undefined) {
        cell.lunarText = annotation.secondary;
        cell.holidayName = annotation.holidayName;
        cell.dayBadge = annotation.badge;
        cell.statutoryHoliday = annotation.statutoryHoliday;
      }
      cell.tasks = byDate[date];
      // Cells show at most two titles; the remainder collapse into overflowCount.
      cell.visibleTasks = cell.tasks.slice(0, 2);
      cell.overflowCount = Math.max(0, cell.tasks.length - cell.visibleTasks.length);
      cells.push(cell);
      if (date === selectedDate) {
        result.selectedTasks = cell.tasks.slice();
      }
      if (date.substring(0, 7) === month) {
        result.totalTasks += cell.tasks.length;
      }
    }
    weeks.push(new CalendarWeekData(cells));
  }
  result.weeks = weeks;
  result.subtitle = result.totalTasks === 0 ? '本月暂无任务' : `本月 ${result.totalTasks} 项日程`;
  return result;
}

export function matrixQuadrant(task: Task, today: string): string {
  // "Urgent" means scheduled within three days or overdue; medium/high priority counts as important.
  const important = task.priority === TaskPriority.high || task.priority === TaskPriority.medium;
  const urgent = isValidIsoDate(task.scheduleDate) && task.scheduleDate <= addDaysIso(today, 3);
  if (important && urgent) {
    return 'importantUrgent';
  }
  if (important) {
    return 'importantNotUrgent';
  }
  if (urgent) {
    return 'notImportantUrgent';
  }
  return 'notImportantNotUrgent';
}

// Match Android: inspect the latest due occurrence, then the next active one, not the template.
export function projectMatrixOccurrences(tasks: Task[], today: string): Task[] {
  const visible: Task[] = [];
  const horizon = QhControlPolicy.filterOverdueLookbackDays;
  for (const task of tasks) {
    if (task.deleted || task.completed || task.kanbanStatus === 'abandoned') { continue; }
    if (!supportsRepeatExpansion(task)) { visible.push(task); continue; }
    const nextDay = addDaysIso(today, 1);
    // Only the past is limited by the overdue window. Forward expansion stops at the next active row.
    const until = addDaysIso(task.scheduleDate > today ? task.scheduleDate : today,
      QhControlPolicy.repeatMatrixNextMaxScannedDays);
    const pastStart = addDaysIso(today, -horizon);
    const around = isCountLimitedRepeat(task) ? repeatOccurrences(task, pastStart, until, QhControlPolicy.repeatMaxInstances, today) : undefined;
    let previous = around ?? repeatOccurrences(task, addDaysIso(today, -QhControlPolicy.filterOverdueRecentDays), today);
    if (around === undefined && previous.length === 0) { previous = repeatOccurrences(task, pastStart, today); }
    let latest: Task | undefined = undefined;
    for (const item of previous) {
      if (item.scheduleDate <= today && (latest === undefined || matrixScheduleOrder(item, latest) > 0)) {
        latest = item;
      }
    }
    if (latest !== undefined && !latest.completed && latest.kanbanStatus !== 'abandoned') {
      visible.push(latest);
      continue;
    }
    let next: Task | undefined = undefined;
    for (const item of around ?? repeatOccurrences(task, nextDay, until, QhControlPolicy.repeatMaxInstances, today)) {
      if (item.scheduleDate > today && !item.completed && item.kanbanStatus !== 'abandoned' &&
        (next === undefined || matrixScheduleOrder(item, next) < 0)) {
        next = item;
      }
    }
    if (next !== undefined) { visible.push(next); }
  }
  return visible;
}

function matrixScheduleOrder(left: Task, right: Task): number {
  if (left.scheduleDate !== right.scheduleDate) { return left.scheduleDate < right.scheduleDate ? -1 : 1; }
  if (left.scheduleTime !== right.scheduleTime) { return left.scheduleTime < right.scheduleTime ? -1 : 1; }
  return left.id === right.id ? 0 : (left.id < right.id ? -1 : 1);
}

function compareMatrixTasks(left: Task, right: Task): number {
  const leftDate = left.scheduleDate.length === 0 ? '9999-99-99' : left.scheduleDate;
  const rightDate = right.scheduleDate.length === 0 ? '9999-99-99' : right.scheduleDate;
  if (leftDate !== rightDate) {
    return leftDate < rightDate ? -1 : 1;
  }
  const priorityDelta = TaskPriority.rank(right.priority) - TaskPriority.rank(left.priority);
  if (priorityDelta !== 0) {
    return priorityDelta;
  }
  return right.updatedAt - left.updatedAt;
}

export function buildMatrixBoard(
  tasks: Task[],
  today: string,
  categoryId: string = 'all'
): MatrixBoardData {
  const buckets: Task[][] = [[], [], [], []];
  tasks.forEach((task: Task) => {
    if (task.deleted || task.completed ||
      (categoryId !== 'all' && task.categoryId !== categoryId)) {
      return;
    }
    const quadrant = matrixQuadrant(task, today);
    if (quadrant === 'importantUrgent') {
      buckets[0].push(task);
    } else if (quadrant === 'importantNotUrgent') {
      buckets[1].push(task);
    } else if (quadrant === 'notImportantUrgent') {
      buckets[2].push(task);
    } else {
      buckets[3].push(task);
    }
  });
  buckets.forEach((bucket: Task[]) => {
    bucket.sort(compareMatrixTasks);
  });
  const result = new MatrixBoardData();
  result.groups = [
    new MatrixGroupData('importantUrgent', '重要且紧急', '立即处理', buckets[0]),
    new MatrixGroupData('importantNotUrgent', '重要不紧急', '安排时间', buckets[1]),
    new MatrixGroupData('notImportantUrgent', '不重要但紧急', '尽快清理', buckets[2]),
    new MatrixGroupData('notImportantNotUrgent', '不重要不紧急', '稍后再看', buckets[3])
  ];
  result.totalTasks = buckets[0].length + buckets[1].length + buckets[2].length + buckets[3].length;
  return result;
}

export function filterMatrixTasksByCategories(
  tasks: Task[],
  categoryIds: string[]
): Task[] {
  if (categoryIds.length === 0) {
    return tasks;
  }
  return tasks.filter((task: Task) => categoryIds.indexOf(task.categoryId) >= 0);
}

export function searchMatrixTasks(
  tasks: Task[],
  categoryIds: string[],
  query: string
): Task[] {
  const scoped = filterMatrixTasksByCategories(tasks, categoryIds);
  const keyword = query.trim().toLocaleLowerCase();
  if (keyword.length === 0) {
    return scoped;
  }
  return scoped.filter((task: Task) =>
    task.title.toLocaleLowerCase().includes(keyword) ||
    task.note.toLocaleLowerCase().includes(keyword) ||
    task.url.toLocaleLowerCase().includes(keyword) ||
    task.checklistJson.toLocaleLowerCase().includes(keyword) ||
    task.kanbanStatus.toLocaleLowerCase().includes(keyword));
}

export function taskDateSummary(task: Task, today: string): string {
  if (task.scheduleDate.length === 0) {
    return '未安排日期';
  }
  if (task.scheduleDate === today) {
    return '今天到期';
  }
  if (task.scheduleDate < today) {
    return `已逾期 ${task.scheduleDate}`;
  }
  return task.scheduleDate;
}

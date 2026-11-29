import {
  CompletedTasksMode,
  FutureTaskGroup,
  Task,
  TaskView,
  TaskViewData
} from './TaskModels';
import { buildTaskViewData, formatLongDate, sortTasks } from './TaskLogic';
import {
  addDaysIso,
  daysBetweenIso,
  isValidIsoDate,
  repeatOccurrences,
  supportsRepeatExpansion
} from './RepeatProjection';

export const FUTURE_LOOKAHEAD_DAYS: number = 7;

export class FutureRange {
  start: string;
  end: string;

  constructor(start: string, end: string) {
    this.start = start;
    this.end = end;
  }
}

export function futureRange(today: string): FutureRange {
  if (!isValidIsoDate(today)) {
    return new FutureRange('', '');
  }
  return new FutureRange(
    addDaysIso(today, 1),
    addDaysIso(today, FUTURE_LOOKAHEAD_DAYS)
  );
}

function taskEnd(task: Task): string {
  if (!isValidIsoDate(task.scheduleDate)) {
    return '';
  }
  return isValidIsoDate(task.endDate) && task.endDate >= task.scheduleDate
    ? task.endDate
    : task.scheduleDate;
}

function taskSpanDays(task: Task): number {
  if (!isValidIsoDate(task.scheduleDate)) {
    return 0;
  }
  return Math.max(0, daysBetweenIso(task.scheduleDate, taskEnd(task)));
}

function overlapsFutureRange(task: Task, range: FutureRange): boolean {
  if (task.deleted || !isValidIsoDate(task.scheduleDate)) {
    return false;
  }
  const end = taskEnd(task);
  return end >= range.start && task.scheduleDate <= range.end;
}

function windowOccurrences(task: Task, range: FutureRange): Task[] {
  if (task.repeatSeriesId.length > 0) {
    return overlapsFutureRange(task, range) ? [task] : [];
  }
  if (!supportsRepeatExpansion(task)) {
    return overlapsFutureRange(task, range) ? [task] : [];
  }
  const projectionStart = addDaysIso(range.start, -taskSpanDays(task));
  const days = Math.max(1, daysBetweenIso(projectionStart, range.end) + 1);
  return repeatOccurrences(task, projectionStart, range.end, days)
    .filter((occurrence: Task) => overlapsFutureRange(occurrence, range));
}

function coversDate(task: Task, date: string): boolean {
  if (!isValidIsoDate(task.scheduleDate)) {
    return false;
  }
  return task.scheduleDate <= date && taskEnd(task) >= date;
}

export function buildFutureTaskGroups(
  tasks: Task[],
  today: string
): FutureTaskGroup[] {
  const range = futureRange(today);
  if (range.start.length === 0) {
    return [];
  }
  const occurrences: Task[] = [];
  tasks.forEach((task: Task) => {
    windowOccurrences(task, range).forEach((occurrence: Task) => {
      occurrences.push(occurrence);
    });
  });

  const groups: FutureTaskGroup[] = [];
  let date = range.start;
  while (date <= range.end) {
    const group = new FutureTaskGroup(date, formatLongDate(date));
    const active: Task[] = [];
    const completed: Task[] = [];
    occurrences.forEach((occurrence: Task) => {
      if (!coversDate(occurrence, date)) {
        return;
      }
      if (occurrence.completed) {
        completed.push(occurrence);
      } else {
        active.push(occurrence);
      }
    });
    group.active = sortTasks(active, true);
    group.completed = sortTasks(completed, true);
    if (!group.isEmpty()) {
      groups.push(group);
    }
    date = addDaysIso(date, 1);
  }
  return groups;
}

export function buildTaskPageViewData(
  tasks: Task[],
  view: TaskView,
  today: string
): TaskViewData {
  const data = buildTaskViewData(tasks, view, today);
  if (view.type === TaskView.upcoming) {
    data.current = [];
    data.completed = [];
    data.futureGroups = buildFutureTaskGroups(tasks, today);
  }
  return data;
}

export function futureActiveTaskCount(tasks: Task[], today: string): number {
  const seen: Record<string, boolean> = {};
  let count = 0;
  buildFutureTaskGroups(tasks, today).forEach((group: FutureTaskGroup) => {
    group.active.forEach((task: Task) => {
      if (seen[task.id] !== true) {
        seen[task.id] = true;
        count += 1;
      }
    });
  });
  return count;
}

function upcomingRoot(task: Task, byId: Map<string, Task>): Task {
  if (task.parentId.length === 0) {
    return task;
  }
  return byId.get(task.parentId) ?? task;
}

function upcomingPinned(task: Task, byId: Map<string, Task>): boolean {
  return task.pinned ||
    (task.repeatSeriesId.length > 0 && byId.get(task.repeatSeriesId)?.pinned === true);
}

export function sortUpcomingTasks(tasks: Task[], allTasks: Task[] = []): Task[] {
  const byId = new Map<string, Task>();
  allTasks.forEach((task: Task) => {
    byId.set(task.id, task);
  });
  return tasks.slice().sort((left: Task, right: Task): number => {
    const leftRoot = upcomingRoot(left, byId);
    const rightRoot = upcomingRoot(right, byId);
    const leftPinned = upcomingPinned(left, byId);
    const rightPinned = upcomingPinned(right, byId);
    if (leftPinned !== rightPinned) {
      return leftPinned ? -1 : 1;
    }
    if (leftRoot.scheduleDate !== rightRoot.scheduleDate) {
      if (leftRoot.scheduleDate.length === 0) {
        return 1;
      }
      if (rightRoot.scheduleDate.length === 0) {
        return -1;
      }
      return leftRoot.scheduleDate < rightRoot.scheduleDate ? -1 : 1;
    }
    if (leftRoot.scheduleTime !== rightRoot.scheduleTime) {
      return leftRoot.scheduleTime < rightRoot.scheduleTime ? -1 : 1;
    }
    if (leftRoot.id !== rightRoot.id) {
      return leftRoot.id < rightRoot.id ? -1 : 1;
    }
    const leftHasParent = left.parentId.length > 0;
    const rightHasParent = right.parentId.length > 0;
    if (leftHasParent !== rightHasParent) {
      return leftHasParent ? 1 : -1;
    }
    if (left.scheduleDate !== right.scheduleDate) {
      return left.scheduleDate < right.scheduleDate ? -1 : 1;
    }
    if (left.scheduleTime !== right.scheduleTime) {
      return left.scheduleTime < right.scheduleTime ? -1 : 1;
    }
    return 0;
  });
}

export function visibleCompletedTasks(
  tasks: Task[],
  mode: string,
  expanded: boolean
): Task[] {
  if (tasks.length === 0 || mode === CompletedTasksMode.hide) {
    return [];
  }
  if (mode === CompletedTasksMode.collapse && !expanded) {
    return [];
  }
  return tasks.slice();
}

export function taskViewHasVisibleContent(
  data: TaskViewData,
  mode: string
): boolean {
  if (data.overdue.length > 0 || data.current.length > 0) {
    return true;
  }
  if (mode === CompletedTasksMode.hide) {
    return data.futureGroups.some((group: FutureTaskGroup) => group.active.length > 0);
  }
  return data.futureGroups.length > 0 || data.completed.length > 0;
}

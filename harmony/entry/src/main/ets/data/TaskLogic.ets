// Pure task helpers: cloning, local-edit bookkeeping, labels and sorting. Every local mutation
// bumps version, sets dirty and makes updatedAt strictly newer than the previous value, which is
// what the sync compare-and-set and conflict ordering rely on. Counterpart:
// app/src/main/java/com/qinghui/tasks/data/Task.kt and data/TaskRowEdit.kt.
import { Task, TaskPriority, TaskView, TaskViewData } from './TaskModels';

let idSequence: number = 0;

function pad2(value: number): string {
  return value < 10 ? `0${value}` : `${value}`;
}

export function todayIso(now: Date = new Date()): string {
  return `${now.getFullYear()}-${pad2(now.getMonth() + 1)}-${pad2(now.getDate())}`;
}

export function updatedDateIso(updatedAt: number): string {
  return todayIso(new Date(updatedAt));
}

export function formatLongDate(isoDate: string): string {
  const parts = isoDate.split('-');
  if (parts.length !== 3) {
    return isoDate;
  }
  const year = Number(parts[0]);
  const month = Number(parts[1]);
  const day = Number(parts[2]);
  if (year < 2000 || month < 1 || month > 12 || day < 1 || day > 31) {
    return isoDate;
  }
  const weekdays: string[] = ['星期日', '星期一', '星期二', '星期三', '星期四', '星期五', '星期六'];
  const weekday = weekdays[new Date(year, month - 1, day).getDay()];
  return `${month}月${day}日 ${weekday}`;
}

function nextIsoDate(isoDate: string): string {
  const date = new Date(`${isoDate}T12:00:00`);
  if (Number.isNaN(date.getTime())) {
    return '';
  }
  date.setDate(date.getDate() + 1);
  return todayIso(date);
}

function dueText(date: string, time: string, referenceDate: string): string {
  if (!/^\d{4}-\d{2}-\d{2}$/.test(date)) {
    return date;
  }
  const parts = date.split('-');
  let label = `${Number(parts[1])}月${Number(parts[2])}日`;
  if (date === referenceDate) {
    label = '今天';
  } else if (date === nextIsoDate(referenceDate)) {
    label = '明天';
  }
  return time.length > 0 ? `${label} ${time}` : label;
}

export function taskScheduleLabel(task: Task, referenceDate: string): string {
  if (task.scheduleDate.length === 0) {
    return task.endDate.length === 0
      ? ''
      : dueText(task.endDate, task.endTime, referenceDate);
  }
  const start = dueText(task.scheduleDate, task.scheduleTime, referenceDate);
  if (task.endDate.length === 0 || task.endDate === task.scheduleDate) {
    return task.endTime.length === 0 || task.endTime === task.scheduleTime
      ? start
      : `${start}–${task.endTime}`;
  }
  const end = dueText(task.endDate, task.endTime, referenceDate);
  return `${start} – ${end}`;
}

export function newTaskId(): string {
  idSequence += 1;
  return `task-${Date.now()}-${idSequence}`;
}

export function canSaveTask(title: string): boolean {
  return title.trim().length > 0;
}

export function cloneTask(task: Task): Task {
  const copy = new Task(
    task.id,
    task.title,
    task.note,
    task.projectId,
    task.categoryId,
    task.scheduleDate,
    task.scheduleTime,
    task.priority
  );
  copy.tagIds = task.tagIds.slice();
  copy.timezone = task.timezone;
  copy.allDay = task.allDay;
  copy.endDate = task.endDate;
  copy.endTime = task.endTime;
  copy.deadlineDate = task.deadlineDate;
  copy.url = task.url;
  copy.completed = task.completed;
  copy.completedAt = task.completedAt;
  copy.pinned = task.pinned;
  copy.parentId = task.parentId;
  copy.checklistJson = task.checklistJson;
  copy.remindersJson = task.remindersJson;
  copy.repeatJson = task.repeatJson;
  copy.kanbanStatus = task.kanbanStatus;
  copy.sortOrder = task.sortOrder;
  copy.version = task.version;
  copy.createdAt = task.createdAt;
  copy.updatedAt = task.updatedAt;
  copy.dirty = task.dirty;
  copy.serverVersion = task.serverVersion;
  copy.serverRevision = task.serverRevision;
  copy.updatedBy = task.updatedBy;
  copy.conflictJson = task.conflictJson;
  copy.deleted = task.deleted;
  copy.deletedAt = task.deletedAt;
  copy.purgedAt = task.purgedAt;
  copy.serverDeleted = task.serverDeleted;
  copy.restoreJson = task.restoreJson;
  copy.repeatSeriesId = task.repeatSeriesId;
  copy.repeatInstanceDate = task.repeatInstanceDate;
  return copy;
}

export function withLocalTaskEdit(task: Task, previous: Task, now: number = Date.now()): Task {
  const copy = cloneTask(task);
  copy.createdAt = previous.createdAt;
  // Monotonic updatedAt guards same-millisecond edits and gives pulls a stable ordering key.
  copy.updatedAt = Math.max(now, previous.updatedAt + 1);
  copy.version = previous.version + 1;
  copy.dirty = true;
  return copy;
}

export function withCompleted(task: Task, completed: boolean, now: number = Date.now()): Task {
  const copy = cloneTask(task);
  copy.completed = completed;
  copy.completedAt = completed ? (task.completed ? task.completedAt : now) : 0;
  copy.updatedAt = Math.max(now, task.updatedAt + 1);
  copy.version = task.version + 1;
  copy.dirty = true;
  return copy;
}

export function withDeleted(task: Task, now: number = Date.now()): Task {
  const copy = cloneTask(task);
  copy.deleted = true;
  // Deletion is a tombstone push; purgedAt is only set later by the trash purge path.
  copy.deletedAt = now;
  copy.purgedAt = 0;
  copy.updatedAt = Math.max(now, task.updatedAt + 1);
  copy.version = task.version + 1;
  copy.dirty = true;
  return copy;
}

export function withTrashPurged(task: Task, now: number = Date.now()): Task {
  const copy = cloneTask(task);
  copy.deleted = true;
  copy.deletedAt = task.deletedAt > 0 ? task.deletedAt : now;
  copy.purgedAt = now;
  copy.updatedAt = Math.max(now, task.updatedAt + 1);
  copy.version = task.version + 1;
  copy.dirty = true;
  return copy;
}

export function withoutTrashPurge(task: Task, now: number = Date.now()): Task {
  const copy = cloneTask(task);
  copy.deleted = true;
  copy.deletedAt = task.deletedAt > 0 ? task.deletedAt : now;
  copy.purgedAt = 0;
  copy.updatedAt = Math.max(now, task.updatedAt + 1);
  copy.version = task.version + 1;
  copy.dirty = true;
  return copy;
}

export function isOverdue(task: Task, today: string): boolean {
  return !task.completed && !task.deleted && task.scheduleDate.length > 0 && task.scheduleDate < today;
}

function comparePriorityThenUpdated(left: Task, right: Task): number {
  const priorityDelta = TaskPriority.rank(right.priority) - TaskPriority.rank(left.priority);
  if (priorityDelta !== 0) {
    return priorityDelta;
  }
  return right.updatedAt - left.updatedAt;
}

function compareTime(left: Task, right: Task): number {
  if (left.scheduleTime.length === 0 && right.scheduleTime.length > 0) {
    return 1;
  }
  if (left.scheduleTime.length > 0 && right.scheduleTime.length === 0) {
    return -1;
  }
  if (left.scheduleTime !== right.scheduleTime) {
    return left.scheduleTime < right.scheduleTime ? -1 : 1;
  }
  return comparePriorityThenUpdated(left, right);
}

export function sortTasks(tasks: Task[], byTime: boolean): Task[] {
  const sorted = tasks.slice();
  // Undated tasks go last; within a date, timed work sorts before untimed, then by priority.
  sorted.sort((left: Task, right: Task): number => {
    if (byTime) {
      return compareTime(left, right);
    }
    if (left.scheduleDate !== right.scheduleDate) {
      if (left.scheduleDate.length === 0) {
        return 1;
      }
      if (right.scheduleDate.length === 0) {
        return -1;
      }
      return left.scheduleDate < right.scheduleDate ? -1 : 1;
    }
    return comparePriorityThenUpdated(left, right);
  });
  return sorted;
}

function filterByProject(tasks: Task[], projectId: string): Task[] {
  return tasks.filter((task: Task) => task.projectId === projectId);
}

export function buildTaskViewData(
  tasks: Task[],
  view: TaskView,
  today: string = todayIso()
): TaskViewData {
  const result = new TaskViewData();
  const visible = tasks.filter((task: Task) => !task.deleted);
  let scoped = visible;
  if (view.type === TaskView.inbox) {
    scoped = filterByProject(visible, 'inbox');
  } else if (view.type === TaskView.project) {
    scoped = filterByProject(visible, view.projectId);
  }

  if (view.type === TaskView.today) {
    const overdue = scoped.filter((task: Task) => isOverdue(task, today));
    const current = scoped.filter((task: Task) =>
      !task.completed && task.scheduleDate === today);
    // A task completed today counts as today's work even if scheduled earlier; the date comes
    // from the local updatedAt.
    const completed = scoped.filter((task: Task) =>
      task.completed && (task.scheduleDate === today || updatedDateIso(task.updatedAt) === today));
    result.overdue = sortTasks(overdue, false);
    result.current = sortTasks(current, true);
    result.completed = sortTasks(completed, false);
  } else {
    result.current = sortTasks(scoped.filter((task: Task) => !task.completed), false);
    result.completed = sortTasks(scoped.filter((task: Task) => task.completed), false);
  }
  return result;
}

export function countActiveTasks(tasks: Task[]): number {
  return tasks.filter((task: Task) => !task.deleted && !task.completed).length;
}

export function countTodayTasks(tasks: Task[], today: string = todayIso()): number {
  return tasks.filter((task: Task) =>
    !task.deleted &&
    !task.completed &&
    task.scheduleDate.length > 0 &&
    task.scheduleDate <= today).length;
}

export function makeNewTask(
  title: string,
  note: string,
  projectId: string,
  categoryId: string,
  scheduleDate: string,
  scheduleTime: string,
  priority: string,
  now: number = Date.now()
): Task {
  const task = new Task(
    newTaskId(),
    title.trim(),
    note.trim(),
    projectId,
    categoryId,
    scheduleDate,
    scheduleTime,
    priority
  );
  task.createdAt = now;
  task.updatedAt = now;
  task.version = 1;
  task.dirty = true;
  task.deleted = false;
  return task;
}

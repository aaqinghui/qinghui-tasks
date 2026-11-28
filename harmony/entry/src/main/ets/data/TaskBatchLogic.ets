import { Task } from './TaskModels';
import { cloneTask, withLocalTaskEdit } from './TaskLogic';
import { endDateAfterReschedule, withTaskProject } from './TaskEditorLogic';
import {
  decodeRepeatRule,
  isValidIsoDate,
  repeatOccurrence,
  RepeatInstanceEditScope,
  withRepeatInstanceEdits
} from './RepeatProjection';

export enum TaskBatchAction {
  reschedule,
  move
}

export class TaskBatchTarget {
  readonly id: string;
  readonly entityId: string;
  readonly originalDate: string;

  constructor(task: Task) {
    this.id = task.id;
    this.entityId = task.repeatSeriesId.length > 0 ? task.repeatSeriesId : task.id;
    this.originalDate = task.repeatInstanceDate;
  }
}

export class TaskEditChange {
  before: Task;
  after: Task;
  count: number;

  constructor(before: Task, after: Task, count: number = 1) {
    this.before = before;
    this.after = after;
    this.count = count;
  }
}

export class TaskBatchResult {
  generation: number;
  orderOnly: boolean;
  changed: TaskEditChange[] = [];
  changedCount: number = 0;
  skippedCount: number = 0;
  requestPermission: boolean = false;

  constructor(generation: number, orderOnly: boolean = false) {
    this.generation = generation;
    this.orderOnly = orderOnly;
  }
}

export function isBatchSeries(task: Task): boolean {
  return task.repeatInstanceDate.length === 0 && task.repeatJson.length > 0 &&
    decodeRepeatRule(task.repeatJson).enabled;
}

function applyBatchAction(
  task: Task,
  action: TaskBatchAction,
  value: string,
  tags: Set<string>
): Task {
  if (action === TaskBatchAction.move) {
    return withTaskProject(task, value, tags);
  }
  if (task.scheduleDate === value) {
    return task;
  }
  const updated = cloneTask(task);
  updated.endDate = endDateAfterReschedule(task.scheduleDate, task.endDate, value);
  updated.scheduleDate = value;
  return updated;
}

export function planTaskBatch(
  targets: TaskBatchTarget[],
  tasks: Task[],
  action: TaskBatchAction,
  value: string,
  tags: Set<string>,
  now: number,
  generation: number,
  confirmedSeriesIds: Set<string> = new Set<string>()
): TaskBatchResult {
  if (action === TaskBatchAction.reschedule && !isValidIsoDate(value)) {
    throw new Error('请选择有效日期');
  }
  const wholeTasks = new Set<string>(
    targets.filter((target: TaskBatchTarget) => target.originalDate.length === 0)
      .map((target: TaskBatchTarget) => target.entityId)
  );
  if (targets.some((target: TaskBatchTarget) =>
    target.originalDate.length > 0 && wholeTasks.has(target.entityId))) {
    throw new Error('请分别操作重复系列和单次事项');
  }
  const plan = new TaskBatchResult(generation);
  const byId = new Map<string, Task>();
  const changes = new Map<string, TaskEditChange>();
  const seen = new Set<string>();
  tasks.forEach((task: Task) => {
    byId.set(task.id, task);
  });
  targets.forEach((target: TaskBatchTarget) => {
    if (seen.has(target.id)) {
      return;
    }
    seen.add(target.id);
    const before = byId.get(target.entityId);
    if (before === undefined || before.deleted) {
      plan.skippedCount += 1;
      return;
    }
    const change = changes.get(before.id);
    const row = change === undefined ? before : change.after;
    const isInstance = target.originalDate.length > 0;
    const task = isInstance ? repeatOccurrence(row, target.originalDate) : row;
    if (task === undefined) {
      plan.skippedCount += 1;
      return;
    }
    if (isBatchSeries(task) && !confirmedSeriesIds.has(before.id)) {
      throw new Error('请先确认要修改的重复系列');
    }
    const updated = applyBatchAction(task, action, value, tags);
    if (updated === task) {
      return;
    }
    const stamp = Math.max(now, before.updatedAt + 1);
    const edited = isInstance ? withRepeatInstanceEdits(
      row,
      target.originalDate,
      updated,
      stamp,
      action === TaskBatchAction.move ? RepeatInstanceEditScope.project : RepeatInstanceEditScope.schedule
    ) : updated;
    if (change === undefined) {
      changes.set(before.id, new TaskEditChange(before, withLocalTaskEdit(edited, before, stamp)));
    } else {
      change.after = withLocalTaskEdit(edited, before, stamp);
      change.count += 1;
    }
    plan.changedCount += 1;
    if (!updated.completed && updated.scheduleDate.length > 0 &&
      (updated.scheduleTime.length > 0 || updated.remindersJson.trim().length > 2)) {
      plan.requestPermission = true;
    }
  });
  changes.forEach((change: TaskEditChange) => {
    plan.changed.push(change);
  });
  return plan;
}

export function undoTaskEdit(change: TaskEditChange, current: Task, now: number): Task | undefined {
  const after = change.after;
  if (current.updatedAt !== after.updatedAt || current.conflictJson !== after.conflictJson ||
    current.deleted || current.title !== after.title || current.note !== after.note ||
    current.projectId !== after.projectId || current.categoryId !== after.categoryId ||
    current.scheduleDate !== after.scheduleDate || current.scheduleTime !== after.scheduleTime ||
    current.endDate !== after.endDate || current.endTime !== after.endTime ||
    current.deadlineDate !== after.deadlineDate ||
    current.url !== after.url || current.priority !== after.priority ||
    current.completed !== after.completed || current.completedAt !== after.completedAt || current.pinned !== after.pinned ||
    current.parentId !== after.parentId || current.checklistJson !== after.checklistJson ||
    current.remindersJson !== after.remindersJson || current.repeatJson !== after.repeatJson ||
    current.kanbanStatus !== after.kanbanStatus || current.sortOrder !== after.sortOrder ||
    current.tagIds.length !== after.tagIds.length ||
    current.tagIds.some((id: string, index: number) => id !== after.tagIds[index])) {
    return undefined;
  }
  // A push acknowledgment can change bookkeeping without editing this task.
  const restored = withLocalTaskEdit(change.before, current, now);
  restored.serverVersion = current.serverVersion;
  restored.serverRevision = current.serverRevision;
  restored.updatedBy = current.updatedBy;
  restored.conflictJson = current.conflictJson;
  return restored;
}

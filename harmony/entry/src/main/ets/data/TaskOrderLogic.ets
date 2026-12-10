import { QhControlPolicy } from '../interaction/QhControlPolicy';
import { Task, TaskPriority, TaskView, TaskViewData } from './TaskModels';
import { cloneTask, withLocalTaskEdit } from './TaskLogic';
import { TaskEditChange } from './TaskBatchLogic';

const TASK_ORDER_GAP: number = QhControlPolicy.manualSortGap;

export class TaskSortMode {
  static readonly date: string = 'date';
  static readonly priority: string = 'priority';
  static readonly created: string = 'created';
  static readonly title: string = 'title';
  static readonly manual: string = 'manual';

  static values(): string[] {
    return [TaskSortMode.date, TaskSortMode.priority, TaskSortMode.created, TaskSortMode.title, TaskSortMode.manual];
  }

  static labels(): string[] {
    return ['日期', '优先级', '创建时间', '标题', '手动排序'];
  }

  static summaryLabel(mode: string): string {
    return ['日期', '优先级', '创建时间', '标题', '手动'][TaskSortMode.values().indexOf(mode)] ?? '';
  }
}

export function concreteProjectId(view: TaskView): string {
  if (view.type === TaskView.inbox) {
    return 'inbox';
  }
  return view.type === TaskView.project ? view.projectId : '';
}

export function compareTaskOrder(left: Task, right: Task): number {
  if (left.sortOrder !== right.sortOrder) {
    if (left.sortOrder === 0) {
      return 1;
    }
    if (right.sortOrder === 0) {
      return -1;
    }
    return left.sortOrder < right.sortOrder ? -1 : 1;
  }
  // Relational string comparison uses UTF-16 code units, regardless of locale.
  return left.id < right.id ? -1 : (left.id > right.id ? 1 : 0);
}

export function sameTaskOrderGroup(left: Task, right: Task): boolean {
  return left.projectId === right.projectId && left.parentId === right.parentId &&
    left.pinned === right.pinned && left.completed === right.completed;
}

function taskOrderGroupKey(task: Task): string {
  return JSON.stringify([task.projectId, task.parentId, task.pinned, task.completed]);
}

class TaskOutlineNode {
  task: Task;
  depth: number;

  constructor(task: Task, depth: number) {
    this.task = task;
    this.depth = depth;
  }
}

function outlineTaskGroup(tasks: Task[], data: TaskViewData): Task[] {
  const ordered = tasks.slice().sort(compareTaskOrder);
  const byId = new Map<string, Task>();
  tasks.forEach((task: Task) => {
    byId.set(task.id, task);
  });
  const children = new Map<string, Task[]>();
  const groups = new Map<string, Task[]>();
  const roots: Task[] = [];
  ordered.forEach((task: Task) => {
    const parent = byId.get(task.parentId);
    if (parent !== undefined && parent.id !== task.id && parent.projectId === task.projectId) {
      const siblings = children.get(task.parentId) ?? [];
      siblings.push(task);
      children.set(task.parentId, siblings);
    } else {
      roots.push(task);
    }
    if (task.repeatSeriesId.length === 0) {
      const key = taskOrderGroupKey(task);
      const siblings = groups.get(key) ?? [];
      siblings.push(task);
      groups.set(key, siblings);
    }
  });
  groups.forEach((siblings: Task[]) => {
    if (siblings.length > 1) {
      siblings.forEach((task: Task) => {
        data.reorderableIds.add(task.id);
      });
    }
  });

  const seen = new Set<string>();
  const result: Task[] = [];
  const stack: TaskOutlineNode[] = [];
  const visit = (task: Task): void => {
    stack.push(new TaskOutlineNode(task, 0));
    while (stack.length > 0) {
      const node = stack.pop() as TaskOutlineNode;
      if (seen.has(node.task.id)) {
        continue;
      }
      seen.add(node.task.id);
      result.push(node.task);
      if (node.depth > 0) {
        data.taskDepths.set(node.task.id, node.depth);
      }
      const branch = children.get(node.task.id) ?? [];
      for (let index = branch.length - 1; index >= 0; index -= 1) {
        stack.push(new TaskOutlineNode(branch[index], node.depth + 1));
      }
    }
  };
  roots.forEach(visit);
  // Legacy backups can contain a parent cycle. Each row still appears once.
  ordered.forEach(visit);
  return result;
}

function manualTaskOutline(tasks: Task[], data: TaskViewData): Task[] {
  const pinned = tasks.filter((task: Task) => task.pinned);
  const unpinned = tasks.filter((task: Task) => !task.pinned);
  return outlineTaskGroup(pinned, data).concat(outlineTaskGroup(unpinned, data));
}

function compareIds(left: string, right: string): number {
  return left < right ? -1 : (left > right ? 1 : 0);
}

export function applyTaskListSort(data: TaskViewData, mode: string, workspaceTasks: Task[] = []): void {
  if (mode === TaskSortMode.manual) {
    data.current = manualTaskOutline(data.current, data);
    data.completed = manualTaskOutline(data.completed, data);
  } else {
    const tasks = new Map<string, Task>();
    data.current.concat(data.completed).forEach((task: Task) => { tasks.set(task.id, task); });
    workspaceTasks.forEach((task: Task) => { tasks.set(task.id, task); });
    const isPinned = (task: Task): boolean => task.pinned || tasks.get(task.repeatSeriesId)?.pinned === true;
    const dateKey = (task: Task): string => {
      const value = task.scheduleDate.length > 0 ? task.scheduleDate : task.endDate;
      return value.length === 0 ? '9999-12-31' : value;
    };
    const timeKey = (task: Task): string => task.scheduleTime.length > 0 ? task.scheduleTime : task.endTime;
    const compare = (a: Task, b: Task): number => {
      const pinned = Number(isPinned(b)) - Number(isPinned(a));
      if (pinned !== 0) { return pinned; }
      const left = tasks.get(a.parentId) ?? a;
      const right = tasks.get(b.parentId) ?? b;
      let order = 0;
      if (mode === TaskSortMode.priority) { order = TaskPriority.rank(right.priority) - TaskPriority.rank(left.priority); }
      if (mode === TaskSortMode.created) { order = right.createdAt - left.createdAt; }
      if (mode === TaskSortMode.title) { order = left.title.localeCompare(right.title, 'zh-CN'); }
      return order || dateKey(left).localeCompare(dateKey(right)) || timeKey(left).localeCompare(timeKey(right)) ||
        compareIds(left.id, right.id) || Number(!!a.parentId) - Number(!!b.parentId) ||
        dateKey(a).localeCompare(dateKey(b)) || timeKey(a).localeCompare(timeKey(b)) || compareIds(a.id, b.id);
    };
    data.current.sort(compare);
    data.completed.sort(compare);
  }
}

function orderBetween(previous: Task | undefined, next: Task | undefined): number {
  if (previous?.sortOrder === 0) {
    return 0;
  }
  const low = Math.max(0, previous?.sortOrder ?? 0);
  const high = next?.sortOrder ?? 0;
  if (high === 0) {
    if (low <= Number.MAX_SAFE_INTEGER - TASK_ORDER_GAP) {
      return low + TASK_ORDER_GAP;
    }
    return low < Number.MAX_SAFE_INTEGER ? low + 1 : 0;
  }
  return high - low > 1 ? low + Math.floor((high - low) / 2) : 0;
}

export function planTaskReorder(
  group: Task[],
  sourceId: string,
  targetId: string,
  before: boolean,
  now: number
): TaskEditChange[] {
  if (sourceId === targetId) {
    return [];
  }
  const source = group.find((task: Task) => task.id === sourceId);
  if (source === undefined || source.deleted || source.repeatSeriesId.length > 0) {
    return [];
  }
  const ordered = group.filter((task: Task) =>
    !task.deleted && task.repeatSeriesId.length === 0 && sameTaskOrderGroup(task, source)).sort(compareTaskOrder);
  const sourceIndex = ordered.findIndex((task: Task) => task.id === sourceId);
  const targetIndex = ordered.findIndex((task: Task) => task.id === targetId);
  if (targetIndex < 0) {
    return [];
  }
  const insertionIndex = targetIndex + (before ? 0 : 1) - (sourceIndex < targetIndex ? 1 : 0);
  if (insertionIndex === sourceIndex) {
    return [];
  }
  const moved = ordered.splice(sourceIndex, 1)[0];
  const between = orderBetween(ordered[insertionIndex - 1], ordered[insertionIndex]);
  if (between > 0) {
    const updated = cloneTask(moved);
    updated.sortOrder = between;
    return [new TaskEditChange(moved, withLocalTaskEdit(updated, moved, now))];
  }
  ordered.splice(insertionIndex, 0, moved);
  const changes: TaskEditChange[] = [];
  ordered.forEach((task: Task, index: number) => {
    const order = (index + 1) * TASK_ORDER_GAP;
    if (task.sortOrder !== order) {
      const updated = cloneTask(task);
      updated.sortOrder = order;
      changes.push(new TaskEditChange(task, withLocalTaskEdit(updated, task, now)));
    }
  });
  return changes;
}

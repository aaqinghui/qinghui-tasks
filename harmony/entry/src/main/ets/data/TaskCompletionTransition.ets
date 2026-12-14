import { Task } from './TaskModels';
import { cloneTask } from './TaskLogic';

export class TaskCompletionSnapshot {
  task: Task;
  index: number;
  nextTaskId: string;
  section: string;

  constructor(task: Task, index: number, nextTaskId: string, section: string) {
    this.task = task;
    this.index = index;
    this.nextTaskId = nextTaskId;
    this.section = section;
  }
}

export function completionSnapshot(task: Task, source: Task[], section: string): TaskCompletionSnapshot {
  const found = source.findIndex((item: Task) => item.id === task.id);
  const index = found < 0 ? 0 : found;
  const visual = cloneTask(task);
  visual.completed = true;
  if (visual.completedAt === 0) {
    visual.completedAt = Date.now();
  }
  return new TaskCompletionSnapshot(
    visual,
    index,
    index + 1 < source.length ? source[index + 1].id : '',
    section
  );
}

export function shouldStartCompletionTransition(
  selectionActive: boolean,
  task: Task,
  snapshots: TaskCompletionSnapshot[]
): boolean {
  return !selectionActive && !task.completed &&
    !snapshots.some((snapshot: TaskCompletionSnapshot) => snapshot.task.id === task.id);
}

export function shouldReleaseCompletionSnapshot(
  active: boolean,
  elapsedMillis: number,
  holdMillis: number,
  timeoutMillis: number
): boolean {
  if (elapsedMillis >= timeoutMillis) {
    return true;
  }
  if (elapsedMillis < holdMillis) {
    return false;
  }
  return !active;
}

export function mergeCompletionSnapshots(
  source: Task[],
  snapshots: TaskCompletionSnapshot[],
  section: string
): Task[] {
  const sectionSnapshots = snapshots.filter((snapshot: TaskCompletionSnapshot) => snapshot.section === section);
  if (sectionSnapshots.length === 0) {
    return source;
  }
  const pendingIds = new Set<string>();
  sectionSnapshots.forEach((snapshot: TaskCompletionSnapshot) => pendingIds.add(snapshot.task.id));
  const merged = source.filter((task: Task) => !pendingIds.has(task.id));
  sectionSnapshots.sort((left: TaskCompletionSnapshot, right: TaskCompletionSnapshot) => left.index - right.index);
  sectionSnapshots.forEach((snapshot: TaskCompletionSnapshot) => {
    const nextIndex = snapshot.nextTaskId.length > 0
      ? merged.findIndex((task: Task) => task.id === snapshot.nextTaskId)
      : -1;
    const insertAt = nextIndex >= 0 ? nextIndex : Math.max(0, Math.min(snapshot.index, merged.length));
    merged.splice(insertAt, 0, snapshot.task);
  });
  return merged;
}

export function withoutCompletionSnapshots(
  tasks: Task[],
  snapshots: TaskCompletionSnapshot[]
): Task[] {
  if (snapshots.length === 0) {
    return tasks;
  }
  const pendingIds = new Set<string>();
  snapshots.forEach((snapshot: TaskCompletionSnapshot) => pendingIds.add(snapshot.task.id));
  return tasks.filter((task: Task) => !pendingIds.has(task.id));
}

// A snackbar receipt may only undo the version it was created for. Replaying the same
// receipt after the row changed (undo, edit or sync echo) must be rejected.
export function completionVersionMatches(expectedVersion: number, currentVersion: number): boolean {
  return expectedVersion === currentVersion;
}

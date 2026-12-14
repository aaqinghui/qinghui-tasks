import { describe, expect, it } from '@ohos/hypium';
import { CompletionTarget } from '../main/ets/interaction/QhInteractionRules';
import { Task } from '../main/ets/data/TaskModels';
import { cloneTask, withCompleted } from '../main/ets/data/TaskLogic';
import { completionVersionMatches } from '../main/ets/data/TaskCompletionTransition';
import { TaskScreenRefresh } from '../main/ets/data/TaskScreenRefresh';

// Mirrors the task/count publication in Index.readTaskScreen, with a pausable local store.
// Every step is ordered by a gate; the test adds no timers or delay claims.
class PausableTaskStore {
  rows: Task[];
  writes: number = 0;
  generation: number = 1;
  started: Promise<void> = Promise.resolve();
  private pauseArmed: boolean = false;
  private startedResolve: (() => void) | undefined = undefined;
  private release: Promise<void> = Promise.resolve();
  private releaseResolve: (() => void) | undefined = undefined;

  constructor(rows: Task[]) {
    this.rows = rows;
  }

  armPause(): void {
    this.pauseArmed = true;
    this.started = new Promise<void>((resolve: () => void) => {
      this.startedResolve = resolve;
    });
    this.release = new Promise<void>((resolve: () => void) => {
      this.releaseResolve = resolve;
    });
  }

  releasePause(): void {
    if (this.releaseResolve !== undefined) {
      this.releaseResolve();
    }
  }

  async read(): Promise<Task[]> {
    const snapshot = this.rows.map((task: Task) => cloneTask(task));
    if (this.pauseArmed) {
      this.pauseArmed = false;
      if (this.startedResolve !== undefined) {
        this.startedResolve();
      }
      await this.release;
    }
    return snapshot;
  }

  setCompleted(target: CompletionTarget, completed: boolean, generation: number,
    expectedVersion?: number): Task | undefined {
    if (generation !== this.generation) {
      return undefined;
    }
    let root: Task | undefined = undefined;
    for (let index = 0; index < this.rows.length; index += 1) {
      if (this.rows[index].id === target.id) {
        root = this.rows[index];
        break;
      }
    }
    if (root === undefined) {
      return undefined;
    }
    if (expectedVersion !== undefined && !completionVersionMatches(expectedVersion, root.version)) {
      return undefined;
    }
    if (root.completed === completed) {
      return undefined;
    }
    const rootId = root.id;
    const next = withCompleted(root, completed);
    this.rows = this.rows.map((task: Task) => task.id === rootId ? next : task);
    this.writes += 1;
    return next;
  }
}

class TaskScreenPageState {
  tasks: Task[] = [];
  completedCount: number = 0;
  pendingCount: number = 0;
  generation: number = 1;
  private store: PausableTaskStore;
  private refresh: TaskScreenRefresh = new TaskScreenRefresh();

  constructor(store: PausableTaskStore) {
    this.store = store;
  }

  reload(): Promise<void> {
    return this.refresh.refresh(() => this.generation, async (valid: () => boolean): Promise<void> => {
      const rows = await this.store.read();
      if (!valid()) {
        return;
      }
      this.tasks = rows;
      this.completedCount = rows.filter((task: Task) => !task.deleted && task.completed).length;
      this.pendingCount = rows.filter((task: Task) => !task.deleted && !task.completed).length;
    });
  }
}

export default function taskCompletionUndoFlowTest() {
  describe('TaskCompletionUndoFlow', () => {
    it('doesNotPublishTheStaleReadOrReplayTheUndo', 0, async () => {
      const store = new PausableTaskStore([new Task('a', '任务 A')]);
      const page = new TaskScreenPageState(store);
      await page.reload();
      expect(page.tasks.length).assertEqual(1);
      expect(page.pendingCount).assertEqual(1);
      expect(page.completedCount).assertEqual(0);

      store.armPause();
      const staleRead = page.reload();
      await store.started;

      const target = new CompletionTarget('a', '');
      const completed = store.setCompleted(target, true, page.generation);
      if (completed === undefined) {
        throw new Error('completion did not write');
      }
      const undoVersion = completed.version;

      // Two change notifications arrive while the first read is still paused.
      const firstNotice = page.reload();
      const secondNotice = page.reload();
      const undone = store.setCompleted(target, false, page.generation, undoVersion);
      expect(undone !== undefined).assertTrue();
      const afterUndo = page.reload();

      store.releasePause();
      await Promise.all([staleRead, firstNotice, secondNotice, afterUndo]);

      expect(page.tasks.length).assertEqual(1);
      expect(page.tasks[0].id).assertEqual('a');
      expect(page.tasks[0].completed).assertFalse();
      expect(page.pendingCount).assertEqual(1);
      expect(page.completedCount).assertEqual(0);
      expect(store.writes).assertEqual(2);

      // Replaying the same receipt after undo is rejected by the version guard.
      expect(store.setCompleted(target, false, page.generation, undoVersion) === undefined).assertTrue();
      await page.reload();
      expect(store.writes).assertEqual(2);
      expect(page.tasks[0].completed).assertFalse();

      // A read that began before the account switch must not publish its rows.
      store.armPause();
      const oldAccountRead = page.reload();
      await store.started;
      page.generation = 2;
      store.generation = 2;
      // Simulate the account-clear event. Stale A must not reappear before B loads.
      page.tasks = [];
      page.pendingCount = 0;
      store.rows = [new Task('b', '任务 B')];
      store.releasePause();
      await oldAccountRead;
      expect(page.tasks.length).assertEqual(0);
      expect(page.pendingCount).assertEqual(0);
      await page.reload();
      expect(page.tasks.length).assertEqual(1);
      expect(page.tasks[0].id).assertEqual('b');
      expect(page.pendingCount).assertEqual(1);
      expect(page.tasks[0].completed).assertFalse();
      expect(store.setCompleted(target, false, 1, undoVersion) === undefined).assertTrue();
    });
  });
}

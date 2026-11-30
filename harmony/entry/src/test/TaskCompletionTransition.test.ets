import { describe, expect, it } from '@ohos/hypium';
import { Task } from '../main/ets/data/TaskModels';
import {
  TaskCompletionSnapshot,
  completionSnapshot,
  mergeCompletionSnapshots,
  shouldReleaseCompletionSnapshot,
  shouldStartCompletionTransition,
  withoutCompletionSnapshots
} from '../main/ets/data/TaskCompletionTransition';

function task(id: string): Task {
  return new Task(id, id);
}

export default function taskCompletionTransitionTest() {
  describe('TaskCompletionTransition', () => {
    it('keeps the row at its current place', 0, () => {
      const source = [task('a'), task('b'), task('c')];
      const snapshot = completionSnapshot(source[1], source, 'current');
      const merged = mergeCompletionSnapshots(source, [snapshot], 'current');
      expect(merged.map((item: Task) => item.id).join(',')).assertEqual('a,b,c');
      expect(merged[1].completed).assertTrue();
    });

    it('stays anchored after the completed task leaves the source', 0, () => {
      const source = [task('a'), task('b'), task('c')];
      const snapshot = completionSnapshot(source[1], source, 'current');
      const refreshed = source.filter((item: Task) => item.id !== 'b');
      const merged = mergeCompletionSnapshots(refreshed, [snapshot], 'current');
      expect(merged.map((item: Task) => item.id).join(',')).assertEqual('a,b,c');
    });

    it('keeps adjacent snapshots in order', 0, () => {
      const source = [task('a'), task('b'), task('c'), task('d')];
      const snapshots: TaskCompletionSnapshot[] = [
        completionSnapshot(source[0], source, 'current'),
        completionSnapshot(source[1], source, 'current')
      ];
      const refreshed = source.filter((item: Task) => item.id !== 'a' && item.id !== 'b');
      const merged = mergeCompletionSnapshots(refreshed, snapshots, 'current');
      expect(merged.map((item: Task) => item.id).join(',')).assertEqual('a,b,c,d');
    });

    it('keeps completed rows hidden while the snapshot is leaving', 0, () => {
      const source = [task('a'), task('b')];
      const snapshot = completionSnapshot(source[1], source, 'current');
      const refreshed = [source[0], source[1]];
      refreshed[1].completed = true;
      const visible = withoutCompletionSnapshots(refreshed, [snapshot]);
      expect(visible.length).assertEqual(1);
      expect(visible[0].id).assertEqual('a');
    });

    it('keeps overdue and current snapshots separate', 0, () => {
      const overdue = [task('old')];
      const current = [task('today')];
      const overdueSnapshot = completionSnapshot(overdue[0], overdue, 'overdue');
      const currentSnapshot = completionSnapshot(current[0], current, 'current');
      const snapshots = [overdueSnapshot, currentSnapshot];
      expect(mergeCompletionSnapshots([], snapshots, 'overdue')[0].id).assertEqual('old');
      expect(mergeCompletionSnapshots([], snapshots, 'current')[0].id).assertEqual('today');
    });

    it('does not start completion while selecting or already pending', 0, () => {
      const source = [task('a'), task('b')];
      const snapshot = completionSnapshot(source[0], source, 'current');
      expect(shouldStartCompletionTransition(false, source[1], [snapshot])).assertTrue();
      expect(shouldStartCompletionTransition(true, source[1], [snapshot])).assertFalse();
      expect(shouldStartCompletionTransition(false, snapshot.task, [])).assertFalse();
      expect(shouldStartCompletionTransition(false, source[0], [snapshot])).assertFalse();
    });

    it('waits for refreshed data and respects the timeout', 0, () => {
      expect(shouldReleaseCompletionSnapshot(true, 420, 420, 3000)).assertFalse();
      expect(shouldReleaseCompletionSnapshot(false, 470, 420, 3000)).assertTrue();
      expect(shouldReleaseCompletionSnapshot(true, 3000, 420, 3000)).assertTrue();
      expect(shouldReleaseCompletionSnapshot(false, 0, 0, 3000)).assertTrue();
    });
  });
}

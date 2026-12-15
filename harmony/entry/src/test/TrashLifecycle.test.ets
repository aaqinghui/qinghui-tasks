import { describe, expect, it } from '@ohos/hypium';
import { QhInteractionRules } from '../main/ets/interaction/QhInteractionRules';
import { TrashLifecycle } from '../main/ets/data/TrashLifecycle';
import { Task } from '../main/ets/data/TaskModels';
import { cloneTask, withDeleted, withoutTrashPurge, withTrashPurged } from '../main/ets/data/TaskLogic';

export default function trashLifecycleTest() {
  describe('TrashLifecycle', () => {
    it('undo matches only the exact committed tombstone', 0, () => {
      const removed = withDeleted(new Task('task', '任务'), 100);
      const receipt = withTrashPurged(removed, 200);
      expect(TrashLifecycle.matchesPurgeReceipt(cloneTask(receipt), receipt)).assertTrue();
      const acknowledged = cloneTask(receipt);
      acknowledged.serverVersion = 2;
      acknowledged.dirty = false;
      expect(TrashLifecycle.matchesPurgeReceipt(acknowledged, receipt)).assertFalse();
      const purgedAgain = withTrashPurged(withoutTrashPurge(receipt, 300), 400);
      expect(TrashLifecycle.matchesPurgeReceipt(purgedAgain, receipt)).assertFalse();
      const unrelated = withTrashPurged(withDeleted(new Task('other', '另一项'), 100), 200);
      expect(TrashLifecycle.matchesPurgeReceipt(unrelated, receipt)).assertFalse();
    });

    it('shares retention options and default', 0, () => {
      expect(QhInteractionRules.trashRetentionDays.join(',')).assertEqual('7,30,90,0');
      expect(TrashLifecycle.normalizeRetentionDays(30)).assertEqual(30);
      expect(TrashLifecycle.normalizeRetentionDays(12)).assertEqual(30);
      expect(TrashLifecycle.normalizeRetentionDays(0)).assertEqual(0);
    });

    it('forever never expires', 0, () => {
      expect(TrashLifecycle.retentionCutoff(1800000000000, 0) === undefined).assertTrue();
      expect(TrashLifecycle.expired(1, 1, 1800000000000, 0)).assertFalse();
    });

    it('uses deletion time and falls back to updated time', 0, () => {
      const now = 1800000000000;
      const cutoff = TrashLifecycle.retentionCutoff(now, 30) as number;
      expect(TrashLifecycle.expired(cutoff, cutoff, now, 30)).assertTrue();
      expect(TrashLifecycle.expired(cutoff + 1, cutoff + 1, now, 30)).assertFalse();
      expect(TrashLifecycle.expired(0, cutoff - 1, now, 30)).assertTrue();
      expect(TrashLifecycle.expired(0, cutoff + 1, now, 30)).assertFalse();
    });

    it('formats deletion time with a minute', 0, () => {
      const timestamp = new Date(2026, 10, 30, 22, 5).getTime();
      expect(TrashLifecycle.deletedAtLabel(timestamp)).assertEqual('2026-11-30 22:05');
    });

    it('toggles selected trash rows', 0, () => {
      let selected: string[] = [];
      selected = TrashLifecycle.toggleSelected(selected, 'a');
      selected = TrashLifecycle.toggleSelected(selected, 'b');
      expect(selected.join(',')).assertEqual('a,b');
      selected = TrashLifecycle.toggleSelected(selected, 'a');
      expect(selected.join(',')).assertEqual('b');
    });

    it('selects all visible rows and clears them again', 0, () => {
      const available = ['a', 'b', 'c'];
      let selected = TrashLifecycle.toggleAllSelected([], available);
      expect(TrashLifecycle.allSelected(selected, available)).assertTrue();
      expect(selected.join(',')).assertEqual('a,b,c');
      selected = TrashLifecycle.toggleAllSelected(selected, available);
      expect(selected.length).assertEqual(0);
      expect(TrashLifecycle.allSelected(selected, available)).assertFalse();
    });

    it('ignores selected rows that left the trash', 0, () => {
      const selected = TrashLifecycle.availableSelected(['a', 'b'], ['a', 'c']);
      expect(selected.join(',')).assertEqual('a');
      expect(TrashLifecycle.allSelected(selected, ['a', 'c'])).assertFalse();
    });
  });
}

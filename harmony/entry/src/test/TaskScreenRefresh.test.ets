import { describe, expect, it } from '@ohos/hypium';
import { TaskScreenRefresh } from '../main/ets/data/TaskScreenRefresh';

export default function taskScreenRefreshTest() {
  describe('TaskScreenRefresh', () => {
    it('coalescesNotificationsDuringReadAndDropsOldBatch', 0, async () => {
      const gate = new TaskScreenRefresh();
      let reads = 0;
      let seen = '';
      const read = async (valid: () => boolean): Promise<void> => {
        reads += 1;
        if (reads === 1) {
          gate.refresh(() => 1, read);
          gate.refresh(() => 1, read);
        }
        if (valid()) { seen += reads.toString(); }
      };
      await gate.refresh(() => 1, read);
      expect(seen).assertEqual('2');
    });
    it('rejectsRowsWhenAccountChangesDuringRead', 0, async () => {
      const gate = new TaskScreenRefresh();
      let generation = 1;
      let seen = false;
      await gate.refresh(() => generation, async (valid: () => boolean): Promise<void> => {
        generation += 1;
        seen = valid();
      });
      expect(seen).assertFalse();
    });
    it('releasesFailedReadForRetry', 0, async () => {
      const gate = new TaskScreenRefresh();
      let failed = false;
      let seen = false;
      try {
        await gate.refresh(() => 1, async (): Promise<void> => { throw new Error('read'); });
      } catch (_) { failed = true; }
      await gate.refresh(() => 1, async (valid: () => boolean): Promise<void> => { seen = valid(); });
      expect(failed && seen).assertTrue();
    });
    it('retainsQueuedReadAfterObsoleteFailure', 0, async () => {
      const gate = new TaskScreenRefresh();
      let reads = 0;
      const read = async (): Promise<void> => {
        reads += 1;
        if (reads === 1) {
          gate.refresh(() => 1, read);
          throw new Error('obsolete');
        }
      };
      await gate.refresh(() => 1, read);
      expect(reads).assertEqual(2);
    });
  });
}

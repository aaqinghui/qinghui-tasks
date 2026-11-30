import { describe, expect, it } from '@ohos/hypium';
import { QhInteractionRules } from '../main/ets/interaction/QhInteractionRules';
import { TrashLifecycle } from '../main/ets/data/TrashLifecycle';

export default function trashLifecycleTest() {
  describe('TrashLifecycle', () => {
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
  });
}

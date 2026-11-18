import { describe, expect, it } from '@ohos/hypium';
import { SyncOutcome, SyncTaskStatus } from '../main/ets/data/HttpSyncModels';
import { SyncRunCoordinator } from '../main/ets/data/SyncRunCoordinator';

export default function syncRunCoordinatorTest() {
  describe('SyncRunCoordinator', () => {
    it('coalescesConcurrentForegroundAndBackgroundRuns', 0, async () => {
      const coordinator = new SyncRunCoordinator();
      let starts = 0;
      let release: () => void = () => {};
      const pending = new Promise<SyncOutcome>((resolve) => {
        release = () => {
          resolve(new SyncOutcome(SyncTaskStatus.success, 'done'));
        };
      });
      const start = (): Promise<SyncOutcome> => {
        starts += 1;
        return pending;
      };
      const first = coordinator.run(start);
      const second = coordinator.run(start);
      expect(starts).assertEqual(1);
      expect(coordinator.isRunning()).assertTrue();
      release();
      const firstOutcome = await first;
      const secondOutcome = await second;
      expect(firstOutcome.message).assertEqual('done');
      expect(secondOutcome.message).assertEqual('done');
      expect(coordinator.isRunning()).assertFalse();
    });

    it('allowsANewRunAfterThePreviousRunFinishes', 0, async () => {
      const coordinator = new SyncRunCoordinator();
      let starts = 0;
      const run = (): Promise<SyncOutcome> => {
        starts += 1;
        return Promise.resolve(new SyncOutcome(SyncTaskStatus.success, `run-${starts}`));
      };
      const first = await coordinator.run(run);
      const second = await coordinator.run(run);
      expect(first.message).assertEqual('run-1');
      expect(second.message).assertEqual('run-2');
    });
  });
}

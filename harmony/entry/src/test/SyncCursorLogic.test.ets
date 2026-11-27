import { describe, expect, it } from '@ohos/hypium';
import { Task } from '../main/ets/data/TaskModels';
import {
  pullAdvance,
  pullChangeKey,
  MARK_TASK_SYNCED_SQL,
  markTaskSyncedBindings,
  pushMutationCanSettle,
  shouldApplyPullChange,
  shouldPushTask,
  stableMutationId,
  syncSummaryText
} from '../main/ets/data/SyncCursorLogic';
import { PullChangeJson, SyncTaskStatus } from '../main/ets/data/HttpSyncModels';

export default function syncCursorLogicTest() {
  describe('SyncCursorLogic', () => {
    it('advancesPullCursorAndStopsAtLastPage', 0, () => {
      const first = pullAdvance(41, 44, true, 0, 50);
      expect(first.revision).assertEqual(44);
      expect(first.continuePulling).assertTrue();
      const last = pullAdvance(44, 47, false, 1, 50);
      expect(last.revision).assertEqual(47);
      expect(last.continuePulling).assertFalse();
    });

    it('stopsOnNonAdvancingHasMoreToAvoidInfiniteLoop', 0, () => {
      const stalled = pullAdvance(50, 50, true, 2, 50);
      expect(stalled.revision).assertEqual(50);
      expect(stalled.continuePulling).assertFalse();
      const capped = pullAdvance(1, 2, true, 49, 50);
      expect(capped.continuePulling).assertFalse();
    });

    it('deduplicatesChangesByRevisionTypeAndId', 0, () => {
      const change: PullChangeJson = {
        revision: 42,
        entityType: 'task',
        entityId: 'task-1'
      };
      expect(pullChangeKey(change)).assertEqual('42|task|task-1');
      expect(shouldApplyPullChange(41, 42)).assertTrue();
      expect(shouldApplyPullChange(42, 42)).assertFalse();
      expect(shouldApplyPullChange(42, 41)).assertFalse();
    });

    it('pushesOnlyDirtyUnconflictedTasks', 0, () => {
      const task = new Task('task-1', '任务');
      task.dirty = true;
      expect(shouldPushTask(task)).assertTrue();
      task.conflictJson = '{"revision":1}';
      expect(shouldPushTask(task)).assertFalse();
      task.conflictJson = '';
      task.dirty = false;
      expect(shouldPushTask(task)).assertFalse();
    });

    it('requiresServerEchoVersionBeforeClearingDirty', 0, () => {
      expect(pushMutationCanSettle(1)).assertTrue();
      expect(pushMutationCanSettle(undefined)).assertFalse();
      expect(pushMutationCanSettle(0)).assertFalse();
    });

    it('buildsReadablePersistedSyncSummaries', 0, () => {
      expect(syncSummaryText(SyncTaskStatus.success, '', 4, 2, 0))
        .assertEqual('同步完成：服务器拉取 4、推送 2');
      expect(syncSummaryText(SyncTaskStatus.conflict, '', 4, 2, 1))
        .assertEqual('同步完成：服务器拉取 4、推送 2；1 个冲突待处理');
      expect(syncSummaryText(SyncTaskStatus.failed, '网络不可用', 0, 0, 0))
        .assertEqual('同步失败：网络不可用');
    });

    it('keepsMutationIdStableForRetryAndChangesAfterLocalEdit', 0, () => {
      const task = new Task('task-stable', '稳定幂等');
      task.version = 3;
      task.serverVersion = 2;
      task.updatedAt = 1700000000000;
      const first = stableMutationId(task);
      const retry = stableMutationId(task);
      expect(first).assertEqual(retry);
      expect(first.length >= 8).assertTrue();
      task.version = 4;
      task.updatedAt = 1700000000001;
      expect(stableMutationId(task) !== first).assertTrue();
    });

    it('bindsEveryMarkSyncedPlaceholderWithTheLocalVersion', 0, () => {
      const bindings = markTaskSyncedBindings('task-1', 3, 2, 9, 'device-1');
      expect(bindings.length).assertEqual(8);
      expect(MARK_TASK_SYNCED_SQL.split('?').length - 1).assertEqual(bindings.length);
      expect(bindings[0]).assertEqual(3);
      expect(bindings[4]).assertEqual(3);
      expect(bindings[5]).assertEqual(3);
      expect(bindings[6]).assertEqual(2);
      expect(bindings[7]).assertEqual('task-1');
    });
  });
}

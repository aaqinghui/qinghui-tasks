import { describe, expect, it } from '@ohos/hypium';
import { Task, TaskView } from '../main/ets/data/TaskModels';
import { cloneTask } from '../main/ets/data/TaskLogic';
import { repeatOccurrence } from '../main/ets/data/RepeatProjection';
import { buildFilteredTaskPageViewData, TaskFilterCriteria } from '../main/ets/data/TaskFilterLogic';
import { planTaskBatch, TaskBatchAction, TaskBatchTarget, undoTaskEdit } from '../main/ets/data/TaskBatchLogic';

function timedTask(id: string): Task {
  const task = new Task(id, '跨日', '', 'inbox', 'life', '2026-12-01', '23:00');
  task.endDate = '2026-12-03';
  task.endTime = '02:30';
  task.remindersJson = '["22:45"]';
  task.version = 7;
  task.serverVersion = 4;
  task.serverRevision = 12;
  task.dirty = false;
  return task;
}

export default function taskBatchLogicTest() {
  describe('TaskBatchLogic', () => {
    it('reschedulesUniqueIdsKeepingDurationAndSyncState', 0, () => {
      const task = timedTask('a');
      const target = new TaskBatchTarget(task);
      const unchanged = timedTask('b');
      unchanged.scheduleDate = '2026-12-10';
      const result = planTaskBatch([target, target, new TaskBatchTarget(unchanged)], [task, unchanged],
        TaskBatchAction.reschedule, '2026-12-10', new Set<string>(), 30, 1);
      expect(result.changedCount).assertEqual(1);
      expect(result.changed.length).assertEqual(1);
      const after = result.changed[0].after;
      expect(after.scheduleDate).assertEqual('2026-12-10');
      expect(after.endDate).assertEqual('2026-12-12');
      expect(after.scheduleTime).assertEqual('23:00');
      expect(after.endTime).assertEqual('02:30');
      expect(after.remindersJson).assertEqual(task.remindersJson);
      expect(after.version).assertEqual(8);
      expect(after.serverVersion).assertEqual(4);
      expect(after.serverRevision).assertEqual(12);
      expect(after.dirty).assertTrue();
      expect(result.requestPermission).assertTrue();
    });

    it('cleansProjectMetadataOnlyWhenProjectChanges', 0, () => {
      const task = timedTask('move');
      task.tagIds = ['old', 'target'];
      task.kanbanStatus = 'review';
      task.sortOrder = 1024;
      task.parentId = 'parent';
      task.conflictJson = '{"revision":1}';
      const target = new TaskBatchTarget(task);
      const tags = new Set<string>(['target']);
      const same = planTaskBatch([target], [task], TaskBatchAction.move, 'inbox', tags, 30, 1);
      expect(same.changed.length).assertEqual(0);
      const moved = planTaskBatch([target], [task], TaskBatchAction.move, 'work', tags, 30, 1).changed[0].after;
      expect(moved.projectId).assertEqual('work');
      expect(moved.tagIds.join(',')).assertEqual('target');
      expect(moved.kanbanStatus).assertEqual('');
      expect(moved.sortOrder).assertEqual(0);
      expect(moved.parentId).assertEqual('parent');
      expect(moved.conflictJson).assertEqual(task.conflictJson);
    });

    it('editsSelectedOccurrencesOnOneRowWithoutRewritingSeriesDefaults', 0, () => {
      const series = timedTask('series');
      series.repeatJson = '{"enabled":true,"type":"daily","instances":{"2026-12-04":{"title":"单次标题"}}}';
      series.kanbanStatus = 'review';
      const first = repeatOccurrence(series, '2026-12-02') as Task;
      const second = repeatOccurrence(series, '2026-12-03') as Task;
      const result = planTaskBatch(
        [new TaskBatchTarget(series), new TaskBatchTarget(first), new TaskBatchTarget(second)],
        [series], TaskBatchAction.reschedule, '2026-12-10', new Set<string>(), 30, 2
      );
      expect(result.changed.length).assertEqual(1);
      expect(result.changedCount).assertEqual(2);
      expect(result.skippedCount).assertEqual(1);
      const rescheduled = result.changed[0].after;
      expect(rescheduled.scheduleDate).assertEqual('2026-12-01');
      expect(rescheduled.version).assertEqual(8);
      expect((repeatOccurrence(rescheduled, '2026-12-02') as Task).endDate).assertEqual('2026-12-12');
      expect((repeatOccurrence(rescheduled, '2026-12-03') as Task).scheduleDate).assertEqual('2026-12-10');
      expect((repeatOccurrence(rescheduled, '2026-12-04') as Task).title).assertEqual('单次标题');

      const moved = planTaskBatch([new TaskBatchTarget(first)], [rescheduled],
        TaskBatchAction.move, 'work', new Set<string>(), 31, 2).changed[0].after;
      expect(moved.projectId).assertEqual('inbox');
      expect((repeatOccurrence(moved, '2026-12-02') as Task).kanbanStatus).assertEqual('');
      expect((repeatOccurrence(moved, '2026-12-03') as Task).projectId).assertEqual('inbox');
      const view = buildFilteredTaskPageViewData(
        [moved], TaskView.projectView('work', '工作'), new TaskFilterCriteria(), '2026-12-10'
      );
      expect(view.current.length).assertEqual(1);
      expect(view.current[0].id).assertEqual(first.id);
    });

    it('undoKeepsLaterEditsAndUsesLatestServerAcknowledgment', 0, () => {
      const task = timedTask('undo');
      const change = planTaskBatch([new TaskBatchTarget(task)], [task], TaskBatchAction.move,
        'work', new Set<string>(), 30, 3).changed[0];
      const acknowledged = cloneTask(change.after);
      acknowledged.version = 6;
      acknowledged.serverVersion = 6;
      acknowledged.serverRevision = 18;
      acknowledged.dirty = false;
      const restored = undoTaskEdit(change, acknowledged, 40) as Task;
      expect(restored.projectId).assertEqual('inbox');
      expect(restored.version).assertEqual(7);
      expect(restored.serverRevision).assertEqual(18);
      expect(restored.dirty).assertTrue();
      acknowledged.title = '后续标题';
      expect(undoTaskEdit(change, acknowledged, 40) === undefined).assertTrue();
      acknowledged.title = change.after.title;
      acknowledged.conflictJson = '{"revision":19}';
      expect(undoTaskEdit(change, acknowledged, 40) === undefined).assertTrue();
    });
  });
}

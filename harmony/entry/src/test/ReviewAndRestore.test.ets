import { describe, expect, it } from '@ohos/hypium';
import { DayPlanData, OrganizerEntity, OrganizerKind } from '../main/ets/data/OrganizerModels';
import { shouldPushTask } from '../main/ets/data/SyncCursorLogic';
import { taskFromApiJson } from '../main/ets/data/TaskHttpMapper';
import { withDeleted } from '../main/ets/data/TaskLogic';
import { Task, TaskProject } from '../main/ets/data/TaskModels';
import { readRestoreIntent, TaskRestoreIntent } from '../main/ets/data/TaskRestoreLogic';
import { ReviewWeek, weeklyReviewGroups } from '../main/ets/data/WeeklyReviewLogic';

export default function reviewAndRestoreTest() {
  describe('ReviewAndRestore', () => {
    it('uses actual completion, day plans and projected deadlines for the selected week', 0, () => {
      const finished = new Task('one', '真完成时间');
      finished.completed = true;
      finished.completedAt = new Date('2026-11-25T10:15:00').getTime();
      finished.updatedAt = new Date('2026-12-02T15:00:00').getTime();
      const late = new Task('two', '周末仍未完成', '', 'inbox', 'life', '2026-11-27');
      late.completed = true;
      late.completedAt = new Date('2026-11-30T07:00:00').getTime();
      const picked = new Task('three', '手选但没有日期');
      const next = new Task('four', '下周截止');
      next.deadlineDate = '2026-12-01';
      const series = new Task('series', '保持原实例键', '', 'inbox', 'life', '2026-11-23');
      series.deadlineDate = '2026-11-27';
      series.repeatJson = '{"enabled":true,"type":"weekly","instances":{"2026-11-23":' +
        '{"date":"2026-11-25","completed":true,"completedTime":"2026-11-27T12:00:00"}}}';
      const data: DayPlanData = { items: [{ taskId: picked.id }, { taskId: series.id, occurrenceDate: '2026-11-23' }] };
      const plans: OrganizerEntity[] = [
        { id: '2026-11-24', kind: OrganizerKind.dayPlan, version: 0, modifiedAt: 0, data: data }
      ];
      const week = new ReviewWeek('2026-11-26');
      expect(week.start).assertEqual('2026-11-23');
      expect(week.end).assertEqual('2026-11-29');
      const groups = weeklyReviewGroups([finished, late, picked, next, series],
        [new TaskProject('inbox', '收集箱')], plans, week);
      expect(groups[0].completed.map((task: Task) => task.id).join(',')).assertEqual('series::2026-11-23,one');
      expect(groups[0].missed.map((task: Task) => task.id).join(',')).assertEqual('three,two');
      expect(groups[0].nextDue.map((task: Task) => task.id).join(',')).assertEqual('four,series::2026-11-30');
    });

    it('does not upload first-sync local deletions and keeps the explicit restore base intact', 0, () => {
      const local = withDeleted(new Task('local', '本地任务'), 1000);
      expect(shouldPushTask(local)).assertFalse();
      expect(local.deletedAt).assertEqual(1000);
      local.serverVersion = 3;
      expect(shouldPushTask(local)).assertTrue();
      const intent: TaskRestoreIntent = {
        projectId: 'other', baseVersion: 5, mutationId: 'restore-mutation', deletedAt: 1000
      };
      const stored = readRestoreIntent(JSON.stringify(intent)) as TaskRestoreIntent;
      expect(stored.baseVersion).assertEqual(5);
      expect(stored.projectId).assertEqual('other');
      expect(stored.mutationId).assertEqual(intent.mutationId);
    });

    it('keeps the last real snapshot for a minimal tombstone and rejects a snapshot with no task content', 0, () => {
      const local = new Task('task', '已知标题', '备注', 'project');
      local.parentId = 'parent';
      local.checklistJson = '[{"id":"check","title":"检查项"}]';
      local.remindersJson = '["09:30"]';
      const deleted = taskFromApiJson({ id: 'task', version: 3, deletedAt: '2026-11-26T00:00:00Z' }, [],
        14, local) as Task;
      expect(deleted.deleted).assertTrue();
      expect(deleted.serverDeleted).assertTrue();
      expect(deleted.parentId).assertEqual(local.parentId);
      expect(deleted.checklistJson).assertEqual(local.checklistJson);
      expect(deleted.remindersJson).assertEqual(local.remindersJson);
      expect(taskFromApiJson({ id: 'unknown', version: 1, deletedAt: '2026-11-26T00:00:00Z' }, [], 14) === undefined)
        .assertTrue();
    });
  });
}

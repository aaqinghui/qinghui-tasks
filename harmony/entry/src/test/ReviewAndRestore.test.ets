import { describe, expect, it } from '@ohos/hypium';
import { DayPlanData, OrganizerEntity, OrganizerKind } from '../main/ets/data/OrganizerModels';
import { shouldPushTask } from '../main/ets/data/SyncCursorLogic';
import { taskFromApiJson } from '../main/ets/data/TaskHttpMapper';
import { cloneTask, withDeleted } from '../main/ets/data/TaskLogic';
import { Task, TaskProject } from '../main/ets/data/TaskModels';
import { readRestoreIntent, settleRestoredTask, TaskRestoreIntent } from '../main/ets/data/TaskRestoreLogic';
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

    it('settles a restore without a second write and adopts the accepted task fields', 0, () => {
      const task = new Task('task', '还原任务', '', 'destination');
      task.deadlineDate = '2026-11-27';
      task.version = 7;
      task.serverVersion = 2;
      task.serverDeleted = true;
      task.dirty = true;
      task.tagIds = ['local-tag'];
      const intent: TaskRestoreIntent = {
        mutationId: 'restore-mutation', projectId: 'destination', baseVersion: 2, deletedAt: 1000, localVersion: 7
      };
      task.restoreJson = JSON.stringify(intent);
      const server = taskFromApiJson({ id: task.id, title: task.title, projectId: 'destination',
        deadlineDate: '2026-11-27', updatedAt: '2026-11-26T00:02:00Z', version: 3 }, [], 18, task) as Task;
      const settled = settleRestoredTask(task, readRestoreIntent(task.restoreJson) as TaskRestoreIntent, server);
      expect(shouldPushTask(settled)).assertFalse();
      expect(settled.serverVersion).assertEqual(3);
      expect(settled.serverRevision).assertEqual(18);
      expect(settled.restoreJson).assertEqual('');
      expect(settled.deadlineDate).assertEqual('2026-11-27');
      expect(settled.tagIds.length).assertEqual(0);
    });

    it('rebases real edits made during restoration onto the acknowledged version', 0, () => {
      const server = taskFromApiJson({ id: 'task', title: '原有标题', projectId: 'inbox',
        deadlineDate: '2026-11-27', version: 3 }, [], 18) as Task;
      const edited = cloneTask(server);
      edited.version = 8;
      edited.serverVersion = 2;
      edited.serverDeleted = true;
      edited.deadlineDate = '';
      edited.note = '还原期间写入的备注';
      const intent: TaskRestoreIntent = {
        mutationId: 'restore-mutation', projectId: 'inbox', baseVersion: 2, deletedAt: 1000, localVersion: 7
      };
      edited.restoreJson = JSON.stringify(intent);
      const settled = settleRestoredTask(edited, intent, server);
      expect(shouldPushTask(settled)).assertTrue();
      expect(settled.serverVersion).assertEqual(3);
      expect(settled.serverRevision).assertEqual(18);
      expect(settled.version).assertEqual(8);
      expect(settled.serverDeleted).assertFalse();
      expect(settled.note).assertEqual(edited.note);
      expect(settled.deadlineDate).assertEqual('');
      expect(settled.restoreJson).assertEqual('');
    });

    it('settles legacy restore intents using writable fields rather than metadata', 0, () => {
      const remote = taskFromApiJson({ id: 'task', title: '原有标题', projectId: 'inbox',
        tagIds: ['first', 'second'], dueDate: '2026-11-27', version: 3 }, [], 18) as Task;
      const local = cloneTask(remote);
      local.version = 12;
      local.updatedAt = remote.updatedAt + 10;
      local.tagIds.reverse();
      local.dirty = true;
      const intent: TaskRestoreIntent = {
        mutationId: 'restore-mutation', projectId: 'inbox', baseVersion: 2, deletedAt: 1000
      };
      expect(shouldPushTask(settleRestoredTask(local, intent, remote))).assertFalse();
      local.scheduleTime = '09:30';
      expect(shouldPushTask(settleRestoredTask(local, intent, remote))).assertTrue();
    });

    it('preserves a concurrent deadline edit even if the restore reply omits that field', 0, () => {
      const local = new Task('task', '原有标题');
      local.version = 8;
      local.deadlineDate = '2026-11-27';
      const server = taskFromApiJson({ id: local.id, title: local.title, version: 3 }, [], 18, local) as Task;
      const intent: TaskRestoreIntent = {
        mutationId: 'restore-mutation', projectId: 'inbox', baseVersion: 2, deletedAt: 1000, localVersion: 7
      };
      const settled = settleRestoredTask(local, intent, server);
      expect(shouldPushTask(settled)).assertTrue();
      expect(settled.deadlineDate).assertEqual('2026-11-27');
    });
  });
}

import { describe, expect, it } from '@ohos/hypium';
import {
  buildTaskViewData,
  canSaveTask,
  formatLongDate,
  sortTasks,
  todayIso,
  withCompleted,
  withDeleted,
  makeNewTask,
  withLocalTaskEdit
} from '../main/ets/data/TaskLogic';
import { Task, TaskPriority, TaskView } from '../main/ets/data/TaskModels';

function task(
  id: string,
  title: string,
  date: string,
  priority: string = TaskPriority.none,
  projectId: string = 'inbox'
): Task {
  const item = new Task(id, title, '', projectId, 'life', date, '', priority);
  item.updatedAt = 1000;
  return item;
}

export default function localUnitTest() {
  describe('TaskLogic', () => {
    it('keepsTheOriginalCreationTimeOnSubsequentEdits', 0, () => {
      const task = makeNewTask('新建', '', 'inbox', 'life', '', '', 'none', 1234);
      expect(task.createdAt).assertEqual(1234);
      expect(withLocalTaskEdit(task, task, 5678).createdAt).assertEqual(1234);
    });

    it('formatsLocalDate', 0, () => {
      expect(todayIso(new Date(2026, 10, 17))).assertEqual('2026-11-17');
      expect(formatLongDate('2026-11-17')).assertEqual('11月17日 星期二');
    });

    it('validatesTitle', 0, () => {
      expect(canSaveTask('   ')).assertFalse();
      expect(canSaveTask('整理本周项目计划')).assertTrue();
    });

    it('sortsPriorityBeforeUpdatedAt', 0, () => {
      const low = task('low', '低', '2026-11-17', TaskPriority.low);
      const high = task('high', '高', '2026-11-17', TaskPriority.high);
      low.updatedAt = 2000;
      high.updatedAt = 1000;
      const sorted = sortTasks([low, high], false);
      expect(sorted[0].id).assertEqual('high');
      expect(sorted[1].id).assertEqual('low');
    });

    it('buildsTodaySections', 0, () => {
      const today = '2026-11-17';
      const overdue = task('overdue', '逾期', '2026-11-16');
      const current = task('current', '今天', today, TaskPriority.high);
      const completed = task('completed', '已完成', today);
      completed.completed = true;
      completed.updatedAt = Date.now();
      const data = buildTaskViewData([overdue, current, completed], TaskView.todayView(), today);
      expect(data.overdue.length).assertEqual(1);
      expect(data.current.length).assertEqual(1);
      expect(data.completed.length).assertEqual(1);
      expect(data.activeCount()).assertEqual(2);
    });

    it('filtersInboxAndProject', 0, () => {
      const inbox = task('inbox', '收件箱', '2026-11-17', TaskPriority.none, 'inbox');
      const project = task('project', '项目', '2026-11-17', TaskPriority.none, 'work');
      const inboxData = buildTaskViewData([inbox, project], TaskView.inboxView(), '2026-11-17');
      const projectData = buildTaskViewData(
        [inbox, project],
        TaskView.projectView('work', '工作'),
        '2026-11-17'
      );
      expect(inboxData.current.length).assertEqual(1);
      expect(inboxData.current[0].id).assertEqual('inbox');
      expect(projectData.current.length).assertEqual(1);
      expect(projectData.current[0].id).assertEqual('project');
    });

    it('completionIncrementsVersionAndMarksDirty', 0, () => {
      const original = task('task', '任务', '2026-11-17');
      const completed = withCompleted(original, true, 3000);
      expect(completed.completed).assertTrue();
      expect(completed.version).assertEqual(2);
      expect(completed.updatedAt).assertEqual(3000);
      expect(completed.dirty).assertTrue();
    });

    it('softDeleteExcludedFromViews', 0, () => {
      const original = task('task', '任务', '2026-11-17');
      const deleted = withDeleted(original, 4000);
      const data = buildTaskViewData([deleted], TaskView.todayView(), '2026-11-17');
      expect(deleted.deleted).assertTrue();
      expect(deleted.version).assertEqual(2);
      expect(data.isEmpty()).assertTrue();
    });
  });
}

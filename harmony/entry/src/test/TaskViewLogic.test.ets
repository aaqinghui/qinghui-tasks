import { describe, expect, it } from '@ohos/hypium';
import { CompletedTasksMode, Task, TaskPriority, TaskView } from '../main/ets/data/TaskModels';
import { buildRepeatConfig } from '../main/ets/data/RepeatProjection';
import {
  buildFutureTaskGroups,
  buildTaskPageViewData,
  futureRange,
  futureActiveTaskCount,
  sortUpcomingTasks,
  taskViewHasVisibleContent,
  visibleCompletedTasks
} from '../main/ets/data/TaskViewLogic';
import { taskScheduleLabel } from '../main/ets/data/TaskLogic';

const TODAY: string = '2026-11-17';

function task(
  id: string,
  title: string,
  date: string,
  endDate: string = '',
  completed: boolean = false
): Task {
  const item = new Task(id, title, '', 'inbox', 'life', date, '');
  item.endDate = endDate;
  item.completed = completed;
  item.updatedAt = 1000;
  return item;
}

function groupDates(tasks: Task[]): string {
  return buildFutureTaskGroups(tasks, TODAY)
    .map((group) => group.date)
    .join(',');
}

export default function taskViewLogicTest() {
  describe('TaskViewLogic', () => {
    it('usesSevenDayFutureWindowWithoutToday', 0, () => {
      const range = futureRange(TODAY);
      expect(range.start).assertEqual('2026-11-18');
      expect(range.end).assertEqual('2026-11-24');
      const dates = groupDates([
        task('today', '今天', TODAY),
        task('tomorrow', '明天', '2026-11-18'),
        task('last', '第七天', '2026-11-24'),
        task('outside', '第八天', '2026-11-25')
      ]);
      expect(dates).assertEqual('2026-11-18,2026-11-24');
    });

    it('placesCrossDayTaskOnEveryCoveredFutureDate', 0, () => {
      const crossDay = task('cross', '跨日', '2026-11-17', '2026-11-20');
      const groups = buildFutureTaskGroups([crossDay], TODAY);
      expect(groups.length).assertEqual(3);
      expect(groups[0].date).assertEqual('2026-11-18');
      expect(groups[1].date).assertEqual('2026-11-19');
      expect(groups[2].date).assertEqual('2026-11-20');
      expect(groups[2].active[0].id).assertEqual('cross');
      expect(futureActiveTaskCount([crossDay], TODAY)).assertEqual(1);
      expect(buildTaskPageViewData([crossDay], TaskView.upcomingView(), TODAY).activeCount())
        .assertEqual(1);
    });

    it('excludesOverdueTasksButKeepsOngoingCrossDayTasks', 0, () => {
      const overdue = task('overdue', '已经逾期', '2026-11-14', '2026-11-16');
      const ongoing = task('ongoing', '仍在进行', '2026-11-15', '2026-11-18');
      const groups = buildFutureTaskGroups([overdue, ongoing], TODAY);
      expect(groups.length).assertEqual(1);
      expect(groups[0].active[0].id).assertEqual('ongoing');
    });

    it('projectsOnlyRepeatInstancesInsideFutureWindow', 0, () => {
      const series = task('repeat', '每日站会', TODAY);
      series.repeatJson = buildRepeatConfig(
        'daily',
        TODAY,
        1,
        [],
        1,
        'never',
        '',
        1
      );
      const groups = buildFutureTaskGroups([series], TODAY);
      expect(groups.length).assertEqual(7);
      expect(groups[0].active[0].id.indexOf('repeat::') >= 0).assertTrue();
      expect(groups[0].active[0].scheduleDate).assertEqual('2026-11-18');
      expect(groups[6].active[0].scheduleDate).assertEqual('2026-11-24');
    });

    it('keepsCompletedPolicySeparateFromCounts', 0, () => {
      const active = task('active', '待办', '2026-11-18');
      const completed = task('done', '完成', '2026-11-18', '', true);
      const data = buildTaskPageViewData([active, completed], TaskView.upcomingView(), TODAY);
      expect(data.activeCount()).assertEqual(1);
      expect(data.futureGroups[0].completed.length).assertEqual(1);
      expect(visibleCompletedTasks(data.futureGroups[0].completed, CompletedTasksMode.hide, false).length)
        .assertEqual(0);
      expect(visibleCompletedTasks(data.futureGroups[0].completed, CompletedTasksMode.collapse, false).length)
        .assertEqual(0);
      expect(visibleCompletedTasks(data.futureGroups[0].completed, CompletedTasksMode.collapse, true).length)
        .assertEqual(1);
      expect(visibleCompletedTasks(data.futureGroups[0].completed, CompletedTasksMode.show, false).length)
        .assertEqual(1);
      expect(taskViewHasVisibleContent(data, CompletedTasksMode.hide)).assertTrue();
    });

    it('reportsHiddenCompletedOnlyViewAsEmpty', 0, () => {
      const completed = task('done', '完成', '2026-11-18', '', true);
      const data = buildTaskPageViewData([completed], TaskView.upcomingView(), TODAY);
      expect(taskViewHasVisibleContent(data, CompletedTasksMode.hide)).assertFalse();
      expect(taskViewHasVisibleContent(data, CompletedTasksMode.collapse)).assertTrue();
    });

    it('keepsParentsBeforeChildrenInUpcomingOrder', 0, () => {
      const parent = task('parent', '父任务', '2026-11-18');
      const child = task('child', '子任务', '2026-11-18');
      parent.scheduleTime = '09:00';
      child.scheduleTime = '09:00';
      child.parentId = parent.id;
      const sorted = sortUpcomingTasks([child, parent], [parent, child]);
      expect(sorted.map((item: Task) => item.id).join(',')).assertEqual('parent,child');
    });

    it('buildsAllTasksViewAcrossProjects', 0, () => {
      const inboxTask = task('inbox-item', '收集箱任务', TODAY);
      const projectTask = new Task(
        'project-item',
        '清单任务',
        '',
        'project_release',
        'work',
        TODAY,
        ''
      );
      const data = buildTaskPageViewData(
        [inboxTask, projectTask],
        TaskView.allView(),
        TODAY
      );
      expect(data.current.length).assertEqual(2);
      expect(data.current.map((item: Task) => item.id).sort().join(','))
        .assertEqual('inbox-item,project-item');
    });

    it('formatsScheduleLabelsLikeAndroid', 0, () => {
      const todayTask = task('today', '今天任务', TODAY);
      todayTask.scheduleTime = '18:00';
      const tomorrowTask = task('tomorrow', '明天任务', '2026-11-18');
      tomorrowTask.scheduleTime = '09:30';
      const laterTask = task('later', '后天任务', '2026-11-19');
      const rangeTask = task('range', '跨日任务', TODAY, '2026-11-18');
      rangeTask.scheduleTime = '18:00';
      rangeTask.endTime = '10:00';
      expect(taskScheduleLabel(todayTask, TODAY)).assertEqual('今天 18:00');
      expect(taskScheduleLabel(tomorrowTask, TODAY)).assertEqual('明天 09:30');
      expect(taskScheduleLabel(laterTask, TODAY)).assertEqual('11月19日');
      expect(taskScheduleLabel(rangeTask, TODAY))
        .assertEqual('今天 18:00 – 明天 10:00');
    });
  });
}

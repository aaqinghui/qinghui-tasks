import { describe, expect, it } from '@ohos/hypium';
import {
  CompletedTasksMode,
  Task,
  TaskCategory,
  TaskPriority,
  TaskProject,
  TaskTag,
  TaskView
} from '../main/ets/data/TaskModels';
import {
  buildFilteredTaskPageViewData,
  criteriaForTaskView,
  decodeFilterCriteria,
  decodeTaskFilterState,
  encodeFilterCriteria,
  encodeTaskFilterState,
  filterCriteriaEquals,
  filterCriteriaSummary,
  isValidFilterName,
  matchesTaskFilter,
  mergeSavedFilters,
  SavedTaskFilter,
  sanitizeFilterCriteria,
  searchTasksForView,
  TASK_FILTER_ALL,
  TaskFilterCriteria,
  TaskFilterDateScope
} from '../main/ets/data/TaskFilterLogic';
import {
  buildRepeatConfig,
  withRepeatInstanceCompleted
} from '../main/ets/data/RepeatProjection';

const TODAY: string = '2026-11-17';

function task(
  id: string,
  title: string,
  date: string,
  categoryId: string = 'life',
  projectId: string = 'inbox',
  priority: string = TaskPriority.none
): Task {
  const item = new Task(id, title, '', projectId, categoryId, date, '', priority);
  item.updatedAt = 1000;
  return item;
}

export default function taskFilterLogicTest() {
  describe('TaskFilterLogic', () => {
    it('requiresEveryConfiguredDimension', 0, () => {
      const item = task('work', '提交周报', TODAY, 'work', 'project-work', TaskPriority.high);
      item.tagIds = ['tag-a'];
      const criteria = new TaskFilterCriteria(
        'project-work',
        'work',
        'tag-a',
        TaskPriority.high,
        TaskFilterDateScope.today,
        false
      );
      expect(matchesTaskFilter(item, criteria, TODAY)).assertTrue();
      expect(matchesTaskFilter(item, new TaskFilterCriteria(
        'project-other',
        'work',
        'tag-a',
        TaskPriority.high,
        TaskFilterDateScope.today,
        false
      ), TODAY)).assertFalse();
      expect(matchesTaskFilter(item, new TaskFilterCriteria(
        'project-work',
        'life',
        'tag-a',
        TaskPriority.high,
        TaskFilterDateScope.today,
        false
      ), TODAY)).assertFalse();
      expect(matchesTaskFilter(item, new TaskFilterCriteria(
        'project-work',
        'work',
        'tag-b',
        TaskPriority.high,
        TaskFilterDateScope.today,
        false
      ), TODAY)).assertFalse();
      expect(matchesTaskFilter(item, new TaskFilterCriteria(
        'project-work',
        'work',
        'tag-a',
        TaskPriority.low,
        TaskFilterDateScope.today,
        false
      ), TODAY)).assertFalse();
    });

    it('coversDateScopeBoundariesAndCrossDayTasks', 0, () => {
      const spanning = task('spanning', '跨日', '2026-11-16');
      spanning.endDate = TODAY;
      const overdue = task('overdue', '逾期', '2026-11-14');
      overdue.endDate = '2026-11-16';
      const daySix = task('day-six', '第七天边界', '2026-11-23');
      const outside = task('outside', '窗口外', '2026-11-24');
      const undated = task('undated', '无日期', '');

      const todayCriteria = new TaskFilterCriteria(
        TASK_FILTER_ALL,
        TASK_FILTER_ALL,
        TASK_FILTER_ALL,
        TASK_FILTER_ALL,
        TaskFilterDateScope.today
      );
      const overdueCriteria = new TaskFilterCriteria(
        TASK_FILTER_ALL,
        TASK_FILTER_ALL,
        TASK_FILTER_ALL,
        TASK_FILTER_ALL,
        TaskFilterDateScope.overdue
      );
      const next7Criteria = new TaskFilterCriteria(
        TASK_FILTER_ALL,
        TASK_FILTER_ALL,
        TASK_FILTER_ALL,
        TASK_FILTER_ALL,
        TaskFilterDateScope.next7Days
      );
      const noDateCriteria = new TaskFilterCriteria(
        TASK_FILTER_ALL,
        TASK_FILTER_ALL,
        TASK_FILTER_ALL,
        TASK_FILTER_ALL,
        TaskFilterDateScope.noDate
      );

      expect(matchesTaskFilter(spanning, todayCriteria, TODAY)).assertTrue();
      expect(matchesTaskFilter(spanning, overdueCriteria, TODAY)).assertFalse();
      expect(matchesTaskFilter(overdue, overdueCriteria, TODAY)).assertTrue();
      expect(matchesTaskFilter(daySix, next7Criteria, TODAY)).assertTrue();
      expect(matchesTaskFilter(outside, next7Criteria, TODAY)).assertFalse();
      expect(matchesTaskFilter(undated, noDateCriteria, TODAY)).assertTrue();
    });

    it('projectsRepeatOccurrenceBeforeApplyingTodayFilter', 0, () => {
      const recurring = task('daily', '每日复盘', '2026-11-10', 'work');
      recurring.repeatJson = buildRepeatConfig(
        'daily',
        '2026-11-10',
        1,
        [],
        1,
        'never',
        '',
        1
      );
      const criteria = new TaskFilterCriteria(
        TASK_FILTER_ALL,
        'work',
        TASK_FILTER_ALL,
        TASK_FILTER_ALL,
        TaskFilterDateScope.today
      );
      const data = buildFilteredTaskPageViewData(
        [recurring],
        TaskView.todayView(),
        criteria,
        TODAY
      );
      expect(data.current.length).assertEqual(1);
      expect(data.current[0].id).assertEqual(`daily::${TODAY}`);
      expect(data.current[0].repeatInstanceDate).assertEqual(TODAY);
    });

    it('projectsFutureOccurrencesWithoutDoubleExpansion', 0, () => {
      const recurring = task('daily', '每日站会', TODAY, 'work');
      recurring.repeatJson = buildRepeatConfig(
        'daily',
        TODAY,
        1,
        [],
        1,
        'never',
        '',
        1
      );
      const criteria = new TaskFilterCriteria(
        TASK_FILTER_ALL,
        'work',
        TASK_FILTER_ALL,
        TASK_FILTER_ALL,
        TaskFilterDateScope.next7Days
      );
      const data = buildFilteredTaskPageViewData(
        [recurring],
        TaskView.upcomingView(),
        criteria,
        TODAY
      );
      expect(data.futureGroups.length).assertEqual(0);
      expect(data.current.length).assertEqual(6);
      expect(data.current[0].scheduleDate).assertEqual('2026-11-18');
      expect(data.current[5].scheduleDate).assertEqual('2026-11-23');
    });

    it('appliesCompletedOverrideAfterRepeatProjection', 0, () => {
      const recurring = task('daily', '每日站会', TODAY, 'work');
      recurring.repeatJson = buildRepeatConfig(
        'daily',
        TODAY,
        1,
        [],
        1,
        'never',
        '',
        1
      );
      const completedTomorrow = withRepeatInstanceCompleted(
        recurring,
        '2026-11-18',
        true,
        2000
      );
      const activeOnly = new TaskFilterCriteria(
        TASK_FILTER_ALL,
        TASK_FILTER_ALL,
        TASK_FILTER_ALL,
        TASK_FILTER_ALL,
        TaskFilterDateScope.all,
        false
      );
      const data = buildFilteredTaskPageViewData(
        [completedTomorrow],
        TaskView.upcomingView(),
        activeOnly,
        TODAY
      );
      expect(data.current.length).assertEqual(6);
      expect(data.current[0].scheduleDate).assertEqual('2026-11-19');
      expect(data.futureGroups.length).assertEqual(0);
      expect(data.completed.length).assertEqual(0);
    });

    it('roundTripsCriteriaAndToleratesInvalidJson', 0, () => {
      const criteria = new TaskFilterCriteria(
        'project-work',
        'work',
        'tag-a',
        TaskPriority.high,
        TaskFilterDateScope.next7Days,
        true
      );
      const encoded = encodeFilterCriteria(criteria);
      expect(encoded.indexOf('"projectId":"project-work"') >= 0).assertTrue();
      const decoded = decodeFilterCriteria(encoded);
      expect(filterCriteriaEquals(criteria, decoded)).assertTrue();

      const fallback = decodeFilterCriteria('{broken json');
      expect(fallback.isDefault()).assertTrue();
      const legacy = decodeFilterCriteria(
        '{"projectId":"全部","priority":"全部","dateScope":"Today"}'
      );
      expect(legacy.projectId).assertEqual(TASK_FILTER_ALL);
      expect(legacy.priority).assertEqual(TASK_FILTER_ALL);
      expect(legacy.dateScope).assertEqual(TaskFilterDateScope.today);
    });

    it('roundTripsPersistedActiveFilterState', 0, () => {
      const criteria = new TaskFilterCriteria(
        'project-work',
        TASK_FILTER_ALL,
        TASK_FILTER_ALL,
        TaskPriority.medium,
        TaskFilterDateScope.next7Days,
        false
      );
      const state = decodeTaskFilterState(encodeTaskFilterState('filter-a', criteria));
      expect(state.activeFilterId).assertEqual('filter-a');
      expect(filterCriteriaEquals(state.criteria, criteria)).assertTrue();
      expect(decodeTaskFilterState('not-json').activeFilterId).assertEqual('');
    });

    it('validatesNamesAndFallsBackDanglingMetadata', 0, () => {
      expect(isValidFilterName(' 本周重点 ')).assertTrue();
      expect(isValidFilterName('   ')).assertFalse();
      expect(isValidFilterName('a'.repeat(41))).assertFalse();
      const criteria = new TaskFilterCriteria(
        'deleted-project',
        'deleted-category',
        'deleted-tag',
        'invalid-priority',
        'invalid-date',
        true
      );
      const sanitized = sanitizeFilterCriteria(
        criteria,
        [new TaskProject('inbox', '收集箱')],
        [new TaskCategory('life', '生活', '#4FAF91', '☘️')],
        [new TaskTag('tag-a', 'inbox', '稍后')]
      );
      expect(sanitized.projectId).assertEqual(TASK_FILTER_ALL);
      expect(sanitized.categoryId).assertEqual(TASK_FILTER_ALL);
      expect(sanitized.tagId).assertEqual(TASK_FILTER_ALL);
      expect(sanitized.priority).assertEqual(TASK_FILTER_ALL);
      expect(sanitized.dateScope).assertEqual(TaskFilterDateScope.all);
      expect(sanitized.includeCompleted).assertTrue();
    });

    it('keepsNewestTombstoneWhenMergingFilters', 0, () => {
      const old = new SavedTaskFilter(
        'filter-a',
        '旧名字',
        new TaskFilterCriteria(),
        1,
        100,
        false
      );
      const updated = new SavedTaskFilter(
        'filter-a',
        '新名字',
        new TaskFilterCriteria('project-work'),
        2,
        200,
        false
      );
      const deleted = new SavedTaskFilter(
        'filter-a',
        '新名字',
        updated.criteria,
        3,
        300,
        true
      );
      let merged = mergeSavedFilters([old], [updated]);
      expect(merged.length).assertEqual(1);
      expect(merged[0].name).assertEqual('新名字');
      merged = mergeSavedFilters(merged, [deleted]);
      expect(merged[0].deleted).assertTrue();
      expect(merged[0].version).assertEqual(3);
    });

    it('summarizesResolvedCriteriaWithoutDanglingIds', 0, () => {
      const projects = [new TaskProject('project-work', '工作')];
      const categories = [new TaskCategory('work', '工作分类', '#4D6EF5', '💼')];
      const tags = [new TaskTag('tag-a', 'project-work', '会议')];
      const criteria = new TaskFilterCriteria(
        'project-work',
        'work',
        'tag-a',
        TaskPriority.high,
        TaskFilterDateScope.today,
        true
      );
      const summary = filterCriteriaSummary(criteria, projects, categories, tags);
      expect(summary.indexOf('工作') >= 0).assertTrue();
      expect(summary.indexOf('工作分类') >= 0).assertTrue();
      expect(summary.indexOf('#会议') >= 0).assertTrue();
      expect(summary.indexOf('高优先级') >= 0).assertTrue();
      expect(summary.indexOf('今天') >= 0).assertTrue();
      expect(summary.indexOf('含已完成') >= 0).assertTrue();
    });

    it('scopesInboxCriteriaForFilterRailAndSummary', 0, () => {
      const projects = [
        new TaskProject('inbox', '收集箱'),
        new TaskProject('project-work', '工作')
      ];
      const categories = [new TaskCategory('work', '工作分类', '#4D6EF5', '💼')];
      const tags = [new TaskTag('tag-a', 'project-work', '会议')];
      const inbox = criteriaForTaskView(new TaskFilterCriteria(), TaskView.inboxView());
      expect(inbox.projectId).assertEqual('inbox');
      expect(inbox.isDefault()).assertFalse();
      expect(filterCriteriaSummary(inbox, projects, categories, tags)).assertEqual('收集箱');

      const category = new TaskFilterCriteria(TASK_FILTER_ALL, 'work');
      const scoped = criteriaForTaskView(category, TaskView.inboxView());
      expect(scoped.categoryId).assertEqual('work');
      expect(filterCriteriaSummary(scoped, projects, categories, tags).indexOf('收集箱') >= 0).assertTrue();

      const all = criteriaForTaskView(new TaskFilterCriteria(), TaskView.allView());
      expect(all.isDefault()).assertTrue();
    });

    it('searchesOnlyCurrentViewFilterAndDescription', 0, () => {
      const current = task('current', '整理发布说明', TODAY, 'work');
      current.note = '检查桌面端菜单';
      const otherCategory = task('category', '整理发布说明', TODAY, 'life');
      otherCategory.note = '检查桌面端菜单';
      const tomorrow = task('tomorrow', '整理发布说明', '2026-11-18', 'work');
      tomorrow.note = '检查桌面端菜单';
      const completed = task('completed', '整理发布说明', TODAY, 'work');
      completed.note = '检查桌面端菜单';
      completed.completed = true;
      const criteria = new TaskFilterCriteria(
        TASK_FILTER_ALL,
        'work',
        TASK_FILTER_ALL,
        TASK_FILTER_ALL,
        TaskFilterDateScope.today,
        true
      );

      const scoped = searchTasksForView(
        [current, otherCategory, tomorrow, completed],
        TaskView.todayView(),
        criteria,
        CompletedTasksMode.show,
        '桌面端',
        TODAY
      );
      expect(scoped.length).assertEqual(2);
      expect(scoped.some((item: Task) => item.id === 'current')).assertTrue();
      expect(scoped.some((item: Task) => item.id === 'completed')).assertTrue();

      const hiddenCompleted = searchTasksForView(
        [current, completed],
        TaskView.todayView(),
        criteria,
        CompletedTasksMode.hide,
        '',
        TODAY
      );
      expect(hiddenCompleted.length).assertEqual(1);
      expect(hiddenCompleted[0].id).assertEqual('current');
    });
  });
}

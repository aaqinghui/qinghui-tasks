import { describe, expect, it } from '@ohos/hypium';
import { buildCalendarDayPanelRows, CalendarDayPanelRow } from '../main/ets/data/CalendarDayPanelRows';
import { ExternalCalendarEvent } from '../main/ets/data/ExternalCalendarModels';
import { Task, TaskPriority } from '../main/ets/data/TaskModels';
import {
  buildCalendarMonth,
  buildMatrixBoard,
  buildMonthGridDates,
  CalendarCellData,
  CalendarMonthData,
  calendarMonthForPage,
  calendarMonthPageIndex,
  calendarMonthTasksOnDate,
  CalendarMonthProjectionCache,
  filterMatrixTasksByCategories,
  matrixQuadrant,
  projectMatrixOccurrences,
  searchMatrixTasks,
  shiftSelectedDateMonth,
  shiftMonth
} from '../main/ets/data/CalendarMatrixLogic';
import { buildRepeatConfig } from '../main/ets/data/RepeatProjection';

function calendarCell(month: CalendarMonthData, date: string): CalendarCellData {
  for (let weekIndex = 0; weekIndex < month.weeks.length; weekIndex += 1) {
    const cells = month.weeks[weekIndex].cells;
    for (let cellIndex = 0; cellIndex < cells.length; cellIndex += 1) {
      if (cells[cellIndex].date === date) {
        return cells[cellIndex];
      }
    }
  }
  throw new Error(`Missing calendar cell ${date}`);
}

function task(
  id: string,
  title: string,
  date: string,
  priority: string = TaskPriority.none,
  categoryId: string = 'life'
): Task {
  const item = new Task(id, title, '', 'inbox', categoryId, date, '', priority);
  item.updatedAt = 1000;
  return item;
}

export default function calendarMatrixTest() {
  describe('CalendarMatrix', () => {
    it('keeps the next occurrence of a completed long interval series', 0, () => {
      for (const years of [2, 12, 99]) {
        const series = task('long', '年度任务', '2026-11-15');
        series.repeatJson = '{"enabled":true,"type":"yearly","interval":' + years +
          ',"instances":{"2026-11-15":{"completed":true}}}';
        const displayed = projectMatrixOccurrences([series], '2026-11-15');
        expect(displayed.length).assertEqual(1);
        expect(displayed[0].scheduleDate).assertEqual((2026 + years).toString() + '-11-15');
      }
    });

    it('keeps a real moved occurrence when the series starts beyond the matrix window', 0, () => {
      const series = task('far-yearly', '年度任务', '2028-02-14', TaskPriority.high);
      series.repeatJson = '{"enabled":true,"type":"yearly","endType":"count","endCount":1,' +
        '"instances":{"2028-02-14":{"date":"2028-02-17","title":"更新标题"}}}';
      const displayed = projectMatrixOccurrences([series], '2026-11-15');
      expect(displayed.length).assertEqual(1);
      expect(displayed[0].repeatInstanceDate).assertEqual('2028-02-14');
      expect(displayed[0].scheduleDate).assertEqual('2028-02-17');
      expect(displayed[0].title).assertEqual('更新标题');
      expect(matrixQuadrant(displayed[0], '2026-11-15')).assertEqual('importantNotUrgent');
    });

    it('keeps active, external and completed rows ordered in the selected day', 0, () => {
      const first = task('task', '待完成', '2026-11-19');
      const done = task('done', '已完成', '2026-11-19');
      done.completed = true;
      const event = new ExternalCalendarEvent();
      event.id = 'external';
      event.subscriptionId = 'work';
      const next = new ExternalCalendarEvent();
      next.id = event.id;
      next.subscriptionId = 'home';

      const collapsed = buildCalendarDayPanelRows('2026-11-19', [first], [event, next], [done], false);
      expect(collapsed.length).assertEqual(4);
      expect(collapsed[0].task?.id).assertEqual(first.id);
      expect(collapsed[1].externalEvent?.subscriptionId).assertEqual(event.subscriptionId);
      expect(collapsed[1].showDivider).assertTrue();
      expect(collapsed[2].externalEvent?.subscriptionId).assertEqual(next.subscriptionId);
      expect(collapsed[2].showDivider).assertFalse();
      expect(collapsed[1].key === collapsed[2].key).assertFalse();
      expect(collapsed[3].key).assertEqual('completed-header-2026-11-19');
      const expanded = buildCalendarDayPanelRows('2026-11-19', [first], [event, next], [done], true);
      expect(expanded.slice(0, 4).map((row: CalendarDayPanelRow) => row.key).join('|'))
        .assertEqual(collapsed.map((row: CalendarDayPanelRow) => row.key).join('|'));
      expect(expanded[4].task?.id).assertEqual(done.id);
      expect(buildCalendarDayPanelRows('2026-11-19', [], [], [], true).length).assertEqual(0);
    });

    it('keeps the same day row key through task edits and completion', 0, () => {
      const initial = task('series', '原标题', '2026-11-19');
      initial.repeatInstanceDate = '2026-11-18';
      const edited = task(initial.id, '新标题', initial.scheduleDate);
      edited.repeatInstanceDate = initial.repeatInstanceDate;
      edited.updatedAt += 1;
      edited.completed = true;

      const before = buildCalendarDayPanelRows('2026-11-19', [initial], [], [], false)[0];
      const after = buildCalendarDayPanelRows('2026-11-19', [], [], [edited], true)[1];
      expect(before.key).assertEqual(after.key);
      expect(after.task?.title).assertEqual('新标题');
      expect(buildCalendarDayPanelRows('2026-11-20', [initial], [], [], false)[0].key === before.key).assertFalse();
      edited.repeatInstanceDate = '2026-11-19';
      expect(buildCalendarDayPanelRows('2026-11-19', [edited], [], [], false)[0].key === before.key).assertFalse();
    });

    it('buildsMondayFirstMonthGrid', 0, () => {
      const dates = buildMonthGridDates('2026-11');
      expect(dates.length).assertEqual(42);
      expect(dates[0]).assertEqual('2026-10-26');
      expect(dates[41]).assertEqual('2026-12-06');
      expect(shiftMonth('2026-01', -1)).assertEqual('2025-12');
      expect(shiftMonth('2026-12', 1)).assertEqual('2027-01');
      expect(shiftSelectedDateMonth('2026-01-31', 1)).assertEqual('2026-02-28');
      expect(shiftSelectedDateMonth('2026-03-31', 1)).assertEqual('2026-04-30');
    });

    it('retains absolute monthly pages and shares their date projections', 0, () => {
      const october = calendarMonthPageIndex('2026-10');
      expect(calendarMonthForPage(october - 1)).assertEqual('2026-09');
      expect(calendarMonthForPage(october + 1)).assertEqual('2026-11');
      expect(calendarMonthForPage(october + 3)).assertEqual('2027-01');

      const tasks = [task('one', '月末任务', '2026-10-31')];
      const cache = new CalendarMonthProjectionCache();
      const previous = cache.get(tasks, '2026-09', '2026-11-17');
      const current = cache.get(tasks, '2026-10', '2026-11-17');
      const next = cache.get(tasks, '2026-11', '2026-11-17');
      expect(previous.weeks.length).assertEqual(5);
      expect(current.weeks.length).assertEqual(5);
      expect(next.weeks.length).assertEqual(6);
      expect(calendarMonthTasksOnDate(current, '2026-10-30').length).assertEqual(0);
      expect(calendarMonthTasksOnDate(current, '2026-10-31')[0].id).assertEqual('one');
      expect(cache.get(tasks, '2026-10', '2026-11-17') === current).assertTrue();
      expect(cache.get([], '2026-10', '2026-11-17').totalTasks).assertEqual(0);
    });

    it('refreshes a month projection when the task revision changes', 0, () => {
      const tasks = [task('one', '已有任务', '2026-11-17')];
      const cache = new CalendarMonthProjectionCache();
      const first = cache.get(tasks, '2026-11', '2026-11-17', false, 1);
      expect(calendarMonthTasksOnDate(first, '2026-11-17').length).assertEqual(1);
      tasks.push(task('two', '同步新增', '2026-11-17'));
      const second = cache.get(tasks, '2026-11', '2026-11-17', false, 2);
      expect(calendarMonthTasksOnDate(second, '2026-11-17').length).assertEqual(2);
    });

    it('refreshes month annotations when calendar display options change', 0, () => {
      const tasks: Task[] = [];
      const cache = new CalendarMonthProjectionCache();
      const plain = cache.get(tasks, '2026-10', '2026-11-17');
      expect(calendarCell(plain, '2026-10-01').lunarText).assertEqual('');

      const lunar = cache.get(tasks, '2026-10', '2026-11-17', false, 0, true, false, false);
      const lunarCell = calendarCell(lunar, '2026-10-01');
      expect(lunarCell.lunarText.length > 0).assertTrue();
      expect(lunarCell.dayBadge).assertEqual('');

      const holidays = cache.get(tasks, '2026-10', '2026-11-17', false, 0, false, true, false);
      const nationalDay = calendarCell(holidays, '2026-10-01');
      expect(nationalDay.lunarText).assertEqual('国庆节');
      expect(nationalDay.holidayName).assertEqual('国庆节');
      expect(nationalDay.dayBadge).assertEqual('休');
      expect(calendarCell(holidays, '2026-10-10').dayBadge).assertEqual('班');

      const observanceOff = buildCalendarMonth([], '2026-12', '', '2026-12-01', false, false, true, false);
      const observanceOn = buildCalendarMonth([], '2026-12', '', '2026-12-01', false, false, true, true);
      expect(calendarCell(observanceOff, '2026-12-13').holidayName).assertEqual('');
      expect(calendarCell(observanceOn, '2026-12-13').holidayName).assertEqual('国家公祭日');

      expect(cache.get(tasks, '2026-10', '2026-11-17') === plain).assertFalse();
    });

    it('projectsRepeatedTasksAcrossMonthGrid', 0, () => {
      const series = task('repeat', '每两周周一', '2026-11-02', TaskPriority.high);
      series.repeatJson = buildRepeatConfig(
        'weekly',
        '2026-11-02',
        2,
        [1],
        1,
        'never',
        '',
        1
      );
      const october = buildCalendarMonth([series], '2026-10', '2026-10-26', '2026-11-17');
      const november = buildCalendarMonth([series], '2026-11', '2026-11-17', '2026-11-17');
      const december = buildCalendarMonth([series], '2026-12', '2026-12-01', '2026-11-17');
      expect(october.totalTasks).assertEqual(0);
      expect(november.totalTasks).assertEqual(3);
      expect(december.totalTasks).assertEqual(2);
      const cell = november.weeks[0].cells[6];
      expect(cell.date).assertEqual('2026-11-01');
      const selected = buildCalendarMonth(
        [series],
        '2026-11',
        '2026-11-16',
        '2026-11-17'
      );
      expect(selected.selectedTasks.length).assertEqual(1);
      expect(selected.selectedTasks[0].title).assertEqual('每两周周一');
    });

    it('classifiesMatrixQuadrants', 0, () => {
      const urgentImportant = task('one', '高优先级今天', '2026-11-17', TaskPriority.high);
      const plannedImportant = task('two', '中优先级下周', '2026-11-25', TaskPriority.medium);
      const urgentOnly = task('three', '低优先级明天', '2026-11-18', TaskPriority.low);
      const later = task('four', '无优先级下月', '2026-12-20', TaskPriority.none);
      expect(matrixQuadrant(urgentImportant, '2026-11-17')).assertEqual('importantUrgent');
      expect(matrixQuadrant(plannedImportant, '2026-11-17')).assertEqual('importantNotUrgent');
      expect(matrixQuadrant(urgentOnly, '2026-11-17')).assertEqual('notImportantUrgent');
      expect(matrixQuadrant(later, '2026-11-17')).assertEqual('notImportantNotUrgent');
    });

    it('filtersCompletedAndCategoryFromMatrix', 0, () => {
      const work = task('work', '工作任务', '2026-11-17', TaskPriority.high, 'work');
      const life = task('life', '生活任务', '2026-11-18', TaskPriority.low, 'life');
      const done = task('done', '已完成', '2026-11-17', TaskPriority.high, 'work');
      done.completed = true;
      const all = buildMatrixBoard([work, life, done], '2026-11-17');
      const workOnly = buildMatrixBoard([work, life, done], '2026-11-17', 'work');
      expect(all.totalTasks).assertEqual(2);
      expect(workOnly.totalTasks).assertEqual(1);
      expect(workOnly.groups[0].tasks[0].id).assertEqual('work');
    });

    it('groupsUnscheduledAndLowPriorityTasks', 0, () => {
      const urgentOne = task('urgent-one', '临时一', '2026-11-17');
      const urgentTwo = task('urgent-two', '临时二', '2026-11-17');
      const unscheduled = task('unscheduled', '稍后处理', '');
      const board = buildMatrixBoard([urgentOne, urgentTwo, unscheduled], '2026-11-17');
      expect(board.groups[2].tasks.length).assertEqual(2);
      expect(board.groups[3].tasks.length).assertEqual(1);
      expect(board.totalTasks).assertEqual(3);
    });

    it('filtersMatrixTasksByMultipleCategoryIds', 0, () => {
      const work = task('work', '工作', '2026-11-17', TaskPriority.high, 'work');
      const study = task('study', '学习', '2026-11-18', TaskPriority.medium, 'study');
      const life = task('life', '生活', '2026-11-19', TaskPriority.low, 'life');
      expect(filterMatrixTasksByCategories([work, study, life], []).length)
        .assertEqual(3);
      expect(filterMatrixTasksByCategories([work, study, life], ['work', 'study']).length)
        .assertEqual(2);
      expect(filterMatrixTasksByCategories([work, study, life], ['life'])[0].id)
        .assertEqual('life');
    });

    it('keepsMatrixSearchInsideSelectedCategories', 0, () => {
      const work = task('work', '项目复盘', '2026-11-17', TaskPriority.high, 'work');
      const study = task('study', '项目阅读', '2026-11-18', TaskPriority.medium, 'study');
      const life = task('life', '项目采购', '2026-11-19', TaskPriority.low, 'life');
      const scoped = searchMatrixTasks([work, study, life], ['work', 'study'], '项目');
      expect(scoped.length).assertEqual(2);
      expect(scoped[0].categoryId).assertEqual('work');
      expect(scoped[1].categoryId).assertEqual('study');
      expect(searchMatrixTasks([work, study, life], ['life'], '复盘').length)
        .assertEqual(0);
    });
  });
}

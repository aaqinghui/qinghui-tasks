import { describe, expect, it } from '@ohos/hypium';
import { CalendarMonthProjectionCache, calendarMonthTasksOnDate } from '../main/ets/data/CalendarMatrixLogic';
import { buildRepeatConfig, withRepeatInstanceCompleted } from '../main/ets/data/RepeatProjection';
import { ExternalCalendarEvent } from '../main/ets/data/ExternalCalendarModels';
import { Task } from '../main/ets/data/TaskModels';
import {
  buildCalendarAgenda,
  buildCalendarListData,
  buildCalendarListGroups,
  buildCalendarYear,
  CalendarViewMode,
  calendarMonthCellEntries,
  calendarHeaderPendingCount,
  calendarMonthTaskTitle,
  calendarPageSubtitle,
  calendarPageTitle,
  calendarViewMenuModes,
  calendarRangeDates,
  calendarRangeLabel,
  clockFromMinutes,
  filterCalendarTasksByQuery,
  parseClockMinutes,
  shiftCalendarViewDate,
  weekStart
} from '../main/ets/data/CalendarViewLogic';
import { qhWithAlpha } from '../main/ets/theme/QinghuiTheme';

function task(
  id: string,
  title: string,
  date: string,
  time: string = '',
  endDate: string = '',
  endTime: string = '',
  categoryId: string = 'work'
): Task {
  const item = new Task(id, title, '', 'inbox', categoryId, date, time);
  item.endDate = endDate;
  item.endTime = endTime;
  item.updatedAt = 1000;
  return item;
}

export default function calendarViewLogicTest() {
  describe('CalendarViewLogic', () => {
    it('starts a week on the ISO Monday across month and year boundaries', 0, () => {
      const dates = calendarRangeDates('2026-11-30', CalendarViewMode.week);
      expect(dates[0]).assertEqual('2026-11-30');
      expect(dates[6]).assertEqual('2026-12-06');
      expect(weekStart('2027-01-01')).assertEqual('2026-12-28');
    });
    it('filters completed occurrences consistently in month, timeline and week list', 0, () => {
      const series = task('series', '重复任务', '2026-11-23', '09:00');
      series.repeatJson = buildRepeatConfig('daily', '2026-11-23', 1, [], 1, 'never', '', 1);
      const tasks = [withRepeatInstanceCompleted(series, '2026-11-25', true, 1)];
      const cache = new CalendarMonthProjectionCache();
      const shown = cache.get(tasks, '2026-11', '2026-11-25');
      const hidden = cache.get(tasks, '2026-11', '2026-11-25', true);
      expect(calendarMonthTasksOnDate(shown, '2026-11-25')[0].completed).assertTrue();
      expect(calendarMonthTasksOnDate(hidden, '2026-11-25').length).assertEqual(0);
      expect(calendarMonthTasksOnDate(hidden, '2026-11-26').length).assertEqual(1);
      const dates = calendarRangeDates('2026-11-25', CalendarViewMode.week);
      expect(buildCalendarAgenda(tasks, dates, '2026-11-25', 'all', true).days[2].timedTasks.length).assertEqual(0);
      expect(buildCalendarAgenda(tasks, dates, '2026-11-25', 'all', true).days[3].timedTasks.length).assertEqual(1);
      expect(buildCalendarListData(tasks, dates[0], dates[6]).completed.length).assertEqual(1);
      expect(buildCalendarListData(tasks, dates[0], dates[6], 'all', true).completed.length).assertEqual(0);
    });
    it('shiftsEachViewByOnePage', 0, () => {
      expect(shiftCalendarViewDate('2026-11-17', CalendarViewMode.list, 1))
        .assertEqual('2026-11-18');
      expect(shiftCalendarViewDate('2026-11-17', CalendarViewMode.day, 1))
        .assertEqual('2026-11-18');
      expect(shiftCalendarViewDate('2026-11-17', CalendarViewMode.threeDay, 1))
        .assertEqual('2026-11-20');
      expect(shiftCalendarViewDate('2026-11-17', CalendarViewMode.week, 1))
        .assertEqual('2026-11-24');
      expect(shiftCalendarViewDate('2026-11-17', CalendarViewMode.month, 1))
        .assertEqual('2026-12-17');
      expect(shiftCalendarViewDate('2026-11-17', CalendarViewMode.year, 1))
        .assertEqual('2027-11-17');
    });

    it('buildsMondayFirstWeekAndRangeLabels', 0, () => {
      expect(weekStart('2026-11-17')).assertEqual('2026-11-16');
      const dates = calendarRangeDates('2026-11-17', CalendarViewMode.week);
      expect(dates.length).assertEqual(7);
      expect(dates[0]).assertEqual('2026-11-16');
      expect(dates[6]).assertEqual('2026-11-22');
      expect(calendarRangeLabel(dates)).assertEqual('11月16日–22日');
      const listDates = calendarRangeDates('2026-11-18', CalendarViewMode.list);
      expect(listDates.length).assertEqual(7);
      expect(listDates[0]).assertEqual('2026-11-18');
      expect(listDates[6]).assertEqual('2026-11-24');
    });

    it('formatsPageTitlesForAllCalendarModes', 0, () => {
      expect(calendarPageTitle('2026-11-17', CalendarViewMode.list))
        .assertEqual('11月17日 起');
      expect(calendarPageTitle('2026-11-17', CalendarViewMode.day))
        .assertEqual('11月17日 星期二');
      expect(calendarPageTitle('2026-11-17', CalendarViewMode.day, true))
        .assertEqual('11月17日');
      expect(calendarPageTitle('2026-11-17', CalendarViewMode.threeDay))
        .assertEqual('11月17日 · 三日');
      expect(calendarPageTitle('2026-11-17', CalendarViewMode.week))
        .assertEqual('11月16日 – 11月22日');
      expect(calendarPageTitle('2026-11-17', CalendarViewMode.month))
        .assertEqual('2026年11月');
      expect(calendarPageTitle('2026-11-17', CalendarViewMode.month, true))
        .assertEqual('2026.11');
      expect(calendarPageTitle('2026-11-17', CalendarViewMode.year))
        .assertEqual('2026年');
    });

    it('usesSharedDisplaySubmenuOrderAndThreeDayLabel', 0, () => {
      expect(calendarViewMenuModes().join(','))
        .assertEqual('list,year,month,week,threeDay,day');
      expect(CalendarViewMode.label(CalendarViewMode.threeDay)).assertEqual('3日');
      expect(calendarPageSubtitle(CalendarViewMode.threeDay, 2))
        .assertEqual('3日视图 · 2 项待完成');
    });

    it('formatsPageSubtitlesAndClampsPendingCount', 0, () => {
      expect(calendarPageSubtitle(CalendarViewMode.week, 4))
        .assertEqual('周视图 · 4 项待完成');
      expect(calendarPageSubtitle(CalendarViewMode.week, -3, true))
        .assertEqual('周视图 · 0 项');
      expect(calendarPageSubtitle(CalendarViewMode.month, 2.9, true))
        .assertEqual('月视图 · 2 项');
    });

    it('countsHeaderTasksByAndroidVisibleRange', 0, () => {
      const overdue = task('overdue', '逾期任务', '2026-11-17');
      const first = task('first', '今天第一项', '2026-11-18', '15:00');
      const second = task('second', '今天第二项', '2026-11-18', '18:00');
      const completed = task('completed', '已完成', '2026-11-18');
      completed.completed = true;
      const nextWeek = task('next', '下周任务', '2026-11-24');
      const tasks = [overdue, first, second, completed, nextWeek];
      expect(calendarHeaderPendingCount(tasks, CalendarViewMode.month, '2026-11-18'))
        .assertEqual(2);
      expect(calendarHeaderPendingCount(tasks, CalendarViewMode.week, '2026-11-18'))
        .assertEqual(3);
      expect(calendarHeaderPendingCount(tasks, CalendarViewMode.list, '2026-11-18'))
        .assertEqual(3);
      expect(calendarHeaderPendingCount(tasks, CalendarViewMode.year, '2026-11-18'))
        .assertEqual(2);
    });

    it('countsReadOnlyCalendarEventsOnceInVisibleHeaderRanges', 0, () => {
      const first = task('first', '今天第一项', '2026-11-18', '15:00');
      const external = new ExternalCalendarEvent();
      external.subscriptionId = 'sub';
      external.calendarId = 'cal';
      external.id = 'external-18';
      external.startDate = '2026-11-18';
      external.endDate = '2026-11-18';
      external.startTime = '10:00';
      const duplicate = new ExternalCalendarEvent();
      duplicate.subscriptionId = external.subscriptionId;
      duplicate.calendarId = external.calendarId;
      duplicate.id = external.id;
      duplicate.startDate = external.startDate;
      duplicate.endDate = external.endDate;
      duplicate.startTime = external.startTime;
      const next = new ExternalCalendarEvent();
      next.subscriptionId = 'sub';
      next.calendarId = 'cal';
      next.id = 'external-19';
      next.startDate = '2026-11-19';
      next.endDate = '2026-11-19';
      const events = [external, duplicate, next];

      expect(calendarHeaderPendingCount(
        [first], CalendarViewMode.day, '2026-11-18', 'all', events
      )).assertEqual(2);
      expect(calendarHeaderPendingCount(
        [first], CalendarViewMode.week, '2026-11-18', 'all', events
      )).assertEqual(3);
      expect(calendarHeaderPendingCount(
        [first], CalendarViewMode.list, '2026-11-18', 'all', events
      )).assertEqual(3);
    });

    it('limitsMonthTitles', 0, () => {
      expect(calendarMonthTaskTitle('整理本周项目计划书', 8))
        .assertEqual('整理本周项目计划');
      expect(calendarMonthTaskTitle('  预约牙科复诊  ', 8))
        .assertEqual('预约牙科复诊');
      expect(calendarMonthTaskTitle('整理本周项目计划书', 10))
        .assertEqual('整理本周项目计划');
    });

    it('ordersMonthCellTasksAndExternalEventsTogether', 0, () => {
      const laterTask = task('later', 'B 任务', '2026-11-18');
      laterTask.scheduleTime = '10:00';
      const earlierExternal = new ExternalCalendarEvent(
        'external-a', 'sub', 'cal', '工作', '#336699', 'uid-a', 'A 日程', '', '',
        '2026-11-18', '2026-11-18', '09:00', '10:00'
      );
      const entries = calendarMonthCellEntries([laterTask], [earlierExternal]);
      expect(entries.length).assertEqual(2);
      expect(entries[0].external === undefined).assertFalse();
      if (entries[0].external !== undefined) {
        expect(entries[0].external.id).assertEqual('external-a');
      }
      expect(entries[1].task === undefined).assertFalse();
      if (entries[1].task !== undefined) {
        expect(entries[1].task.id).assertEqual('later');
      }
    });

    it('filtersCalendarTasksByTitleAndNote', 0, () => {
      const release = task('release', '鸿蒙发布检查', '2026-11-17');
      release.note = '确认 HAP 签名';
      const personal = task('personal', '预约复诊', '2026-11-17');
      personal.note = '带上报告';
      const tasks = [release, personal];
      expect(filterCalendarTasksByQuery(tasks, '').length).assertEqual(2);
      const titleMatch = filterCalendarTasksByQuery(tasks, '  发布 ');
      expect(titleMatch.length).assertEqual(1);
      expect(titleMatch[0].id).assertEqual('release');
      const noteMatch = filterCalendarTasksByQuery(tasks, 'hap');
      expect(noteMatch.length).assertEqual(1);
      expect(noteMatch[0].id).assertEqual('release');
      const personalMatch = filterCalendarTasksByQuery(tasks, '报告');
      expect(personalMatch.length).assertEqual(1);
      expect(personalMatch[0].id).assertEqual('personal');
    });

    it('parsesAndFormatsClockMinutes', 0, () => {
      expect(parseClockMinutes('09:45')).assertEqual(585);
      expect(parseClockMinutes('24:00')).assertEqual(-1);
      expect(clockFromMinutes(585)).assertEqual('09:45');
      expect(clockFromMinutes(1440)).assertEqual('23:59');
    });

    it('formatsArgbTintForHarmonyColors', 0, () => {
      expect(qhWithAlpha('#E26966', '18')).assertEqual('#18E26966');
      expect(qhWithAlpha('transparent', '18')).assertEqual('transparent');
    });

    it('placesTimedAndAllDayTasksInAgenda', 0, () => {
      const timed = task('timed', '评审', '2026-11-17', '15:00', '', '16:30');
      const untimed = task('all', '提交材料', '2026-11-17');
      const crossDay = task('cross', '出差', '2026-11-16', '20:00', '2026-11-18', '10:00');
      const data = buildCalendarAgenda(
        [timed, untimed, crossDay],
        ['2026-11-16', '2026-11-17', '2026-11-18'],
        '2026-11-17'
      );
      expect(data.days.length).assertEqual(3);
      expect(data.days[0].allDayTasks.length).assertEqual(1);
      expect(data.days[1].allDayTasks.length).assertEqual(2);
      expect(data.days[1].timedTasks.length).assertEqual(1);
      expect(data.days[1].timedTasks[0].startMinutes).assertEqual(900);
      expect(data.days[1].timedTasks[0].endMinutes).assertEqual(990);
      expect(data.days[1].isToday).assertTrue();
    });

    it('groupsListByDateAndFiltersCategory', 0, () => {
      const work = task('work', '周报', '2026-11-17', '18:00');
      const life = task('life', '复诊', '2026-11-17', '11:00', '', '', 'life');
      const crossDay = task('cross', '出差', '2026-11-16', '', '2026-11-18');
      const groups = buildCalendarListGroups([work, life, crossDay], '2026-11', 'all');
      expect(groups.length).assertEqual(3);
      expect(groups[0].date).assertEqual('2026-11-16');
      expect(groups[1].date).assertEqual('2026-11-17');
      expect(groups[1].tasks.length).assertEqual(3);
      const workOnly = buildCalendarListGroups([work, life], '2026-11', 'work');
      expect(workOnly.length).assertEqual(1);
      expect(workOnly[0].tasks[0].title).assertEqual('周报');
    });

    it('buildsSevenDayListFromSelectedDateAndSeparatesCompleted', 0, () => {
      const before = task('before', '范围外', '2026-11-17');
      const crossDay = task('cross', '出差', '2026-11-17', '20:00', '2026-11-19', '10:00');
      const selectedDay = task('selected', '周报', '2026-11-18', '18:00');
      const lastDay = task('last', '复盘', '2026-11-24', '09:00');
      const outside = task('outside', '下个范围', '2026-11-25');
      const completed = task('completed', '已完成', '2026-11-20', '10:00');
      completed.completed = true;
      const data = buildCalendarListData(
        [before, crossDay, selectedDay, lastDay, outside, completed],
        '2026-11-18',
        '2026-11-24'
      );
      expect(data.groups.length).assertEqual(2);
      expect(data.groups[0].date).assertEqual('2026-11-18');
      expect(data.groups[0].tasks[0].title).assertEqual('周报');
      expect(data.groups[0].tasks[1].title).assertEqual('出差');
      expect(data.groups[1].date).assertEqual('2026-11-24');
      expect(data.completed.length).assertEqual(1);
      expect(data.completed[0].title).assertEqual('已完成');
      expect(data.taskDates.indexOf('2026-11-17')).assertEqual(-1);
      expect(data.taskDates.indexOf('2026-11-19') >= 0).assertTrue();
      expect(data.taskDates.indexOf('2026-11-24') >= 0).assertTrue();
      expect(data.totalActive).assertEqual(3);
    });

    it('countsAnOccurrenceOncePerMonthAndIncludesReadOnlyEvents', 0, () => {
      const spanning = task('span', '跨日任务', '2026-11-28', '', '2026-12-01');
      const external = new ExternalCalendarEvent();
      external.startDate = '2026-11-29';
      external.endDate = '2026-12-02';
      external.calendarColor = '#336699';
      const year = buildCalendarYear([spanning], 2026, 'all', true, [external]);
      expect(year.months[10].taskCount).assertEqual(2);
      expect(year.months[11].taskCount).assertEqual(2);
      expect(year.months[11].taskDays[1]).assertTrue();
      expect(year.months[11].taskDays[2]).assertFalse();
      expect(year.months[10].taskColors[28]).assertEqual('#336699');
      expect(year.months[11].taskColors[0]).assertEqual('#336699');
      expect(year.months[11].taskColors[1]).assertEqual('#336699');
    });

    it('buildsYearCountsByMonth', 0, () => {
      const november = task('nov', '十一月任务', '2026-11-17');
      const december = task('dec', '十二月任务', '2026-12-01');
      const year = buildCalendarYear([november, december], 2026);
      expect(year.months.length).assertEqual(12);
      expect(year.months[10].taskCount).assertEqual(1);
      expect(year.months[11].taskCount).assertEqual(1);
      expect(year.totalTasks).assertEqual(2);
      expect(year.months[10].taskDays[16]).assertTrue();
      expect(year.months[10].taskDays[15]).assertFalse();
    });
  });
}

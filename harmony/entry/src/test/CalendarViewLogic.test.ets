import { describe, expect, it } from '@ohos/hypium';
import { Task } from '../main/ets/data/TaskModels';
import {
  buildCalendarAgenda,
  buildCalendarListGroups,
  buildCalendarYear,
  CalendarViewMode,
  calendarRangeDates,
  calendarRangeLabel,
  clockFromMinutes,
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
    it('shiftsEachViewByOnePage', 0, () => {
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

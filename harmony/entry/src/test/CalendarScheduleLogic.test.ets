import { describe, expect, it } from '@ohos/hypium';
import {
  calendarScheduleConflicts, ScheduleSlot, scheduleDuration, snapPlanningMinutes, withCalendarSchedule
} from '../main/ets/data/CalendarScheduleLogic';
import { ExternalCalendarEvent } from '../main/ets/data/ExternalCalendarModels';
import {
  repeatOccurrence, RepeatInstanceEditScope, withRepeatInstanceEdits, withRepeatScheduleRestored
} from '../main/ets/data/RepeatProjection';
import { Task } from '../main/ets/data/TaskModels';

export default function calendarScheduleLogicTest() {
  describe('CalendarScheduleLogic', () => {
    it('retains duration across midnight and never shifts a deadline', 0, () => {
      const task = new Task('span', '跨日任务', '', 'inbox', 'life', '2026-11-26', '23:30');
      task.endDate = '2026-11-27';
      task.endTime = '01:45';
      task.deadlineDate = '2026-12-02';
      const duration = scheduleDuration(task);
      expect(duration).assertEqual(135);
      const moved = withCalendarSchedule(task, new ScheduleSlot('2026-11-30', '23:00', duration));
      expect(moved.endDate).assertEqual('2026-12-01');
      expect(moved.endTime).assertEqual('01:15');
      expect(moved.deadlineDate).assertEqual('2026-12-02');
      expect(scheduleDuration(new Task('unscheduled', '未定时'))).assertEqual(30);
      expect(snapPlanningMinutes(563)).assertEqual(570);
    });

    it('uses 30 minutes when the same-day task has only a start clock', 0, () => {
      const timed = new Task('t', '仅开始时间', '', 'inbox', 'life', '2026-11-23', '09:00');
      expect(scheduleDuration(timed)).assertEqual(30);
      const allDay = new Task('span', '仅起止日期', '', 'inbox', 'life', '2026-11-23');
      allDay.endDate = '2026-11-24';
      expect(allDay.allDay).assertTrue();
      const moved = withCalendarSchedule(allDay, new ScheduleSlot('2026-11-25', '09:00', scheduleDuration(allDay)));
      expect(moved.endDate).assertEqual('2026-11-26');
      expect(moved.endTime).assertEqual('09:30');
      expect(moved.allDay).assertFalse();
    });

    it('treats intervals as half-open and names read-only conflicts', 0, () => {
      const task = new Task('next', '待安排');
      const other = new Task('other', '已排期', '', 'inbox', 'life', '2026-11-26', '08:00');
      other.endTime = '09:00';
      const calendar = new ExternalCalendarEvent();
      calendar.id = 'event';
      calendar.title = '订阅会议';
      calendar.startDate = '2026-11-26';
      calendar.endDate = '2026-11-26';
      calendar.startTime = '09:15';
      calendar.endTime = '10:00';
      const result = calendarScheduleConflicts(task, new ScheduleSlot('2026-11-26', '09:00', 30), [other], [calendar]);
      expect(result.length).assertEqual(1);
      expect(result[0].includes('订阅会议')).assertTrue();
    });

    it('restores inherited instance schedule while preserving intervening edits', 0, () => {
      const series = new Task('repeat', '重复系列', '', 'inbox', 'life', '2026-11-26', '08:30');
      series.repeatJson = '{"enabled":true,"type":"daily"}';
      series.deadlineDate = '2026-11-28';
      const date = '2026-11-27';
      const original = repeatOccurrence(series, date) as Task;
      const moved = withCalendarSchedule(original, new ScheduleSlot('2026-11-29', '11:00', 30));
      const saved = withRepeatInstanceEdits(series, date, moved, 1000, RepeatInstanceEditScope.timeSlot);
      const laterEdit = repeatOccurrence(saved, date) as Task;
      laterEdit.title = '本次另有标题';
      laterEdit.deadlineDate = '2026-11-30';
      const savedLater = withRepeatInstanceEdits(saved, date, laterEdit, 2000);
      const undone = repeatOccurrence(withRepeatScheduleRestored(savedLater, series, date, 3000), date) as Task;
      expect(undone.scheduleDate).assertEqual(date);
      expect(undone.scheduleTime).assertEqual('08:30');
      expect(undone.title).assertEqual(laterEdit.title);
      expect(undone.deadlineDate).assertEqual(laterEdit.deadlineDate);
    });
  });
}

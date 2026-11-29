import { describe, expect, it } from '@ohos/hypium';
import { Task, TaskPriority } from '../main/ets/data/TaskModels';
import { buildRepeatConfig } from '../main/ets/data/RepeatProjection';
import {
  buildWeekFormSnapshot,
  decodeWeekFormSnapshot,
  weekFormDateLabel,
  weekFormDayLabel,
  weekFormTimeLabel,
  WeekFormSnapshot
} from '../main/ets/forms/WeekFormProjection';

const TODAY: string = '2026-11-29';

function task(
  id: string,
  title: string,
  date: string,
  time: string = ''
): Task {
  const item = new Task(id, title, '', 'inbox', 'life', date, time, TaskPriority.none);
  item.updatedAt = 1000;
  return item;
}

function repeating(id: string, title: string, baseDate: string, time: string = ''): Task {
  const item = task(id, title, baseDate, time);
  item.repeatJson = buildRepeatConfig('daily', baseDate, 1, [], 1, 'never', '', 1);
  return item;
}

function ids(snapshot: WeekFormSnapshot, index: number): string {
  return snapshot.days[index].tasks.map((item) => item.taskId).join(',');
}

export default function weekFormProjectionTest() {
  describe('WeekFormProjection', () => {
    it('startsTodayAndShowsFiveDays', 0, () => {
      const snapshot = buildWeekFormSnapshot([], TODAY);
      expect(snapshot.days.length).assertEqual(5);
      expect(snapshot.days[0].date).assertEqual('2026-11-29');
      expect(snapshot.days[4].date).assertEqual('2026-12-03');
      expect(snapshot.days[0].isToday).assertTrue();
      expect(snapshot.days[0].label).assertEqual('今天');
      expect(snapshot.days[1].label).assertEqual('周一');
      expect(snapshot.days[0].dateLabel).assertEqual('29');
      expect(snapshot.days[2].dateLabel).assertEqual('12/1');
    });

    it('putsCrossDayAndTimedTasksIntoTheRightColumns', 0, () => {
      const cross = task('cross', '跨日任务', '2026-11-29');
      cross.endDate = '2026-12-01';
      const late = task('late', '晚间任务', '2026-12-01', '20:00');
      const early = task('early', '早间任务', '2026-12-01', '08:00');
      const snapshot = buildWeekFormSnapshot([cross, late, early], TODAY);
      expect(ids(snapshot, 0)).assertEqual('cross');
      expect(ids(snapshot, 1)).assertEqual('cross');
      expect(ids(snapshot, 2)).assertEqual('cross,early,late');
      expect(snapshot.days[2].overflowCount).assertEqual(0);
      expect(weekFormTimeLabel(cross, '2026-12-01')).assertEqual('全天');
      expect(weekFormTimeLabel(late, '2026-12-01')).assertEqual('20:00');
    });

    it('projectsRepeatingTasksAndExcludesCompletedStates', 0, () => {
      const daily = repeating('daily', '每日阅读', '2026-11-27', '09:00');
      const completed = task('completed', '已完成', '2026-11-30');
      completed.completed = true;
      const deleted = task('deleted', '已删除', '2026-11-30');
      deleted.deleted = true;
      const abandoned = task('abandoned', '已放弃', '2026-11-30');
      abandoned.kanbanStatus = 'abandoned';
      const snapshot = buildWeekFormSnapshot([daily, completed, deleted, abandoned], TODAY);
      expect(snapshot.days.every((day) => day.tasks.length === 1)).assertTrue();
      expect(snapshot.days.every((day) => day.tasks[0].taskId === 'daily')).assertTrue();
    });

    it('formatsDateLabelsAndFallsBackSafely', 0, () => {
      expect(weekFormDayLabel('2026-11-29', TODAY)).assertEqual('今天');
      expect(weekFormDayLabel('2026-11-30', TODAY)).assertEqual('周一');
      expect(weekFormDateLabel('2026-12-01', TODAY)).assertEqual('12/1');
      expect(weekFormDateLabel('bad', TODAY)).assertEqual('');
    });

    it('keepsFourTasksAndMarksOverlappingTimes', 0, () => {
      const first = task('first', '设计评审', TODAY, '09:00');
      first.endTime = '10:00';
      const second = task('second', '项目周会', TODAY, '09:30');
      second.endTime = '10:30';
      const third = task('third', '整理计划', TODAY, '14:00');
      const fourth = task('fourth', '晚间复盘', TODAY, '18:00');
      const fifth = task('fifth', '第五项', TODAY, '19:00');
      const snapshot = buildWeekFormSnapshot([first, second, third, fourth, fifth], TODAY);
      expect(snapshot.days[0].tasks.length).assertEqual(4);
      expect(snapshot.days[0].overflowCount).assertEqual(1);
      expect(snapshot.days[0].tasks[0].overlapping).assertTrue();
      expect(snapshot.days[0].tasks[1].overlapping).assertTrue();
      expect(snapshot.days[0].tasks[2].overlapping).assertFalse();
    });

    it('decodesBindingPayloadAndFallsBackSafely', 0, () => {
      const snapshot = buildWeekFormSnapshot([
        task('decode', '解码任务', '2026-11-29', '11:00')
      ], TODAY);
      const decoded = decodeWeekFormSnapshot(snapshot.toJson());
      expect(decoded.days.length).assertEqual(5);
      expect(decoded.days[0].tasks[0].title).assertEqual('解码任务');
      expect(decodeWeekFormSnapshot('{broken').days.length).assertEqual(0);
    });
  });
}

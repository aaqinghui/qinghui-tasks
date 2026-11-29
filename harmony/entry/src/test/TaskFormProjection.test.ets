import { describe, expect, it } from '@ohos/hypium';
import { Task, TaskPriority } from '../main/ets/data/TaskModels';
import { buildRepeatConfig } from '../main/ets/data/RepeatProjection';
import {
  buildTaskFormSnapshot,
  decodeTaskFormSnapshot,
  isTaskFormSnapshotForAccount,
  taskFormDateLabel,
  taskFormMeta,
  TASK_FORM_ACCOUNT_LOCAL,
  TASK_FORM_DIMENSION_2X2,
  TASK_FORM_DIMENSION_4X4,
  taskFormAccountScope,
  TaskFormSnapshot
} from '../main/ets/forms/TaskFormProjection';

const TODAY: string = '2026-11-17';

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

function repeating(
  id: string,
  title: string,
  baseDate: string,
  time: string = ''
): Task {
  const item = task(id, title, baseDate, time);
  item.repeatJson = buildRepeatConfig(
    'weekly',
    baseDate,
    1,
    [2],
    1,
    'never',
    '',
    1
  );
  return item;
}

function dates(snapshot: TaskFormSnapshot): string {
  return snapshot.items
    .map((item) => item.scheduleDate)
    .join(',');
}

export default function taskFormProjectionTest() {
  describe('TaskFormProjection', () => {
    it('showsOverdueAndTodayWithStableOrder', 0, () => {
      const snapshot = buildTaskFormSnapshot(
        [
          task('today-late', '今天九点', TODAY, '09:00'),
          task('overdue', '逾期任务', '2026-11-16', '10:00'),
          task('today-anytime', '今天无时间', TODAY)
        ],
        TODAY,
        TASK_FORM_ACCOUNT_LOCAL,
        TASK_FORM_DIMENSION_4X4
      );
      expect(snapshot.mode).assertEqual('today');
      expect(snapshot.title).assertEqual('11月17日 星期二');
      expect(snapshot.countLabel).assertEqual('3 项待办');
      expect(snapshot.items[0].taskId).assertEqual('overdue');
      expect(snapshot.items[1].taskId).assertEqual('today-anytime');
      expect(snapshot.items[2].taskId).assertEqual('today-late');
    });

    it('fallsBackToEarliestUpcomingWithinSevenDays', 0, () => {
      const snapshot = buildTaskFormSnapshot(
        [
          task('later', '周末整理', '2026-11-20'),
          task('first', '明天评审', '2026-11-18', '09:00'),
          task('too-far', '下周之后', '2026-11-25')
        ],
        TODAY,
        TASK_FORM_ACCOUNT_LOCAL,
        TASK_FORM_DIMENSION_4X4
      );
      expect(snapshot.mode).assertEqual('upcoming');
      expect(snapshot.title).assertEqual('11月17日 星期二');
      expect(snapshot.countLabel).assertEqual('接下来 2 项安排');
      expect(snapshot.items[0].taskId).assertEqual('first');
      expect(snapshot.items[1].taskId).assertEqual('later');
    });

    it('showsExplicitEmptyState', 0, () => {
      const snapshot = buildTaskFormSnapshot([], TODAY);
      expect(snapshot.mode).assertEqual('empty');
      expect(snapshot.title).assertEqual('11月17日 星期二');
      expect(snapshot.countLabel).assertEqual('今天没有待办');
      expect(snapshot.emptyTitle).assertEqual('今天没有待办');
      expect(snapshot.emptyBody.indexOf('轻触') >= 0).assertTrue();
    });

    it('excludesCompletedDeletedAbandonedAndUndatedTasks', 0, () => {
      const completed = task('completed', '已完成', TODAY);
      completed.completed = true;
      const deleted = task('deleted', '已删除', TODAY);
      deleted.deleted = true;
      const abandoned = task('abandoned', '已放弃', TODAY);
      abandoned.kanbanStatus = 'abandoned';
      const undated = task('undated', '无日期', '');
      const snapshot = buildTaskFormSnapshot(
        [completed, deleted, abandoned, undated],
        TODAY
      );
      expect(snapshot.items.length).assertEqual(0);
      expect(snapshot.mode).assertEqual('empty');
    });

    it('projectsRepeatingOverdueAndTodayInstances', 0, () => {
      const series = repeating('weekly', '每周复盘', '2026-11-03', '18:00');
      const snapshot = buildTaskFormSnapshot(
        [series],
        TODAY,
        TASK_FORM_ACCOUNT_LOCAL,
        TASK_FORM_DIMENSION_4X4
      );
      expect(snapshot.items.length).assertEqual(2);
      expect(dates(snapshot)).assertEqual('2026-11-10,2026-11-17');
      expect(snapshot.items[0].taskId).assertEqual('weekly');
      expect(snapshot.items[1].taskId).assertEqual('weekly');
      expect(snapshot.items[0].occurrenceDate).assertEqual('2026-11-10');
      expect(snapshot.items[1].occurrenceDate).assertEqual('2026-11-17');
    });

    it('sortsByDateTimeAndTitle', 0, () => {
      const snapshot = buildTaskFormSnapshot(
        [
          task('b', 'B 任务', TODAY, '09:00'),
          task('a', 'A 任务', TODAY, '09:00'),
          task('early', '早到', TODAY, '08:00')
        ],
        TODAY,
        TASK_FORM_ACCOUNT_LOCAL,
        TASK_FORM_DIMENSION_4X4
      );
      expect(snapshot.items[0].taskId).assertEqual('early');
      expect(snapshot.items[1].taskId).assertEqual('a');
      expect(snapshot.items[2].taskId).assertEqual('b');
    });

    it('usesDifferentLimitsForTwoByTwoAndFourByFour', 0, () => {
      const tasks: Task[] = [];
      for (let index = 0; index < 8; index += 1) {
        tasks.push(task(`task-${index}`, `任务 ${index}`, TODAY, `0${index}:00`));
      }
      const compact = buildTaskFormSnapshot(tasks, TODAY);
      const expanded = buildTaskFormSnapshot(
        tasks,
        TODAY,
        TASK_FORM_ACCOUNT_LOCAL,
        TASK_FORM_DIMENSION_4X4
      );
      expect(compact.items.length).assertEqual(2);
      expect(compact.totalCount).assertEqual(8);
      expect(expanded.items.length).assertEqual(8);
      expect(expanded.totalCount).assertEqual(8);
    });

    it('truncatesLongTitlesWithoutBreakingSurrogatePairs', 0, () => {
      const longTitle = `${'超长任务标题😀'.repeat(20)}尾`;
      const compact = buildTaskFormSnapshot(
        [task('long', longTitle, TODAY)],
        TODAY
      );
      const expanded = buildTaskFormSnapshot(
        [task('long', longTitle, TODAY)],
        TODAY,
        TASK_FORM_ACCOUNT_LOCAL,
        TASK_FORM_DIMENSION_4X4
      );
      expect(compact.items[0].title.length <= 28).assertTrue();
      expect(expanded.items[0].title.length <= 48).assertTrue();
      expect(compact.items[0].title.endsWith('…')).assertTrue();
      expect(expanded.items[0].title.endsWith('…')).assertTrue();
    });

    it('showsOneCompactTaskAtTwoHundredPercentFont', 0, () => {
      const tasks: Task[] = [];
      for (let index = 0; index < 8; index += 1) {
        tasks.push(task(`large-font-${index}`, `大字任务 ${index}`, TODAY, `0${index}:00`));
      }
      const compact = buildTaskFormSnapshot(
        tasks,
        TODAY,
        TASK_FORM_ACCOUNT_LOCAL,
        TASK_FORM_DIMENSION_2X2,
        1.45
      );
      const expanded = buildTaskFormSnapshot(
        tasks,
        TODAY,
        TASK_FORM_ACCOUNT_LOCAL,
        TASK_FORM_DIMENSION_4X4,
        1.45
      );
      expect(compact.items.length).assertEqual(1);
      expect(compact.visibleLimit).assertEqual(1);
      expect(expanded.items.length).assertEqual(8);
    });

    it('formatsDateAndTimeMetaVariants', 0, () => {
      const snapshot = buildTaskFormSnapshot(
        [
          task('anytime', '无时间', TODAY),
          task('timed', '有时间', TODAY, '09:05'),
          task('overdue', '逾期', '2026-11-16', '08:00')
        ],
        TODAY,
        TASK_FORM_ACCOUNT_LOCAL,
        TASK_FORM_DIMENSION_4X4
      );
      expect(snapshot.items[0].meta).assertEqual('逾期 · 11月16日 08:00');
      expect(snapshot.items[1].meta).assertEqual('今天');
      expect(snapshot.items[2].meta).assertEqual('今天 09:05');
    });

    it('marksCrossDayTaskAsInProgress', 0, () => {
      const item = task('cross', '跨日任务', '2026-11-16');
      item.endDate = '2026-11-18';
      expect(taskFormMeta(item, TODAY)).assertEqual('进行中 · 至 11月18日');
    });

    it('formatsHeaderDateWithChineseWeekday', 0, () => {
      expect(taskFormDateLabel('2026-11-29')).assertEqual('11月29日 星期日');
      expect(taskFormDateLabel('2026-12-01')).assertEqual('12月1日 星期二');
      expect(taskFormDateLabel('bad')).assertEqual('今天');
    });

    it('keepsAccountSnapshotsIsolated', 0, () => {
      const scopeA = taskFormAccountScope('workspace-a');
      const scopeB = taskFormAccountScope('workspace-b');
      const oldSnapshot = buildTaskFormSnapshot(
        [task('old', '旧账号任务', TODAY)],
        TODAY,
        scopeA
      );
      const newSnapshot = buildTaskFormSnapshot([], TODAY, scopeB);
      expect(scopeA === scopeB).assertFalse();
      expect(oldSnapshot.items[0].title).assertEqual('旧账号任务');
      expect(newSnapshot.items.length).assertEqual(0);
      expect(isTaskFormSnapshotForAccount(oldSnapshot, scopeB)).assertFalse();
      expect(isTaskFormSnapshotForAccount(newSnapshot, scopeB)).assertTrue();
    });

    it('producesStableBindingObjectsForSameTasks', 0, () => {
      const firstTask = task('stable', '稳定快照', TODAY, '10:00');
      const secondTask = task('stable', '稳定快照', TODAY, '10:00');
      secondTask.updatedAt = 999999;
      const first = buildTaskFormSnapshot([firstTask], TODAY);
      const second = buildTaskFormSnapshot([secondTask], TODAY);
      expect(first.toJson()).assertEqual(second.toJson());
      expect(first.bindingData().snapshotJson).assertEqual(second.bindingData().snapshotJson);
    });

    it('decodesBindingPayloadAndFallsBackSafely', 0, () => {
      const snapshot = buildTaskFormSnapshot(
        [task('decode', '解码任务', TODAY, '11:00')],
        TODAY
      );
      const decoded = decodeTaskFormSnapshot(snapshot.toJson());
      expect(decoded.items.length).assertEqual(1);
      expect(decoded.items[0].title).assertEqual('解码任务');
      expect(decodeTaskFormSnapshot('{broken').mode).assertEqual('empty');
    });
  });
}

import { describe, expect, it } from '@ohos/hypium';
import { Task, TaskPriority } from '../main/ets/data/TaskModels';
import {
  buildReminderPlans,
  preservedSnoozePlans,
  effectiveReminderTimes,
  localTimestamp,
  nextPlanForSlot,
  reconcileSignature,
  ReminderPlan,
  ReminderPlanOptions,
  timestampAtOffset
} from '../main/ets/data/ReminderPlan';
import { ReminderBinding } from '../main/ets/data/ReminderRegistry';
import {
  buildRepeatConfig,
  withRepeatInstanceCompleted,
  withRepeatInstanceEdits,
  withRepeatInstanceSkipped
} from '../main/ets/data/RepeatProjection';

const NOW = new Date(2026, 10, 17, 9, 0, 0, 0).getTime();

function task(
  id: string,
  date: string,
  time: string = '',
  reminders: string[] = []
): Task {
  const item = new Task(id, id, '', 'inbox', 'life', date, time, TaskPriority.none);
  item.remindersJson = reminders.length > 0 ? JSON.stringify(reminders) : '';
  item.updatedAt = NOW;
  return item;
}

function weeklyTask(): Task {
  const item = task('weekly', '2026-11-02', '20:00', ['19:30']);
  item.repeatJson = buildRepeatConfig(
    'weekly',
    '2026-11-02',
    1,
    [2],
    2,
    'never',
    '',
    1
  );
  return item;
}

function dates(plans: ReminderPlan[]): string {
  return plans.map((plan: ReminderPlan) => plan.scheduleDate).join(',');
}

export default function reminderPlanTest() {
  describe('ReminderPlan', () => {
    it('deduplicatesMultipleReminderTimesWithScheduleTime', 0, () => {
      const item = task('multi', '2026-11-17', '10:00', ['09:30', '10:00', '11:00']);
      expect(effectiveReminderTimes(item).join(',')).assertEqual('10:00,09:30,11:00');
      const plans = buildReminderPlans([item], NOW);
      expect(plans.length).assertEqual(3);
      expect(plans[0].reminderTime).assertEqual('09:30');
      expect(plans[2].reminderTime).assertEqual('11:00');
    });

    it('skipsExpiredAndCompletedTasks', 0, () => {
      const expired = task('expired', '2026-11-16', '09:30');
      const boundary = task('boundary', '2026-11-17', '09:00');
      const completed = task('completed', '2026-11-18', '10:00');
      completed.completed = true;
      const deleted = task('deleted', '2026-11-18', '10:00');
      deleted.deleted = true;
      const plans = buildReminderPlans([expired, boundary, completed, deleted], NOW);
      expect(plans.length).assertEqual(0);
    });

    it('schedulesFirstFutureRepeatOccurrence', 0, () => {
      const plans = buildReminderPlans([weeklyTask()], NOW);
      expect(plans.length > 0).assertTrue();
      expect(plans[0].scheduleDate).assertEqual('2026-11-17');
      expect(plans[0].occurrenceDate).assertEqual('2026-11-17');
      expect(plans[0].triggerAt > NOW).assertTrue();
      const dueTimePlans = plans.filter((plan: ReminderPlan) =>
        plan.reminderTime === '20:00');
      expect(dueTimePlans[1].scheduleDate).assertEqual('2026-11-24');
      const next = nextPlanForSlot(weeklyTask(), 0, NOW);
      expect(next === undefined ? '' : next.scheduleDate).assertEqual('2026-11-17');
    });

    it('rebuildsAfterCompletionSkipAndInstanceMove', 0, () => {
      const completed = withRepeatInstanceCompleted(
        weeklyTask(),
        '2026-11-17',
        true,
        NOW
      );
      const skipped = withRepeatInstanceSkipped(weeklyTask(), '2026-11-17', NOW);
      const movedTask = task('moved', '2026-11-17', '10:00');
      const moved = withRepeatInstanceEdits(
        weeklyTask(),
        '2026-11-17',
        movedTask,
        NOW
      );
      expect(buildReminderPlans([completed], NOW)[0].scheduleDate)
        .assertEqual('2026-11-24');
      expect(buildReminderPlans([skipped], NOW)[0].scheduleDate)
        .assertEqual('2026-11-24');
      expect(buildReminderPlans([moved], NOW)[0].scheduleDate)
        .assertEqual('2026-11-17');
      expect(buildReminderPlans([moved], NOW)[0].reminderTime)
        .assertEqual('10:00');
    });

    it('capsPerTaskAndGlobalReminderCounts', 0, () => {
      const daily = task(
        'daily',
        '2026-11-17',
        '10:00',
        ['11:00', '12:00', '13:00']
      );
      daily.repeatJson = buildRepeatConfig(
        'daily',
        '2026-11-17',
        1,
        [],
        17,
        'never',
        '',
        1
      );
      const other = task('other', '2026-11-18', '10:00');
      const options = new ReminderPlanOptions(30, 4, 5);
      const plans = buildReminderPlans([daily, other], NOW, options);
      expect(plans.length).assertEqual(5);
      expect(plans.filter((plan: ReminderPlan) => plan.taskId === 'daily').length)
        .assertEqual(4);
    });

    it('keepsFixedClockAndTimezoneCalculationsPure', 0, () => {
      const local = localTimestamp('2026-11-17', '09:30');
      const utc = timestampAtOffset('2026-11-17', '09:30', 0);
      const shanghai = timestampAtOffset('2026-11-17', '09:30', -480);
      expect(utc - shanghai).assertEqual(8 * 60 * 60 * 1000);
      expect(new Date(local).getMinutes()).assertEqual(30);
      expect(reconcileSignature(NOW))
        .assertEqual(reconcileSignature(NOW));
      expect(reconcileSignature(NOW) !== reconcileSignature(NOW + 24 * 60 * 60 * 1000))
        .assertTrue();
    });

    it('ordersRepeatOccurrenceDatesForDeletionCleanup', 0, () => {
      const plans = buildReminderPlans([weeklyTask()], NOW);
      expect(dates(plans).startsWith('2026-11-17')).assertTrue();
      const empty = weeklyTask();
      empty.deleted = true;
      expect(buildReminderPlans([empty], NOW).length).assertEqual(0);
    });

    it('preservesOnlyActiveFutureSnoozes', 0, () => {
      const active = task('active', '2026-11-17', '10:00');
      const completed = task('completed', '2026-11-17', '10:00');
      completed.completed = true;
      const edited = task('edited', '2026-11-17', '11:00');
      const binding = (
        id: string,
        scheduleTime: string,
        triggerAt: number
      ): ReminderBinding =>
        new ReminderBinding(
          1,
          2,
          id,
          '',
          '2026-11-17',
          scheduleTime,
          triggerAt,
          id,
          0,
          true
        );
      const bindings = [
        binding('active', '10:00', NOW + 60_000),
        binding('completed', '10:00', NOW + 60_000),
        binding('edited', '10:00', NOW + 60_000),
        binding('active', '10:00', NOW - 60_000)
      ];
      const plans = preservedSnoozePlans(bindings, [active, completed, edited], NOW);
      expect(plans.length).assertEqual(1);
      expect(plans[0].taskId).assertEqual('active');
    });
  });
}

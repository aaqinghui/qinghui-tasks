import { describe, expect, it } from '@ohos/hypium';
import { buildSnoozePlan } from '../main/ets/data/ReminderPlan';
import { reminderLaunchTaskKey } from '../main/ets/data/ReminderLaunchIntents';

export default function reminderActionsTest() {
  describe('ReminderActions', () => {
    it('mapsNotificationWantToTaskRoute', 0, () => {
      const parameters: Record<string, Object> = {};
      parameters['qh_task_id'] = 'task-1';
      parameters['qh_occurrence_date'] = '2026-11-17';
      expect(reminderLaunchTaskKey(parameters)).assertEqual('task-1::2026-11-17');
      parameters['qh_occurrence_date'] = '';
      expect(reminderLaunchTaskKey(parameters)).assertEqual('task-1');
      parameters['qh_task_id'] = '';
      expect(reminderLaunchTaskKey(parameters)).assertEqual('');
    });

    it('reschedulesSnoozeTenMinutesAhead', 0, () => {
      const now = new Date(2026, 10, 17, 12, 15, 0, 0).getTime();
      const plan = buildSnoozePlan(
        'task-1',
        '2026-11-17',
        '提醒验收',
        2,
        now
      );
      expect(plan.triggerAt).assertEqual(now + 10 * 60 * 1000);
      expect(plan.taskId).assertEqual('task-1');
      expect(plan.occurrenceDate).assertEqual('2026-11-17');
      expect(plan.slot).assertEqual(2);
      expect(plan.isSnooze).assertTrue();
      expect(plan.reminderTime).assertEqual('12:25');
    });
  });
}

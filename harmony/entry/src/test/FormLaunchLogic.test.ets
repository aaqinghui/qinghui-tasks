import { describe, expect, it } from '@ohos/hypium';
import {
  FORM_ACTION_PARAMETER,
  FORM_DATE_PARAMETER,
  FORM_OCCURRENCE_DATE_PARAMETER,
  FORM_SOURCE_TODAY_TASKS,
  FORM_TASK_ID_PARAMETER,
  formLaunchTargetFromParameters
} from '../main/ets/data/FormLaunchIntents';
import {
  TASK_FORM_ACTION_CALENDAR,
  TASK_FORM_ACTION_QUICK_ADD,
  TASK_FORM_ACTION_TASK,
  TASK_FORM_ACTION_TODAY
} from '../main/ets/forms/TaskFormProjection';

export default function formLaunchLogicTest() {
  describe('FormLaunchLogic', () => {
    it('parsesTodayAndQuickAddActions', 0, () => {
      const todayParameters: Record<string, Object> = {};
      todayParameters[FORM_ACTION_PARAMETER] = TASK_FORM_ACTION_TODAY;
      const quickAddParameters: Record<string, Object> = {};
      quickAddParameters[FORM_ACTION_PARAMETER] = TASK_FORM_ACTION_QUICK_ADD;
      const today = formLaunchTargetFromParameters(todayParameters);
      const quickAdd = formLaunchTargetFromParameters(quickAddParameters);
      expect(today?.action).assertEqual(TASK_FORM_ACTION_TODAY);
      expect(quickAdd?.action).assertEqual(TASK_FORM_ACTION_QUICK_ADD);
    });

    it('keepsOccurrenceDateForRepeatingTask', 0, () => {
      const parameters: Record<string, Object> = {};
      parameters[FORM_ACTION_PARAMETER] = TASK_FORM_ACTION_TASK;
      parameters[FORM_TASK_ID_PARAMETER] = 'series-1';
      parameters[FORM_OCCURRENCE_DATE_PARAMETER] = '2026-11-17';
      parameters['qh_form_source'] = FORM_SOURCE_TODAY_TASKS;
      const target = formLaunchTargetFromParameters(parameters);
      expect(target?.action).assertEqual(TASK_FORM_ACTION_TASK);
      expect(target?.taskKey()).assertEqual('series-1::2026-11-17');
    });

    it('parsesWeekAndDayCalendarActions', 0, () => {
      const week: Record<string, Object> = {};
      week[FORM_ACTION_PARAMETER] = TASK_FORM_ACTION_CALENDAR;
      const day: Record<string, Object> = {};
      day[FORM_ACTION_PARAMETER] = TASK_FORM_ACTION_CALENDAR;
      day[FORM_DATE_PARAMETER] = '2026-12-01';
      const invalid: Record<string, Object> = {};
      invalid[FORM_ACTION_PARAMETER] = TASK_FORM_ACTION_CALENDAR;
      invalid[FORM_DATE_PARAMETER] = '12/1';
      expect(formLaunchTargetFromParameters(week)?.action).assertEqual(TASK_FORM_ACTION_CALENDAR);
      expect(formLaunchTargetFromParameters(week)?.date).assertEqual('');
      expect(formLaunchTargetFromParameters(day)?.date).assertEqual('2026-12-01');
      expect(formLaunchTargetFromParameters(invalid) === undefined).assertTrue();
    });

    it('keepsWeekTaskSourceAndDate', 0, () => {
      const parameters: Record<string, Object> = {};
      parameters[FORM_ACTION_PARAMETER] = TASK_FORM_ACTION_TASK;
      parameters[FORM_TASK_ID_PARAMETER] = 'task-1';
      parameters['qh_form_source'] = 'week_calendar_card';
      parameters[FORM_DATE_PARAMETER] = '2026-12-01';
      const target = formLaunchTargetFromParameters(parameters);
      expect(target?.source).assertEqual('week_calendar_card');
      expect(target?.date).assertEqual('2026-12-01');
    });

    it('rejectsMissingTaskAndInvalidOccurrence', 0, () => {
      const missingTask: Record<string, Object> = {};
      missingTask[FORM_ACTION_PARAMETER] = TASK_FORM_ACTION_TASK;
      const invalidDate: Record<string, Object> = {};
      invalidDate[FORM_ACTION_PARAMETER] = TASK_FORM_ACTION_TASK;
      invalidDate[FORM_TASK_ID_PARAMETER] = 'series-1';
      invalidDate[FORM_OCCURRENCE_DATE_PARAMETER] = 'not-a-date';
      expect(formLaunchTargetFromParameters(missingTask) === undefined).assertTrue();
      expect(formLaunchTargetFromParameters(invalidDate) === undefined).assertTrue();
    });

    it('ignoresOrdinaryLaunchParameters', 0, () => {
      const parameters: Record<string, Object> = {};
      parameters['unrelated'] = 'value';
      expect(formLaunchTargetFromParameters(parameters) === undefined).assertTrue();
      expect(formLaunchTargetFromParameters(undefined) === undefined).assertTrue();
    });
  });
}

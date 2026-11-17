import { Want } from '@kit.AbilityKit';
import { publishReminderLaunch } from './TaskChangeBus';

const EXTRA_TASK_ID: string = 'qh_task_id';
const EXTRA_OCCURRENCE_DATE: string = 'qh_occurrence_date';

export function reminderLaunchTaskKey(
  parameters: Record<string, Object> | undefined
): string {
  if (parameters === undefined) {
    return '';
  }
  const taskId = parameters[EXTRA_TASK_ID];
  if (typeof taskId !== 'string' || taskId.length === 0) {
    return '';
  }
  const occurrenceDate = parameters[EXTRA_OCCURRENCE_DATE];
  return typeof occurrenceDate === 'string' && occurrenceDate.length > 0
    ? `${taskId}::${occurrenceDate}`
    : taskId;
}

export class ReminderLaunchIntents {
  private static pendingTaskId: string = '';
  private static pendingOccurrenceDate: string = '';

  static capture(want: Want): void {
    const parameters = want.parameters;
    const taskKey = reminderLaunchTaskKey(parameters);
    if (taskKey.length === 0) {
      return;
    }
    const separator = taskKey.indexOf('::');
    ReminderLaunchIntents.pendingTaskId = separator < 0
      ? taskKey
      : taskKey.substring(0, separator);
    ReminderLaunchIntents.pendingOccurrenceDate = separator < 0
      ? ''
      : taskKey.substring(separator + 2);
    publishReminderLaunch();
  }

  static takeTaskKey(): string {
    const taskId = ReminderLaunchIntents.pendingTaskId;
    if (taskId.length === 0) {
      return '';
    }
    const occurrenceDate = ReminderLaunchIntents.pendingOccurrenceDate;
    ReminderLaunchIntents.pendingTaskId = '';
    ReminderLaunchIntents.pendingOccurrenceDate = '';
    return occurrenceDate.length > 0 ? `${taskId}::${occurrenceDate}` : taskId;
  }
}

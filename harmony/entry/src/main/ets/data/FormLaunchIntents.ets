import { Want } from '@kit.AbilityKit';
import { isValidIsoDate } from './RepeatProjection';
import { publishFormLaunch } from './TaskChangeBus';
import {
  TASK_FORM_ACTION_CALENDAR,
  TASK_FORM_ACTION_QUICK_ADD,
  TASK_FORM_ACTION_TASK,
  TASK_FORM_ACTION_TODAY,
  TASK_FORM_PARAM_ACTION,
  TASK_FORM_PARAM_OCCURRENCE_DATE,
  TASK_FORM_PARAM_SOURCE,
  TASK_FORM_PARAM_TASK_ID,
  TASK_FORM_SOURCE_TODAY_TASKS
} from '../forms/TaskFormProjection';

export const FORM_ACTION_PARAMETER: string = TASK_FORM_PARAM_ACTION;
export const FORM_TASK_ID_PARAMETER: string = TASK_FORM_PARAM_TASK_ID;
export const FORM_OCCURRENCE_DATE_PARAMETER: string = TASK_FORM_PARAM_OCCURRENCE_DATE;
export const FORM_SOURCE_PARAMETER: string = TASK_FORM_PARAM_SOURCE;
export const FORM_SOURCE_TODAY_TASKS: string = TASK_FORM_SOURCE_TODAY_TASKS;
export const FORM_DATE_PARAMETER: string = 'qh_form_date';

const MAX_PENDING_FORM_LAUNCHES: number = 20;

export class FormLaunchTarget {
  action: string;
  taskId: string;
  occurrenceDate: string;
  date: string;
  source: string;

  constructor(
    action: string,
    taskId: string = '',
    occurrenceDate: string = '',
    date: string = '',
    source: string = ''
  ) {
    this.action = action;
    this.taskId = taskId;
    this.occurrenceDate = occurrenceDate;
    this.date = date;
    this.source = source;
  }

  taskKey(): string {
    return this.taskId.length > 0 && this.occurrenceDate.length > 0
      ? `${this.taskId}::${this.occurrenceDate}`
      : this.taskId;
  }
}

function parameterString(
  parameters: Record<string, Object> | undefined,
  key: string
): string {
  if (parameters === undefined) {
    return '';
  }
  const value = parameters[key];
  return typeof value === 'string' ? value.trim() : '';
}

export function formLaunchTargetFromParameters(
  parameters: Record<string, Object> | undefined
): FormLaunchTarget | undefined {
  const action = parameterString(parameters, FORM_ACTION_PARAMETER);
  const source = parameterString(parameters, FORM_SOURCE_PARAMETER);
  if (action === TASK_FORM_ACTION_TODAY || action === TASK_FORM_ACTION_QUICK_ADD) {
    return new FormLaunchTarget(action, '', '', '', source);
  }
  if (action === TASK_FORM_ACTION_CALENDAR) {
    const date = parameterString(parameters, FORM_DATE_PARAMETER);
    if (date.length > 0 && !isValidIsoDate(date)) {
      return undefined;
    }
    return new FormLaunchTarget(action, '', '', date, source);
  }
  if (action !== TASK_FORM_ACTION_TASK) {
    return undefined;
  }
  const taskId = parameterString(parameters, FORM_TASK_ID_PARAMETER);
  if (taskId.length === 0) {
    return undefined;
  }
  const occurrenceDate = parameterString(parameters, FORM_OCCURRENCE_DATE_PARAMETER);
  if (occurrenceDate.length > 0 && !isValidIsoDate(occurrenceDate)) {
    return undefined;
  }
  const date = parameterString(parameters, FORM_DATE_PARAMETER);
  if (date.length > 0 && !isValidIsoDate(date)) {
    return undefined;
  }
  return new FormLaunchTarget(action, taskId, occurrenceDate, date, source);
}

export class FormLaunchIntents {
  private static pending: FormLaunchTarget[] = [];

  static capture(want: Want): void {
    const target = formLaunchTargetFromParameters(want.parameters);
    if (target === undefined) {
      return;
    }
    FormLaunchIntents.pending.push(target);
    if (FormLaunchIntents.pending.length > MAX_PENDING_FORM_LAUNCHES) {
      FormLaunchIntents.pending.shift();
    }
    publishFormLaunch();
  }

  static hasPending(): boolean {
    return FormLaunchIntents.pending.length > 0;
  }

  static takeNext(): FormLaunchTarget | undefined {
    return FormLaunchIntents.pending.length > 0
      ? FormLaunchIntents.pending.shift()
      : undefined;
  }
}

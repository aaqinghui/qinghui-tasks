// Builds local reminder plans for tasks and recurring occurrences. Times are device-local wall
// clock; triggerAt is epoch milliseconds. Only future reminders inside the policy window and caps
// survive. Snoozes are preserved across reconciles only while the task/occurrence, schedule date
// and reminder time still match (ReminderRegistry identifies bindings). Counterpart:
// app/src/main/java/com/qinghui/tasks/notifications/NotificationScheduler.kt.
import { Task } from './TaskModels';
import {
  addDaysIso,
  isValidIsoDate,
  repeatOccurrence,
  repeatOccurrences,
  supportsRepeatExpansion
} from './RepeatProjection';
import { todayIso } from './TaskLogic';
import { decodeReminderTimes } from './TaskJson';
import { ReminderBinding } from './ReminderRegistry';
import { QhControlPolicy } from '../interaction/QhControlPolicy';

export class ReminderPlanOptions {
  windowDays: number = QhControlPolicy.reminderWindowDays;
  maxPerTask: number = QhControlPolicy.reminderMaxPerTask;
  maxTotal: number = QhControlPolicy.reminderMaxTotal;

  constructor(
    windowDays: number = QhControlPolicy.reminderWindowDays,
    maxPerTask: number = QhControlPolicy.reminderMaxPerTask,
    maxTotal: number = QhControlPolicy.reminderMaxTotal
  ) {
    this.windowDays = Math.max(1, Math.floor(windowDays));
    this.maxPerTask = Math.max(1, Math.floor(maxPerTask));
    this.maxTotal = Math.max(1, Math.floor(maxTotal));
  }
}

export class ReminderPlan {
  taskId: string;
  occurrenceDate: string;
  scheduleDate: string;
  reminderTime: string;
  triggerAt: number;
  title: string;
  slot: number;
  isSnooze: boolean;

  constructor(
    taskId: string,
    occurrenceDate: string,
    scheduleDate: string,
    reminderTime: string,
    triggerAt: number,
    title: string,
    slot: number,
    isSnooze: boolean = false
  ) {
    this.taskId = taskId;
    this.occurrenceDate = occurrenceDate;
    this.scheduleDate = scheduleDate;
    this.reminderTime = reminderTime;
    this.triggerAt = triggerAt;
    this.title = title;
    this.slot = slot;
    this.isSnooze = isSnooze;
  }
}

function pad2(value: number): string {
  return value < 10 ? `0${value}` : `${value}`;
}

function validClock(value: string): boolean {
  return QhControlPolicy.normalizeReminderClock(value).length > 0;
}

export function effectiveReminderTimes(task: Task): string[] {
  // The schedule clock is itself a reminder; explicit reminderTimes add extra slots, deduplicated.
  const times: string[] = [];
  const scheduleClock = QhControlPolicy.normalizeReminderClock(task.scheduleTime);
  if (scheduleClock.length > 0 && times.indexOf(scheduleClock) < 0) {
    times.push(scheduleClock);
  }
  decodeReminderTimes(task.remindersJson).forEach((time: string) => {
    const normalized = QhControlPolicy.normalizeReminderClock(time);
    if (normalized.length > 0 && times.indexOf(normalized) < 0) {
      times.push(normalized);
    }
  });
  return times;
}

/** Epoch millis for a wall-clock date/time in the device zone; -1 when any part is malformed. */
export function localTimestamp(isoDate: string, clock: string): number {
  if (!isValidIsoDate(isoDate) || !validClock(clock)) {
    return -1;
  }
  const dateParts = isoDate.split('-');
  const timeParts = clock.split(':');
  return new Date(
    Number(dateParts[0]),
    Number(dateParts[1]) - 1,
    Number(dateParts[2]),
    Number(timeParts[0]),
    Number(timeParts[1]),
    0,
    0
  ).getTime();
}

/** Epoch millis for a wall-clock date/time at a fixed UTC offset given in minutes east of UTC. */
export function timestampAtOffset(
  isoDate: string,
  clock: string,
  timeZoneOffsetMinutes: number
): number {
  if (!isValidIsoDate(isoDate) || !validClock(clock)) {
    return -1;
  }
  const dateParts = isoDate.split('-');
  const timeParts = clock.split(':');
  return Date.UTC(
    Number(dateParts[0]),
    Number(dateParts[1]) - 1,
    Number(dateParts[2]),
    Number(timeParts[0]),
    Number(timeParts[1])
  ) + timeZoneOffsetMinutes * 60 * 1000;
}

export function reminderPlanKey(plan: ReminderPlan): string {
  return `${plan.taskId}|${plan.occurrenceDate}|${plan.scheduleDate}|` +
    `${plan.reminderTime}|${plan.slot}|${plan.isSnooze ? 'snooze' : 'schedule'}`;
}

export function reconcileSignature(nowEpoch: number): string {
  const now = new Date(nowEpoch);
  return `${todayIso(now)}|${now.getTimezoneOffset()}`;
}

function occurrencePlans(
  series: Task,
  occurrence: Task,
  nowEpoch: number,
  occurrenceDate: string
): ReminderPlan[] {
  const result: ReminderPlan[] = [];
  const times = effectiveReminderTimes(occurrence);
  for (let slot = 0; slot < times.length; slot += 1) {
    const triggerAt = localTimestamp(occurrence.scheduleDate, times[slot]);
    if (triggerAt > nowEpoch) {
      result.push(new ReminderPlan(
        series.id,
        occurrenceDate,
        occurrence.scheduleDate,
        times[slot],
        triggerAt,
        occurrence.title,
        slot
      ));
    }
  }
  return result;
}

function taskPlans(
  task: Task,
  options: ReminderPlanOptions,
  nowEpoch: number
): ReminderPlan[] {
  if (task.deleted || task.completed || !isValidIsoDate(task.scheduleDate) ||
    effectiveReminderTimes(task).length === 0) {
    return [];
  }
  const today = todayIso(new Date(nowEpoch));
  const endDate = addDaysIso(today, options.windowDays);
  if (!supportsRepeatExpansion(task)) {
    return occurrencePlans(task, task, nowEpoch, '');
  }
  const occurrences = repeatOccurrences(
    task,
    today,
    endDate,
    // Expand a bounded number first, then keep the earliest maxPerTask plans, so a long daily
    // series cannot crowd the global plan list.
    options.maxPerTask * 4
  );
  const plans: ReminderPlan[] = [];
  for (let index = 0; index < occurrences.length; index += 1) {
    const occurrence = occurrences[index];
    if (!occurrence.completed) {
      occurrencePlans(
        task,
        occurrence,
        nowEpoch,
        occurrence.repeatInstanceDate
      ).forEach((plan: ReminderPlan) => plans.push(plan));
    }
  }
  plans.sort((left: ReminderPlan, right: ReminderPlan): number => {
    if (left.triggerAt !== right.triggerAt) {
      return left.triggerAt - right.triggerAt;
    }
    return left.slot - right.slot;
  });
  return plans.slice(0, options.maxPerTask);
}

export function buildReminderPlans(
  tasks: Task[],
  nowEpoch: number,
  options: ReminderPlanOptions = new ReminderPlanOptions()
): ReminderPlan[] {
  const plans: ReminderPlan[] = [];
  tasks.forEach((task: Task) => {
    taskPlans(task, options, nowEpoch).forEach((plan: ReminderPlan) => {
      plans.push(plan);
    });
  });
  plans.sort((left: ReminderPlan, right: ReminderPlan): number => {
    if (left.triggerAt !== right.triggerAt) {
      return left.triggerAt - right.triggerAt;
    }
    return reminderPlanKey(left).localeCompare(reminderPlanKey(right));
  });
  return plans.slice(0, options.maxTotal);
}

export function nextPlanForSlot(
  task: Task,
  slot: number,
  afterEpoch: number,
  options: ReminderPlanOptions = new ReminderPlanOptions()
): ReminderPlan | undefined {
  const plans = buildReminderPlans([task], afterEpoch, options);
  for (let index = 0; index < plans.length; index += 1) {
    if (plans[index].slot === slot) {
      return plans[index];
    }
  }
  return undefined;
}

export function buildSnoozePlan(
  taskId: string,
  occurrenceDate: string,
  title: string,
  slot: number,
  nowEpoch: number,
  snoozeMinutes: number = 10
): ReminderPlan {
  const triggerAt = nowEpoch + Math.max(1, Math.floor(snoozeMinutes)) * 60 * 1000;
  const trigger = new Date(triggerAt);
  const month = trigger.getMonth() + 1;
  const day = trigger.getDate();
  const hour = trigger.getHours();
  const minute = trigger.getMinutes();
  const dateText = `${trigger.getFullYear()}-${pad2(month)}-${pad2(day)}`;
  const timeText = `${pad2(hour)}:${pad2(minute)}`;
  return new ReminderPlan(
    taskId,
    occurrenceDate,
    dateText,
    timeText,
    triggerAt,
    title,
    slot,
    true
  );
}

export function preservedSnoozePlans(
  bindings: ReminderBinding[],
  tasks: Task[],
  nowEpoch: number
): ReminderPlan[] {
  const byId: Record<string, Task> = {};
  tasks.forEach((task: Task) => {
    byId[task.id] = task;
  });
  const plans: ReminderPlan[] = [];
  // A snooze survives only while it still matches an active occurrence; task edits drop it
  // instead of firing a reminder for a stale time.
  bindings.forEach((binding: ReminderBinding) => {
    if (!binding.isSnooze || binding.triggerAt <= nowEpoch) {
      return;
    }
    const task = byId[binding.taskId];
    if (task === undefined || task.deleted || task.completed) {
      return;
    }
    let resolved: Task | undefined = task;
    if (binding.occurrenceDate.length > 0 && supportsRepeatExpansion(task)) {
      resolved = repeatOccurrence(task, binding.occurrenceDate);
      if (resolved === undefined || resolved.completed) {
        return;
      }
    }
    if (resolved === undefined ||
      resolved.scheduleDate !== binding.scheduleDate ||
      effectiveReminderTimes(resolved).indexOf(binding.reminderTime) < 0) {
      return;
    }
    plans.push(new ReminderPlan(
      binding.taskId,
      binding.occurrenceDate,
      binding.scheduleDate,
      binding.reminderTime,
      binding.triggerAt,
      binding.title,
      binding.slot,
      true
    ));
  });
  return plans;
}

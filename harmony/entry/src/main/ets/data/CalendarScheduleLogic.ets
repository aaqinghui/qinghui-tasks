import { calendarTasksForRange } from './CalendarMatrixLogic';
import { clockFromMinutes, parseClockMinutes } from './CalendarViewLogic';
import { externalEventIdentity, externalEventTimeLabel } from './ExternalCalendarLogic';
import { ExternalCalendarEvent } from './ExternalCalendarModels';
import { addDaysIso, daysBetweenIso, isValidIsoDate } from './RepeatProjection';
import { cloneTask, taskScheduleLabel } from './TaskLogic';
import { Task } from './TaskModels';

const DAY_MINUTES: number = 1440;
export const SCHEDULE_MAX_MINUTES: number = 3660 * DAY_MINUTES;

export class ScheduleSlot {
  readonly date: string;
  readonly time: string;
  readonly duration: number;

  constructor(date: string, time: string, duration: number) {
    this.date = date;
    this.time = time;
    this.duration = duration;
  }
}

export class ScheduleEdit {
  readonly before: Task;
  readonly after: Task;
  readonly originalDate: string;
  readonly generation: number;

  constructor(before: Task, after: Task, originalDate: string, generation: number) {
    this.before = before;
    this.after = after;
    this.originalDate = originalDate;
    this.generation = generation;
  }
}

export function snapPlanningMinutes(minutes: number): number {
  return Math.max(0, Math.min(1425, Math.round(minutes / 15) * 15));
}

export function scheduleDuration(task: Task): number {
  if (!isValidIsoDate(task.scheduleDate)) {
    return 30;
  }
  const start = parseClockMinutes(task.scheduleTime);
  const end = parseClockMinutes(task.endTime);
  const days = Math.max(0, daysBetweenIso(task.scheduleDate, task.endDate));
  if (start < 0 || end < 0) {
    return days * DAY_MINUTES + 30;
  }
  const duration = days * DAY_MINUTES + end - start;
  return duration > 0 ? duration : 30;
}

export function sameSchedule(left: Task, right: Task): boolean {
  return left.scheduleDate === right.scheduleDate && left.scheduleTime === right.scheduleTime &&
    left.endDate === right.endDate && left.endTime === right.endTime;
}

export function withCalendarSchedule(task: Task, slot: ScheduleSlot): Task {
  const start = parseClockMinutes(slot.time);
  if (!isValidIsoDate(slot.date) || start < 0 || !Number.isSafeInteger(slot.duration) ||
    slot.duration < 1 || slot.duration > SCHEDULE_MAX_MINUTES) {
    throw new Error('请选择有效日期、时间和时长');
  }
  const end = start + slot.duration;
  const endDate = addDaysIso(slot.date, Math.floor(end / DAY_MINUTES));
  if (!isValidIsoDate(endDate)) {
    throw new Error('排期结束日期超出范围');
  }
  const updated = cloneTask(task);
  updated.scheduleDate = slot.date;
  updated.scheduleTime = slot.time;
  updated.endDate = endDate === slot.date ? '' : endDate;
  updated.endTime = clockFromMinutes(end % DAY_MINUTES);
  updated.allDay = updated.scheduleTime.length === 0 && updated.endTime.length === 0;
  return updated;
}

export function scheduleOverlap(start: number, end: number, otherStart: number, otherEnd: number): boolean {
  return start < otherEnd && otherStart < end;
}

export function calendarScheduleConflicts(
  selected: Task,
  slot: ScheduleSlot,
  tasks: Task[],
  externalEvents: ExternalCalendarEvent[]
): string[] {
  const planned = withCalendarSchedule(selected, slot);
  const endDate = planned.endDate || planned.scheduleDate;
  const start = parseClockMinutes(slot.time);
  const end = start + slot.duration;
  const conflicts = new Map<string, string>();
  for (const task of calendarTasksForRange(tasks, slot.date, endDate)) {
    if (task.id === selected.id || !isValidIsoDate(task.scheduleDate) || parseClockMinutes(task.scheduleTime) < 0) {
      continue;
    }
    const otherStart = daysBetweenIso(slot.date, task.scheduleDate) * DAY_MINUTES + parseClockMinutes(task.scheduleTime);
    if (scheduleOverlap(start, end, otherStart, otherStart + scheduleDuration(task))) {
      conflicts.set(task.id, `${task.title} · ${taskScheduleLabel(task, slot.date)}`);
    }
  }
  for (const event of externalEvents) {
    if (!isValidIsoDate(event.startDate) || event.startDate > endDate ||
      (event.endDate || event.startDate) < slot.date || event.status === 'cancelled') {
      continue;
    }
    const otherStart = daysBetweenIso(slot.date, event.startDate) * DAY_MINUTES +
      (event.allDay ? 0 : Math.max(0, parseClockMinutes(event.startTime)));
    const endOfEvent = daysBetweenIso(slot.date, event.endDate || event.startDate) * DAY_MINUTES +
      (event.allDay ? 0 : Math.max(0, parseClockMinutes(event.endTime)));
    const otherEnd = endOfEvent > otherStart ? endOfEvent : otherStart + (event.allDay ? DAY_MINUTES : 60);
    if (scheduleOverlap(start, end, otherStart, otherEnd)) {
      conflicts.set(`external:${externalEventIdentity(event)}`, `${event.title} · ${externalEventTimeLabel(event)} · 订阅`);
    }
  }
  return Array.from(conflicts.values());
}

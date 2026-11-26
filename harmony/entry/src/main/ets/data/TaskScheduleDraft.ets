import { isValidIsoDate } from './RepeatProjection';

export function scheduleRangeValid(date: string, time: string, end: string, endTime: string, allDay: boolean): boolean {
  if (!isValidIsoDate(date) || !isValidIsoDate(end) || end < date) { return false; }
  if (allDay) { return true; }
  return /^([01]\d|2[0-3]):[0-5]\d$/.test(time) && /^([01]\d|2[0-3]):[0-5]\d$/.test(endTime) &&
    (end > date || endTime > time);
}

export function replacingFirstReminder(times: string[], first: string): string[] {
  const remaining = times.slice(1).filter((value: string) => value !== first);
  return first ? [first].concat(remaining) : remaining;
}

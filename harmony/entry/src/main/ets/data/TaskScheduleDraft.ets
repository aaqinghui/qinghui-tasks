import { QhInteractionRules } from '../interaction/QhInteractionRules';
import { addDaysIso, isValidIsoDate } from './RepeatProjection';

export function scheduleRangeValid(date: string, time: string, end: string, endTime: string, allDay: boolean): boolean {
  if (!isValidIsoDate(date) || !isValidIsoDate(end)) { return false; }
  if (!allDay && (!/^([01]\d|2[0-3]):[0-5]\d$/.test(time) || !/^([01]\d|2[0-3]):[0-5]\d$/.test(endTime))) {
    return false;
  }
  return QhInteractionRules.scheduleRangeAllowed(date, time, end, endTime, allDay);
}

export function replacingFirstReminder(times: string[], first: string): string[] {
  const remaining = times.slice(1).filter((value: string) => value !== first);
  return first ? [first].concat(remaining) : remaining;
}

export function datePickerSelectedDay(draftDate: string, visibleMonth: string): number {
  return draftDate.substring(0, 7) === visibleMonth ? Number(draftDate.substring(8, 10)) : 0;
}

export function scheduleToolLabel(startDate: string, startTime: string, endDate: string, endTime: string,
  allDay: boolean, today: string): string {
  return QhInteractionRules.scheduleToolLabel(
    isValidIsoDate(startDate) ? startDate : '', startTime, isValidIsoDate(endDate) ? endDate : '', endTime,
    allDay, today, addDaysIso(today, 1));
}

export function datePickerMonth(year: number, month: number): string {
  return `${year.toString().padStart(4, '0')}-${month.toString().padStart(2, '0')}`;
}

export function datePickerCellDate(visibleMonth: string, day: number): string {
  return `${visibleMonth}-${day.toString().padStart(2, '0')}`;
}

export function datePickerNextMonday(today: string): string {
  const day = new Date(`${today}T12:00:00Z`).getUTCDay();
  return addDaysIso(today, day === 1 ? 7 : (8 - day) % 7);
}

export function repeatEndAllowed(endType: string, baseDate: string, endDate: string, countText: string): boolean {
  if (endType === 'date') {
    return isValidIsoDate(baseDate) && isValidIsoDate(endDate) && endDate >= baseDate;
  }
  if (endType === 'count') {
    return /^\d{1,4}$/.test(countText) && Number(countText) >= 1;
  }
  return true;
}

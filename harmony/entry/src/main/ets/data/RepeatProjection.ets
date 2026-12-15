// Recurrence engine shared in shape with Android's data/TaskRecurrence.kt: JSON repeat configs are
// expanded in memory over a bounded window (QhControlPolicy limits), never written as rows.
// Occurrence identity is the original series date; per-instance overrides live in config.instances
// and exclusions in config.excludeDates. All dates are date-only civil strings, with no timezone
// math, and every returned occurrence has id `${seriesId}::${originalDate}`.
import { Task, TaskPriority } from './TaskModels';
import { cloneTask } from './TaskLogic';
import { LunarCalendar } from './LunarCalendar';
import { QhControlPolicy } from '../interaction/QhControlPolicy';

const DAY_MS: number = 24 * 60 * 60 * 1000;
const DEFAULT_MAX_SCANNED_DAYS: number = QhControlPolicy.repeatMaxScannedDays;
const COUNT_MAX_SCANNED_DAYS: number = QhControlPolicy.repeatCountMaxScannedDays;
const DEFAULT_MAX_INSTANCES: number = QhControlPolicy.repeatMaxInstances;

interface RepeatInstanceState {
  title?: string;
  note?: string;
  date?: string | null;
  time?: string | null;
  endDate?: string | null;
  endTime?: string | null;
  deadlineDate?: string | null;
  url?: string | null;
  priority?: string;
  categoryId?: string;
  projectId?: string;
  completed?: boolean;
  completedTime?: string;
  deleted?: boolean;
  modifiedAt?: string;
  tagIds?: string[];
  reminderTimes?: string[];
  checklistItems?: Object[];
  kanbanStatus?: string | null;
}

interface RepeatConfig {
  enabled?: boolean;
  type?: string;
  interval?: number;
  weekDays?: number[];
  monthDays?: number[];
  months?: number[];
  lunarMonth?: number;
  lunarDay?: number;
  lunarLeap?: boolean;
  monthlyRepeatMode?: string;
  monthlyWeekRules?: MonthlyWeekRule[];
  monthlyWeekOrder?: number;
  monthlyWeekday?: number;
  ebbinghausPattern?: number[];
  endType?: string;
  endDate?: string;
  endCount?: number;
  excludeDates?: string[];
  instances?: Record<string, RepeatInstanceState>;
}

interface MonthlyWeekRule {
  order?: number;
  weekday?: number;
}

export class RepeatRule {
  enabled: boolean = false;
  type: string = 'daily';
  interval: number = 1;
  weekDays: number[] = [];
  monthDays: number[] = [];
  months: number[] = [];
  lunarMonth: number = 0;
  lunarDay: number = 0;
  lunarLeap: boolean = false;
  endType: string = 'never';
  endDate: string = '';
  endCount: number = 1;
  excludeDates: string[] = [];
  instances: Record<string, RepeatInstanceState> = {};
}

function emptyInstanceState(): RepeatInstanceState {
  const state: RepeatInstanceState = {};
  return state;
}

function emptyInstances(): Record<string, RepeatInstanceState> {
  const instances: Record<string, RepeatInstanceState> = {};
  return instances;
}

function emptyRepeatConfig(): RepeatConfig {
  const config: RepeatConfig = {};
  return config;
}

function pad2(value: number): string {
  return value < 10 ? `0${value}` : `${value}`;
}

function dayNumber(year: number, month: number, day: number): number {
  return Math.floor(Date.UTC(year, month - 1, day) / DAY_MS);
}

function parseParts(isoDate: string): number[] | undefined {
  if (!/^\d{4}-\d{2}-\d{2}$/.test(isoDate)) {
    return undefined;
  }
  const year = Number(isoDate.substring(0, 4));
  const month = Number(isoDate.substring(5, 7));
  const day = Number(isoDate.substring(8, 10));
  if (year < 1 || month < 1 || month > 12 || day < 1 || day > daysInMonth(year, month)) {
    return undefined;
  }
  return [year, month, day];
}

function dateFromDayNumber(value: number): string {
  const date = new Date(value * DAY_MS);
  return `${date.getUTCFullYear()}-${pad2(date.getUTCMonth() + 1)}-${pad2(date.getUTCDate())}`;
}

export function isValidIsoDate(isoDate: string): boolean {
  return parseParts(isoDate) !== undefined;
}

export function daysInMonth(year: number, month: number): number {
  return new Date(Date.UTC(year, month, 0)).getUTCDate();
}

export function addDaysIso(isoDate: string, days: number): string {
  const parts = parseParts(isoDate);
  if (parts === undefined) {
    return isoDate;
  }
  return dateFromDayNumber(dayNumber(parts[0], parts[1], parts[2]) + days);
}

export function daysBetweenIso(startDate: string, endDate: string): number {
  const start = parseParts(startDate);
  const end = parseParts(endDate);
  if (start === undefined || end === undefined) {
    return 0;
  }
  return dayNumber(end[0], end[1], end[2]) - dayNumber(start[0], start[1], start[2]);
}

export function weekdayIso(isoDate: string): number {
  const parts = parseParts(isoDate);
  if (parts === undefined) {
    return 0;
  }
  return new Date(Date.UTC(parts[0], parts[1] - 1, parts[2])).getUTCDay();
}

function parseRepeatConfig(raw: string): RepeatConfig | undefined {
  if (raw.trim().length === 0) {
    return undefined;
  }
  try {
    const config = JSON.parse(raw) as RepeatConfig;
    return config === null ? undefined : config;
  } catch (error) {
    return undefined;
  }
}

export function decodeRepeatRule(raw: string): RepeatRule {
  const rule = new RepeatRule();
  const config = parseRepeatConfig(raw);
  if (config === undefined) {
    return rule;
  }
  rule.enabled = config.enabled === true;
  rule.type = typeof config.type === 'string' && config.type.length > 0 ? config.type : 'daily';
  rule.interval = typeof config.interval === 'number'
    ? Math.max(1, Math.floor(config.interval))
    : 1;
  rule.weekDays = Array.isArray(config.weekDays) ? config.weekDays.slice() : [];
  rule.monthDays = Array.isArray(config.monthDays) ? config.monthDays.slice() : [];
  rule.months = Array.isArray(config.months) ? config.months.slice() : [];
  rule.lunarMonth = typeof config.lunarMonth === 'number' ? Math.floor(config.lunarMonth) : 0;
  rule.lunarDay = typeof config.lunarDay === 'number' ? Math.floor(config.lunarDay) : 0;
  rule.lunarLeap = config.lunarLeap === true;
  rule.endType = typeof config.endType === 'string' ? config.endType : 'never';
  rule.endDate = typeof config.endDate === 'string' ? config.endDate : '';
  rule.endCount = typeof config.endCount === 'number' ? Math.max(1, Math.floor(config.endCount)) : 1;
  rule.excludeDates = Array.isArray(config.excludeDates) ? config.excludeDates.slice() : [];
  rule.instances = config.instances === undefined ? emptyInstances() : config.instances;
  return rule;
}

function baseRepeatConfig(raw: string): RepeatConfig {
  const config = parseRepeatConfig(raw);
  return config === undefined ? emptyRepeatConfig() : config;
}

export function buildRepeatConfig(
  type: string,
  baseDate: string,
  interval: number,
  weekDays: number[],
  monthDay: number,
  endType: string,
  endDate: string,
  endCount: number,
  preserveInstances: boolean = false,
  previousJson: string = ''
): string {
  const config = baseRepeatConfig(previousJson);
  config.enabled = type.length > 0;
  config.type = type;
  config.interval = Math.max(1, Math.floor(interval));
  config.weekDays = weekDays.slice();
  config.monthDays = [];
  config.months = [];
  config.lunarMonth = undefined;
  config.lunarDay = undefined;
  config.lunarLeap = undefined;
  config.endType = endType;
  config.endDate = endType === 'date' ? endDate : '';
  config.endCount = endType === 'count' ? Math.max(1, Math.floor(endCount)) : 1;
  if (!preserveInstances) {
    // Changing the rule normally drops per-instance edits, which no longer match the new dates.
    config.excludeDates = [];
    config.instances = emptyInstances();
  }
  if (type === 'weekly' && config.weekDays.length === 0) {
    config.weekDays = [weekdayIso(baseDate)];
  }
  if (type === 'monthly') {
    const parts = parseParts(baseDate);
    config.monthDays = [monthDay > 0 ? monthDay : (parts === undefined ? 1 : parts[2])];
  }
  if (type === 'yearly') {
    const parts = parseParts(baseDate);
    if (parts !== undefined) {
      config.months = [parts[1]];
      config.monthDays = [parts[2]];
    }
  }
  if (type === 'yearly_lunar') {
    config.weekDays = undefined;
    config.months = undefined;
    config.monthDays = undefined;
    const lunar = LunarCalendar.fromSolar(baseDate);
    if (lunar !== null) {
      config.lunarMonth = lunar.month;
      config.lunarDay = lunar.day;
      config.lunarLeap = lunar.isLeapMonth;
    } else {
      const parts = parseParts(baseDate);
      config.type = 'yearly';
      if (parts !== undefined) {
        config.months = [parts[1]];
        config.monthDays = [parts[2]];
      }
    }
  }
  return JSON.stringify(config);
}

function isSupportedRepeatType(type: string): boolean {
  return QhControlPolicy.supportsRepeat(type);
}

function supportsRepeat(task: Task): boolean {
  if (!isValidIsoDate(task.scheduleDate)) {
    return false;
  }
  const config = parseRepeatConfig(task.repeatJson);
  return config !== undefined &&
    config.enabled === true &&
    typeof config.type === 'string' &&
    isSupportedRepeatType(config.type);
}

export function supportsRepeatExpansion(task: Task): boolean {
  return !task.deleted && supportsRepeat(task);
}

export function isCountLimitedRepeat(task: Task): boolean {
  const rule = parseRepeatConfig(task.repeatJson);
  return rule !== undefined && rule.endType === 'count' && (rule.endCount ?? 0) > 0;
}

function intArray(values: number[] | undefined): number[] {
  return Array.isArray(values) ? values.filter((value: number) => Number.isFinite(value)) : [];
}

function stringArray(values: string[] | undefined): string[] {
  return Array.isArray(values)
    ? values.filter((value: string) => typeof value === 'string' && value.length > 0 && value !== 'null')
    : [];
}

function parseReminderArray(raw: string): string[] {
  if (raw.length === 0) {
    return [];
  }
  try {
    const values = JSON.parse(raw) as string[];
    return Array.isArray(values) ? values : [];
  } catch (error) {
    return [];
  }
}

function parseChecklistArray(raw: string): Object[] {
  if (raw.length === 0) {
    return [];
  }
  try {
    const values = JSON.parse(raw) as Object[];
    return Array.isArray(values) ? values : [];
  } catch (error) {
    return [];
  }
}

function instanceDeleted(state: RepeatInstanceState | undefined): boolean {
  if (state === undefined) {
    return false;
  }
  return state.deleted === true || state.date === null;
}

function monthlyWeekdayDate(year: number, month: number, order: number, weekday: number): number {
  if (weekday < 0 || weekday > 6 || (order !== -1 && (order < 1 || order > 5))) {
    return -1;
  }
  const lastDay = daysInMonth(year, month);
  if (order === -1) {
    const lastWeekday = weekdayIso(`${year}-${pad2(month)}-${pad2(lastDay)}`);
    return lastDay - ((lastWeekday - weekday + 7) % 7);
  }
  const firstWeekday = weekdayIso(`${year}-${pad2(month)}-01`);
  const offset = (weekday - firstWeekday + 7) % 7;
  const candidate = 1 + offset + (order - 1) * 7;
  return candidate <= lastDay ? candidate : -1;
}

function matchesMonthlyWeekday(date: string, config: RepeatConfig): boolean {
  const parts = parseParts(date);
  if (parts === undefined) {
    return false;
  }
  const rules: MonthlyWeekRule[] = [];
  if (Array.isArray(config.monthlyWeekRules)) {
    config.monthlyWeekRules.forEach((rule: MonthlyWeekRule) => {
      rules.push(rule);
    });
  }
  if (rules.length === 0 &&
    typeof config.monthlyWeekOrder === 'number' &&
    typeof config.monthlyWeekday === 'number') {
    rules.push({
      order: config.monthlyWeekOrder,
      weekday: config.monthlyWeekday
    });
  }
  for (let index = 0; index < rules.length; index += 1) {
    const order = typeof rules[index].order === 'number' ? rules[index].order as number : 0;
    const weekday = typeof rules[index].weekday === 'number' ? rules[index].weekday as number : -1;
    if (monthlyWeekdayDate(parts[0], parts[1], order, weekday) === parts[2]) {
      return true;
    }
  }
  return false;
}

function matchesRepeatDate(
  date: string,
  baseDate: string,
  config: RepeatConfig,
  interval: number
): boolean {
  const days = daysBetweenIso(baseDate, date);
  if (days < 0) {
    return false;
  }
  const baseParts = parseParts(baseDate);
  const dateParts = parseParts(date);
  if (baseParts === undefined || dateParts === undefined) {
    return false;
  }
  const weekday = weekdayIso(date);
  const weekDays = intArray(config.weekDays);
  const monthDays = intArray(config.monthDays);
  const months = intArray(config.months);
  const type = config.type === undefined ? '' : config.type;

  if (type === 'daily') {
    return days % interval === 0;
  }
  if (type === 'weekly') {
    const weeks = Math.floor(days / 7);
    const selectedDays = weekDays.length === 0 ? [weekdayIso(baseDate)] : weekDays;
    return weeks % interval === 0 && selectedDays.indexOf(weekday) >= 0;
  }
  if (type === 'monthly') {
    const monthsDiff = (dateParts[0] - baseParts[0]) * 12 + dateParts[1] - baseParts[1];
    if (monthsDiff < 0 || monthsDiff % interval !== 0) {
      return false;
    }
    if (config.monthlyRepeatMode === 'weekday') {
      return matchesMonthlyWeekday(date, config);
    }
    if (monthDays.length > 0) {
      // Clamp day-of-month to the month length so "the 31st" still occurs in shorter months.
      const monthLength = daysInMonth(dateParts[0], dateParts[1]);
      return monthDays.some((day: number) =>
        Math.min(Math.max(Math.floor(day), 1), monthLength) === dateParts[2]);
    }
    return dateParts[2] === baseParts[2];
  }
  if (type === 'yearly') {
    const years = dateParts[0] - baseParts[0];
    if (years < 0 || years % interval !== 0) {
      return false;
    }
    if (months.length > 0 && monthDays.length > 0) {
      return months.indexOf(dateParts[1]) >= 0 && monthDays.indexOf(dateParts[2]) >= 0;
    }
    return dateParts[1] === baseParts[1] && dateParts[2] === baseParts[2];
  }
  if (type === 'yearly_lunar') {
    const lunarMonth = typeof config.lunarMonth === 'number' ? Math.floor(config.lunarMonth) : 0;
    const lunarDay = typeof config.lunarDay === 'number' ? Math.floor(config.lunarDay) : 0;
    if (lunarMonth < 1 || lunarMonth > 12 || lunarDay < 1 || lunarDay > 30) {
      return false;
    }
    const lunar = LunarCalendar.fromSolar(date);
    const baseLunar = LunarCalendar.fromSolar(baseDate);
    if (lunar === null || baseLunar === null) {
      return false;
    }
    const years = lunar.year - baseLunar.year;
    if (years < 0 || years % interval !== 0) {
      return false;
    }
    if (lunar.month !== lunarMonth || lunar.day !== lunarDay) {
      return false;
    }
    if (config.lunarLeap === true) {
      return lunar.isLeapMonth || !LunarCalendar.hasLeapMonth(lunar.year, lunarMonth);
    }
    return !lunar.isLeapMonth;
  }
  if (type === 'custom') {
    return (weekDays.length === 0 || weekDays.indexOf(weekday) >= 0) &&
      (monthDays.length === 0 || monthDays.indexOf(dateParts[2]) >= 0) &&
      (months.length === 0 || months.indexOf(dateParts[1]) >= 0);
  }
  if (type === 'ebbinghaus') {
    const configured = intArray(config.ebbinghausPattern);
    const pattern = configured.length === 0 ? QhControlPolicy.repeatEbbinghausPattern : configured;
    const last = pattern.length === 0 ? 0 : pattern[pattern.length - 1];
    return days === 0 || pattern.indexOf(days) >= 0 ||
      (last > 0 && days > last && (days - last) % QhControlPolicy.repeatEbbinghausIntervalDays === 0);
  }
  return false;
}

function withinRepeatCount(
  targetDate: string,
  baseDate: string,
  config: RepeatConfig,
  interval: number,
  excludeDates: string[],
  instances: Record<string, RepeatInstanceState>,
  endCount: number
): boolean {
  let cursor = baseDate;
  let generatedCount = 0;
  let scannedDays = 0;
  while (daysBetweenIso(cursor, targetDate) >= 0 && scannedDays < COUNT_MAX_SCANNED_DAYS) {
    if (excludeDates.indexOf(cursor) < 0 && matchesRepeatDate(cursor, baseDate, config, interval)) {
      if (!instanceDeleted(instances[cursor])) {
        generatedCount += 1;
        if (cursor === targetDate) {
          return generatedCount <= endCount;
        }
        if (generatedCount >= endCount) {
          return false;
        }
      }
    }
    cursor = addDaysIso(cursor, 1);
    scannedDays += 1;
  }
  return false;
}

function occurrenceEndDate(task: Task, occurrenceDate: string): string {
  if (task.endDate.length === 0 || !isValidIsoDate(task.scheduleDate) || !isValidIsoDate(task.endDate)) {
    return task.endDate;
  }
  const duration = Math.max(0, daysBetweenIso(task.scheduleDate, task.endDate));
  return addDaysIso(occurrenceDate, duration);
}

function overrideString(value: string | null | undefined, fallback: string): string {
  if (value === undefined) {
    return fallback;
  }
  return value === null ? '' : value;
}

function copyAsOccurrence(
  task: Task,
  originalDate: string,
  occurrenceDate: string,
  state: RepeatInstanceState
): Task {
  const occurrence = cloneTask(task);
  occurrence.id = `${task.id}::${originalDate}`;
  occurrence.title = overrideString(state.title, task.title);
  occurrence.note = overrideString(state.note, task.note);
  occurrence.scheduleDate = occurrenceDate;
  occurrence.scheduleTime = overrideString(state.time, task.scheduleTime);
  occurrence.endDate = overrideString(state.endDate, occurrenceEndDate(task, occurrenceDate));
  occurrence.endTime = overrideString(state.endTime, task.endTime);
  const inheritedDeadline = isValidIsoDate(task.deadlineDate)
    ? addDaysIso(originalDate, daysBetweenIso(task.scheduleDate, task.deadlineDate)) : '';
  occurrence.deadlineDate = overrideString(state.deadlineDate, inheritedDeadline);
  occurrence.url = overrideString(state.url, task.url);
  occurrence.priority = overrideString(state.priority, task.priority);
  occurrence.categoryId = overrideString(state.categoryId, task.categoryId);
  occurrence.projectId = overrideString(state.projectId, task.projectId);
  occurrence.kanbanStatus = overrideString(state.kanbanStatus, task.kanbanStatus);
  if (occurrence.projectId !== task.projectId) {
    occurrence.sortOrder = 0;
  }
  occurrence.completed = state.completed === true;
  const completedAt = typeof state.completedTime === 'string' ? Date.parse(state.completedTime) : 0;
  occurrence.completedAt = occurrence.completed && Number.isFinite(completedAt) ? completedAt : 0;
  occurrence.repeatSeriesId = task.id;
  occurrence.repeatInstanceDate = originalDate;
  if (Array.isArray(state.tagIds)) {
    occurrence.tagIds = state.tagIds.slice();
  }
  if (Array.isArray(state.reminderTimes)) {
    occurrence.remindersJson = JSON.stringify(state.reminderTimes);
  }
  if (Array.isArray(state.checklistItems)) {
    occurrence.checklistJson = JSON.stringify(state.checklistItems);
  }
  return occurrence;
}

function occurrenceState(
  instances: Record<string, RepeatInstanceState>,
  originalDate: string
): RepeatInstanceState {
  const state = instances[originalDate];
  return state === undefined ? emptyInstanceState() : state;
}

function occurrenceFromOriginal(
  task: Task,
  config: RepeatConfig,
  baseDate: string,
  originalDate: string,
  occurrenceDate: string,
  state: RepeatInstanceState
): Task {
  if (state.date === null || state.date === '') {
    return copyAsOccurrence(task, originalDate, originalDate, state);
  }
  return copyAsOccurrence(task, originalDate, occurrenceDate, state);
}

export function repeatOccurrences(
  task: Task,
  startDate: string,
  endDate: string,
  maxInstances: number = DEFAULT_MAX_INSTANCES,
  matrixNextAfter: string = ''
): Task[] {
  if (!supportsRepeat(task) || !isValidIsoDate(startDate) || !isValidIsoDate(endDate) ||
    startDate > endDate || task.deleted) {
    return [];
  }
  const config = parseRepeatConfig(task.repeatJson);
  if (config === undefined) {
    return [];
  }
  const baseDate = task.scheduleDate;
  const interval = typeof config.interval === 'number'
    ? Math.max(1, Math.floor(config.interval))
    : 1;
  const endType = typeof config.endType === 'string' ? config.endType : 'never';
  const repeatEndDate = endType === 'date' && isValidIsoDate(config.endDate ?? '')
    ? config.endDate as string
    : '';
  const endCount = endType === 'count' && typeof config.endCount === 'number'
    ? Math.max(0, Math.floor(config.endCount))
    : 0;
  const excludeDates = stringArray(config.excludeDates);
  const instances = config.instances === undefined ? emptyInstances() : config.instances;
  const results: Task[] = [];
  const scannedDates: string[] = [];
  let cursor = endCount > 0 || baseDate >= startDate ? baseDate : startDate;
  let generatedCount = 0;
  let scannedDays = 0;
  const maxScannedDays = endCount > 0 ? COUNT_MAX_SCANNED_DAYS :
    (matrixNextAfter.length > 0 ? QhControlPolicy.repeatMatrixNextMaxScannedDays : DEFAULT_MAX_SCANNED_DAYS);

  // Scan day by day because weekday, lunar and ebbinghaus rules are not arithmetic; both the
  // requested window and the scan length are capped by the shared control policy.
  while (cursor <= endDate && scannedDays < maxScannedDays && results.length < maxInstances) {
    if (repeatEndDate.length > 0 && cursor > repeatEndDate) {
      break;
    }
    scannedDates.push(cursor);
    if (excludeDates.indexOf(cursor) < 0 &&
      matchesRepeatDate(cursor, baseDate, config, interval)) {
      const state = occurrenceState(instances, cursor);
      if (!instanceDeleted(state)) {
        generatedCount += 1;
        if (endCount <= 0 || generatedCount <= endCount) {
          const occurrenceDate = overrideString(state.date, cursor);
          if (isValidIsoDate(occurrenceDate) &&
            occurrenceDate >= startDate && occurrenceDate <= endDate) {
            const item = occurrenceFromOriginal(task, config, baseDate, cursor, occurrenceDate, state);
            results.push(item);
            // Match Android: a postponed row may be overtaken. Sparse moves still run below.
            if (matrixNextAfter.length > 0 && cursor > matrixNextAfter && occurrenceDate > matrixNextAfter &&
              occurrenceDate <= cursor && !item.completed && item.kanbanStatus !== 'abandoned') {
              break;
            }
          }
        }
        if (endCount > 0 && generatedCount >= endCount) {
          break;
        }
      }
    }
    cursor = addDaysIso(cursor, 1);
    scannedDays += 1;
  }

  const instanceDates = Object.keys(instances);
  // Instances moved outside the scanned range must still surface in the requested window, so they
  // are appended separately; withinRepeatCount keeps count-based rules consistent after moves.
  for (let index = 0; index < instanceDates.length && results.length < maxInstances; index += 1) {
    const originalDate = instanceDates[index];
    if (scannedDates.indexOf(originalDate) >= 0 ||
      originalDate < baseDate ||
      (repeatEndDate.length > 0 && originalDate > repeatEndDate) ||
      excludeDates.indexOf(originalDate) >= 0 ||
      !matchesRepeatDate(originalDate, baseDate, config, interval)) {
      continue;
    }
    const state = instances[originalDate];
    if (instanceDeleted(state)) {
      continue;
    }
    if (endCount > 0 &&
      !withinRepeatCount(originalDate, baseDate, config, interval, excludeDates, instances, endCount)) {
      continue;
    }
    const occurrenceDate = overrideString(state.date, originalDate);
    if (isValidIsoDate(occurrenceDate) &&
      occurrenceDate >= startDate && occurrenceDate <= endDate) {
      results.push(occurrenceFromOriginal(
        task,
        config,
        baseDate,
        originalDate,
        occurrenceDate,
        state
      ));
    }
  }

  results.sort((left: Task, right: Task): number => {
    if (left.scheduleDate !== right.scheduleDate) {
      return left.scheduleDate < right.scheduleDate ? -1 : 1;
    }
    const leftTime = left.scheduleTime.length === 0 ? '00:00' : left.scheduleTime;
    const rightTime = right.scheduleTime.length === 0 ? '00:00' : right.scheduleTime;
    if (leftTime !== rightTime) {
      return leftTime < rightTime ? -1 : 1;
    }
    return left.title.localeCompare(right.title);
  });
  return results;
}

/** Resolves one occurrence by its original series date; undefined when excluded, deleted or out of range. */
export function repeatOccurrence(task: Task, originalDate: string): Task | undefined {
  if (!supportsRepeat(task) || !isValidIsoDate(originalDate)) {
    return undefined;
  }
  const config = parseRepeatConfig(task.repeatJson);
  if (config === undefined) {
    return undefined;
  }
  return repeatOccurrenceFromConfig(task, config, originalDate);
}

function repeatOccurrenceFromConfig(task: Task, config: RepeatConfig, originalDate: string): Task | undefined {
  const baseDate = task.scheduleDate;
  const interval = typeof config.interval === 'number'
    ? Math.max(1, Math.floor(config.interval))
    : 1;
  const endType = typeof config.endType === 'string' ? config.endType : 'never';
  if (endType === 'date' && isValidIsoDate(config.endDate ?? '') && originalDate > (config.endDate as string)) {
    return undefined;
  }
  const excludeDates = stringArray(config.excludeDates);
  if (excludeDates.indexOf(originalDate) >= 0 ||
    !matchesRepeatDate(originalDate, baseDate, config, interval)) {
    return undefined;
  }
  const instances = config.instances === undefined ? emptyInstances() : config.instances;
  const state = occurrenceState(instances, originalDate);
  if (instanceDeleted(state)) {
    return undefined;
  }
  const endCount = endType === 'count' && typeof config.endCount === 'number'
    ? Math.max(0, Math.floor(config.endCount))
    : 0;
  if (endCount > 0 &&
    !withinRepeatCount(originalDate, baseDate, config, interval, excludeDates, instances, endCount)) {
    return undefined;
  }
  const occurrenceDate = overrideString(state.date, originalDate);
  if (!isValidIsoDate(occurrenceDate)) {
    return undefined;
  }
  return occurrenceFromOriginal(task, config, baseDate, originalDate, occurrenceDate, state);
}

export function completedRepeatOccurrences(task: Task, from: string, to: string): Task[] {
  const config = parseRepeatConfig(task.repeatJson);
  if (!supportsRepeatExpansion(task) || config === undefined || config.instances === undefined ||
    config.instances === null || !isValidIsoDate(from) || !isValidIsoDate(to) || from > to) {
    return [];
  }
  const start = fromLocalDay(from);
  const end = fromLocalDay(addDaysIso(to, 1));
  const result: Task[] = [];
  for (const original of Object.keys(config.instances)) {
    const state = config.instances[original];
    if (state?.completed === true && typeof state.completedTime === 'string') {
      const time = Date.parse(state.completedTime);
      if (isValidIsoDate(original) && Number.isFinite(time) && time >= start && time < end) {
        const occurrence = repeatOccurrenceFromConfig(task, config, original);
        if (occurrence !== undefined) {
          result.push(occurrence);
        }
      }
    }
  }
  return result;
}

function fromLocalDay(date: string): number {
  return new Date(`${date}T00:00:00`).getTime();
}

export function repeatDeadlineOccurrences(task: Task, from: string, to: string): Task[] {
  const config = parseRepeatConfig(task.repeatJson);
  if (!supportsRepeatExpansion(task) || config === undefined || !isValidIsoDate(from) ||
    !isValidIsoDate(to) || from > to) {
    return [];
  }
  const dates = new Set<string>();
  if (isValidIsoDate(task.deadlineDate)) {
    const offset = daysBetweenIso(task.scheduleDate, task.deadlineDate);
    let original = addDaysIso(from, -offset);
    const end = addDaysIso(to, -offset);
    while (isValidIsoDate(original) && original <= end) {
      dates.add(original);
      original = addDaysIso(original, 1);
    }
  }
  for (const key of Object.keys(config.instances ?? emptyInstances())) {
    const deadline = config.instances?.[key]?.deadlineDate;
    if (isValidIsoDate(key) && typeof deadline === 'string' && isValidIsoDate(deadline) && deadline >= from && deadline <= to) {
      dates.add(key);
    }
  }
  const result: Task[] = [];
  for (const original of dates) {
    const occurrence = repeatOccurrenceFromConfig(task, config, original);
    if (occurrence !== undefined && occurrence.deadlineDate >= from && occurrence.deadlineDate <= to) {
      result.push(occurrence);
    }
  }
  return result;
}

export function movedRepeatOccurrences(task: Task): Task[] {
  const config = parseRepeatConfig(task.repeatJson);
  if (config?.instances === undefined || !supportsRepeatExpansion(task)) {
    return [];
  }
  const instances = config.instances;
  const moved: Task[] = [];
  Object.keys(instances).forEach((originalDate: string) => {
    const projectId = instances[originalDate]?.projectId;
    if (isValidIsoDate(originalDate) && typeof projectId === 'string' && projectId.length > 0 && projectId !== task.projectId) {
      const occurrence = repeatOccurrenceFromConfig(task, config, originalDate);
      if (occurrence !== undefined) {
        moved.push(occurrence);
      }
    }
  });
  return moved;
}

function serializeRepeatConfig(config: RepeatConfig): string {
  return JSON.stringify(config);
}

export function sanitizeInheritedRepeatProjectOverrides(raw: string, allowedTags: Set<string>): string {
  const config = parseRepeatConfig(raw);
  const instances = config?.instances;
  if (config?.enabled !== true || instances === undefined || instances === null) {
    return raw;
  }
  let changed = false;
  Object.keys(instances).forEach((originalDate: string) => {
    const state = instances[originalDate];
    if (state === undefined || state === null || state.projectId !== undefined) {
      return;
    }
    if (Array.isArray(state.tagIds)) {
      const tags = state.tagIds.filter((id: string) => allowedTags.has(id));
      if (tags.length !== state.tagIds.length) {
        state.tagIds = tags;
        changed = true;
      }
    }
    if (typeof state.kanbanStatus === 'string' && state.kanbanStatus.length > 0) {
      state.kanbanStatus = null;
      changed = true;
    }
  });
  return changed ? serializeRepeatConfig(config) : raw;
}

export function withRepeatInstanceCompleted(
  task: Task,
  originalDate: string,
  completed: boolean,
  now: number = Date.now()
): Task {
  const config = baseRepeatConfig(task.repeatJson);
  const instances = config.instances === undefined ? emptyInstances() : config.instances;
  const current = instances[originalDate] === undefined ? emptyInstanceState() : instances[originalDate];
  current.completedTime = completed
    ? (current.completed === true ? current.completedTime : new Date(now).toISOString()) : undefined;
  current.completed = completed;
  current.modifiedAt = new Date(now).toISOString();
  instances[originalDate] = current;
  config.instances = instances;
  const updated = cloneTask(task);
  updated.repeatJson = serializeRepeatConfig(config);
  updated.updatedAt = now;
  updated.dirty = true;
  return updated;
}

export function withRepeatInstanceSkipped(
  task: Task,
  originalDate: string,
  now: number = Date.now()
): Task {
  const config = baseRepeatConfig(task.repeatJson);
  const excluded = stringArray(config.excludeDates);
  if (excluded.indexOf(originalDate) < 0) {
    excluded.push(originalDate);
  }
  config.excludeDates = excluded;
  const instances = config.instances === undefined ? emptyInstances() : config.instances;
  const remaining: Record<string, RepeatInstanceState> = {};
  Object.keys(instances).forEach((key: string) => {
    if (key !== originalDate) {
      remaining[key] = instances[key];
    }
  });
  config.instances = remaining;
  const updated = cloneTask(task);
  updated.repeatJson = serializeRepeatConfig(config);
  updated.updatedAt = now;
  updated.dirty = true;
  return updated;
}

export enum RepeatInstanceEditScope {
  all,
  schedule,
  timeSlot,
  project
}

export function withRepeatInstanceEdits(
  task: Task,
  originalDate: string,
  occurrence: Task,
  now: number = Date.now(),
  scope: RepeatInstanceEditScope = RepeatInstanceEditScope.all
): Task {
  const config = baseRepeatConfig(task.repeatJson);
  const instances = config.instances === undefined ? emptyInstances() : config.instances;
  const current = instances[originalDate] === undefined ? emptyInstanceState() : instances[originalDate];
  // Only the fields selected by the edit scope are stored, so "this occurrence only" edits keep
  // inheriting everything else from the series.
  if (scope !== RepeatInstanceEditScope.project) {
    current.date = occurrence.scheduleDate.length > 0 ? occurrence.scheduleDate : originalDate;
    current.endDate = occurrence.endDate.length > 0 ? occurrence.endDate : null;
  }
  if (scope === RepeatInstanceEditScope.all || scope === RepeatInstanceEditScope.project) {
    current.projectId = occurrence.projectId;
    current.tagIds = occurrence.tagIds.slice();
    current.kanbanStatus = occurrence.kanbanStatus.length > 0 ? occurrence.kanbanStatus : null;
  }
  if (scope === RepeatInstanceEditScope.timeSlot || scope === RepeatInstanceEditScope.all) {
    current.time = occurrence.scheduleTime.length > 0 ? occurrence.scheduleTime : null;
    current.endTime = occurrence.endTime.length > 0 ? occurrence.endTime : null;
  }
  if (scope === RepeatInstanceEditScope.all) {
    current.title = occurrence.title.trim();
    current.note = occurrence.note;
    const previous = repeatOccurrence(task, originalDate);
    if (previous !== undefined && previous.deadlineDate !== occurrence.deadlineDate) {
      current.deadlineDate = occurrence.deadlineDate.length > 0 ? occurrence.deadlineDate : null;
    }
    current.url = occurrence.url.length > 0 ? occurrence.url : null;
    current.priority = occurrence.priority;
    current.categoryId = occurrence.categoryId;
    current.completedTime = occurrence.completed
      ? (current.completed === true ? current.completedTime :
        new Date(occurrence.completedAt > 0 ? occurrence.completedAt : now).toISOString()) : undefined;
    current.completed = occurrence.completed;
    current.reminderTimes = parseReminderArray(occurrence.remindersJson);
    current.checklistItems = parseChecklistArray(occurrence.checklistJson);
  }
  current.modifiedAt = new Date(now).toISOString();
  instances[originalDate] = current;
  config.instances = instances;
  const updated = cloneTask(task);
  updated.repeatJson = serializeRepeatConfig(config);
  updated.updatedAt = now;
  updated.dirty = true;
  return updated;
}

export function withRepeatScheduleRestored(task: Task, before: Task, originalDate: string, now: number): Task {
  const config = baseRepeatConfig(task.repeatJson);
  const instances = config.instances ?? emptyInstances();
  const current = instances[originalDate] ?? emptyInstanceState();
  // Undo restores exactly the previous override fields; unrelated instance state stays untouched.
  const previous = baseRepeatConfig(before.repeatJson).instances?.[originalDate];
  current.date = previous?.date;
  current.time = previous?.time;
  current.endDate = previous?.endDate;
  current.endTime = previous?.endTime;
  current.modifiedAt = new Date(now).toISOString();
  instances[originalDate] = current;
  config.instances = instances;
  const updated = cloneTask(task);
  updated.repeatJson = serializeRepeatConfig(config);
  return updated;
}

export function withRepeatBoardChange(task: Task, originalDate: string, columnId: string, completed: boolean,
  now: number, restore: Task | undefined = undefined): Task {
  const config = baseRepeatConfig(task.repeatJson);
  const instances = config.instances ?? emptyInstances();
  const current = instances[originalDate] ?? emptyInstanceState();
  if (restore !== undefined) {
    const previous = baseRepeatConfig(restore.repeatJson).instances?.[originalDate];
    current.kanbanStatus = previous?.kanbanStatus;
    current.completed = previous?.completed;
    current.completedTime = previous?.completedTime;
  } else {
    current.kanbanStatus = columnId.length > 0 ? columnId : null;
    current.completedTime = completed
      ? (current.completed === true ? current.completedTime : new Date(now).toISOString()) : undefined;
    current.completed = completed;
  }
  current.modifiedAt = new Date(now).toISOString();
  instances[originalDate] = current;
  config.instances = instances;
  const updated = cloneTask(task);
  updated.repeatJson = serializeRepeatConfig(config);
  return updated;
}

export function syncRepeatDateAnchor(raw: string, date: string): string {
  const config = parseRepeatConfig(raw);
  if (config === undefined || config.enabled !== true) {
    return raw;
  }
  const parts = parseParts(date);
  if (parts === undefined) {
    return raw;
  }
  if (config.type === 'yearly') {
    config.months = [parts[1]];
    config.monthDays = [parts[2]];
    return JSON.stringify(config);
  }
  if (config.type === 'yearly_lunar') {
    const lunar = LunarCalendar.fromSolar(date);
    if (lunar === null) {
      return raw;
    }
    config.lunarMonth = lunar.month;
    config.lunarDay = lunar.day;
    config.lunarLeap = lunar.isLeapMonth;
    return JSON.stringify(config);
  }
  return raw;
}

export function repeatRuleLabel(raw: string): string {
  const config = parseRepeatConfig(raw);
  if (config === undefined || config.enabled !== true) {
    return '不重复';
  }
  const interval = typeof config.interval === 'number'
    ? Math.max(1, Math.floor(config.interval))
    : 1;
  const type = config.type === undefined ? '' : config.type;
  let label = '自定义规则';
  if (type === 'daily') {
    label = interval === 1 ? '每天' : `每 ${interval} 天`;
  } else if (type === 'weekly') {
    const weekNames: string[] = ['周日', '周一', '周二', '周三', '周四', '周五', '周六'];
    const selected = intArray(config.weekDays)
      .filter((day: number) => day >= 0 && day <= 6)
      .filter((day: number, index: number, values: number[]) => values.indexOf(day) === index)
      .sort((left: number, right: number): number => left - right)
      .map((day: number) => weekNames[day])
      .join('、');
    label = (interval === 1 ? '每周' : `每 ${interval} 周`) + (selected.length > 0 ? ` ${selected}` : '');
  } else if (type === 'monthly') {
    const days = intArray(config.monthDays)
      .filter((day: number) => day >= 1 && day <= 31)
      .filter((day: number, index: number, values: number[]) => values.indexOf(day) === index)
      .sort((left: number, right: number): number => left - right)
      .join('、');
    label = (interval === 1 ? '每月' : `每 ${interval} 月`) + (days.length > 0 ? ` ${days} 日` : '');
  } else if (type === 'yearly') {
    const months = intArray(config.months);
    const days = intArray(config.monthDays);
    label = months.length === 1 && days.length === 1
      ? `每年 ${months[0]}月${days[0]}日`
      : (interval === 1 ? '每年' : `每 ${interval} 年`);
  } else if (type === 'yearly_lunar') {
    const lunarMonth = typeof config.lunarMonth === 'number' ? Math.floor(config.lunarMonth) : 0;
    const lunarDay = typeof config.lunarDay === 'number' ? Math.floor(config.lunarDay) : 0;
    const prefix = interval === 1 ? '每年' : `每 ${interval} 年`;
    label = lunarMonth >= 1 && lunarDay >= 1
      ? `${prefix}${LunarCalendar.repeatLabel(lunarMonth, lunarDay, config.lunarLeap === true)}`
      : prefix;
  }
  if (config.endType === 'date' && typeof config.endDate === 'string' && config.endDate.length > 0) {
    label += `，至 ${config.endDate}`;
  } else if (config.endType === 'count' &&
    typeof config.endCount === 'number' && config.endCount > 0) {
    label += `，共 ${config.endCount} 次`;
  }
  return label;
}

export function repeatPriorityLabel(priority: string): string {
  return priority === TaskPriority.none ? '' : `${TaskPriority.label(priority)}优先级`;
}

// Natural-language quick-add parser shared in behavior with Android QuickAddTextParser.kt: extracts a
// date, clock time, advance reminder, priority, #tags and @project, then returns the remaining text
// as the title. Tokens are removed right-to-left so earlier indices stay valid. Bare URLs are
// treated as a title only. All date math is date-only and "today" is injected for testability.
import { TaskPriority } from './TaskModels';
import {
  addDaysIso,
  daysBetweenIso,
  daysInMonth,
  isValidIsoDate,
  weekdayIso
} from './RepeatProjection';
import { todayIso } from './TaskLogic';

class DateMatchData {
  index: number;
  length: number;
  value: string;
  periodHint: string = '';

  constructor(index: number, length: number, value: string, periodHint: string = '') {
    this.index = index;
    this.length = length;
    this.value = value;
    this.periodHint = periodHint;
  }
}

class TimeMatchData {
  index: number;
  length: number;
  hour: number;
  minute: number;
  period: string;

  constructor(index: number, length: number, hour: number, minute: number, period: string) {
    this.index = index;
    this.length = length;
    this.hour = hour;
    this.minute = minute;
    this.period = period;
  }
}

class AdvanceMatchData {
  index: number;
  length: number;
  minutes: number;

  constructor(index: number, length: number, minutes: number) {
    this.index = index;
    this.length = length;
    this.minutes = minutes;
  }
}

export class ParsedQuickAdd {
  title: string = '';
  dueDate: string = '';
  time: string = '';
  reminderTime: string = '';
  advanceMinutes: number = 0;
  priority: string = TaskPriority.none;
  tagNames: string[] = [];
  projectName: string = '';
  advanceIgnored: boolean = false;
}

const ISO_DATE = /(?<!\d)(\d{4})[-/.](\d{1,2})[-/.](\d{1,2})(?!\d)/g;
const CHINESE_DATE = /(?:(\d{4})年)?(\d{1,2})月(\d{1,2})[日号]?/g;
const NEXT_MONTH_DATE = /下个?月\s*(\d{1,2})[日号]?/g;
const MONTH_END = /下个?月底|这个月底|本月底|月底/g;
const RELATIVE_DATE = /大后天|后天|明天|明早|今晚|今天/g;
const RELATIVE_DAYS = /(?<!\d)(\d{1,3})\s*天后(?!\d)/g;
const RELATIVE_WEEKS = /(?<!\d)(\d{1,2})\s*周后(?!\d)/g;
const WEEKDAY_DATE = /(下下|下|本|这)?(?:周|星期)([一二三四五六日天])/g;
const WEEKEND_DATE = /(下|本|这)?周末/g;
const PRIORITY_TOKEN = /!([高中低]|p[123])/gi;
const TAG_TOKEN = /#([A-Za-z0-9_\-\u4e00-\u9fff]{1,32})/g;
const PROJECT_TOKEN = /@([A-Za-z0-9_\-\u4e00-\u9fff]{1,60})/g;
const ADVANCE_REMINDER = /提前\s*(半小时|半(?:个)?小时|(\d{1,3})\s*分钟|(\d{1,2})\s*(?:个)?小时)/g;
const CLOCK_TIME = /((上午|下午|晚上|中午|早上|早晨|凌晨)\s*)?(\d{1,2})\s*[:：]\s*(\d{2})(?:\s*(AM|PM))?/gi;
const CHINESE_TIME = /((上午|下午|晚上|中午|早上|早晨|凌晨)\s*)?(\d{1,2}|[一二两三四五六七八九十]+)\s*(?:点|时)(?:(半)|(\d{1,2})\s*分?)?(?:\s*(AM|PM))?/gi;

function isDigit(value: string): boolean {
  return value.length === 1 && value >= '0' && value <= '9';
}

function isWordChar(value: string): boolean {
  if (value.length === 0) {
    return false;
  }
  return isDigit(value) ||
    (value >= 'A' && value <= 'Z') ||
    (value >= 'a' && value <= 'z') ||
    value === '_';
}

function validBoundary(text: string, index: number, length: number, wordBoundary: boolean): boolean {
  const before = index > 0 ? text.substring(index - 1, index) : '';
  const afterIndex = index + length;
  const after = afterIndex < text.length ? text.substring(afterIndex, afterIndex + 1) : '';
  if (wordBoundary) {
    return !isWordChar(before) && !isWordChar(after);
  }
  return !isDigit(before) && !isDigit(after);
}

function firstMatch(pattern: RegExp, text: string, checkBoundary: boolean = false): RegExpExecArray | undefined {
  pattern.lastIndex = 0;
  let match: RegExpExecArray | null = pattern.exec(text);
  while (match !== null) {
    if (!checkBoundary || validBoundary(text, match.index, match[0].length, true)) {
      return match;
    }
    match = pattern.exec(text);
  }
  return undefined;
}

function allMatches(pattern: RegExp, text: string, checkBoundary: boolean = false): RegExpExecArray[] {
  const matches: RegExpExecArray[] = [];
  pattern.lastIndex = 0;
  let match: RegExpExecArray | null = pattern.exec(text);
  while (match !== null) {
    if (!checkBoundary || validBoundary(text, match.index, match[0].length, true)) {
      matches.push(match);
    }
    match = pattern.exec(text);
  }
  return matches;
}

function removeRange(text: string, index: number, length: number): string {
  return text.substring(0, index) + text.substring(index + length);
}

function removeRanges(text: string, start: number[], length: number[]): string {
  // Remove matches from the end first so the indices of earlier matches remain valid.
  let result = text;
  const order: number[] = [];
  for (let index = 0; index < start.length; index += 1) {
    order.push(index);
  }
  order.sort((left: number, right: number): number => start[right] - start[left]);
  for (let index = 0; index < order.length; index += 1) {
    const item = order[index];
    result = removeRange(result, start[item], length[item]);
  }
  return result;
}

function isoFromParts(year: number, month: number, day: number): string {
  if (year < 1 || month < 1 || month > 12 || day < 1 || day > daysInMonth(year, month)) {
    return '';
  }
  const monthText = month < 10 ? `0${month}` : `${month}`;
  const dayText = day < 10 ? `0${day}` : `${day}`;
  return `${year}-${monthText}-${dayText}`;
}

function monthEndDate(today: string, nextMonth: boolean): string {
  const parts = today.split('-');
  let year = Number(parts[0]);
  let month = Number(parts[1]);
  if (nextMonth) {
    month += 1;
    if (month > 12) {
      year += 1;
      month = 1;
    }
  }
  return isoFromParts(year, month, daysInMonth(year, month));
}

function nextMonthDate(today: string, day: number): string {
  const parts = today.split('-');
  let year = Number(parts[0]);
  let month = Number(parts[1]) + 1;
  if (month > 12) {
    year += 1;
    month = 1;
  }
  return isoFromParts(year, month, Math.min(Math.max(day, 1), daysInMonth(year, month)));
}

function weekdayNumber(label: string): number {
  if (label === '一') {
    return 1;
  }
  if (label === '二') {
    return 2;
  }
  if (label === '三') {
    return 3;
  }
  if (label === '四') {
    return 4;
  }
  if (label === '五') {
    return 5;
  }
  if (label === '六') {
    return 6;
  }
  return 7;
}

function findDate(text: string, today: string): DateMatchData | undefined {
  const matches: DateMatchData[] = [];
  const iso = firstMatch(ISO_DATE, text);
  if (iso !== undefined) {
    const value = isoFromParts(Number(iso[1]), Number(iso[2]), Number(iso[3]));
    if (value.length > 0) {
      matches.push(new DateMatchData(iso.index, iso[0].length, value));
    }
  }
  const chinese = firstMatch(CHINESE_DATE, text);
  if (chinese !== undefined) {
    const parts = today.split('-');
    const explicitYear = chinese[1] !== undefined && chinese[1].length > 0
      ? Number(chinese[1])
      : Number(parts[0]);
    let value = isoFromParts(explicitYear, Number(chinese[2]), Number(chinese[3]));
    // A month/day without a year means the next upcoming occurrence: if it would be more than a
    // month in the past, roll it into next year.
    if (value.length > 0 &&
      (chinese[1] === undefined || chinese[1].length === 0) &&
      daysBetweenIso(value, today) > 31) {
      value = `${explicitYear + 1}${value.substring(4)}`;
    }
    if (value.length > 0) {
      matches.push(new DateMatchData(chinese.index, chinese[0].length, value));
    }
  }
  const nextMonth = firstMatch(NEXT_MONTH_DATE, text);
  if (nextMonth !== undefined) {
    matches.push(new DateMatchData(
      nextMonth.index,
      nextMonth[0].length,
      nextMonthDate(today, Number(nextMonth[1]))
    ));
  }
  const monthEnd = firstMatch(MONTH_END, text);
  if (monthEnd !== undefined) {
    matches.push(new DateMatchData(
      monthEnd.index,
      monthEnd[0].length,
      monthEndDate(today, monthEnd[0].startsWith('下'))
    ));
  }
  const relative = firstMatch(RELATIVE_DATE, text);
  if (relative !== undefined) {
    const value = relative[0];
    const offset = value === '今天' || value === '今晚'
      ? 0
      : (value === '明天' || value === '明早' ? 1 : (value === '后天' ? 2 : 3));
    const hint = value === '今晚' ? '晚上' : (value === '明早' ? '早上' : '');
    matches.push(new DateMatchData(
      relative.index,
      relative[0].length,
      addDaysIso(today, offset),
      hint
    ));
  }
  const days = firstMatch(RELATIVE_DAYS, text);
  if (days !== undefined) {
    matches.push(new DateMatchData(
      days.index,
      days[0].length,
      addDaysIso(today, Number(days[1]))
    ));
  }
  const weeks = firstMatch(RELATIVE_WEEKS, text);
  if (weeks !== undefined) {
    matches.push(new DateMatchData(
      weeks.index,
      weeks[0].length,
      addDaysIso(today, Number(weeks[1]) * 7)
    ));
  }
  const weekdayMatch = firstMatch(WEEKDAY_DATE, text);
  if (weekdayMatch !== undefined) {
    const todayWeekday = weekdayIso(today);
    const mondayDelta = todayWeekday === 0 ? 6 : todayWeekday - 1;
    const weekStart = addDaysIso(today, -mondayDelta);
    let candidate = addDaysIso(weekStart, weekdayNumber(weekdayMatch[2]) - 1);
    const prefix = weekdayMatch[1] === undefined ? '' : weekdayMatch[1];
    // Without a prefix, a weekday that already passed this week means next week (Monday-first).
    if (prefix === '下') {
      candidate = addDaysIso(candidate, 7);
    } else if (prefix === '下下') {
      candidate = addDaysIso(candidate, 14);
    } else if (prefix.length === 0 && candidate < today) {
      candidate = addDaysIso(candidate, 7);
    }
    matches.push(new DateMatchData(weekdayMatch.index, weekdayMatch[0].length, candidate));
  }
  const weekend = firstMatch(WEEKEND_DATE, text);
  if (weekend !== undefined) {
    const todayWeekday = weekdayIso(today);
    const daysUntilSunday = (7 - todayWeekday) % 7;
    let candidate = addDaysIso(today, daysUntilSunday);
    if (weekend[1] === '下') {
      candidate = addDaysIso(candidate, 7);
    }
    matches.push(new DateMatchData(weekend.index, weekend[0].length, candidate));
  }
  matches.sort((left: DateMatchData, right: DateMatchData): number => left.index - right.index);
  return matches.length > 0 ? matches[0] : undefined;
}

function parseChineseNumber(value: string): number {
  if (/^\d+$/.test(value)) {
    return Number(value);
  }
  if (value.indexOf('十') >= 0) {
    const pieces = value.split('十');
    const tens = pieces[0].length === 0 ? 1 : chineseDigit(pieces[0]);
    const ones = pieces.length < 2 || pieces[1].length === 0 ? 0 : chineseDigit(pieces[1]);
    return tens < 0 || ones < 0 ? -1 : tens * 10 + ones;
  }
  return value.length === 1 ? chineseDigit(value) : -1;
}

function chineseDigit(value: string): number {
  if (value === '零') {
    return 0;
  }
  if (value === '一') {
    return 1;
  }
  if (value === '二' || value === '两') {
    return 2;
  }
  if (value === '三') {
    return 3;
  }
  if (value === '四') {
    return 4;
  }
  if (value === '五') {
    return 5;
  }
  if (value === '六') {
    return 6;
  }
  if (value === '七') {
    return 7;
  }
  if (value === '八') {
    return 8;
  }
  if (value === '九') {
    return 9;
  }
  return -1;
}

function timeWithPeriod(hour: number, minute: number, period: string): string {
  // Period words only adjust ambiguous 12-hour values; 12 AM maps to 00 and 12 PM stays 12.
  let resolvedHour = hour;
  const upper = period.toUpperCase();
  if ((period === '下午' || period === '晚上' || upper === 'PM') && hour >= 1 && hour <= 11) {
    resolvedHour += 12;
  }
  if ((period === '上午' || period === '早上' || period === '早晨' ||
    period === '凌晨' || upper === 'AM') && hour === 12) {
    resolvedHour = 0;
  }
  if (period === '中午' && hour >= 1 && hour <= 10) {
    resolvedHour += 12;
  }
  const hourText = resolvedHour < 10 ? `0${resolvedHour}` : `${resolvedHour}`;
  const minuteText = minute < 10 ? `0${minute}` : `${minute}`;
  return `${hourText}:${minuteText}`;
}

function findTime(text: string, datePeriod: string): TimeMatchData | undefined {
  const clock = firstMatch(CLOCK_TIME, text);
  if (clock !== undefined) {
    const hour = Number(clock[3]);
    const minute = Number(clock[4]);
    const period = clock[2] !== undefined && clock[2].length > 0
      ? clock[2]
      : (clock[5] !== undefined ? clock[5] : datePeriod);
    if (hour >= 0 && hour <= 23 && minute >= 0 && minute <= 59) {
      return new TimeMatchData(clock.index, clock[0].length, hour, minute, period);
    }
    return new TimeMatchData(clock.index, clock[0].length, -1, -1, period);
  }
  const chinese = firstMatch(CHINESE_TIME, text);
  if (chinese !== undefined) {
    const hour = parseChineseNumber(chinese[3]);
    const minute = chinese[4] !== undefined && chinese[4].length > 0
      ? 30
      : (chinese[5] !== undefined && chinese[5].length > 0 ? Number(chinese[5]) : 0);
    const period = chinese[2] !== undefined && chinese[2].length > 0
      ? chinese[2]
      : (chinese[6] !== undefined ? chinese[6] : datePeriod);
    if (hour >= 0 && hour <= 23 && minute >= 0 && minute <= 59) {
      return new TimeMatchData(chinese.index, chinese[0].length, hour, minute, period);
    }
    return new TimeMatchData(chinese.index, chinese[0].length, -1, -1, period);
  }
  return undefined;
}

function findAdvance(text: string): AdvanceMatchData | undefined {
  const match = firstMatch(ADVANCE_REMINDER, text);
  if (match === undefined) {
    return undefined;
  }
  let minutes = 30;
  if (match[2] !== undefined && match[2].length > 0) {
    minutes = Number(match[2]);
  } else if (match[3] !== undefined && match[3].length > 0) {
    minutes = Number(match[3]) * 60;
  }
  return new AdvanceMatchData(match.index, match[0].length, minutes);
}

function clockMinutes(time: string): number {
  if (time.length !== 5) {
    return 0;
  }
  return Number(time.substring(0, 2)) * 60 + Number(time.substring(3, 5));
}

function shiftTime(time: string, minutes: number): string {
  if (time.length !== 5) {
    return time;
  }
  const hour = Number(time.substring(0, 2));
  const minute = Number(time.substring(3, 5));
  let total = hour * 60 + minute + minutes;
  total = ((total % 1440) + 1440) % 1440;
  const newHour = Math.floor(total / 60);
  const newMinute = total % 60;
  return `${newHour < 10 ? '0' : ''}${newHour}:${newMinute < 10 ? '0' : ''}${newMinute}`;
}

function normalizeTitle(text: string): string {
  return text
    .replace(/^[\s,，、;；:：]+/, '')
    .replace(/[\s,，、;；:：]+$/, '')
    .replace(/\s{2,}/g, ' ')
    .trim();
}

export function parseQuickAdd(input: string, today: string = todayIso()): ParsedQuickAdd {
  const result = new ParsedQuickAdd();
  const trimmed = input.trim();
  if (/^https?:\/\/\S+$/i.test(trimmed)) {
    result.title = trimmed;
    return result;
  }
  let working = input;
  const metadataStarts: number[] = [];
  const metadataLengths: number[] = [];

  const priorityMatches = allMatches(PRIORITY_TOKEN, input, true);
  if (priorityMatches.length > 0) {
    const token = priorityMatches[0][1].toLowerCase();
    result.priority = token === '高' || token === 'p1'
      ? TaskPriority.high
      : (token === '中' || token === 'p2'
        ? TaskPriority.medium
        : (token === '低' || token === 'p3' ? TaskPriority.low : TaskPriority.none));
  }
  const tagsSeen: string[] = [];
  allMatches(TAG_TOKEN, input, true).forEach((match: RegExpExecArray) => {
    const name = match[1].trim();
    const lower = name.toLowerCase();
    if (name.length > 0 && tagsSeen.indexOf(lower) < 0) {
      tagsSeen.push(lower);
      result.tagNames.push(name);
    }
  });
  const project = firstMatch(PROJECT_TOKEN, input, true);
  if (project !== undefined) {
    result.projectName = project[1].trim();
  }
  const metadata = allMatches(PRIORITY_TOKEN, input, true)
    .concat(allMatches(TAG_TOKEN, input, true))
    .concat(allMatches(PROJECT_TOKEN, input, true));
  metadata.forEach((match: RegExpExecArray) => {
    metadataStarts.push(match.index);
    metadataLengths.push(match[0].length);
  });
  working = removeRanges(working, metadataStarts, metadataLengths);

  const dateMatch = findDate(working, today);
  if (dateMatch !== undefined) {
    result.dueDate = dateMatch.value;
    working = removeRange(working, dateMatch.index, dateMatch.length);
  }
  const timeMatch = findTime(working, dateMatch === undefined ? '' : dateMatch.periodHint);
  if (timeMatch !== undefined) {
    if (timeMatch.hour >= 0) {
      result.time = timeWithPeriod(timeMatch.hour, timeMatch.minute, timeMatch.period);
    }
    working = removeRange(working, timeMatch.index, timeMatch.length);
  }
  if (result.time.length > 0) {
    const advance = findAdvance(working);
    if (advance !== undefined) {
      // A reminder that would fall on the previous day is dropped: the parsed task has no date to
      // anchor it, so keep the due time and flag the ignored advance.
      const crossesMidnight = advance.minutes > clockMinutes(result.time);
      result.advanceMinutes = crossesMidnight ? 0 : advance.minutes;
      result.advanceIgnored = crossesMidnight;
      result.reminderTime = crossesMidnight ? result.time : shiftTime(result.time, -advance.minutes);
      working = removeRange(working, advance.index, advance.length);
    } else {
      result.reminderTime = result.time;
    }
  }
  result.title = normalizeTitle(working);
  if (result.priority.length === 0) {
    result.priority = TaskPriority.none;
  }
  return result;
}

export function quickAddDateLabel(isoDate: string, today: string = todayIso()): string {
  if (!isValidIsoDate(isoDate)) {
    return '';
  }
  if (isoDate === today) {
    return '今天';
  }
  if (isoDate === addDaysIso(today, 1)) {
    return '明天';
  }
  const parts = isoDate.split('-');
  return `${Number(parts[1])}月${Number(parts[2])}日`;
}

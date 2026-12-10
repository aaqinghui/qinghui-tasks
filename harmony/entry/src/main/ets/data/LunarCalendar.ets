// Lunar calendar, solar terms and festival annotations over the generated 1900–2100 table in
// LunarCalendarData.ets (regenerate from design/parity/lunar-calendar.json, never edit by hand).
// All inputs and outputs are date-only civil ISO strings with no timezone conversion. Festival
// priority is statutory > common > observance, and the optional 休/班 badge follows
// LUNAR_SCHEDULES. Counterpart: Android LunarCalendar.kt (same table and rules).
import {
  LUNAR_FESTIVALS,
  LUNAR_INFO,
  LUNAR_SCHEDULES,
  LunarFestivalData,
  LunarYearScheduleData,
  LUNAR_SOLAR_TERM_CORRECTIONS,
  SOLAR_TERM_INFO,
  SOLAR_TERM_NAMES
} from './LunarCalendarData';

const DAY_MS: number = 24 * 60 * 60 * 1000;
const FIRST_YEAR: number = 1900;
const LAST_YEAR: number = 2100;
const BASE_EPOCH_DAY: number = Date.UTC(FIRST_YEAR, 0, 31) / DAY_MS;
const SOLAR_TERM_EPOCH_MILLIS: number = Date.UTC(FIRST_YEAR, 0, 6, 2, 5);

interface LunarDateParts {
  year: number;
  month: number;
  day: number;
  epochDay: number;
}

function pad2(value: number): string {
  return value < 10 ? `0${value}` : `${value}`;
}

function daysInMonth(year: number, month: number): number {
  if (month === 2) {
    const leap = (year % 4 === 0 && year % 100 !== 0) || year % 400 === 0;
    return leap ? 29 : 28;
  }
  if (month === 4 || month === 6 || month === 9 || month === 11) {
    return 30;
  }
  return 31;
}

function parseIso(value: string): LunarDateParts | null {
  if (!/^\d{4}-\d{2}-\d{2}$/.test(value)) {
    return null;
  }
  const year = Number(value.substring(0, 4));
  const month = Number(value.substring(5, 7));
  const day = Number(value.substring(8, 10));
  // Date.UTC treats 0-99 as 1900-1999; the lunar engine never needs those years.
  if (year < 100 || month < 1 || month > 12 || day < 1 || day > daysInMonth(year, month)) {
    return null;
  }
  const epochDay = Math.floor(Date.UTC(year, month - 1, day) / DAY_MS);
  const parts: LunarDateParts = {
    year: year,
    month: month,
    day: day,
    epochDay: epochDay
  };
  return parts;
}

function isoFromEpochDay(epochDay: number): string {
  const date = new Date(epochDay * DAY_MS);
  return `${date.getUTCFullYear()}-${pad2(date.getUTCMonth() + 1)}-${pad2(date.getUTCDate())}`;
}

function isoWeekday(epochDay: number): number {
  const sundayFirst = new Date(epochDay * DAY_MS).getUTCDay();
  return sundayFirst === 0 ? 7 : sundayFirst;
}

function emptyYearDayCache(): number[] {
  const values: number[] = [];
  for (let index = 0; index <= LAST_YEAR - FIRST_YEAR; index++) {
    values.push(0);
  }
  return values;
}

const YEAR_DAY_CACHE: number[] = emptyYearDayCache();

// Year lengths are computed once; the generated table is immutable, so caching is safe and keeps
// month projections cheap.
function leapMonthForYear(year: number): number {
  if (year < FIRST_YEAR || year > LAST_YEAR) {
    return 0;
  }
  return LUNAR_INFO[year - FIRST_YEAR] & 0x0f;
}

function leapDays(year: number): number {
  if (leapMonthForYear(year) === 0) {
    return 0;
  }
  return (LUNAR_INFO[year - FIRST_YEAR] & 0x10000) !== 0 ? 30 : 29;
}

function monthDays(year: number, month: number): number {
  return (LUNAR_INFO[year - FIRST_YEAR] & (0x10000 >> month)) !== 0 ? 30 : 29;
}

function yearDays(year: number): number {
  const index = year - FIRST_YEAR;
  if (index < 0 || index >= YEAR_DAY_CACHE.length) {
    return 0;
  }
  const cached = YEAR_DAY_CACHE[index];
  if (cached !== 0) {
    return cached;
  }
  let days = 0;
  for (let month = 1; month <= 12; month++) {
    days += monthDays(year, month);
  }
  days += leapDays(year);
  YEAR_DAY_CACHE[index] = days;
  return days;
}

function fromSolarEpochDay(epochDay: number): LunarDate | null {
  let offset = epochDay - BASE_EPOCH_DAY;
  if (offset < 0) {
    return null;
  }
  let year = FIRST_YEAR;
  // Walk whole lunar years first, then months, stopping at the leap month in its correct position.
  while (year <= LAST_YEAR && offset >= yearDays(year)) {
    offset -= yearDays(year);
    year++;
  }
  if (year > LAST_YEAR) {
    return null;
  }
  const leap = leapMonthForYear(year);
  let days = offset;
  for (let month = 1; month <= 12; month++) {
    const length = monthDays(year, month);
    if (days < length) {
      return new LunarDate(year, month, days + 1, false);
    }
    days -= length;
    if (leap === month) {
      const leapLength = leapDays(year);
      if (days < leapLength) {
        return new LunarDate(year, month, days + 1, true);
      }
      days -= leapLength;
    }
  }
  return null;
}

function buildSolarTermCorrections(): Map<string, number> {
  const result = new Map<string, number>();
  for (let index = 0; index < LUNAR_SOLAR_TERM_CORRECTIONS.length; index++) {
    const item = LUNAR_SOLAR_TERM_CORRECTIONS[index];
    const parts = parseIso(item.date);
    if (parts !== null) {
      result.set(`${item.year}-${item.termIndex}`, parts.epochDay);
    }
  }
  return result;
}

const SOLAR_TERM_CORRECTION_EPOCH_DAYS: Map<string, number> = buildSolarTermCorrections();
const SOLAR_LUNAR_CACHE: Map<number, LunarDate> = new Map<number, LunarDate>();

function solarTermEpochDay(year: number, index: number): number {
  const corrected = SOLAR_TERM_CORRECTION_EPOCH_DAYS.get(`${year}-${index}`);
  if (corrected !== undefined) {
    return corrected;
  }
  const millis = Math.floor(31556925974.7 * (year - FIRST_YEAR)) +
    SOLAR_TERM_INFO[index] * 60000 + SOLAR_TERM_EPOCH_MILLIS;
  return Math.floor(millis / DAY_MS);
}

function solarTermForParts(parts: LunarDateParts): string {
  if (parts.year < FIRST_YEAR || parts.year > LAST_YEAR) {
    return '';
  }
  const first = (parts.month - 1) * 2;
  for (let index = first; index <= first + 1; index++) {
    if (solarTermEpochDay(parts.year, index) === parts.epochDay) {
      return SOLAR_TERM_NAMES[index];
    }
  }
  return '';
}

function lunarDayLabel(lunar: LunarDate): string {
  return lunar.day === 1
    ? LunarCalendar.monthName(lunar.month, lunar.isLeapMonth)
    : LunarCalendar.dayName(lunar.day);
}

function appendAll(target: LunarFestivalData[], source: LunarFestivalData[] | undefined): void {
  if (source === undefined) {
    return;
  }
  for (let index = 0; index < source.length; index++) {
    target.push(source[index]);
  }
}

function buildSolarFestivals(): Map<number, LunarFestivalData[]> {
  const result = new Map<number, LunarFestivalData[]>();
  for (let index = 0; index < LUNAR_FESTIVALS.length; index++) {
    const festival = LUNAR_FESTIVALS[index];
    if (festival.solarMonth <= 0) {
      continue;
    }
    const key = festival.solarMonth * 100 + festival.solarDay;
    const bucket = result.get(key);
    if (bucket === undefined) {
      result.set(key, [festival]);
    } else {
      bucket.push(festival);
    }
  }
  return result;
}

function buildLunarFestivals(): Map<number, LunarFestivalData[]> {
  const result = new Map<number, LunarFestivalData[]>();
  for (let index = 0; index < LUNAR_FESTIVALS.length; index++) {
    const festival = LUNAR_FESTIVALS[index];
    if (festival.lunarMonth <= 0) {
      continue;
    }
    const key = festival.lunarMonth * 100 + festival.lunarDay;
    const bucket = result.get(key);
    if (bucket === undefined) {
      result.set(key, [festival]);
    } else {
      bucket.push(festival);
    }
  }
  return result;
}

function buildSolarTermFestivals(): Map<string, LunarFestivalData> {
  const result = new Map<string, LunarFestivalData>();
  for (let index = 0; index < LUNAR_FESTIVALS.length; index++) {
    const festival = LUNAR_FESTIVALS[index];
    if (festival.solarTerm.length > 0) {
      result.set(festival.solarTerm, festival);
    }
  }
  return result;
}

function buildLastDayFestivals(): LunarFestivalData[] {
  const result: LunarFestivalData[] = [];
  for (let index = 0; index < LUNAR_FESTIVALS.length; index++) {
    if (LUNAR_FESTIVALS[index].lunarLastDay) {
      result.push(LUNAR_FESTIVALS[index]);
    }
  }
  return result;
}

function buildNthWeekdayFestivals(): LunarFestivalData[] {
  const result: LunarFestivalData[] = [];
  for (let index = 0; index < LUNAR_FESTIVALS.length; index++) {
    if (LUNAR_FESTIVALS[index].nthWeekdayMonth > 0) {
      result.push(LUNAR_FESTIVALS[index]);
    }
  }
  return result;
}

function buildSchedules(): Map<number, LunarYearScheduleData> {
  const result = new Map<number, LunarYearScheduleData>();
  for (let index = 0; index < LUNAR_SCHEDULES.length; index++) {
    result.set(LUNAR_SCHEDULES[index].year, LUNAR_SCHEDULES[index]);
  }
  return result;
}

const SOLAR_FESTIVALS: Map<number, LunarFestivalData[]> = buildSolarFestivals();
const LUNAR_FESTIVALS_BY_DAY: Map<number, LunarFestivalData[]> = buildLunarFestivals();
const SOLAR_TERM_FESTIVALS: Map<string, LunarFestivalData> = buildSolarTermFestivals();
const LAST_DAY_FESTIVALS: LunarFestivalData[] = buildLastDayFestivals();
const NTH_WEEKDAY_FESTIVALS: LunarFestivalData[] = buildNthWeekdayFestivals();
const SCHEDULES: Map<number, LunarYearScheduleData> = buildSchedules();

function festivalCategoryRank(category: string): number {
  if (category === 'statutory') {
    return 0;
  }
  if (category === 'common') {
    return 1;
  }
  return 2;
}

function nthWeekdayMatches(parts: LunarDateParts, festival: LunarFestivalData): boolean {
  if (parts.month !== festival.nthWeekdayMonth) {
    return false;
  }
  if (isoWeekday(parts.epochDay) !== festival.nthWeekdayWeekday) {
    return false;
  }
  if (festival.nthWeekdayWeek === -1) {
    const nextWeek = new Date((parts.epochDay + 7) * DAY_MS);
    return nextWeek.getUTCMonth() + 1 !== parts.month;
  }
  return Math.floor((parts.day - 1) / 7) + 1 === festival.nthWeekdayWeek;
}

function festivalMatches(parts: LunarDateParts, includeObservances: boolean): LunarFestivalData[] {
  const matches: LunarFestivalData[] = [];
  appendAll(matches, SOLAR_FESTIVALS.get(parts.month * 100 + parts.day));

  const lunar = fromSolarEpochDay(parts.epochDay);
  if (lunar !== null && !lunar.isLeapMonth) {
    // Traditional festivals follow the regular month; leap-month repetitions get no label.
    appendAll(matches, LUNAR_FESTIVALS_BY_DAY.get(lunar.month * 100 + lunar.day));
    if (lunar.month === 12 && lunar.day === monthDays(lunar.year, 12)) {
      appendAll(matches, LAST_DAY_FESTIVALS);
    }
  }

  const term = solarTermForParts(parts);
  if (term.length > 0) {
    const termFestival = SOLAR_TERM_FESTIVALS.get(term);
    if (termFestival !== undefined) {
      matches.push(termFestival);
    }
  }

  for (let index = 0; index < NTH_WEEKDAY_FESTIVALS.length; index++) {
    const festival = NTH_WEEKDAY_FESTIVALS[index];
    if (nthWeekdayMatches(parts, festival)) {
      matches.push(festival);
    }
  }

  const filtered: LunarFestivalData[] = [];
  const seen = new Set<string>();
  for (let index = 0; index < matches.length; index++) {
    const festival = matches[index];
    if (!includeObservances && festival.category === 'observance') {
      continue;
    }
    if (seen.has(festival.id)) {
      continue;
    }
    seen.add(festival.id);
    filtered.push(festival);
  }
  filtered.sort((left: LunarFestivalData, right: LunarFestivalData): number =>
    festivalCategoryRank(left.category) - festivalCategoryRank(right.category));
  return filtered;
}

function badgeFor(parts: LunarDateParts, holiday: LunarFestivalData | null): string {
  const schedule = SCHEDULES.get(parts.year);
  if (schedule !== undefined) {
    const iso = isoFromEpochDay(parts.epochDay);
    for (let index = 0; index < schedule.work.length; index++) {
      if (schedule.work[index] === iso) {
        return '班';
      }
    }
    for (let index = 0; index < schedule.off.length; index++) {
      if (iso >= schedule.off[index].start && iso <= schedule.off[index].end) {
        return '休';
      }
    }
    return '';
  }
  // Years without an official schedule still mark statutory festival days as rest days.
  return holiday !== null && holiday.category === 'statutory' ? '休' : '';
}

/**
 * Lunar date in the 1900-2100 table shared with Android and the CLI.
 * All calculations use civil dates; no timezone conversion is involved.
 */
export class LunarDate {
  year: number;
  month: number;
  day: number;
  isLeapMonth: boolean;

  constructor(year: number, month: number, day: number, isLeapMonth: boolean) {
    this.year = year;
    this.month = month;
    this.day = day;
    this.isLeapMonth = isLeapMonth;
  }
}

/**
 * Secondary month-grid label and optional 休/班 badge for one solar date.
 * The badge is '休', '班' or an empty string.
 */
export class LunarDayAnnotation {
  secondary: string;
  holidayName: string;
  badge: string;
  statutoryHoliday: boolean;

  constructor(secondary: string, holidayName: string, badge: string, statutoryHoliday: boolean = false) {
    this.secondary = secondary;
    this.holidayName = holidayName;
    this.badge = badge;
    this.statutoryHoliday = statutoryHoliday;
  }
}

export class LunarCalendar {
  static fromSolar(date: string): LunarDate | null {
    const parts = parseIso(date);
    if (parts === null) {
      return null;
    }
    const cached = SOLAR_LUNAR_CACHE.get(parts.epochDay);
    if (cached !== undefined) {
      return cached;
    }
    const computed = fromSolarEpochDay(parts.epochDay);
    // Bounded cache: month grids revisit the same dates, but arbitrary dates must not grow forever.
    if (computed !== null && SOLAR_LUNAR_CACHE.size < 8192) {
      SOLAR_LUNAR_CACHE.set(parts.epochDay, computed);
    }
    return computed;
  }

  static toSolar(year: number, month: number, day: number, isLeap: boolean = false): string | null {
    if (year < FIRST_YEAR || year > LAST_YEAR || month < 1 || month > 12 || day < 1 || day > 30) {
      return null;
    }
    const leap = leapMonthForYear(year);
    if (isLeap && leap !== month) {
      return null;
    }
    let offset = 0;
    for (let cursor = FIRST_YEAR; cursor < year; cursor++) {
      offset += yearDays(cursor);
    }
    for (let cursor = 1; cursor < month; cursor++) {
      offset += monthDays(year, cursor);
      if (leap === cursor) {
        offset += leapDays(year);
      }
    }
    if (isLeap) {
      offset += monthDays(year, month);
    }
    const length = isLeap ? leapDays(year) : monthDays(year, month);
    if (day > length) {
      return null;
    }
    offset += day - 1;
    return isoFromEpochDay(BASE_EPOCH_DAY + offset);
  }

  static hasLeapMonth(year: number, month: number): boolean {
    return year >= FIRST_YEAR && year <= LAST_YEAR && leapMonthForYear(year) === month;
  }

  static lastDayOfLunarMonth(year: number, month: number): number {
    if (year < FIRST_YEAR || year > LAST_YEAR || month < 1 || month > 12) {
      return 0;
    }
    return monthDays(year, month);
  }

  static solarTerm(date: string): string {
    const parts = parseIso(date);
    if (parts === null) {
      return '';
    }
    return solarTermForParts(parts);
  }

  static monthName(month: number, isLeap: boolean = false): string {
    let name = '';
    if (month === 1) {
      name = '正月';
    } else if (month === 2) {
      name = '二月';
    } else if (month === 3) {
      name = '三月';
    } else if (month === 4) {
      name = '四月';
    } else if (month === 5) {
      name = '五月';
    } else if (month === 6) {
      name = '六月';
    } else if (month === 7) {
      name = '七月';
    } else if (month === 8) {
      name = '八月';
    } else if (month === 9) {
      name = '九月';
    } else if (month === 10) {
      name = '十月';
    } else if (month === 11) {
      name = '冬月';
    } else if (month === 12) {
      name = '腊月';
    }
    return isLeap && name.length > 0 ? `闰${name}` : name;
  }

  static monthNumberName(month: number): string {
    if (month === 1) {
      return '正';
    } else if (month === 2) {
      return '二';
    } else if (month === 3) {
      return '三';
    } else if (month === 4) {
      return '四';
    } else if (month === 5) {
      return '五';
    } else if (month === 6) {
      return '六';
    } else if (month === 7) {
      return '七';
    } else if (month === 8) {
      return '八';
    } else if (month === 9) {
      return '九';
    } else if (month === 10) {
      return '十';
    } else if (month === 11) {
      return '十一';
    } else if (month === 12) {
      return '十二';
    }
    return '';
  }

  static dayName(day: number): string {
    const digits: string[] = ['一', '二', '三', '四', '五', '六', '七', '八', '九', '十'];
    if (day >= 1 && day <= 10) {
      return `初${digits[day - 1]}`;
    }
    if (day >= 11 && day <= 19) {
      return `十${digits[day - 11]}`;
    }
    if (day === 20) {
      return '二十';
    }
    if (day >= 21 && day <= 29) {
      return `廿${digits[day - 21]}`;
    }
    if (day === 30) {
      return '三十';
    }
    return '';
  }

  static repeatLabel(month: number, day: number, isLeap: boolean = false): string {
    if (month < 1 || month > 12 || day < 1 || day > 30) {
      return '农历';
    }
    const leap = isLeap ? '闰' : '';
    return `农历${leap}${LunarCalendar.monthNumberName(month)}月${LunarCalendar.dayName(day)}`;
  }

  /**
   * Festival names for [date], honoring the observance switch and category priority
   * (statutory > common > observance).
   */
  static festivalsOn(date: string, includeObservances: boolean): string[] {
    const parts = parseIso(date);
    if (parts === null) {
      return [];
    }
    const matches = festivalMatches(parts, includeObservances);
    const names: string[] = [];
    for (let index = 0; index < matches.length; index++) {
      names.push(matches[index].name);
    }
    return names;
  }

  /**
   * Secondary label and 休/班 badge for every visible month-grid date.
   * Holiday names replace solar terms; solar terms replace the lunar day.
   */
  static annotations(
    dates: string[],
    showLunar: boolean,
    showHolidays: boolean,
    showObservances: boolean
  ): Map<string, LunarDayAnnotation> {
    const result = new Map<string, LunarDayAnnotation>();
    if (!showLunar && !showHolidays) {
      return result;
    }
    for (let index = 0; index < dates.length; index++) {
      const date = dates[index];
      const parts = parseIso(date);
      if (parts === null) {
        result.set(date, new LunarDayAnnotation('', '', ''));
        continue;
      }
      const lunar = fromSolarEpochDay(parts.epochDay);
      const matches = showHolidays ? festivalMatches(parts, showObservances) : [];
      const holiday = matches.length > 0 ? matches[0] : null;
      const term = showLunar ? solarTermForParts(parts) : '';
      const lunarLabel = showLunar && lunar !== null ? lunarDayLabel(lunar) : '';
      let secondary = '';
      if (holiday !== null) {
        secondary = holiday.name;
      } else if (term.length > 0) {
        secondary = term;
      } else {
        secondary = lunarLabel;
      }
      const badge = showHolidays ? badgeFor(parts, holiday) : '';
      result.set(date, new LunarDayAnnotation(
        secondary,
        holiday !== null ? holiday.name : '',
        badge,
        holiday !== null && holiday.category === 'statutory'
      ));
    }
    return result;
  }
}

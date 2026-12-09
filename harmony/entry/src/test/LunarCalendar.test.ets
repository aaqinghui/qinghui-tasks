import { describe, expect, it } from '@ohos/hypium';
import { LunarCalendar, LunarDayAnnotation } from '../main/ets/data/LunarCalendar';
import {
  LUNAR_CONVERSION_SAMPLES,
  LUNAR_RECURRENCE_SAMPLES,
  LUNAR_SOLAR_TERM_SAMPLES
} from '../main/ets/data/LunarCalendarData';

function annotationOn(
  annotations: Map<string, LunarDayAnnotation>,
  date: string
): LunarDayAnnotation {
  const value = annotations.get(date);
  expect(value === undefined).assertFalse();
  return value as LunarDayAnnotation;
}

export default function lunarCalendarTest() {
  describe('LunarCalendar', () => {
    it('matches generated solar-to-lunar conversion samples', 0, () => {
      for (let index = 0; index < LUNAR_CONVERSION_SAMPLES.length; index++) {
        const sample = LUNAR_CONVERSION_SAMPLES[index];
        const lunar = LunarCalendar.fromSolar(sample.solar);
        expect(lunar === null).assertFalse();
        if (lunar !== null) {
          expect(lunar.year).assertEqual(sample.lunarYear);
          expect(lunar.month).assertEqual(sample.lunarMonth);
          expect(lunar.day).assertEqual(sample.lunarDay);
          expect(lunar.isLeapMonth).assertEqual(sample.isLeapMonth);
        }
      }
    });

    it('round trips lunar dates back to the generated solar dates', 0, () => {
      for (let index = 0; index < LUNAR_CONVERSION_SAMPLES.length; index++) {
        const sample = LUNAR_CONVERSION_SAMPLES[index];
        const solar = LunarCalendar.toSolar(
          sample.lunarYear,
          sample.lunarMonth,
          sample.lunarDay,
          sample.isLeapMonth
        );
        expect(solar).assertEqual(sample.solar);
      }
    });

    it('matches every generated solar term sample', 0, () => {
      for (let index = 0; index < LUNAR_SOLAR_TERM_SAMPLES.length; index++) {
        const sample = LUNAR_SOLAR_TERM_SAMPLES[index];
        expect(LunarCalendar.solarTerm(sample.date)).assertEqual(sample.term);
      }
      expect(LunarCalendar.solarTerm('2026-12-08')).assertEqual('');
      expect(LunarCalendar.solarTerm('')).assertEqual('');
    });

    it('uses corrected astronomical solar term dates', 0, () => {
      expect(LunarCalendar.solarTerm('2024-08-22')).assertEqual('处暑');
      expect(LunarCalendar.solarTerm('2024-08-23')).assertEqual('');
      expect(LunarCalendar.solarTerm('2026-06-05')).assertEqual('芒种');
      expect(LunarCalendar.solarTerm('2026-12-22')).assertEqual('冬至');
    });

    it('formats lunar month and day labels', 0, () => {
      expect(LunarCalendar.monthName(1)).assertEqual('正月');
      expect(LunarCalendar.monthName(11)).assertEqual('冬月');
      expect(LunarCalendar.monthName(12)).assertEqual('腊月');
      expect(LunarCalendar.monthName(6, true)).assertEqual('闰六月');
      expect(LunarCalendar.monthName(13)).assertEqual('');
      expect(LunarCalendar.monthNumberName(11)).assertEqual('十一');
      expect(LunarCalendar.monthNumberName(12)).assertEqual('十二');
      expect(LunarCalendar.dayName(1)).assertEqual('初一');
      expect(LunarCalendar.dayName(10)).assertEqual('初十');
      expect(LunarCalendar.dayName(11)).assertEqual('十一');
      expect(LunarCalendar.dayName(19)).assertEqual('十九');
      expect(LunarCalendar.dayName(20)).assertEqual('二十');
      expect(LunarCalendar.dayName(21)).assertEqual('廿一');
      expect(LunarCalendar.dayName(29)).assertEqual('廿九');
      expect(LunarCalendar.dayName(30)).assertEqual('三十');
      expect(LunarCalendar.dayName(31)).assertEqual('');
      expect(LunarCalendar.repeatLabel(11, 5)).assertEqual('农历十一月初五');
      expect(LunarCalendar.repeatLabel(6, 1, true)).assertEqual('农历闰六月初一');
      expect(LunarCalendar.repeatLabel(13, 1)).assertEqual('农历');
    });

    it('shows the month name on the first day and the day name after it', 0, () => {
      const labels = LunarCalendar.annotations(
        ['2026-12-09', '2026-12-10', '2026-12-21', '2026-02-16'],
        true,
        false,
        false
      );
      expect(annotationOn(labels, '2026-12-09').secondary).assertEqual('冬月');
      expect(annotationOn(labels, '2026-12-10').secondary).assertEqual('初二');
      expect(annotationOn(labels, '2026-12-21').secondary).assertEqual('十三');
      expect(annotationOn(labels, '2026-02-16').secondary).assertEqual('廿九');
    });

    it('supports leap months in both directions', 0, () => {
      expect(LunarCalendar.hasLeapMonth(2025, 6)).assertTrue();
      expect(LunarCalendar.hasLeapMonth(2025, 5)).assertFalse();
      expect(LunarCalendar.lastDayOfLunarMonth(2025, 6)).assertEqual(30);
      expect(LunarCalendar.toSolar(2025, 6, 1, false)).assertEqual('2025-06-25');
      expect(LunarCalendar.toSolar(2025, 6, 1, true)).assertEqual('2025-07-25');

      const leap = LunarCalendar.fromSolar('2025-07-25');
      expect(leap === null).assertFalse();
      if (leap !== null) {
        expect(leap.month).assertEqual(6);
        expect(leap.day).assertEqual(1);
        expect(leap.isLeapMonth).assertTrue();
      }

      expect(LunarCalendar.toSolar(2025, 5, 1, true) === null).assertTrue();
      expect(LunarCalendar.toSolar(2025, 6, 31) === null).assertTrue();
      expect(LunarCalendar.toSolar(1899, 1, 1) === null).assertTrue();
      expect(LunarCalendar.fromSolar('1900-01-30') === null).assertTrue();
      expect(LunarCalendar.fromSolar('2101-02-01') === null).assertTrue();
    });

    it('renders lunar text and solar terms when holidays are off', 0, () => {
      const annotations = LunarCalendar.annotations(
        ['2026-12-07', '2026-12-09', '2026-12-25'],
        true,
        false,
        false
      );
      expect(annotationOn(annotations, '2026-12-07').secondary).assertEqual('大雪');
      expect(annotationOn(annotations, '2026-12-09').secondary).assertEqual('冬月');
      expect(annotationOn(annotations, '2026-12-25').secondary).assertEqual('十七');
      expect(annotationOn(annotations, '2026-12-25').holidayName).assertEqual('');
      expect(annotationOn(annotations, '2026-12-25').badge).assertEqual('');
      expect(annotationOn(annotations, '2026-12-25').statutoryHoliday).assertFalse();
    });

    it('replaces lunar text with holidays and marks rest and work days', 0, () => {
      const dates = [
        '2026-01-01',
        '2026-01-04',
        '2026-02-16',
        '2026-02-17',
        '2026-12-24',
        '2026-12-25'
      ];
      const annotations = LunarCalendar.annotations(dates, true, true, false);

      expect(annotationOn(annotations, '2026-01-01').secondary).assertEqual('元旦');
      expect(annotationOn(annotations, '2026-01-01').holidayName).assertEqual('元旦');
      expect(annotationOn(annotations, '2026-01-01').badge).assertEqual('休');
      expect(annotationOn(annotations, '2026-01-01').statutoryHoliday).assertTrue();
      expect(annotationOn(annotations, '2026-01-04').holidayName).assertEqual('');
      expect(annotationOn(annotations, '2026-01-04').badge).assertEqual('班');
      expect(annotationOn(annotations, '2026-02-16').secondary).assertEqual('除夕');
      expect(annotationOn(annotations, '2026-02-16').badge).assertEqual('休');
      expect(annotationOn(annotations, '2026-02-17').secondary).assertEqual('春节');
      expect(annotationOn(annotations, '2026-02-17').holidayName).assertEqual('春节');
      expect(annotationOn(annotations, '2026-02-17').badge).assertEqual('休');
      expect(annotationOn(annotations, '2026-12-24').secondary).assertEqual('平安夜');
      expect(annotationOn(annotations, '2026-12-24').badge).assertEqual('');
      expect(annotationOn(annotations, '2026-12-25').secondary).assertEqual('圣诞节');
      expect(annotationOn(annotations, '2026-12-25').badge).assertEqual('');
      expect(annotationOn(annotations, '2026-12-25').statutoryHoliday).assertFalse();
    });

    it('only shows observances when the observance switch is on', 0, () => {
      const dates = ['2026-12-13', '2026-12-20'];
      const hidden = LunarCalendar.annotations(dates, true, true, false);
      expect(annotationOn(hidden, '2026-12-13').secondary).assertEqual('初五');
      expect(annotationOn(hidden, '2026-12-13').holidayName).assertEqual('');
      expect(annotationOn(hidden, '2026-12-13').badge).assertEqual('');
      expect(annotationOn(hidden, '2026-12-20').secondary).assertEqual('十二');

      const shown = LunarCalendar.annotations(dates, true, true, true);
      expect(annotationOn(shown, '2026-12-13').secondary).assertEqual('国家公祭日');
      expect(annotationOn(shown, '2026-12-13').holidayName).assertEqual('国家公祭日');
      expect(annotationOn(shown, '2026-12-20').secondary).assertEqual('澳门回归');
    });

    it('orders festivals by statutory, common and observance priority', 0, () => {
      const both = LunarCalendar.festivalsOn('2026-08-19', true);
      expect(both.length).assertEqual(2);
      expect(both[0]).assertEqual('七夕');
      expect(both[1]).assertEqual('医师节');

      const commonOnly = LunarCalendar.festivalsOn('2026-08-19', false);
      expect(commonOnly.length).assertEqual(1);
      expect(commonOnly[0]).assertEqual('七夕');

      const qingming = LunarCalendar.festivalsOn('2026-04-05', false);
      expect(qingming.length).assertEqual(1);
      expect(qingming[0]).assertEqual('清明节');
      const qingmingAnnotation = LunarCalendar.annotations(['2026-04-05'], true, true, false);
      expect(annotationOn(qingmingAnnotation, '2026-04-05').secondary).assertEqual('清明节');
      expect(annotationOn(qingmingAnnotation, '2026-04-05').badge).assertEqual('休');

      const termOnly = LunarCalendar.annotations(['2026-02-04'], true, true, false);
      expect(annotationOn(termOnly, '2026-02-04').secondary).assertEqual('立春');
    });

    it('matches nth-weekday festivals', 0, () => {
      expect(LunarCalendar.festivalsOn('2026-05-10', false)[0]).assertEqual('母亲节');
      expect(LunarCalendar.festivalsOn('2026-06-21', false)[0]).assertEqual('父亲节');
      expect(LunarCalendar.festivalsOn('2026-11-26', false)[0]).assertEqual('感恩节');
    });

    it('renders holidays without lunar text and stays empty with both switches off', 0, () => {
      const annotations = LunarCalendar.annotations(
        ['2026-12-25', '2026-12-09'],
        false,
        true,
        false
      );
      expect(annotationOn(annotations, '2026-12-25').secondary).assertEqual('圣诞节');
      expect(annotationOn(annotations, '2026-12-09').secondary).assertEqual('');

      const empty = LunarCalendar.annotations(['2026-12-25'], false, false, false);
      expect(empty.size).assertEqual(0);
    });

    it('uses the published 2027 schedule for rest and makeup workdays', 0, () => {
      const annotations = LunarCalendar.annotations(
        ['2027-01-02', '2027-01-31', '2027-02-06'],
        true,
        true,
        false
      );
      expect(annotationOn(annotations, '2027-01-02').badge).assertEqual('休');
      expect(annotationOn(annotations, '2027-01-31').badge).assertEqual('班');
      expect(annotationOn(annotations, '2027-02-06').secondary).assertEqual('春节');
      expect(annotationOn(annotations, '2027-02-06').badge).assertEqual('休');
    });

    it('marks statutory festival days as rest in years without a schedule', 0, () => {
      const annotations = LunarCalendar.annotations(['2028-01-01', '2028-01-26'], true, true, false);
      expect(annotationOn(annotations, '2028-01-01').secondary).assertEqual('元旦');
      expect(annotationOn(annotations, '2028-01-01').badge).assertEqual('休');
      expect(annotationOn(annotations, '2028-01-26').secondary).assertEqual('春节');
      expect(annotationOn(annotations, '2028-01-26').badge).assertEqual('休');
    });

    it('resolves every generated recurrence sample date', 0, () => {
      for (let index = 0; index < LUNAR_RECURRENCE_SAMPLES.length; index++) {
        const sample = LUNAR_RECURRENCE_SAMPLES[index];
        const base = LunarCalendar.fromSolar(sample.base);
        expect(base === null).assertFalse();
        if (base !== null) {
          expect(base.month).assertEqual(sample.lunarMonth);
          expect(base.day).assertEqual(sample.lunarDay);
        }
        for (let nextIndex = 0; nextIndex < sample.next.length; nextIndex++) {
          const next = sample.next[nextIndex];
          const lunar = LunarCalendar.fromSolar(next);
          expect(lunar === null).assertFalse();
          if (lunar !== null) {
            expect(lunar.month).assertEqual(sample.lunarMonth);
            expect(lunar.day).assertEqual(sample.lunarDay);
            expect(lunar.isLeapMonth).assertFalse();
            const roundTrip = LunarCalendar.toSolar(lunar.year, sample.lunarMonth, sample.lunarDay);
            expect(roundTrip).assertEqual(next);
          }
        }
      }
    });
  });
}

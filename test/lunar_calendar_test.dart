import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/domain/generated/lunar_calendar_data.dart';
import 'package:qinghui_tasks/domain/services/lunar_calendar.dart';

void main() {
  test('generated conversion samples match in both directions', () {
    for (final sample in lunarConversionSamples) {
      final solar = DateTime.parse(sample['solar'] as String);
      final lunar = LunarCalendar.fromSolar(solar);
      expect(lunar?.year, sample['lunarYear'], reason: 'solar $solar');
      expect(lunar?.month, sample['lunarMonth'], reason: 'solar $solar');
      expect(lunar?.day, sample['lunarDay'], reason: 'solar $solar');
      expect(lunar?.isLeapMonth, sample['isLeapMonth'], reason: 'solar $solar');
      expect(
        LunarCalendar.toSolar(
          sample['lunarYear'] as int,
          sample['lunarMonth'] as int,
          sample['lunarDay'] as int,
          isLeapMonth: sample['isLeapMonth'] as bool,
        ),
        solar,
      );
    }
  });

  test('generated solar term samples match', () {
    for (final sample in lunarSolarTermSamples) {
      expect(
        LunarCalendar.solarTerm(DateTime.parse(sample['date']!)),
        sample['term'],
        reason: sample['date'],
      );
    }
    expect(LunarCalendar.solarTerm(DateTime(2026, 12, 8)), isNull);
    expect(LunarCalendar.solarTerm(DateTime(2024, 8, 22)), '处暑');
    expect(LunarCalendar.solarTerm(DateTime(2024, 8, 23)), isNull);
    expect(LunarCalendar.solarTerm(DateTime(2026, 6, 5)), '芒种');
    expect(LunarCalendar.solarTerm(DateTime(2026, 12, 22)), '冬至');
  });

  test('supports the table boundary', () {
    final lunar = LunarCalendar.fromSolar(DateTime(2100, 12, 31));
    expect(lunar?.year, 2100);
    expect(LunarCalendar.toSolar(2100, 11, 1), DateTime(2100, 12, 1));
    expect(LunarCalendar.fromSolar(DateTime(1900, 1, 30)), isNull);
  });

  test('lunar labels follow calendar convention', () {
    expect(
      LunarCalendar.lunarDayLabel(
        LunarCalendar.fromSolar(DateTime(2026, 12, 9))!,
      ),
      '冬月',
    );
    expect(
      LunarCalendar.lunarDayLabel(
        LunarCalendar.fromSolar(DateTime(2026, 12, 10))!,
      ),
      '初二',
    );
    expect(
      LunarCalendar.lunarDayLabel(
        LunarCalendar.fromSolar(DateTime(2026, 12, 21))!,
      ),
      '十三',
    );
    expect(
      LunarCalendar.lunarDayLabel(
        LunarCalendar.fromSolar(DateTime(2026, 2, 16))!,
      ),
      '廿九',
    );
    expect(LunarCalendar.dayName(30), '三十');
    expect(LunarCalendar.dayName(20), '二十');
    expect(LunarCalendar.repeatLabel(11, 5), '农历十一月初五');
    expect(LunarCalendar.repeatLabel(6, 1, isLeapMonth: true), '农历闰六月初一');
  });

  test('annotations follow switch and priority rules', () {
    final dates = [
      DateTime(2026, 1, 1),
      DateTime(2026, 1, 4),
      DateTime(2026, 2, 17),
      DateTime(2026, 12, 7),
      DateTime(2026, 12, 9),
      DateTime(2026, 12, 13),
      DateTime(2026, 12, 20),
      DateTime(2026, 12, 24),
      DateTime(2026, 12, 25),
    ];
    expect(
      LunarCalendar.annotations(
        dates,
        showLunar: false,
        showHolidays: false,
        showObservances: false,
      ),
      isEmpty,
    );
    final lunarOnly = LunarCalendar.annotations(
      dates,
      showLunar: true,
      showHolidays: false,
      showObservances: false,
    );
    expect(lunarOnly[DateTime(2026, 12, 7)]!.secondary, '大雪');
    expect(lunarOnly[DateTime(2026, 12, 9)]!.secondary, '冬月');
    expect(lunarOnly[DateTime(2026, 12, 25)]!.secondary, '十七');
    expect(lunarOnly[DateTime(2026, 12, 25)]!.badge, isNull);

    final holidays = LunarCalendar.annotations(
      dates,
      showLunar: true,
      showHolidays: true,
      showObservances: false,
    );
    expect(holidays[DateTime(2026, 1, 1)]!.secondary, '元旦');
    expect(holidays[DateTime(2026, 1, 1)]!.badge, LunarDayBadge.rest);
    expect(holidays[DateTime(2026, 1, 4)]!.badge, LunarDayBadge.work);
    expect(holidays[DateTime(2026, 2, 17)]!.secondary, '春节');
    expect(holidays[DateTime(2026, 2, 17)]!.badge, LunarDayBadge.rest);
    expect(holidays[DateTime(2026, 12, 13)]!.secondary, '初五');
    expect(holidays[DateTime(2026, 12, 25)]!.secondary, '圣诞节');
    expect(holidays[DateTime(2026, 12, 25)]!.badge, isNull);

    final observances = LunarCalendar.annotations(
      [DateTime(2026, 12, 13), DateTime(2026, 12, 20)],
      showLunar: true,
      showHolidays: true,
      showObservances: true,
    );
    expect(observances[DateTime(2026, 12, 13)]!.secondary, '国家公祭日');
    expect(observances[DateTime(2026, 12, 20)]!.secondary, '澳门回归');

    final holidaysOnly = LunarCalendar.annotations(
      [DateTime(2026, 12, 25), DateTime(2026, 12, 9)],
      showLunar: false,
      showHolidays: true,
      showObservances: false,
    );
    expect(holidaysOnly[DateTime(2026, 12, 25)]!.secondary, '圣诞节');
    expect(holidaysOnly[DateTime(2026, 12, 9)]!.secondary, '');
  });

  test('published 2027 schedule marks rest and makeup workdays', () {
    final annotations = LunarCalendar.annotations(
      [DateTime(2027, 1, 2), DateTime(2027, 1, 31), DateTime(2027, 2, 6)],
      showLunar: true,
      showHolidays: true,
      showObservances: false,
    );
    expect(annotations[DateTime(2027, 1, 2)]!.badge, LunarDayBadge.rest);
    expect(annotations[DateTime(2027, 1, 31)]!.badge, LunarDayBadge.work);
    expect(annotations[DateTime(2027, 2, 6)]!.secondary, '春节');
    expect(annotations[DateTime(2027, 2, 6)]!.badge, LunarDayBadge.rest);
  });

  test('generated lunar recurrence samples resolve', () {
    for (final sample in lunarRecurrenceSamples) {
      final base = DateTime.parse(sample['base'] as String);
      final anchor = LunarCalendar.fromSolar(base)!;
      expect(anchor.month, sample['lunarMonth']);
      expect(anchor.day, sample['lunarDay']);
      final next = sample['next'] as List<String>;
      final dates = LunarCalendar.lunarRepeatDates(
        anchor: base,
        lunarMonth: sample['lunarMonth'] as int,
        lunarDay: sample['lunarDay'] as int,
        lunarLeap: sample['lunarLeap'] as bool,
        interval: 1,
        rangeStart: base,
        rangeEnd: DateTime.parse(next.last),
      );
      expect(dates.map((date) => _iso(date)).toList(), [
        sample['base'],
        ...next,
      ]);
      for (final iso in next) {
        final lunar = LunarCalendar.fromSolar(DateTime.parse(iso))!;
        expect(lunar.month, sample['lunarMonth']);
        expect(lunar.day, sample['lunarDay']);
        expect(lunar.isLeapMonth, isFalse);
      }
    }
  });
}

String _iso(DateTime date) {
  return '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';
}

// Pure lunar-date conversion over the generated lunar calendar table.
// Supports yearly lunar repeats and date labels without platform clock APIs.
// No platform or Flutter dependencies are allowed in this domain module.
import '../generated/lunar_calendar_data.dart';

class LunarDate {
  const LunarDate({
    required this.year,
    required this.month,
    required this.day,
    required this.isLeapMonth,
  });

  final int year;
  final int month;
  final int day;
  final bool isLeapMonth;
}

enum LunarFestivalCategory { statutory, common, observance }

class LunarFestival {
  const LunarFestival({
    required this.id,
    required this.name,
    required this.category,
    this.solarMonth = 0,
    this.solarDay = 0,
    this.lunarMonth = 0,
    this.lunarDay = 0,
    this.solarTerm = '',
    this.lunarLastDay = false,
    this.nthWeekdayMonth = 0,
    this.nthWeekdayWeek = 0,
    this.nthWeekdayWeekday = 0,
  });

  final String id;
  final String name;
  final LunarFestivalCategory category;
  final int solarMonth;
  final int solarDay;
  final int lunarMonth;
  final int lunarDay;
  final String solarTerm;
  final bool lunarLastDay;
  final int nthWeekdayMonth;
  final int nthWeekdayWeek;
  final int nthWeekdayWeekday;
}

enum LunarDayBadge { rest, work }

class LunarDayAnnotation {
  const LunarDayAnnotation({
    this.secondary = '',
    this.holidayName = '',
    this.badge,
    this.statutoryHoliday = false,
  });

  final String secondary;
  final String holidayName;
  final LunarDayBadge? badge;
  final bool statutoryHoliday;
}

/// Lunar calendar conversion and month-view annotations for 1900-2100.
///
/// All calculations use civil dates; no timezone conversion is involved.
abstract final class LunarCalendar {
  static final int _baseEpochDay = _toEpochDay(DateTime(1900, 1, 31));
  static final List<int> _yearDayCache = List<int>.filled(201, 0);
  static final List<int> _leapMonthCache = List<int>.generate(
    201,
    (index) => lunarInfo[index] & 0x0f,
  );
  static final Map<int, LunarDate> _solarCache = {};
  static final int _solarTermEpochMillis = DateTime.utc(
    1900,
    1,
    6,
    2,
    5,
  ).millisecondsSinceEpoch;

  static final List<LunarFestival> _festivals = lunarFestivals
      .map((value) {
        return LunarFestival(
          id: value['id'] as String,
          name: value['name'] as String,
          category: switch (value['category']) {
            'statutory' => LunarFestivalCategory.statutory,
            'common' => LunarFestivalCategory.common,
            _ => LunarFestivalCategory.observance,
          },
          solarMonth: value['solarMonth'] as int,
          solarDay: value['solarDay'] as int,
          lunarMonth: value['lunarMonth'] as int,
          lunarDay: value['lunarDay'] as int,
          solarTerm: value['solarTerm'] as String,
          lunarLastDay: value['lunarLastDay'] as bool,
          nthWeekdayMonth: value['nthWeekdayMonth'] as int,
          nthWeekdayWeek: value['nthWeekdayWeek'] as int,
          nthWeekdayWeekday: value['nthWeekdayWeekday'] as int,
        );
      })
      .toList(growable: false);

  static final Map<int, List<LunarFestival>> _solarFestivals = _groupFestivals(
    _festivals.where((item) => item.solarMonth > 0),
    (item) => item.solarMonth * 100 + item.solarDay,
  );
  static final Map<int, List<LunarFestival>> _lunarFestivals = _groupFestivals(
    _festivals.where((item) => item.lunarMonth > 0),
    (item) => item.lunarMonth * 100 + item.lunarDay,
  );
  static final Map<String, LunarFestival> _solarTermFestivals = {
    for (final festival in _festivals)
      if (festival.solarTerm.isNotEmpty) festival.solarTerm: festival,
  };
  static final List<LunarFestival> _lastDayFestivals = _festivals
      .where((item) => item.lunarLastDay)
      .toList(growable: false);
  static final List<LunarFestival> _nthWeekdayFestivals = _festivals
      .where((item) => item.nthWeekdayMonth > 0)
      .toList(growable: false);

  static Map<int, List<LunarFestival>> _groupFestivals(
    Iterable<LunarFestival> values,
    int Function(LunarFestival) keyOf,
  ) {
    final result = <int, List<LunarFestival>>{};
    for (final value in values) {
      (result[keyOf(value)] ??= []).add(value);
    }
    return result;
  }

  static LunarDate? fromSolar(DateTime value) {
    final date = _dateOnly(value);
    final epochDay = _toEpochDay(date);
    final cached = _solarCache[epochDay];
    if (cached != null) return cached;
    final computed = _computeFromSolar(epochDay);
    if (computed != null && _solarCache.length < 8192) {
      _solarCache[epochDay] = computed;
    }
    return computed;
  }

  static LunarDate? _computeFromSolar(int epochDay) {
    var offset = epochDay - _baseEpochDay;
    if (offset < 0) return null;
    var year = 1900;
    while (year <= 2100 && offset >= _yearDays(year)) {
      offset -= _yearDays(year);
      year++;
    }
    if (year > 2100) return null;
    final leap = _leapMonth(year);
    var days = offset;
    for (var month = 1; month <= 12; month++) {
      final length = _monthDays(year, month);
      if (days < length) {
        return LunarDate(
          year: year,
          month: month,
          day: days + 1,
          isLeapMonth: false,
        );
      }
      days -= length;
      if (leap == month) {
        final leapLength = _leapDays(year);
        if (days < leapLength) {
          return LunarDate(
            year: year,
            month: month,
            day: days + 1,
            isLeapMonth: true,
          );
        }
        days -= leapLength;
      }
    }
    return null;
  }

  static DateTime? toSolar(
    int lunarYear,
    int lunarMonth,
    int lunarDay, {
    bool isLeapMonth = false,
  }) {
    if (lunarYear < 1900 ||
        lunarYear > 2100 ||
        lunarMonth < 1 ||
        lunarMonth > 12 ||
        lunarDay < 1 ||
        lunarDay > 30) {
      return null;
    }
    final leap = _leapMonth(lunarYear);
    if (isLeapMonth && leap != lunarMonth) return null;
    var offset = 0;
    for (var year = 1900; year < lunarYear; year++) {
      offset += _yearDays(year);
    }
    for (var month = 1; month < lunarMonth; month++) {
      offset += _monthDays(lunarYear, month);
      if (leap == month) offset += _leapDays(lunarYear);
    }
    if (isLeapMonth) offset += _monthDays(lunarYear, lunarMonth);
    final length = isLeapMonth
        ? _leapDays(lunarYear)
        : _monthDays(lunarYear, lunarMonth);
    if (lunarDay > length) return null;
    offset += lunarDay - 1;
    return _fromEpochDay(_baseEpochDay + offset);
  }

  static bool hasLeapMonth(int lunarYear, int month) {
    return lunarYear >= 1900 &&
        lunarYear <= 2100 &&
        _leapMonth(lunarYear) == month;
  }

  static int lastDayOfLunarMonth(int lunarYear, int month) {
    if (month < 1 || month > 12 || lunarYear < 1900 || lunarYear > 2100) {
      return 0;
    }
    return _monthDays(lunarYear, month);
  }

  static String? solarTerm(DateTime value) {
    final date = _dateOnly(value);
    if (date.year < 1900 || date.year > 2100) return null;
    final first = (date.month - 1) * 2;
    for (var index = first; index <= first + 1; index++) {
      if (_sameDate(_solarTermDate(date.year, index), date)) {
        return solarTermNames[index];
      }
    }
    return null;
  }

  static String monthName(int month, {bool isLeapMonth = false}) {
    final name = switch (month) {
      1 => '正月',
      2 => '二月',
      3 => '三月',
      4 => '四月',
      5 => '五月',
      6 => '六月',
      7 => '七月',
      8 => '八月',
      9 => '九月',
      10 => '十月',
      11 => '冬月',
      12 => '腊月',
      _ => '',
    };
    return isLeapMonth && name.isNotEmpty ? '闰$name' : name;
  }

  static String monthNumberName(int month) {
    return switch (month) {
      1 => '正',
      2 => '二',
      3 => '三',
      4 => '四',
      5 => '五',
      6 => '六',
      7 => '七',
      8 => '八',
      9 => '九',
      10 => '十',
      11 => '十一',
      12 => '十二',
      _ => '',
    };
  }

  static String dayName(int day) {
    const digits = ['一', '二', '三', '四', '五', '六', '七', '八', '九', '十'];
    if (day >= 1 && day <= 10) return '初${digits[day - 1]}';
    if (day >= 11 && day <= 19) return '十${digits[day - 11]}';
    if (day == 20) return '二十';
    if (day >= 21 && day <= 29) return '廿${digits[day - 21]}';
    if (day == 30) return '三十';
    return '';
  }

  static String repeatLabel(
    int lunarMonth,
    int lunarDay, {
    bool isLeapMonth = false,
  }) {
    if (lunarMonth < 1 || lunarMonth > 12 || lunarDay < 1 || lunarDay > 30) {
      return '农历';
    }
    final leap = isLeapMonth ? '闰' : '';
    return '农历$leap${monthNumberName(lunarMonth)}月${dayName(lunarDay)}';
  }

  static String lunarDayLabel(LunarDate lunar) {
    return lunar.day == 1
        ? monthName(lunar.month, isLeapMonth: lunar.isLeapMonth)
        : dayName(lunar.day);
  }

  static List<LunarFestival> festivalsOn(
    DateTime value, {
    required bool includeObservances,
  }) {
    final date = _dateOnly(value);
    final lunar = fromSolar(date);
    final matches = <LunarFestival>[];
    final solarMatches = _solarFestivals[date.month * 100 + date.day];
    if (solarMatches != null) matches.addAll(solarMatches);
    if (lunar != null && !lunar.isLeapMonth) {
      final lunarMatches = _lunarFestivals[lunar.month * 100 + lunar.day];
      if (lunarMatches != null) matches.addAll(lunarMatches);
      if (_lastDayFestivals.isNotEmpty &&
          lunar.month == 12 &&
          lunar.day == lastDayOfLunarMonth(lunar.year, 12)) {
        matches.addAll(_lastDayFestivals);
      }
    }
    final term = solarTerm(date);
    if (term != null) {
      final festival = _solarTermFestivals[term];
      if (festival != null) matches.add(festival);
    }
    for (final festival in _nthWeekdayFestivals) {
      if (_nthWeekdayMatches(date, festival)) matches.add(festival);
    }
    final byId = <String, LunarFestival>{};
    for (final festival in matches) {
      if (includeObservances ||
          festival.category != LunarFestivalCategory.observance) {
        byId[festival.id] = festival;
      }
    }
    final result = byId.values.toList();
    result.sort(
      (left, right) => left.category.index.compareTo(right.category.index),
    );
    return result;
  }

  static Map<DateTime, LunarDayAnnotation> annotations(
    Iterable<DateTime> dates, {
    required bool showLunar,
    required bool showHolidays,
    required bool showObservances,
  }) {
    if (!showLunar && !showHolidays) return const {};
    final result = <DateTime, LunarDayAnnotation>{};
    for (final input in dates) {
      final date = _dateOnly(input);
      final lunar = fromSolar(date);
      final festivals = showHolidays
          ? festivalsOn(date, includeObservances: showObservances)
          : const <LunarFestival>[];
      final holiday = festivals.isEmpty ? null : festivals.first;
      final term = showLunar ? solarTerm(date) : null;
      final lunarLabel = showLunar && lunar != null
          ? lunarDayLabel(lunar)
          : null;
      result[date] = LunarDayAnnotation(
        secondary: holiday?.name ?? term ?? lunarLabel ?? '',
        holidayName: holiday?.name ?? '',
        badge: showHolidays ? _badgeFor(date, holiday) : null,
        statutoryHoliday: holiday?.category == LunarFestivalCategory.statutory,
      );
    }
    return result;
  }

  /// Dates generated by a yearly lunar rule within the requested civil range.
  static List<DateTime> lunarRepeatDates({
    required DateTime anchor,
    required int lunarMonth,
    required int lunarDay,
    required bool lunarLeap,
    required int interval,
    DateTime? until,
    required DateTime rangeStart,
    required DateTime rangeEnd,
    int maxOccurrences = 5000,
  }) {
    final normalizedAnchor = _dateOnly(anchor);
    final normalizedStart = _dateOnly(rangeStart);
    final normalizedEnd = _dateOnly(rangeEnd);
    final anchorLunar = fromSolar(normalizedAnchor);
    if (anchorLunar == null ||
        lunarMonth < 1 ||
        lunarMonth > 12 ||
        lunarDay < 1 ||
        lunarDay > 30 ||
        normalizedEnd.isBefore(normalizedStart)) {
      return const [];
    }
    final normalizedUntil = until == null ? null : _dateOnly(until);
    final step = interval < 1 ? 1 : interval;
    final lastYear =
        (normalizedUntil != null && normalizedUntil.year < normalizedEnd.year
            ? normalizedUntil.year
            : normalizedEnd.year) +
        1;
    final result = <DateTime>[];
    for (
      var lunarYear = anchorLunar.year;
      lunarYear <= lastYear && lunarYear <= 2100;
      lunarYear++
    ) {
      final yearDiff = lunarYear - anchorLunar.year;
      if (yearDiff < 0 || yearDiff % step != 0) continue;
      final targetLeap = lunarLeap && hasLeapMonth(lunarYear, lunarMonth);
      final candidate = toSolar(
        lunarYear,
        lunarMonth,
        lunarDay,
        isLeapMonth: targetLeap,
      );
      if (candidate == null) continue;
      if (candidate.isBefore(normalizedAnchor)) continue;
      if (normalizedUntil != null && candidate.isAfter(normalizedUntil)) {
        continue;
      }
      if (candidate.isBefore(normalizedStart) ||
          candidate.isAfter(normalizedEnd)) {
        continue;
      }
      result.add(candidate);
      if (result.length >= maxOccurrences) break;
    }
    result.sort();
    return result;
  }

  static LunarDayBadge? _badgeFor(DateTime date, LunarFestival? holiday) {
    final epochDay = _toEpochDay(date);
    final workdays = lunarAnnualWorkdays[date.year];
    if (workdays != null) {
      if (workdays.contains(epochDay)) return LunarDayBadge.work;
      final offRanges = lunarAnnualOffRanges[date.year] ?? const [];
      for (final range in offRanges) {
        if (epochDay >= range[0] && epochDay <= range[1]) {
          return LunarDayBadge.rest;
        }
      }
      return null;
    }
    return holiday?.category == LunarFestivalCategory.statutory
        ? LunarDayBadge.rest
        : null;
  }

  static bool _nthWeekdayMatches(DateTime date, LunarFestival festival) {
    if (date.month != festival.nthWeekdayMonth) return false;
    if (date.weekday != festival.nthWeekdayWeekday) return false;
    if (festival.nthWeekdayWeek == -1) {
      return date.day + 7 > _daysInMonth(date.year, date.month);
    }
    return ((date.day - 1) ~/ 7) + 1 == festival.nthWeekdayWeek;
  }

  static DateTime _solarTermDate(int year, int index) {
    final correction = lunarSolarTermCorrections[year * 100 + index];
    if (correction != null) return _fromEpochDay(correction);
    final millis =
        (31556925974.7 * (year - 1900)).toInt() +
        solarTermInfo[index] * Duration.millisecondsPerMinute +
        _solarTermEpochMillis;
    final utc = DateTime.fromMillisecondsSinceEpoch(millis, isUtc: true);
    return DateTime(utc.year, utc.month, utc.day);
  }

  static int _leapMonth(int year) {
    return year >= 1900 && year <= 2100 ? _leapMonthCache[year - 1900] : 0;
  }

  static int _leapDays(int year) {
    if (_leapMonth(year) == 0) return 0;
    return (lunarInfo[year - 1900] & 0x10000) != 0 ? 30 : 29;
  }

  static int _monthDays(int year, int month) {
    return (lunarInfo[year - 1900] & (0x10000 >> month)) != 0 ? 30 : 29;
  }

  static int _yearDays(int year) {
    final index = year - 1900;
    if (index < 0 || index > 200) return 0;
    final cached = _yearDayCache[index];
    if (cached != 0) return cached;
    var days = 0;
    for (var month = 1; month <= 12; month++) {
      days += _monthDays(year, month);
    }
    days += _leapDays(year);
    _yearDayCache[index] = days;
    return days;
  }

  static DateTime _dateOnly(DateTime value) {
    final local = value.toLocal();
    return DateTime(local.year, local.month, local.day);
  }

  static bool _sameDate(DateTime left, DateTime right) {
    return left.year == right.year &&
        left.month == right.month &&
        left.day == right.day;
  }

  static int _toEpochDay(DateTime date) {
    return DateTime.utc(
          date.year,
          date.month,
          date.day,
        ).millisecondsSinceEpoch ~/
        Duration.millisecondsPerDay;
  }

  static DateTime _fromEpochDay(int epochDay) {
    final utc = DateTime.fromMillisecondsSinceEpoch(
      epochDay * Duration.millisecondsPerDay,
      isUtc: true,
    );
    return DateTime(utc.year, utc.month, utc.day);
  }

  static int _daysInMonth(int year, int month) {
    return DateTime(year, month + 1, 0).day;
  }
}

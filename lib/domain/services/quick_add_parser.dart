// Deterministic parser for natural-language quick entry.
// Recognizes dates, clocks, reminders, priorities, tags and project hints;
// outputs are checked against the shared behavior-vectors.json cases.
import '../models/task.dart';
import 'local_date.dart';

class QuickAddResult {
  const QuickAddResult({
    required this.title,
    this.dueDate,
    this.dueTimeMinutes,
    this.reminderTimeMinutes,
    this.priority,
    this.labels = const [],
    this.projectName,
    this.advanceIgnored = false,
  });

  final String title;
  final DateTime? dueDate;
  final int? dueTimeMinutes;
  final int? reminderTimeMinutes;
  final TaskPriority? priority;
  final List<String> labels;
  final String? projectName;
  final bool advanceIgnored;
}

abstract final class QuickAddParser {
  static final _isoDate = RegExp(
    r'(?<!\d)(\d{4})[-/.](\d{1,2})[-/.](\d{1,2})(?!\d)',
  );
  static final _chineseDate = RegExp(r'(?:(\d{4})年)?(\d{1,2})月(\d{1,2})[日号]?');
  static final _nextMonthDate = RegExp(r'下个?月\s*(\d{1,2})[日号]?');
  static final _monthEnd = RegExp(r'下个?月底|这个月底|本月底|月底');
  static final _relativeDate = RegExp(r'大后天|后天|明天|明早|今晚|今天');
  static final _relativeDays = RegExp(r'(?<!\d)(\d{1,3})\s*天后');
  static final _relativeWeeks = RegExp(r'(?<!\d)(\d{1,2})\s*周后');
  static final _weekdayDate = RegExp(r'(下下|下|本|这)?(?:周|星期)([一二三四五六日天])');
  static final _weekendDate = RegExp(r'(下|本|这)?周末');
  static final _priorityToken = RegExp(
    r'(?<![A-Za-z0-9_])!(高|中|低|p[123])(?![A-Za-z0-9_])',
    caseSensitive: false,
  );
  static final _tagToken = RegExp(
    r'(?<![A-Za-z0-9_])#([\p{L}\p{N}_-]{1,32})',
    unicode: true,
  );
  static final _projectToken = RegExp(
    r'(?<![A-Za-z0-9_])@([\p{L}\p{N}_-]{1,60})',
    unicode: true,
  );
  static final _advanceReminder = RegExp(
    r'提前\s*(半小时|半(?:个)?小时|(\d{1,3})\s*分钟|(\d{1,2})\s*(?:个)?小时)',
  );
  static final _clockTime = RegExp(
    r'(?:(上午|下午|晚上|中午|早上|早晨|凌晨)\s*)?(?<!\d)(\d{1,2})\s*[:：]\s*(\d{2})(?!\d)(?:\s*(AM|PM))?',
    caseSensitive: false,
  );
  static final _chineseTime = RegExp(
    r'(?:(上午|下午|晚上|中午|早上|早晨|凌晨)\s*)?(\d{1,2}|[一二两三四五六七八九十]+)\s*(?:点|时)(?:(半)|(\d{1,2})\s*分?)?(?:\s*(AM|PM))?',
    caseSensitive: false,
  );

  static QuickAddResult parse(String input, {DateTime? today}) {
    final trimmed = input.trim();
    final now = today ?? DateTime.now();
    final day = DateTime(now.year, now.month, now.day);
    if (RegExp(r'^https?://\S+$', caseSensitive: false).hasMatch(trimmed)) {
      return QuickAddResult(title: trimmed);
    }

    var working = trimmed;
    final priorityMatches = _priorityToken.allMatches(working).toList();
    final priority = priorityMatches.firstOrNull == null
        ? null
        : switch (priorityMatches.first[1]!.toLowerCase()) {
            '高' || 'p1' => TaskPriority.high,
            '中' || 'p2' => TaskPriority.medium,
            '低' || 'p3' => TaskPriority.low,
            _ => null,
          };
    working = _removeMatches(working, priorityMatches);

    final labels = <String>[];
    final seen = <String>{};
    final tagMatches = _tagToken.allMatches(working).toList();
    for (final match in tagMatches) {
      final value = match[1]!.trim();
      if (value.isNotEmpty && seen.add(value.toLowerCase())) labels.add(value);
    }
    working = _removeMatches(working, tagMatches);

    final projectMatches = _projectToken.allMatches(working).toList();
    final projectName = projectMatches.firstOrNull?[1]?.trim();
    working = _removeMatches(working, projectMatches);

    final dateMatch = _findDate(working, day);
    if (dateMatch != null) {
      working = _removeRange(working, dateMatch.start, dateMatch.end);
    }

    final timeMatch = _findTime(working);
    final parsedTime = timeMatch == null
        ? null
        : _parseTime(timeMatch, dateMatch?.periodHint);
    var timeRemoved = false;
    if (timeMatch != null) {
      working = _removeRange(working, timeMatch.start, timeMatch.end);
      timeRemoved = parsedTime != null;
    }

    final advanceMatch = timeRemoved
        ? _advanceReminder.firstMatch(working)
        : null;
    final advanceMinutes = advanceMatch == null
        ? 0
        : _parseAdvance(advanceMatch);
    final crossesMidnight =
        advanceMatch != null &&
        parsedTime != null &&
        advanceMinutes > parsedTime;
    final effectiveAdvance = crossesMidnight ? 0 : advanceMinutes;
    if (advanceMatch != null) {
      working = _removeRange(working, advanceMatch.start, advanceMatch.end);
    }

    final title = working
        .replaceAll(RegExp(r'^[\s,，、;；:：]+|[\s,，、;；:：]+$'), '')
        .replaceAll(RegExp(r'\s{2,}'), ' ')
        .trim();
    return QuickAddResult(
      title: title,
      dueDate: dateMatch?.date,
      dueTimeMinutes: parsedTime,
      reminderTimeMinutes: parsedTime == null
          ? null
          : (parsedTime - effectiveAdvance) % 1440,
      priority: priority,
      labels: labels,
      projectName: projectName,
      advanceIgnored: crossesMidnight,
    );
  }

  static _DateMatch? _findDate(String input, DateTime today) {
    final matches = <_DateMatch>[];

    final iso = _isoDate.firstMatch(input);
    if (iso != null) {
      final date = _safeDate(
        int.parse(iso[1]!),
        int.parse(iso[2]!),
        int.parse(iso[3]!),
      );
      if (date != null) {
        matches.add(_DateMatch(iso.start, iso.end, date));
      }
    }

    final chinese = _chineseDate.firstMatch(input);
    if (chinese != null) {
      final year = int.tryParse(chinese[1] ?? '');
      final month = int.tryParse(chinese[2]!);
      final day = int.tryParse(chinese[3]!);
      if (month != null && day != null) {
        var date = _safeDate(year ?? today.year, month, day);
        if (date != null &&
            year == null &&
            date.isBefore(addCalendarDays(today, -31))) {
          date = _safeDate(today.year + 1, month, day);
        }
        if (date != null) {
          matches.add(_DateMatch(chinese.start, chinese.end, date));
        }
      }
    }

    final nextMonth = _nextMonthDate.firstMatch(input);
    if (nextMonth != null) {
      final day = int.tryParse(nextMonth[1]!);
      if (day != null) {
        final base = DateTime(today.year, today.month + 1);
        final last = DateTime(base.year, base.month + 1, 0).day;
        matches.add(
          _DateMatch(
            nextMonth.start,
            nextMonth.end,
            DateTime(base.year, base.month, day.clamp(1, last)),
          ),
        );
      }
    }

    final monthEnd = _monthEnd.firstMatch(input);
    if (monthEnd != null) {
      final startsNext = monthEnd[0]!.startsWith('下');
      final base = DateTime(today.year, today.month + (startsNext ? 1 : 0));
      final last = DateTime(base.year, base.month + 1, 0);
      matches.add(_DateMatch(monthEnd.start, monthEnd.end, last));
    }

    final relative = _relativeDate.firstMatch(input);
    if (relative != null) {
      final value = relative[0]!;
      final offset = switch (value) {
        '今天' || '今晚' => 0,
        '明天' || '明早' => 1,
        '后天' => 2,
        _ => 3,
      };
      matches.add(
        _DateMatch(
          relative.start,
          relative.end,
          DateTime(today.year, today.month, today.day + offset),
          periodHint: switch (value) {
            '今晚' => '晚上',
            '明早' => '早上',
            _ => null,
          },
        ),
      );
    }

    final days = _relativeDays.firstMatch(input);
    if (days != null) {
      final count = int.tryParse(days[1]!);
      if (count != null) {
        matches.add(
          _DateMatch(
            days.start,
            days.end,
            DateTime(today.year, today.month, today.day + count),
          ),
        );
      }
    }

    final weeks = _relativeWeeks.firstMatch(input);
    if (weeks != null) {
      final count = int.tryParse(weeks[1]!);
      if (count != null) {
        matches.add(
          _DateMatch(
            weeks.start,
            weeks.end,
            DateTime(today.year, today.month, today.day + count * 7),
          ),
        );
      }
    }

    final weekday = _weekdayDate.firstMatch(input);
    if (weekday != null) {
      final target = switch (weekday[2]!) {
        '一' => 1,
        '二' => 2,
        '三' => 3,
        '四' => 4,
        '五' => 5,
        '六' => 6,
        _ => 7,
      };
      final monday = addCalendarDays(today, -(today.weekday - 1));
      var date = addCalendarDays(monday, target - 1);
      final prefix = weekday[1];
      if (prefix == '下') {
        date = addCalendarDays(date, 7);
      } else if (prefix == '下下') {
        date = addCalendarDays(date, 14);
      } else if (prefix == null && date.isBefore(today)) {
        date = addCalendarDays(date, 7);
      }
      matches.add(_DateMatch(weekday.start, weekday.end, date));
    }

    final weekend = _weekendDate.firstMatch(input);
    if (weekend != null) {
      final untilSunday = (7 - today.weekday) % 7;
      var date = addCalendarDays(today, untilSunday);
      if (weekend[1] == '下') date = addCalendarDays(date, 7);
      matches.add(_DateMatch(weekend.start, weekend.end, date));
    }

    if (matches.isEmpty) return null;
    matches.sort((left, right) => left.start.compareTo(right.start));
    return matches.first;
  }

  static _TimeMatch? _findTime(String input) {
    final candidates = <_TimeMatch>[];
    final clock = _clockTime.firstMatch(input);
    if (clock != null) {
      candidates.add(
        _TimeMatch(
          start: clock.start,
          end: clock.end,
          hourText: clock[2]!,
          minute: int.tryParse(clock[3]!),
          period: clock[1] ?? clock[4],
        ),
      );
    }
    final chinese = _chineseTime.firstMatch(input);
    if (chinese != null) {
      final minute = chinese[3] != null
          ? 30
          : int.tryParse(chinese[4] ?? '') ?? 0;
      candidates.add(
        _TimeMatch(
          start: chinese.start,
          end: chinese.end,
          hourText: chinese[2]!,
          minute: minute,
          period: chinese[1] ?? chinese[5],
        ),
      );
    }
    if (candidates.isEmpty) return null;
    candidates.sort((left, right) => left.start.compareTo(right.start));
    return candidates.first;
  }

  static int? _parseTime(_TimeMatch match, String? periodHint) {
    final rawHour =
        int.tryParse(match.hourText) ?? _parseChineseNumber(match.hourText);
    final minute = match.minute;
    if (rawHour == null || minute == null || minute < 0 || minute > 59) {
      return null;
    }
    var hour = rawHour;
    if (hour < 0 || hour > 23) return null;
    final period = (periodHint ?? match.period ?? '').toUpperCase();
    const afternoon = {'下午', '晚上', 'PM'};
    const morning = {'上午', '早上', '早晨', '凌晨', 'AM'};
    if (afternoon.contains(period) && hour >= 1 && hour <= 11) hour += 12;
    if (morning.contains(period) && hour == 12) hour = 0;
    if (period == '中午' && hour >= 1 && hour <= 10) hour += 12;
    return hour * 60 + minute;
  }

  static int _parseAdvance(RegExpMatch match) {
    if (match[1] == '半小时' || match[1] == '半个小时') return 30;
    if (match[2] != null) return int.tryParse(match[2]!) ?? 0;
    if (match[3] != null) return (int.tryParse(match[3]!) ?? 0) * 60;
    return 0;
  }

  static int? _parseChineseNumber(String value) {
    final direct = int.tryParse(value);
    if (direct != null) return direct;
    final digits = <String, int>{
      '一': 1,
      '二': 2,
      '两': 2,
      '三': 3,
      '四': 4,
      '五': 5,
      '六': 6,
      '七': 7,
      '八': 8,
      '九': 9,
    };
    if (value == '十') return 10;
    if (value.contains('十')) {
      final parts = value.split('十');
      final tens = parts.first.isEmpty ? 1 : digits[parts.first];
      final ones = parts.length < 2 || parts[1].isEmpty ? 0 : digits[parts[1]];
      if (tens == null || ones == null) return null;
      return tens * 10 + ones;
    }
    return digits[value];
  }

  static DateTime? _safeDate(int year, int month, int day) {
    final value = DateTime(year, month, day);
    if (value.year != year || value.month != month || value.day != day) {
      return null;
    }
    return value;
  }

  static String _removeMatches(String input, List<RegExpMatch> matches) {
    var result = input;
    for (final match in matches.reversed) {
      result = _removeRange(result, match.start, match.end);
    }
    return result;
  }

  static String _removeRange(String input, int start, int end) {
    return '${input.substring(0, start)}${input.substring(end)}';
  }
}

class _DateMatch {
  const _DateMatch(this.start, this.end, this.date, {this.periodHint});

  final int start;
  final int end;
  final DateTime date;
  final String? periodHint;
}

class _TimeMatch {
  const _TimeMatch({
    required this.start,
    required this.end,
    required this.hourText,
    required this.minute,
    required this.period,
  });

  final int start;
  final int end;
  final String hourText;
  final int? minute;
  final String? period;
}

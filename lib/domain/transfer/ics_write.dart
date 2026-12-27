// Portable VEVENT output uses date-only exclusive ends or exact UTC instants.
// Keep local wall time for recurring meetings. Incompatible task patterns
// are materialized up to an explicit bound instead of dropping exceptions.
part of 'ics_codec.dart';

String _escape(String raw) => raw
    .replaceAll('\\', '\\\\')
    .replaceAll(RegExp(r'\r\n?|\n'), r'\n')
    .replaceAll(',', r'\,')
    .replaceAll(';', r'\;');
String _calendar(List<String> entries) {
  final out = StringBuffer();
  for (final line in [
    'BEGIN:VCALENDAR',
    'VERSION:2.0',
    'PRODID:-//Qinghui//Tasks//ZH',
    ...entries,
    'END:VCALENDAR',
  ]) {
    if (line.contains('\r') || line.contains('\n')) {
      throw const FormatException('日历属性含有非法换行');
    }
    var bytes = 0;
    for (final rune in line.runes) {
      final n = rune < 128
          ? 1
          : rune < 2048
          ? 2
          : rune < 65536
          ? 3
          : 4;
      if (bytes + n > 75) {
        out.write('\r\n ');
        bytes = 1;
      }
      out.writeCharCode(rune);
      bytes += n;
    }
    out.write('\r\n');
  }
  return out.toString();
}

// Emit each IANA transition once at its pre-transition local wall time.
// Explicit observations avoid guessing a permanent DST rule from one year.
List<String> _zoneLines(String id, int year) {
  final location = _location(id);
  final first = DateTime.utc(year - 1), last = DateTime.utc(2101);
  String offset(Duration d) {
    final seconds = d.inSeconds.abs();
    return '${d.isNegative ? "-" : "+"}${_two(seconds ~/ 3600)}${_two(seconds ~/ 60 % 60)}${seconds % 60 == 0 ? "" : _two(seconds % 60)}';
  }

  final lines = ['BEGIN:VTIMEZONE', 'TZID:$id'];
  void transition(DateTime instant, tz.TimeZone before, tz.TimeZone after) {
    final kind = after.isDst ? 'DAYLIGHT' : 'STANDARD';
    lines.addAll([
      'BEGIN:$kind',
      'DTSTART:${_stamp(instant.add(before.offset))}',
      'TZOFFSETFROM:${offset(before.offset)}',
      'TZOFFSETTO:${offset(after.offset)}',
      'TZNAME:${_escape(after.abbreviation)}',
      'END:$kind',
    ]);
  }

  final initial = location.timeZone(first.millisecondsSinceEpoch);
  transition(first, initial, initial);
  for (final ms in location.transitionAt) {
    if (ms <= first.millisecondsSinceEpoch ||
        ms >= last.millisecondsSinceEpoch) {
      continue;
    }
    final before = location.timeZone(ms - 1), after = location.timeZone(ms);
    if (before.offset != after.offset ||
        before.abbreviation != after.abbreviation) {
      transition(
        DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true),
        before,
        after,
      );
    }
  }
  return [...lines, 'END:VTIMEZONE'];
}

({String text, int expanded}) _writeTasks(Iterable<Task> tasks) {
  var expanded = 0;
  final zones = <String, int>{};
  final lines = <String>[];
  final stamp = _stamp(DateTime.now().toUtc());
  var total = 0;
  void add(Task task, {String? rule}) {
    final start = task.dueDate ?? task.endDate;
    if (start == null || task.purged || task.deleted) return;
    if (++total > 5000) throw const FormatException('日程超过 5,000 条，请缩小范围');
    final key = _hash('${task.id}/${task.occurrenceDate ?? ""}');
    lines.addAll([
      'BEGIN:VEVENT',
      'UID:$key@qinghui.local',
      'DTSTAMP:${stamp}Z',
      'SUMMARY:${_escape(task.title)}',
      if (task.note.isNotEmpty) 'DESCRIPTION:${_escape(task.note)}',
    ]);
    if (task.allDay) {
      lines.add('DTSTART;VALUE=DATE:${_ymd(start)}');
      lines.add(
        'DTEND;VALUE=DATE:${_ymd(addCalendarDays(task.endDate ?? start, 1))}',
      );
    } else {
      String point(String field, DateTime d, int minute) {
        final wall = DateTime.utc(
          d.year,
          d.month,
          d.day,
          minute ~/ 60,
          minute % 60,
        );
        final instant = _instant(wall, task.timezone);
        if (rule != null && task.timezone != 'UTC') {
          zones.update(
            task.timezone,
            (y) => y < d.year ? y : d.year,
            ifAbsent: () => d.year,
          );
          return '$field;TZID=${task.timezone}:${_stamp(wall)}';
        }
        return '$field:${_stamp(instant)}Z';
      }

      lines.add(
        point(
          'DTSTART',
          task.dueTimeMinutes == null ? task.endDate ?? start : start,
          task.dueTimeMinutes ?? task.endTimeMinutes!,
        ),
      );
      if (task.endTimeMinutes != null && task.dueTimeMinutes != null) {
        lines.add(point('DTEND', task.endDate ?? start, task.endTimeMinutes!));
      }
    }
    if (rule != null) lines.add('RRULE:$rule');
    lines.add('END:VEVENT');
  }

  for (final t in tasks) {
    if (!t.repeats) {
      add(t);
      continue;
    }
    final anchor = t.dueDate;
    if (anchor == null) continue;
    final cfg = t.repeatConfig;
    final count = cfg['endType'] == 'count' ? cfg['endCount'] as int? : null;
    final until = t.repeatUntil ?? parseIsoDate(cfg['endDate'] as String?);
    bool has(String k) => cfg[k] is List && (cfg[k] as List).isNotEmpty;
    final simple = switch (t.repeatKind) {
      TaskRepeatKind.daily => true,
      TaskRepeatKind.weekly => !has('weekDays'),
      TaskRepeatKind.monthly =>
        anchor.day <= 28 &&
            !has('monthDays') &&
            cfg['monthlyRepeatMode'] != 'weekday',
      TaskRepeatKind.yearly =>
        !(anchor.month == 2 && anchor.day == 29) &&
            !has('months') &&
            !has('monthDays'),
      _ => false,
    };
    final overrides = cfg['instances'] as Map?;
    final exact =
        simple &&
        !has('excludeDates') &&
        (overrides == null || overrides.isEmpty) &&
        t.completedOccurrences.isEmpty;
    if (exact && until == null) {
      add(
        t,
        rule:
            'FREQ=${t.repeatKind.wireValue.toUpperCase()};INTERVAL=${t.repeatInterval}${count == null ? "" : ";COUNT=$count"}',
      );
      continue;
    }
    if (until == null && count == null) {
      throw const FormatException('含单次例外或特殊重复，请先选择导出的日期范围');
    }
    final last = until ?? addCalendarDays(anchor, 3659);
    if (calendarDayDifference(anchor, last) > 3659) {
      throw const FormatException('系列跨度超过十年，请指定日期范围');
    }
    final items = RecurrenceProjector.projectRange(
      [t],
      start: anchor,
      end: last,
      maxPerTask: 5001,
      originalWindow: true,
    );
    if (count != null && items.length != count) {
      throw const FormatException('无法完整展开计次系列，请指定日期范围');
    }
    expanded += items.length;
    for (final item in items) {
      add(item);
    }
  }
  if (total == 0) throw const FormatException('没有可导出的日程');
  final text = _calendar([
    for (final zone in zones.entries) ..._zoneLines(zone.key, zone.value),
    ...lines,
  ]);
  return (text: text, expanded: expanded);
}

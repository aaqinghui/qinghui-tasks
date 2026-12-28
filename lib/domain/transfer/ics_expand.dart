// Expand file calendars on original wall dates. A COUNT applies before EXDATE.
// Exceptions keep their original instant as identity even if the displayed
// day moves out of the original range. Only overlapping entries are returned.
part of 'ics_codec.dart';

typedef _Clock = ({DateTime wall, DateTime instant, String zone, bool allDay});
_Clock _parseTime(_Prop p, String fallback) {
  final m = RegExp(
    r'^(\d{4})(\d\d)(\d\d)(?:T(\d\d)(\d\d)(\d\d)?(Z)?)?$',
  ).firstMatch(p.value);
  if (m == null) throw const FormatException('日期格式不支持');
  int n(int i) => int.parse(m[i] ?? '0');
  final d = DateTime.utc(n(1), n(2), n(3), n(4), n(5), n(6));
  if (d.month != n(2) || d.day != n(3) || n(4) > 23 || n(5) > 59 || n(6) > 59) {
    throw const FormatException('日期或时间越界');
  }
  final all = m[4] == null;
  final id = all || m[7] != null ? 'UTC' : p.zone ?? fallback;
  return (wall: d, instant: all ? d : _instant(d, id), zone: id, allDay: all);
}

DateTime _instant(DateTime wall, String zone) {
  final z = tz.TZDateTime(
    _location(zone),
    wall.year,
    wall.month,
    wall.day,
    wall.hour,
    wall.minute,
    wall.second,
  );
  if (z.hour != wall.hour || z.minute != wall.minute || z.day != wall.day) {
    throw const FormatException('夏令时切换使该时刻不存在');
  }
  return z.toUtc();
}

Duration _span(_Block block, _Clock start) {
  final until = block['DTEND']?.first, length = block['DURATION']?.first.value;
  if (until != null) {
    final end = _parseTime(until, start.zone);
    if (length != null ||
        start.allDay != end.allDay ||
        end.instant.isBefore(start.instant) ||
        (start.allDay && start.instant == end.instant)) {
      throw const FormatException('结束时间无效');
    }
    return end.instant.difference(start.instant);
  }
  if (length == null) return Duration(days: start.allDay ? 1 : 0);
  final match = RegExp(
    r'^P(?:(\d+)W|(?:(\d+)D)?(?:T(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)S)?)?)$',
  ).firstMatch(length);
  if (match == null) throw const FormatException('无效时长');
  int n(int i) => int.tryParse(match[i] ?? '') ?? 0;
  final d = Duration(
    days: n(1) * 7 + n(2),
    hours: n(3),
    minutes: n(4),
    seconds: n(5),
  );
  if (d <= Duration.zero ||
      d.inDays > 3660 ||
      (start.allDay && d.inHours % 24 != 0)) {
    throw const FormatException('日程时长越界');
  }
  return d;
}

const _days = ['MO', 'TU', 'WE', 'TH', 'FR', 'SA', 'SU'];
Map<String, String> _rule(String? value) {
  if (value == null) return {};
  const error = FormatException('此重复规则无法准确转换');
  final result = <String, String>{};
  for (final part in value.split(';')) {
    final p = part.split('=');
    if (p.length != 2 ||
        p[1].isEmpty ||
        result.containsKey(p[0]) ||
        !const {
          'FREQ',
          'INTERVAL',
          'COUNT',
          'UNTIL',
          'BYDAY',
          'BYMONTHDAY',
          'WKST',
        }.contains(p[0])) {
      throw error;
    }
    result[p[0]] = p[1];
  }
  if (!const {
    'DAILY',
    'WEEKLY',
    'MONTHLY',
    'YEARLY',
  }.contains(result['FREQ'])) {
    throw error;
  }
  if (result.containsKey('COUNT') && result.containsKey('UNTIL')) throw error;
  for (final k in ['COUNT', 'INTERVAL']) {
    final n = int.tryParse(result[k] ?? '1') ?? 0;
    if (n < 1 || n > 100000) throw error;
  }
  if (result['BYDAY']?.split(',').any((s) => !_days.contains(s)) == true ||
      !_days.contains(result['WKST'] ?? 'MO')) {
    throw error;
  }
  if (result.containsKey('BYDAY') &&
      !{'WEEKLY', 'DAILY'}.contains(result['FREQ'])) {
    throw error;
  }
  if (result.containsKey('BYMONTHDAY') &&
      (result['FREQ'] != 'MONTHLY' ||
          result['BYMONTHDAY']!
              .split(',')
              .any((s) => !List.generate(31, (i) => '${i + 1}').contains(s)))) {
    throw error;
  }
  if (result['UNTIL'] != null) {
    _parseTime((value: result['UNTIL']!, zone: null), 'UTC');
  }
  return result;
}

Iterable<DateTime> _dates(_Block b, _Clock first, DateTime limit) sync* {
  final r = _rule(b['RRULE']?.first.value);
  final base = first.wall;
  final interval = int.parse(r['INTERVAL'] ?? '1');
  final count = int.parse(r['COUNT'] ?? '100000');
  final until = r['UNTIL'] == null
      ? null
      : _parseTime((value: r['UNTIL']!, zone: null), first.zone);
  final weekdays = r['BYDAY']?.split(',') ?? [_days[base.weekday - 1]];
  final monthDays = r['BYMONTHDAY']?.split(',') ?? ['${base.day}'];
  final offset = (base.weekday - 1 - _days.indexOf(r['WKST'] ?? 'MO') + 7) % 7;
  var total = 0;
  for (int i = 0; total < count; i++) {
    final d = base.add(Duration(days: i));
    if (d.isAfter(limit)) break;
    if (i > 100000) throw const FormatException('重复系列跨度过大');
    final hit =
        i == 0 ||
        switch (r['FREQ']) {
          'DAILY' =>
            i % interval == 0 &&
                (r['BYDAY'] == null || weekdays.contains(_days[d.weekday - 1])),
          'WEEKLY' =>
            ((i + offset) ~/ 7) % interval == 0 &&
                weekdays.contains(_days[d.weekday - 1]),
          'MONTHLY' =>
            ((d.year - base.year) * 12 + d.month - base.month) % interval ==
                    0 &&
                monthDays.contains('${d.day}'),
          'YEARLY' =>
            (d.year - base.year) % interval == 0 &&
                d.month == base.month &&
                d.day == base.day,
          _ => false,
        };
    if (!hit) continue;
    // RFC 5545: nonexistent wall times are ignored before applying COUNT.
    final DateTime clock;
    try {
      clock = first.allDay ? d : _instant(d, first.zone);
    } on FormatException {
      if (i == 0) rethrow;
      continue;
    }
    if (until != null &&
        (until.allDay
            ? _ymd(d).compareTo(_ymd(until.wall)) > 0
            : clock.isAfter(until.instant))) {
      break;
    }
    total++;
    yield clock;
    if (r.isEmpty) break;
  }
  for (final entry in b['RDATE'] ?? const <_Prop>[]) {
    for (final v in entry.value.split(',')) {
      yield _parseTime((value: v, zone: entry.zone), first.zone).instant;
    }
  }
}

List<ExternalEvent> _expand(
  List<_Block> blocks,
  DateTime from,
  DateTime to,
  tz.Location view,
  String id,
  String name,
  String color,
) {
  final result = <ExternalEvent>[];
  final groups = <String, List<_Block>>{};
  for (final b in blocks) {
    (groups[b['UID']!.first.value] ??= []).add(b);
  }
  final limit = DateTime.utc(to.year, to.month, to.day + 2);
  for (final group in groups.entries) {
    final b = group.value.firstWhere((b) => !b.containsKey('RECURRENCE-ID'));
    final first = _parseTime(b['DTSTART']!.first, view.name);
    final span = _span(b, first);
    final skip = <DateTime>{};
    for (final p in b['EXDATE'] ?? const <_Prop>[]) {
      for (final v in p.value.split(',')) {
        skip.add(_parseTime((value: v, zone: p.zone), first.zone).instant);
      }
    }
    void emit(
      _Block entry,
      DateTime original,
      DateTime start,
      Duration length,
    ) {
      final end = start.add(length);
      final local = first.allDay ? start : tz.TZDateTime.from(start, view);
      final finish = first.allDay ? end : tz.TZDateTime.from(end, view);
      final a = _day(local);
      final z =
          length > Duration.zero &&
              finish.hour == 0 &&
              finish.minute == 0 &&
              finish.second == 0
          ? addCalendarDays(_day(finish), -1)
          : _day(finish);
      if (z.isBefore(from) || a.isAfter(to)) return;
      if (result.length >= 5000) throw const FormatException('日程过多，请缩小查看范围');
      final key = original.toIso8601String();
      String field(String k) => _text((entry[k] ?? b[k])?.first.value ?? '');
      result.add(
        ExternalEvent(
          id: '$id/${group.key}/$key',
          subscriptionId: id,
          calendarId: id,
          calendarName: name,
          title: field('SUMMARY'),
          location: field('LOCATION'),
          description: field('DESCRIPTION'),
          color: color,
          timezone: view.name,
          uid: group.key,
          recurrenceId: key,
          sourceName: name,
          recurring: b.containsKey('RRULE'),
          allDay: first.allDay,
          startDate: a,
          endDate: z,
          startUtc: first.allDay ? null : start,
          endUtc: first.allDay ? null : end,
          startTimeMinutes: first.allDay
              ? null
              : local.hour * 60 + local.minute,
          endTimeMinutes: first.allDay
              ? null
              : finish.hour * 60 + finish.minute,
        ),
      );
    }

    for (final child in group.value.where(
      (v) => v.containsKey('RECURRENCE-ID'),
    )) {
      final rid = _parseTime(child['RECURRENCE-ID']!.first, first.zone).instant;
      skip.add(rid);
      if (child['STATUS']?.first.value == 'CANCELLED') continue;
      final start = _parseTime(child['DTSTART']!.first, first.zone);
      emit(
        child,
        rid,
        start.instant,
        child.containsKey('DTEND') || child.containsKey('DURATION')
            ? _span(child, start)
            : span,
      );
    }
    for (final clock in _dates(b, first, limit)) {
      if (skip.add(clock)) emit(b, clock, clock, span);
    }
  }
  return result..sort(
    (a, b) => a.startDate.compareTo(b.startDate) != 0
        ? a.startDate.compareTo(b.startDate)
        : (a.startTimeMinutes ?? -1).compareTo(b.startTimeMinutes ?? -1),
  );
}

// Validates GET /v1/external-calendars and /v1/external-events into the safe
// subset used by the local cache. Responses may contain private URLs/usernames,
// so only allowlisted identifiers, names, colors and switches are persisted.
import 'dart:convert';

import 'package:timezone/timezone.dart' as tz;
import '../../domain/services/system_timezone.dart';
import '../../domain/models/external_event.dart';
import '../../domain/services/local_date.dart';
import 'sync_protocol.dart';

const _invalid = SyncApiException('订阅列表格式异常，请稍后重新刷新');

List<T> _rows<T>(Object? values, T Function(String, Map) parse) {
  if (values is! List) throw _invalid;
  final ids = <String>{};
  return values
      .map((value) {
        if (value is! Map) throw _invalid;
        final id = value['id'];
        if (id is! String || id.trim().isEmpty || !ids.add(id)) throw _invalid;
        if (value['enabled'] != null && value['enabled'] is! bool) {
          throw _invalid;
        }
        return parse(id, value);
      })
      .toList(growable: false);
}

String _text(Object? value, String fallback) {
  if (value == null) return fallback;
  if (value is! String) throw _invalid;
  return value.trim().isEmpty ? fallback : value;
}

List<ExternalCalendarSource> _children(Object? raw) => _rows(
  raw,
  (id, row) => ExternalCalendarSource(
    id: id,
    name: _text(row['name'], '未命名日历'),
    enabled: row['enabled'] != false,
  ),
);

/// Rejects malformed snapshots before they can overwrite a usable cache.
/// Older servers may omit calendars, but the parent list must be present.
List<ExternalCalendarSubscription> parseExternalSubscriptions(Object? values) =>
    _rows(
      values,
      (id, row) => ExternalCalendarSubscription(
        id: id,
        kind: _text(row['kind'], 'ics'),
        name: _text(row['name'], '外部日历'),
        color: _text(row['color'], '#7B6DD8'),
        enabled: row['enabled'] != false,
        syncFailed: row['status'] == 'error',
        lastSyncedAt: DateTime.tryParse(
          row['lastSyncedAt']?.toString() ?? '',
        )?.toUtc(),
        hasCalendarList: row.containsKey('calendars'),
        calendars: row.containsKey('calendars')
            ? _children(row['calendars'])
            : const [],
      ),
    );

/// Encodes only allowlisted child metadata, never the original server object.
String encodeCalendarSources(List<ExternalCalendarSource> sources) =>
    jsonEncode([
      for (final source in sources)
        {'id': source.id, 'name': source.name, 'enabled': source.enabled},
    ]);

/// A damaged child payload must not prevent startup or hide the parent.
List<ExternalCalendarSource> decodeCalendarSources(String raw) {
  try {
    return _children(jsonDecode(raw));
  } on FormatException {
    return const [];
  } on SyncApiException {
    return const [];
  }
}

const _invalidEvent = SyncApiException('外部日程数据格式异常');

bool _bool(Object? value, bool fallback) {
  if (value == null) return fallback;
  if (value is! bool) throw _invalidEvent;
  return value;
}

String? _optionalString(Object? value) {
  if (value == null) return null;
  if (value is! String) throw _invalidEvent;
  return value;
}

int? _timeMinutes(Object? value) {
  if (value == null) return null;
  if (value is! String) throw _invalidEvent;
  if (value.isEmpty) return null;
  final parts = value.split(':');
  if (parts.length < 2) return null;
  final hour = int.tryParse(parts[0]);
  final minute = int.tryParse(parts[1]);
  if (hour == null || minute == null) return null;
  return hour * 60 + minute;
}

/// Parses `GET /v1/external-events` for the read-only cache. Entries without a
/// stable id or valid start date are skipped like the Android client; a wrong
/// field type rejects the whole response so it cannot replace valid cache.
List<ExternalEvent> parseExternalEvents(Object? values) {
  if (values is! List) throw _invalidEvent;
  final events = <ExternalEvent>[];
  for (final value in values) {
    if (value is! Map) throw _invalidEvent;
    final data = Map<String, dynamic>.from(value);
    final id = _optionalString(data['id']);
    if (id == null || id.trim().isEmpty) continue;
    final start = parseIsoDate(_optionalString(data['startDate']));
    if (start == null) continue;
    final end = parseIsoDate(_optionalString(data['endDate'])) ?? start;
    var a = DateTime.tryParse(_optionalString(data['startUtc']) ?? '')?.toUtc();
    var b = DateTime.tryParse(_optionalString(data['endUtc']) ?? '')?.toUtc();
    if (a == null && b == null && data['allDay'] == false) {
      final zone = _optionalString(data['timezone']);
      final lo = _timeMinutes(data['startTime']),
          hi = _timeMinutes(data['endTime']);
      if (zone != null && lo != null && hi != null) {
        final bounds = legacyEventBounds(start, end, lo, hi, zone);
        a = bounds?.$1;
        b = bounds?.$2;
      }
    }
    if ((a == null) != (b == null) || (a != null && b!.isBefore(a))) {
      throw _invalidEvent;
    }
    final startLocal = viewerWall(a), endLocal = viewerWall(b);
    final exclusive = parseIsoDate(_optionalString(data['endDayExclusive']));
    final inclusive = endLocal == null
        ? (exclusive == null ? end : addCalendarDays(exclusive, -1))
        : addCalendarDays(
            dateOnly(endLocal),
            endLocal.isAfter(startLocal!) &&
                    endLocal.hour == 0 &&
                    endLocal.minute == 0 &&
                    endLocal.second == 0
                ? -1
                : 0,
          );
    final displayStart = startLocal == null ? start : dateOnly(startLocal);
    final calendarName =
        _optionalString(data['calendarName']) ??
        _optionalString(data['sourceName']) ??
        '外部日历';
    events.add(
      ExternalEvent(
        id: id,
        subscriptionId: _optionalString(data['subscriptionId']) ?? '',
        calendarId: _optionalString(data['calendarId']) ?? '',
        calendarName: calendarName.trim().isEmpty ? '外部日历' : calendarName,
        uid: _optionalString(data['uid']) ?? '',
        recurrenceId: _optionalString(data['recurrenceId']) ?? '',
        title: _optionalString(data['title']) ?? '未命名日程',
        startDate: displayStart,
        endDate: inclusive.isBefore(displayStart) ? displayStart : inclusive,
        startUtc: a,
        endUtc: b,
        startTimeMinutes: startLocal == null
            ? _timeMinutes(data['startTime'])
            : startLocal.hour * 60 + startLocal.minute,
        endTimeMinutes: endLocal == null
            ? _timeMinutes(data['endTime'])
            : endLocal.hour * 60 + endLocal.minute,
        allDay: _bool(data['allDay'], true),
        color: _optionalString(data['calendarColor']) ?? '#7B6DD8',
        location: _optionalString(data['location']) ?? '',
        description: _optionalString(data['description']) ?? '',
        timezone: _optionalString(data['timezone']) ?? '',
        status: _optionalString(data['status']) ?? '',
        url: _optionalString(data['url']) ?? '',
        sourceName: _optionalString(data['sourceName']) ?? '',
        recurring: _bool(data['recurring'], false),
      ),
    );
  }
  return events;
}

/// Local calendar fields come from the configured viewer zone, even while
/// the process timezone is still changing. Keep the instant separately.
DateTime? viewerWall(DateTime? utc) {
  if (utc == null) return null;
  final zone = systemTimezoneId();
  final wall = tz.TZDateTime.from(
    utc,
    zone == 'UTC' ? tz.UTC : tz.getLocation(zone),
  );
  return DateTime(
    wall.year,
    wall.month,
    wall.day,
    wall.hour,
    wall.minute,
    wall.second,
  );
}

/// A legacy wall clock may map to no instant or two instants at a DST change.
/// Keep its original label for display, but never guess either instant.
(DateTime, DateTime)? legacyEventBounds(
  DateTime start,
  DateTime end,
  int lo,
  int hi,
  String zone,
) {
  if (zone != 'UTC' && !isValidTimezoneId(zone)) return null;
  final loc = zone == 'UTC' ? tz.UTC : tz.getLocation(zone);
  DateTime? unique(DateTime day, int minute) {
    if (minute < 0 || minute >= 1440) return null;
    final wall = DateTime.utc(
      day.year,
      day.month,
      day.day,
      minute ~/ 60,
      minute % 60,
    );
    final matches = <DateTime>{};
    for (final offset in loc.zones.map((z) => z.offset).toSet()) {
      final instant = wall.subtract(offset);
      if (loc.timeZone(instant.millisecondsSinceEpoch).offset == offset) {
        matches.add(instant);
      }
    }
    return matches.length == 1 ? matches.single : null;
  }

  final a = unique(start, lo),
      b = unique(hi == 0 && lo > 0 ? addCalendarDays(end, 1) : end, hi);
  if (a == null || b == null || b.isBefore(a) || (hi == 0 && lo == 0)) {
    return null;
  }
  return (a, b);
}

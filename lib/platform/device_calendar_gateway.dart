// Device calendars are read-only. Requests carry no application account or
// server credentials. A native response is filtered against the submitted
// source set and never enters the HTTP cache, task repository or assistant.
import 'package:flutter/services.dart';
import '../domain/models/external_event.dart';
import '../domain/services/local_date.dart';

typedef DeviceSource = ({String name, String color});

/// Calendar access is requested exclusively from a user-triggered settings flow.
abstract final class DeviceCalendarGateway {
  static const channel = MethodChannel('qinghui/device_calendars');

  static Future<bool> request() async =>
      await channel.invokeMethod<bool>('request') ?? false;
  static Future<bool> allowed() async =>
      await channel.invokeMethod<bool>('allowed') ?? false;
  static Future<List<({String id, String name, String account})>>
  calendars() async {
    final items = await channel.invokeListMethod<dynamic>('list') ?? [];
    return [
      for (final row in items)
        if (row is Map && row['id'] is String)
          (
            id: row['id'] as String,
            name: row['name'] as String? ?? '日历',
            account: row['account'] as String? ?? '',
          ),
    ];
  }

  /// All-day values use UTC date components. Timed values are absolute instants.
  static Future<List<ExternalEvent>> events(
    Map<String, DeviceSource> sources,
    DateTime start,
    DateTime end,
  ) async {
    if (sources.isEmpty || !await allowed()) return [];
    final rows =
        await channel.invokeListMethod<dynamic>('events', {
          'ids': sources.keys.toList(),
          'from': addCalendarDays(start, -1).millisecondsSinceEpoch,
          'to': addCalendarDays(end, 2).millisecondsSinceEpoch,
        }) ??
        [];
    if (!await allowed()) return [];
    final result = <String, ExternalEvent>{};
    for (final raw in rows) {
      if (raw is! Map) continue;
      final cal = raw['calendar'];
      final source = sources[cal];
      if (source == null ||
          raw['id'] == null ||
          raw['start'] is! int ||
          raw['end'] is! int) {
        continue;
      }
      final all = raw['allDay'] == true;
      final a = DateTime.fromMillisecondsSinceEpoch(
        raw['start'] as int,
        isUtc: all,
      );
      final b = DateTime.fromMillisecondsSinceEpoch(
        raw['end'] as int,
        isUtc: all,
      );
      if (b.isBefore(a)) continue;
      final first = DateTime(a.year, a.month, a.day);
      final last = DateTime(
        b.year,
        b.month,
        b.day -
            (b.isAfter(a) && b.hour == 0 && b.minute == 0 && b.second == 0
                ? 1
                : 0),
      );
      if (last.isBefore(start) || first.isAfter(end)) continue;
      final id = 'device:$cal:${raw['id']}:${a.millisecondsSinceEpoch}';
      result[id] = ExternalEvent(
        id: id,
        subscriptionId: 'device:$cal',
        calendarId: 'device:$cal',
        calendarName: source.name,
        title: raw['title'] as String? ?? '',
        description: raw['note'] as String? ?? '',
        location: raw['location'] as String? ?? '',
        color: source.color,
        startDate: first,
        endDate: last,
        allDay: all,
        startTimeMinutes: all ? null : a.hour * 60 + a.minute,
        endTimeMinutes: all ? null : b.hour * 60 + b.minute,
        startUtc: all ? null : a.toUtc(),
        endUtc: all ? null : b.toUtc(),
      );
    }
    return result.values.toList();
  }
}

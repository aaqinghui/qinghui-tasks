// Local read-only cache for external calendar subscriptions and occurrences.
// Includes the fetched coverage window so an empty range can be distinguished
// from a cache miss; nothing here is written into task tables or backups.
import 'package:sqlite3/sqlite3.dart';

import '../../domain/models/external_event.dart';
import '../../domain/services/local_date.dart';
import '../database/qh_database.dart';
import '../sync/external_subscriptions.dart';

/// Persists the isolated read-only external calendar cache and its coverage.
class ExternalCalendarRepository {
  ExternalCalendarRepository(this._database);

  final QhDatabase _database;
  bool _syncing = false;

  Database get _db => _database.raw;

  List<ExternalCalendarSubscription> subscriptions() {
    return _db
        .select(
          'SELECT * FROM external_calendar_subscriptions ORDER BY name ASC, id ASC',
        )
        .map(
          (row) => ExternalCalendarSubscription(
            id: row['id'] as String,
            kind: row['kind'] as String,
            name: row['name'] as String,
            color: row['color'] as String,
            enabled: (row['enabled'] as int) == 1,
            syncFailed: row['sync_failed'] == 1,
            lastSyncedAt: DateTime.tryParse(
              row['source_sync_at'] as String? ?? '',
            ),
            calendars: decodeCalendarSources(row['calendars_json'] as String),
          ),
        )
        .toList(growable: false);
  }

  List<ExternalEvent> events() {
    return _db
        .select(
          'SELECT * FROM external_events_cache ORDER BY start_date ASC, start_time ASC, title ASC, id ASC',
        )
        .map((row) {
          final day = parseIsoDate(row['start_date'] as String)!,
              last = parseIsoDate(row['end_date'] as String)!;
          final lo = row['start_time'] as int?, hi = row['end_time'] as int?;
          final legacy = lo != null && hi != null && row['all_day'] == 0
              ? legacyEventBounds(day, last, lo, hi, row['timezone'] as String)
              : null;
          final a =
              DateTime.tryParse(row['start_utc'] as String? ?? '') ??
              legacy?.$1;
          final b =
              DateTime.tryParse(row['end_utc'] as String? ?? '') ?? legacy?.$2;
          final start = viewerWall(a), end = viewerWall(b);
          final midnight =
              end != null &&
              start != null &&
              end.isAfter(start) &&
              end.hour == 0 &&
              end.minute == 0;
          return ExternalEvent(
            id: row['id'] as String,
            subscriptionId: row['subscription_id'] as String,
            calendarId: row['calendar_id'] as String,
            calendarName: row['calendar_name'] as String,
            uid: row['uid'] as String,
            recurrenceId: row['recurrence_id'] as String,
            title: row['title'] as String,
            startDate: start == null ? day : dateOnly(start),
            endDate: end == null
                ? last
                : addCalendarDays(dateOnly(end), midnight ? -1 : 0),
            startTimeMinutes: start == null
                ? lo
                : start.hour * 60 + start.minute,
            endTimeMinutes: end == null ? hi : end.hour * 60 + end.minute,
            allDay: (row['all_day'] as int) == 1,
            startUtc: a,
            endUtc: b,
            color: row['color'] as String,
            location: row['location'] as String,
            description: row['description'] as String,
            timezone: row['timezone'] as String,
            status: row['status'] as String,
            url: row['url'] as String,
            sourceName: row['source_name'] as String,
            recurring: (row['recurring'] as int) == 1,
          );
        })
        .toList(growable: false);
  }

  DateTime? cachedAt() {
    final rows = _db.select(
      'SELECT max(fetched_at) AS value FROM external_events_cache',
    );
    final value = rows.single['value'];
    return value is int
        ? DateTime.fromMillisecondsSinceEpoch(value, isUtc: true)
        : null;
  }

  bool get syncing => _syncing;

  void setSyncing(bool value) {
    _syncing = value;
  }

  ExternalCalendarCoverage? coverage() {
    final rows = _db.select(
      'SELECT * FROM external_calendar_coverage WHERE id = 1',
    );
    if (rows.isEmpty) return null;
    final row = rows.single;
    final from = parseIsoDate(row['from_date'] as String?);
    final to = parseIsoDate(row['to_date'] as String?);
    if (from == null || to == null) return null;
    return ExternalCalendarCoverage(
      from: from,
      to: to,
      fetchedAt: DateTime.fromMillisecondsSinceEpoch(
        row['fetched_at'] as int,
        isUtc: true,
      ),
    );
  }

  void _writeSubscriptions(
    List<ExternalCalendarSubscription> subscriptions,
    int now,
  ) {
    _db.execute('DELETE FROM external_calendar_subscriptions');
    for (final subscription in subscriptions) {
      _db.execute(
        '''
          INSERT INTO external_calendar_subscriptions(
            id, kind, name, color, enabled, updated_at, calendars_json,sync_failed,source_sync_at
          ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
          ''',
        [
          subscription.id,
          subscription.kind,
          subscription.name,
          subscription.color,
          subscription.enabled ? 1 : 0,
          now,
          encodeCalendarSources(subscription.calendars),
          subscription.syncFailed ? 1 : 0,
          subscription.lastSyncedAt?.toUtc().toIso8601String(),
        ],
      );
    }
  }

  /// Commits validated metadata independently of event downloads. Removed
  /// or disabled feeds must disappear offline even if the next request fails.
  void replaceSubscriptions(List<ExternalCalendarSubscription> subscriptions) {
    _database.transaction(() {
      _writeSubscriptions(
        subscriptions,
        DateTime.now().toUtc().millisecondsSinceEpoch,
      );
      _db.execute('''
        DELETE FROM external_events_cache WHERE subscription_id NOT IN
        (SELECT id FROM external_calendar_subscriptions WHERE enabled = 1)
      ''');
      for (final parent in subscriptions) {
        if (!parent.hasCalendarList) continue;
        // An explicit server list is authoritative, including after a v13
        // upgrade where the previous child metadata was not cached. Drop rows
        // for removed, disabled or unknown children before a refresh can fail.
        final visible = [
          for (final child in parent.calendars)
            if (child.enabled) child.id,
        ];
        if (visible.isEmpty) {
          _db.execute(
            'DELETE FROM external_events_cache WHERE subscription_id = ?',
            [parent.id],
          );
        } else {
          final placeholders = List.filled(visible.length, '?').join(', ');
          _db.execute(
            'DELETE FROM external_events_cache WHERE subscription_id = ? '
            'AND calendar_id NOT IN ($placeholders)',
            [parent.id, ...visible],
          );
        }
      }
      // A newly enabled feed has no known coverage until events arrive.
      _db.execute('DELETE FROM external_calendar_coverage');
    });
  }

  /// Replaces both lists atomically. Missing bounds invalidate previous coverage.
  void replaceCache({
    required List<ExternalCalendarSubscription> subscriptions,
    required List<ExternalEvent> events,
    DateTime? coverageFrom,
    DateTime? coverageTo,
  }) {
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    _database.transaction(() {
      _writeSubscriptions(subscriptions, now);
      _db.execute('DELETE FROM external_events_cache');
      for (final event in events) {
        _db.execute(
          '''
          INSERT OR REPLACE INTO external_events_cache(
            id, subscription_id, calendar_id, calendar_name, uid,
            recurrence_id, title, start_date, end_date, start_time, end_time,
            all_day, color, location, description, timezone, status, url,
            source_name, recurring, fetched_at, start_utc, end_utc
          ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
          ''',
          [
            event.id,
            event.subscriptionId,
            event.calendarId,
            event.calendarName,
            event.uid,
            event.recurrenceId,
            event.title,
            isoDate(event.startDate),
            isoDate(event.endDate),
            event.startTimeMinutes,
            event.endTimeMinutes,
            event.allDay ? 1 : 0,
            event.color,
            event.location,
            event.description,
            event.timezone,
            event.status,
            event.url,
            event.sourceName,
            event.recurring ? 1 : 0,
            now,
            event.startUtc?.toIso8601String(),
            event.endUtc?.toIso8601String(),
          ],
        );
      }
      if (coverageFrom != null && coverageTo != null) {
        _db.execute(
          '''
          INSERT INTO external_calendar_coverage(id, from_date, to_date, fetched_at)
          VALUES (1, ?, ?, ?)
          ON CONFLICT(id) DO UPDATE SET
            from_date = excluded.from_date,
            to_date = excluded.to_date,
            fetched_at = excluded.fetched_at
          ''',
          [isoDate(coverageFrom), isoDate(coverageTo), now],
        );
      } else {
        // Replacing the cache without a known fetch window invalidates any
        // previous coverage; an old window must not mark new data as complete.
        _db.execute('DELETE FROM external_calendar_coverage');
      }
    });
  }

  void clear() {
    _database.transaction(() {
      _db.execute('DELETE FROM external_calendar_subscriptions');
      _db.execute('DELETE FROM external_events_cache');
      _db.execute('DELETE FROM external_calendar_coverage');
    });
  }
}

class ExternalCalendarCoverage {
  const ExternalCalendarCoverage({
    required this.from,
    required this.to,
    required this.fetchedAt,
  });

  final DateTime from;
  final DateTime to;
  final DateTime fetchedAt;

  bool covers(DateTime start, DateTime end) {
    return !dateOnly(from).isAfter(dateOnly(start)) &&
        !dateOnly(to).isBefore(dateOnly(end));
  }
}

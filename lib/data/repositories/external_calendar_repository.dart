import 'package:sqlite3/sqlite3.dart';

import '../../domain/models/external_event.dart';
import '../../domain/services/local_date.dart';
import '../database/qh_database.dart';

class ExternalCalendarRepository {
  ExternalCalendarRepository(this._database);

  final QhDatabase _database;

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
          ),
        )
        .toList(growable: false);
  }

  List<ExternalEvent> events() {
    return _db
        .select(
          'SELECT * FROM external_events_cache ORDER BY start_date ASC, start_time ASC, title ASC, id ASC',
        )
        .map(
          (row) => ExternalEvent(
            id: row['id'] as String,
            subscriptionId: row['subscription_id'] as String,
            calendarName: row['calendar_name'] as String,
            title: row['title'] as String,
            startDate: parseIsoDate(row['start_date'] as String)!,
            endDate: parseIsoDate(row['end_date'] as String)!,
            startTimeMinutes: row['start_time'] as int?,
            endTimeMinutes: row['end_time'] as int?,
            allDay: (row['all_day'] as int) == 1,
            color: row['color'] as String,
            location: row['location'] as String,
            description: row['description'] as String,
          ),
        )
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

  void replaceCache({
    required List<ExternalCalendarSubscription> subscriptions,
    required List<ExternalEvent> events,
  }) {
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    _database.transaction(() {
      _db.execute('DELETE FROM external_calendar_subscriptions');
      _db.execute('DELETE FROM external_events_cache');
      for (final subscription in subscriptions) {
        _db.execute(
          '''
          INSERT INTO external_calendar_subscriptions(
            id, kind, name, color, enabled, updated_at
          ) VALUES (?, ?, ?, ?, ?, ?)
          ''',
          [
            subscription.id,
            subscription.kind,
            subscription.name,
            subscription.color,
            subscription.enabled ? 1 : 0,
            now,
          ],
        );
      }
      for (final event in events) {
        _db.execute(
          '''
          INSERT OR REPLACE INTO external_events_cache(
            id, subscription_id, calendar_name, title, start_date, end_date,
            start_time, end_time, all_day, color, location, description, fetched_at
          ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
          ''',
          [
            event.id,
            event.subscriptionId,
            event.calendarName,
            event.title,
            isoDate(event.startDate),
            isoDate(event.endDate),
            event.startTimeMinutes,
            event.endTimeMinutes,
            event.allDay ? 1 : 0,
            event.color,
            event.location,
            event.description,
            now,
          ],
        );
      }
    });
  }

  void clear() {
    _database.transaction(() {
      _db.execute('DELETE FROM external_calendar_subscriptions');
      _db.execute('DELETE FROM external_events_cache');
    });
  }
}

import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/application/external_calendar_controller.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/external_calendar_repository.dart';
import 'package:qinghui_tasks/domain/models/external_event.dart';
import 'package:qinghui_tasks/domain/services/local_date.dart';

void main() {
  test('persists and atomically replaces the read-only external cache', () {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = ExternalCalendarRepository(database);
    final subscription = const ExternalCalendarSubscription(
      id: 'sub-1',
      kind: 'ics',
      name: '项目日历',
      color: '#5479D4',
      enabled: true,
    );
    final event = ExternalEvent(
      id: 'event-1',
      subscriptionId: 'sub-1',
      calendarName: '项目日历',
      title: '评审',
      startDate: DateTime(2026, 12, 20),
      endDate: DateTime(2026, 12, 20),
      startTimeMinutes: 9 * 60,
      endTimeMinutes: 10 * 60,
      allDay: false,
      color: '#5479D4',
      calendarId: 'calendar-1',
      uid: 'uid-1',
      recurrenceId: '20261220T090000Z',
      timezone: 'Asia/Shanghai',
      status: 'confirmed',
      url: 'https://calendar.example.com/event-1',
      sourceName: '项目团队',
      recurring: true,
    );

    repository.replaceCache(subscriptions: [subscription], events: [event]);
    expect(repository.subscriptions().single.name, '项目日历');
    final restored = repository.events().single;
    expect(restored.title, '评审');
    expect(restored.startDate, DateTime(2026, 12, 20));
    expect(restored.calendarId, 'calendar-1');
    expect(restored.uid, 'uid-1');
    expect(restored.recurrenceId, '20261220T090000Z');
    expect(restored.timezone, 'Asia/Shanghai');
    expect(restored.status, 'confirmed');
    expect(restored.url, 'https://calendar.example.com/event-1');
    expect(restored.sourceName, '项目团队');
    expect(restored.recurring, isTrue);
    expect(repository.cachedAt(), isNotNull);

    repository.replaceCache(subscriptions: [subscription], events: const []);
    expect(repository.events(), isEmpty);
    repository.clear();
    expect(repository.subscriptions(), isEmpty);
    expect(repository.coverage(), isNull);
  });

  test('persists the fetched coverage window for cache-miss decisions', () {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = ExternalCalendarRepository(database);
    repository.replaceCache(
      subscriptions: const [
        ExternalCalendarSubscription(
          id: 'sub-1',
          kind: 'ics',
          name: '项目日历',
          color: '#5479D4',
          enabled: true,
        ),
      ],
      events: const [],
      coverageFrom: DateTime(2025, 1, 1),
      coverageTo: DateTime(2027, 12, 31),
    );
    final coverage = repository.coverage()!;
    expect(coverage.covers(DateTime(2026, 6, 1), DateTime(2026, 6, 7)), isTrue);
    expect(
      coverage.covers(DateTime(2035, 1, 1), DateTime(2035, 1, 2)),
      isFalse,
    );
  });

  test('fetch window preserves contiguous coverage and pads visible range', () {
    final visible = externalCalendarFetchWindow(
      requestedFrom: DateTime(2026, 12, 20),
      requestedTo: DateTime(2026, 12, 26),
    );
    expect(isoDate(visible.from), '2026-11-19');
    expect(isoDate(visible.to), '2027-01-26');

    final preserved = externalCalendarFetchWindow(
      requestedFrom: DateTime(2026, 12, 20),
      requestedTo: DateTime(2026, 12, 26),
      coveredFrom: DateTime(2025, 1, 1),
      coveredTo: DateTime(2027, 12, 31),
    );
    expect(isoDate(preserved.from), '2025-01-01');
    expect(isoDate(preserved.to), '2027-12-31');

    final bounded = externalCalendarFetchWindow(
      requestedFrom: DateTime(2026, 12, 20),
      requestedTo: DateTime(2026, 12, 26),
      coveredFrom: DateTime(2010, 1, 1),
      coveredTo: DateTime(2010, 12, 31),
    );
    expect(isoDate(bounded.from), '2026-11-19');
    expect(isoDate(bounded.to), '2027-01-26');
  });
}

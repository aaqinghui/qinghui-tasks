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
      calendars: [
        ExternalCalendarSource(id: 'child', name: '工作', enabled: false),
      ],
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
    expect(repository.subscriptions().single.calendars.single.name, '工作');
    expect(repository.subscriptions().single.calendars.single.enabled, isFalse);
    expect(
      () => repository.replaceCache(
        subscriptions: [subscription, subscription],
        events: const [],
      ),
      throwsA(anything),
    );
    expect(repository.subscriptions().single.calendars.single.id, 'child');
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

  test('metadata refresh prunes removed children before events return', () {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repo = ExternalCalendarRepository(database);
    final today = DateTime(2026, 12, 23);
    ExternalCalendarSubscription parent(
      List<ExternalCalendarSource> children,
    ) => ExternalCalendarSubscription(
      id: 'a',
      kind: 'caldav',
      name: '团队',
      color: '#5479D4',
      enabled: true,
      calendars: children,
    );
    const keep = ExternalCalendarSource(id: '1', name: '工作', enabled: true);
    const removed = ExternalCalendarSource(id: '2', name: '归档', enabled: true);
    repo.replaceCache(
      subscriptions: [
        parent([keep, removed]),
      ],
      events: [
        for (final c in [keep, removed])
          ExternalEvent(
            id: c.id,
            subscriptionId: 'a',
            calendarId: c.id,
            calendarName: c.name,
            title: '日程',
            startDate: today,
            endDate: today,
          ),
      ],
      coverageFrom: today,
      coverageTo: today,
    );
    repo.replaceSubscriptions([
      parent([keep]),
    ]);
    expect(repo.events().single.calendarId, '1');
    expect(repo.coverage(), isNull);
  });

  test('explicit child list prunes events unknown to a v13 cache', () {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repo = ExternalCalendarRepository(database);
    final today = DateTime(2026, 12, 23);
    ExternalCalendarSubscription parent(
      List<ExternalCalendarSource> children,
    ) => ExternalCalendarSubscription(
      id: 'a',
      kind: 'caldav',
      name: '团队',
      color: '#5479D4',
      enabled: true,
      calendars: children,
    );
    repo.replaceCache(
      subscriptions: [parent(const [])],
      events: [
        ExternalEvent(
          id: 'legacy',
          subscriptionId: 'a',
          calendarId: 'gone',
          calendarName: '归档',
          title: '旧日程',
          startDate: today,
          endDate: today,
        ),
      ],
      coverageFrom: today,
      coverageTo: today,
    );
    repo.replaceSubscriptions([
      parent(const [
        ExternalCalendarSource(id: 'keep', name: '工作', enabled: true),
      ]),
    ]);
    expect(repo.events(), isEmpty);
    expect(repo.coverage(), isNull);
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

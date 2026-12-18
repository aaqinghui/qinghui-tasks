import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/external_calendar_repository.dart';
import 'package:qinghui_tasks/domain/models/external_event.dart';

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
    );

    repository.replaceCache(subscriptions: [subscription], events: [event]);
    expect(repository.subscriptions().single.name, '项目日历');
    expect(repository.events().single.title, '评审');
    expect(repository.events().single.startDate, DateTime(2026, 12, 20));
    expect(repository.cachedAt(), isNotNull);

    repository.replaceCache(subscriptions: [subscription], events: const []);
    expect(repository.events(), isEmpty);
    repository.clear();
    expect(repository.subscriptions(), isEmpty);
  });
}

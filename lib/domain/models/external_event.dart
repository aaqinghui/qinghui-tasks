// Read-only external calendar occurrence projected from the isolated cache.
// It is never a task entity and never enters task tables, backups or sync logs.
/// One read-only external calendar occurrence cached outside task storage.
class ExternalEvent {
  const ExternalEvent({
    required this.id,
    required this.subscriptionId,
    required this.calendarName,
    required this.title,
    required this.startDate,
    required this.endDate,
    this.startTimeMinutes,
    this.endTimeMinutes,
    this.allDay = true,
    this.color = '#7B6DD8',
    this.location = '',
    this.description = '',
    this.calendarId = '',
    this.uid = '',
    this.recurrenceId = '',
    this.timezone = '',
    this.status = '',
    this.url = '',
    this.sourceName = '',
    this.recurring = false,
    this.startUtc,
    this.endUtc,
  });

  final String id;
  final String subscriptionId;
  final String calendarName;
  final String title;
  final DateTime startDate;
  final DateTime endDate;
  final int? startTimeMinutes;
  final int? endTimeMinutes;
  final bool allDay;
  final String color;
  final String location;
  final String description;
  final String calendarId;
  final String uid;
  final String recurrenceId;
  final String timezone;
  final String status;
  final String url;
  final String sourceName;
  final bool recurring;

  /// Exclusive instant bounds are separate from the inclusive grid dates.
  final DateTime? startUtc, endUtc;

  bool covers(DateTime date) {
    final day = DateTime(date.year, date.month, date.day);
    return !day.isBefore(startDate) && !day.isAfter(endDate);
  }
}

/// A read-only child of a subscription, including calendars without events.
class ExternalCalendarSource {
  const ExternalCalendarSource({
    required this.id,
    required this.name,
    required this.enabled,
  });
  final String id;
  final String name;
  final bool enabled;
}

/// Parent subscription metadata. Empty [calendars] is valid for legacy feeds.
class ExternalCalendarSubscription {
  const ExternalCalendarSubscription({
    required this.id,
    required this.kind,
    required this.name,
    required this.color,
    required this.enabled,
    this.calendars = const [],
    this.hasCalendarList = true,
    this.syncFailed = false,
    this.lastSyncedAt,
  });

  /// Absent lists on older servers cannot establish that a child was removed.
  final bool hasCalendarList;
  final bool syncFailed;
  final DateTime? lastSyncedAt;
  final List<ExternalCalendarSource> calendars;
  final String id;
  final String kind;
  final String name;
  final String color;
  final bool enabled;
}

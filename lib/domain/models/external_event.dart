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

  bool covers(DateTime date) {
    final day = DateTime(date.year, date.month, date.day);
    return !day.isBefore(startDate) && !day.isAfter(endDate);
  }
}

class ExternalCalendarSubscription {
  const ExternalCalendarSubscription({
    required this.id,
    required this.kind,
    required this.name,
    required this.color,
    required this.enabled,
  });

  final String id;
  final String kind;
  final String name;
  final String color;
  final bool enabled;
}

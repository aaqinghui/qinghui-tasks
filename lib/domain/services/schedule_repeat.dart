// Repeat drafts cross quick add, the schedule panel and the full editor.
// As in Android TaskRepeatAndReminder.kt, a frequency change resets pattern
// fields, but an ordinary date edit must preserve exceptions and custom rules.
import '../models/task.dart';
import 'local_date.dart';
import 'lunar_calendar.dart';
import 'repeat_config_editor.dart';

/// Immutable editor snapshot. A null end means no inclusive date limit.
/// Configuration may contain instance overrides and opaque legacy fields.
class ScheduleRepeat {
  const ScheduleRepeat({
    this.kind = TaskRepeatKind.none,
    this.interval = 1,
    this.until,
    this.config = const {},
  });

  final TaskRepeatKind kind;
  final int interval;
  final DateTime? until;
  final Map<String, dynamic> config;

  // Sync can supply the end only in JSON. Match RecurrenceProjector's
  // earlier limit without marking an untouched legacy row as modified.
  DateTime? get effectiveUntil {
    final raw = config['endDate'];
    final boundary = config['endType'] == 'date' && raw is String
        ? parseIsoDate(raw)
        : null;
    final column = until;
    if (column == null) return boundary;
    if (boundary == null) return dateOnly(column);
    return column.isBefore(boundary) ? dateOnly(column) : boundary;
  }

  static const choices = [
    TaskRepeatKind.none,
    TaskRepeatKind.daily,
    TaskRepeatKind.weekly,
    TaskRepeatKind.monthly,
    TaskRepeatKind.yearly,
    TaskRepeatKind.yearlyLunar,
  ];

  List<int> _values(String key) {
    final values = config[key];
    return values is List ? values.whereType<int>().toList() : [];
  }

  Set<int> get weekdays =>
      _values('weekDays').where((v) => v >= 0 && v <= 6).toSet();
  List<int> get monthDays => _values('monthDays');
  List<String> get exclusions {
    final values = config['excludeDates'];
    return values is List ? values.whereType<String>().toList() : [];
  }

  bool get complex =>
      !choices.contains(kind) ||
      config['monthlyRepeatMode'] == 'weekday' ||
      monthDays.length > 1 ||
      _values('months').length > 1;
  String get summary {
    final unit = switch (kind) {
      TaskRepeatKind.daily => '天',
      TaskRepeatKind.weekly => '周',
      TaskRepeatKind.monthly => '月',
      TaskRepeatKind.yearly || TaskRepeatKind.yearlyLunar => '年',
      _ => '',
    };
    if (kind == TaskRepeatKind.none) return '无';
    if (unit.isEmpty || complex) return kind.label;
    return '每${interval == 1 ? '' : interval}$unit${kind == TaskRepeatKind.yearlyLunar ? '（农历）' : ''}';
  }

  /// Retains existing exceptions when explicitly replacing a legacy pattern.
  ScheduleRepeat changeKind(TaskRepeatKind next, DateTime base) {
    if (next == TaskRepeatKind.none) return const ScheduleRepeat();
    final cleared = Map<String, dynamic>.of(config);
    clearRepeatEditorKindFields(cleared);
    return ScheduleRepeat(
      kind: next,
      config: cleared,
    ).resolve(base, 1, 'never', null, 1, {base.weekday % 7}, base.day);
  }

  /// Builds a new rule only after validating the child form.
  ScheduleRepeat resolve(
    DateTime base,
    int every,
    String end,
    DateTime? date,
    int count,
    Set<int> days,
    int day,
  ) {
    final result = resolveRepeatEditorConfig(
      kind: kind,
      repeatInterval: every,
      config: {
        ...config,
        if (kind == TaskRepeatKind.monthly) 'monthDays': [day],
      },
      dueDate: base,
      endType: end,
      repeatUntil: date,
      endCount: count,
      weekDays: days,
      excludeDates: exclusions,
    );
    return ScheduleRepeat(
      kind: kind,
      interval: every,
      until: end == 'date' ? date : null,
      config: result,
    );
  }

  /// Move only single annual anchors. Replacing month lists on imported
  /// multi-date series would silently drop occurrences.
  ScheduleRepeat moveAnchor(DateTime? previous, DateTime next) {
    if (complex || (previous != null && isoDate(previous) == isoDate(next))) {
      return this;
    }
    final values = Map<String, dynamic>.of(config);
    if (kind == TaskRepeatKind.yearly) {
      values['months'] = [next.month];
      values['monthDays'] = [next.day];
    } else if (kind == TaskRepeatKind.yearlyLunar) {
      final lunar = LunarCalendar.fromSolar(next);
      if (lunar == null) return this;
      values['lunarMonth'] = lunar.month;
      values['lunarDay'] = lunar.day;
      values['lunarLeap'] = lunar.isLeapMonth;
    } else {
      return this;
    }
    return ScheduleRepeat(
      kind: kind,
      interval: interval,
      until: until,
      config: values,
    );
  }
}

// Repeat-rule normalization shared by the task editor and create flow.
// Type-specific keys are cleared before defaults are applied so switching
// between solar, lunar, custom and ebbinghaus rules cannot leak stale fields.
import '../models/task.dart';
import 'local_date.dart';
import 'lunar_calendar.dart';

const repeatEditorTypeSpecificKeys = <String>{
  'weekDays',
  'monthDays',
  'months',
  'monthlyRepeatMode',
  'monthlyWeekRules',
  'monthlyWeekOrder',
  'monthlyWeekday',
  'lunarMonth',
  'lunarDay',
  'lunarLeap',
  'ebbinghausPattern',
};

/// Removes date-pattern fields that are not valid for the selected repeat type.
void clearRepeatEditorKindFields(Map<String, dynamic> config) {
  for (final key in repeatEditorTypeSpecificKeys) {
    config.remove(key);
  }
}

/// Builds the persisted repeat JSON from the editor's current field values.
///
/// Existing multi-date solar and lunar fields are preserved unless the caller
/// actually changed them; untouched legacy JSON is merged from the latest row.
Map<String, dynamic> resolveRepeatEditorConfig({
  required TaskRepeatKind kind,
  required int repeatInterval,
  required Map<String, dynamic> config,
  required DateTime? dueDate,
  required String endType,
  required DateTime? repeatUntil,
  required int endCount,
  required Set<int> weekDays,
  required List<String> excludeDates,
  DateTime? now,
}) {
  if (kind == TaskRepeatKind.none) return const {};
  final resolved = Map<String, dynamic>.from(config)
    ..['enabled'] = true
    ..['type'] = kind.wireValue
    ..['interval'] = kind == TaskRepeatKind.ebbinghaus
        ? (config['interval'] is int ? config['interval'] : 15)
        : repeatInterval;
  final keep = switch (kind) {
    TaskRepeatKind.none || TaskRepeatKind.daily => const <String>{},
    TaskRepeatKind.weekly => const {'weekDays'},
    TaskRepeatKind.monthly => const {
      'monthDays',
      'monthlyRepeatMode',
      'monthlyWeekRules',
      'monthlyWeekOrder',
      'monthlyWeekday',
    },
    TaskRepeatKind.yearly => const {'months', 'monthDays'},
    TaskRepeatKind.yearlyLunar => const {'lunarMonth', 'lunarDay', 'lunarLeap'},
    TaskRepeatKind.custom => const {'weekDays', 'monthDays', 'months'},
    TaskRepeatKind.ebbinghaus => const {'ebbinghausPattern'},
  };
  clearRepeatEditorKindFields(resolved);
  for (final entry in config.entries) {
    if (keep.contains(entry.key)) resolved[entry.key] = entry.value;
  }

  final anchor = dueDate ?? dateOnly(now ?? DateTime.now());
  resolved['endType'] = endType;
  if (endType == 'date') {
    resolved['endDate'] = isoDate(repeatUntil ?? anchor);
    resolved.remove('endCount');
  } else if (endType == 'count') {
    resolved['endCount'] = endCount;
    resolved.remove('endDate');
  } else {
    resolved.remove('endDate');
    resolved.remove('endCount');
  }
  if (excludeDates.isEmpty) {
    resolved.remove('excludeDates');
  } else {
    resolved['excludeDates'] = [...excludeDates]..sort();
  }
  if (kind == TaskRepeatKind.weekly) {
    resolved['weekDays'] =
        (weekDays.isEmpty ? {anchor.weekday % 7} : weekDays).toList()..sort();
  } else if (kind == TaskRepeatKind.custom && weekDays.isNotEmpty) {
    resolved['weekDays'] = weekDays.toList()..sort();
  }
  if (kind == TaskRepeatKind.monthly) {
    resolved['monthDays'] ??= [anchor.day];
  }
  if (kind == TaskRepeatKind.yearly) {
    resolved['months'] ??= [anchor.month];
    resolved['monthDays'] ??= [anchor.day];
  }
  if (kind == TaskRepeatKind.yearlyLunar) {
    final lunar = LunarCalendar.fromSolar(anchor);
    if (lunar != null) {
      resolved['lunarMonth'] ??= lunar.month;
      resolved['lunarDay'] ??= lunar.day;
      resolved['lunarLeap'] ??= lunar.isLeapMonth;
    }
  }
  if (kind == TaskRepeatKind.ebbinghaus) {
    resolved['ebbinghausPattern'] ??= const [1, 2, 4, 7, 15];
  }
  return resolved;
}

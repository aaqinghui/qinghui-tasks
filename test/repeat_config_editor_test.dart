import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/domain/models/task.dart';
import 'package:qinghui_tasks/domain/services/repeat_config_editor.dart';

void main() {
  test(
    'keeps existing multi-date yearly rules instead of resetting to anchor',
    () {
      final resolved = resolveRepeatEditorConfig(
        kind: TaskRepeatKind.yearly,
        repeatInterval: 1,
        config: const {
          'months': [2, 8],
          'monthDays': [5, 20],
          'instances': {
            '2026-02-05': {'title': '单次修改'},
          },
        },
        dueDate: DateTime(2026, 12, 19),
        endType: 'never',
        repeatUntil: null,
        endCount: 1,
        weekDays: const {},
        excludeDates: const [],
      );

      expect(resolved['months'], [2, 8]);
      expect(resolved['monthDays'], [5, 20]);
      expect((resolved['instances'] as Map)['2026-02-05'], isNotNull);
    },
  );

  test('lunar rules strip stale solar fields before persisting', () {
    final resolved = resolveRepeatEditorConfig(
      kind: TaskRepeatKind.yearlyLunar,
      repeatInterval: 1,
      config: const {
        'months': [2, 8],
        'monthDays': [5, 20],
        'lunarMonth': 11,
        'lunarDay': 5,
        'lunarLeap': false,
      },
      dueDate: DateTime(2026, 12, 13),
      endType: 'never',
      repeatUntil: null,
      endCount: 1,
      weekDays: const {},
      excludeDates: const [],
    );

    expect(resolved['lunarMonth'], 11);
    expect(resolved['lunarDay'], 5);
    expect(resolved['lunarLeap'], isFalse);
    expect(resolved.containsKey('months'), isFalse);
    expect(resolved.containsKey('monthDays'), isFalse);
  });

  test('custom rules do not silently restrict an empty weekday set', () {
    final resolved = resolveRepeatEditorConfig(
      kind: TaskRepeatKind.custom,
      repeatInterval: 1,
      config: const {
        'monthDays': [1, 15],
      },
      dueDate: DateTime(2026, 12, 19),
      endType: 'never',
      repeatUntil: null,
      endCount: 1,
      weekDays: const {},
      excludeDates: const [],
    );

    expect(resolved['monthDays'], [1, 15]);
    expect(resolved.containsKey('weekDays'), isFalse);
  });
}

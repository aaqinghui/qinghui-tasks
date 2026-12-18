import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/domain/models/task.dart';
import 'package:qinghui_tasks/domain/services/local_date.dart';
import 'package:qinghui_tasks/domain/services/recurrence.dart';

void main() {
  test('monthly recurrence clamps to the last day without drifting', () {
    final task = Task(
      id: 'monthly',
      title: '月末结算',
      dueDate: DateTime(2026, 1, 31),
      repeatKind: TaskRepeatKind.monthly,
      repeatInterval: 1,
      repeatUntil: DateTime(2026, 5),
      completedOccurrences: const {'2026-02-28'},
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );

    final occurrences = RecurrenceProjector.projectRange(
      [task],
      start: DateTime(2026, 1, 1),
      end: DateTime(2026, 6, 30),
    );
    expect(occurrences.map((item) => item.occurrenceDate), [
      '2026-01-31',
      '2026-02-28',
      '2026-03-31',
      '2026-04-30',
    ]);
    expect(occurrences[1].completed, isTrue);
    expect(occurrences[2].completed, isFalse);
  });

  test('weekly interval and until boundary stay deterministic', () {
    final task = Task(
      id: 'weekly',
      title: '每周回顾',
      dueDate: DateTime(2026, 12, 7),
      repeatKind: TaskRepeatKind.weekly,
      repeatInterval: 2,
      repeatUntil: DateTime(2027, 1, 4),
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );

    final occurrences = RecurrenceProjector.projectRange(
      [task],
      start: DateTime(2026, 12, 1),
      end: DateTime(2027, 2, 1),
    );
    expect(occurrences.map((item) => item.occurrenceDate), [
      '2026-12-07',
      '2026-12-21',
      '2027-01-04',
    ]);
  });

  test('daily and weekly rules stay on calendar dates across DST', () {
    final daily = Task(
      id: 'daily-dst',
      title: '跨夏令时每日任务',
      dueDate: DateTime(2026, 10, 31),
      repeatKind: TaskRepeatKind.daily,
      repeatUntil: DateTime(2026, 11, 4),
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );
    final dailyOccurrences = RecurrenceProjector.projectRange(
      [daily],
      start: DateTime(2026, 10, 30),
      end: DateTime(2026, 11, 5),
    );
    expect(dailyOccurrences.map((item) => item.occurrenceDate), [
      '2026-10-31',
      '2026-11-01',
      '2026-11-02',
      '2026-11-03',
      '2026-11-04',
    ]);

    final weekly = Task(
      id: 'weekly-dst',
      title: '跨夏令时每周任务',
      dueDate: DateTime(2026, 10, 26),
      repeatKind: TaskRepeatKind.weekly,
      repeatUntil: DateTime(2026, 11, 9),
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );
    final weeklyOccurrences = RecurrenceProjector.projectRange(
      [weekly],
      start: DateTime(2026, 10, 20),
      end: DateTime(2026, 11, 10),
    );
    expect(weeklyOccurrences.map((item) => item.occurrenceDate), [
      '2026-10-26',
      '2026-11-02',
      '2026-11-09',
    ]);
  });

  test('multi-day occurrence spans keep calendar-day length across DST', () {
    final task = Task(
      id: 'span-dst',
      title: '跨夏令时多日任务',
      dueDate: DateTime(2026, 3, 7),
      endDate: DateTime(2026, 3, 9),
      repeatKind: TaskRepeatKind.daily,
      repeatUntil: DateTime(2026, 3, 8),
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );
    final occurrences = RecurrenceProjector.projectRange(
      [task],
      start: DateTime(2026, 3, 1),
      end: DateTime(2026, 3, 12),
    );
    expect(occurrences.map((item) => item.occurrenceDate), [
      '2026-03-07',
      '2026-03-08',
    ]);
    expect(occurrences.map((item) => isoDate(item.endDate!)), [
      '2026-03-09',
      '2026-03-10',
    ]);
  });

  test('projects tasks overlapping the range by their end date', () {
    final single = Task(
      id: 'span-single',
      title: '跨日项目',
      dueDate: DateTime(2026, 3, 18),
      endDate: DateTime(2026, 3, 21),
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );
    final repeating = Task(
      id: 'span-repeat',
      title: '跨日每日站会',
      dueDate: DateTime(2026, 3, 18),
      endDate: DateTime(2026, 3, 20),
      repeatKind: TaskRepeatKind.daily,
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );

    final occurrences = RecurrenceProjector.projectRange(
      [single, repeating],
      start: DateTime(2026, 3, 19),
      end: DateTime(2026, 3, 19),
    );

    expect(occurrences.map((task) => task.id), [
      'span-single',
      'span-repeat',
      'span-repeat',
    ]);
    expect(occurrences[1].occurrenceDate, '2026-03-18');
    expect(occurrences[1].endDate, DateTime(2026, 3, 20));
    expect(occurrences[2].occurrenceDate, '2026-03-19');
  });

  test('calendar day labels and helpers do not drift across DST', () {
    final start = DateTime(2026, 10, 31);
    expect(
      List.generate(4, (index) => isoDate(addCalendarDays(start, index))),
      ['2026-10-31', '2026-11-01', '2026-11-02', '2026-11-03'],
    );
    expect(taskDateLabel(DateTime(2026, 3, 8), DateTime(2026, 3, 7)), '明天');
    expect(taskDateLabel(DateTime(2026, 11, 2), DateTime(2026, 11, 1)), '明天');
  });

  test('projects custom weekday rules and keeps them bounded', () {
    final custom = Task(
      id: 'custom-repeat',
      title: '自定义重复',
      dueDate: DateTime(2026, 12, 20),
      repeatKind: TaskRepeatKind.custom,
      repeatConfig: const {
        'type': 'custom',
        'weekDays': [1, 3],
        'endType': 'count',
        'endCount': 4,
      },
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );
    final occurrences = RecurrenceProjector.projectRange(
      [custom],
      start: DateTime(2026, 12, 1),
      end: DateTime(2027, 1, 31),
    );
    expect(occurrences.map((item) => item.occurrenceDate), [
      '2026-12-21',
      '2026-12-23',
      '2026-12-28',
      '2026-12-30',
    ]);
    expect(
      occurrences.every((item) => item.repeatKind == TaskRepeatKind.custom),
      isTrue,
    );
  });

  test('projects ebbinghaus review offsets and continues at the interval', () {
    final task = Task(
      id: 'ebbinghaus',
      title: '记忆复习',
      dueDate: DateTime(2026, 12, 1),
      repeatKind: TaskRepeatKind.ebbinghaus,
      repeatConfig: const {
        'type': 'ebbinghaus',
        'ebbinghausPattern': [1, 2, 4, 7, 15],
        'interval': 15,
      },
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );
    final occurrences = RecurrenceProjector.projectRange(
      [task],
      start: DateTime(2026, 12, 1),
      end: DateTime(2027, 1, 16),
    );
    expect(occurrences.map((item) => item.occurrenceDate), [
      '2026-12-01',
      '2026-12-02',
      '2026-12-03',
      '2026-12-05',
      '2026-12-08',
      '2026-12-16',
      '2026-12-31',
      '2027-01-15',
    ]);
  });

  test('projects yearly lunar rules with occurrence offsets', () {
    final lunar = Task(
      id: 'lunar-birthday',
      title: '农历生日',
      dueDate: DateTime(2026, 12, 13),
      endDate: DateTime(2026, 12, 14),
      deadlineDate: DateTime(2026, 12, 15),
      repeatKind: TaskRepeatKind.yearlyLunar,
      repeatConfig: const {
        'type': 'yearly_lunar',
        'lunarMonth': 11,
        'lunarDay': 5,
        'lunarLeap': false,
        'excludeDates': ['2027-12-02'],
      },
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );
    final occurrences = RecurrenceProjector.projectRange(
      [lunar],
      start: DateTime(2026, 12, 1),
      end: DateTime(2028, 12, 31),
    );
    expect(occurrences.map((item) => item.occurrenceDate), [
      '2026-12-13',
      '2028-12-20',
    ]);
    expect(occurrences.last.dueDate, DateTime(2028, 12, 20));
    expect(occurrences.last.endDate, DateTime(2028, 12, 21));
    expect(occurrences.last.deadlineDate, DateTime(2028, 12, 22));
  });

  test('honors repeat count limits without counting excluded dates', () {
    final task = Task(
      id: 'counted',
      title: '限次重复',
      dueDate: DateTime(2026, 12, 1),
      repeatKind: TaskRepeatKind.daily,
      repeatConfig: const {
        'endType': 'count',
        'endCount': 2,
        'excludeDates': ['2026-12-02'],
      },
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );
    final occurrences = RecurrenceProjector.projectRange(
      [task],
      start: DateTime(2026, 12, 1),
      end: DateTime(2026, 12, 10),
    );
    expect(occurrences.map((item) => item.occurrenceDate), [
      '2026-12-01',
      '2026-12-03',
    ]);
  });

  test('projects per-instance overrides and skips deleted instances', () {
    final task = Task(
      id: 'override-series',
      title: '每日复盘',
      note: '系列备注',
      dueDate: DateTime(2026, 12, 19),
      dueTimeMinutes: 9 * 60,
      deadlineDate: DateTime(2026, 12, 20),
      repeatKind: TaskRepeatKind.daily,
      repeatConfig: const {
        'instances': {
          '2026-12-20': {
            'title': '周复盘',
            'note': '本周总结',
            'date': '2026-12-21',
            'time': '14:30',
            'deadlineDate': '2026-12-25',
          },
          '2026-12-22': {'deleted': true},
        },
      },
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );

    final occurrences = RecurrenceProjector.projectRange(
      [task],
      start: DateTime(2026, 12, 19),
      end: DateTime(2026, 12, 23),
    );

    expect(occurrences.map((item) => item.occurrenceDate), [
      '2026-12-19',
      '2026-12-20',
      '2026-12-21',
      '2026-12-23',
    ]);
    final moved = occurrences[1];
    expect(moved.title, '周复盘');
    expect(moved.note, '本周总结');
    expect(moved.dueDate, DateTime(2026, 12, 21));
    expect(moved.dueTimeMinutes, 14 * 60 + 30);
    expect(moved.deadlineDate, DateTime(2026, 12, 25));
    expect(moved.definitionBaseKey, isNotEmpty);
  });
}

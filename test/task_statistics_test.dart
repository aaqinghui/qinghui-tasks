import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/domain/models/task.dart';
import 'package:qinghui_tasks/domain/services/task_statistics.dart';
import 'package:qinghui_tasks/domain/services/local_date.dart';

void main() {
  final now = DateTime(2026, 12, 25, 18), start = DateTime(2026, 12, 21);
  final week = StatisticsPeriod.at(now);
  TaskStatistics calc(
    List<Task> rows, {
    String? project,
    String? category,
    StatisticsPeriod? period,
    DateTime? clock,
  }) => TaskStatistics.build(
    rows,
    period: period ?? week,
    now: clock ?? now,
    projectId: project,
    categoryId: category,
  );
  Task task(
    String id,
    int? day, {
    String project = 'work',
    int? done,
    int? end,
    DateTime? created,
    int? deadline,
  }) => Task(
    id: id,
    title: id,
    projectId: project,
    dueDate: day == null ? null : DateTime(2026, 12, day),
    endDate: end == null ? null : DateTime(2026, 12, end),
    deadlineDate: deadline == null ? null : DateTime(2026, 12, deadline),
    status: done == null ? TaskStatus.open : TaskStatus.completed,
    completedAt: done == null ? null : DateTime(2026, 12, done, 12),
    createdAt: created ?? start,
    updatedAt: now,
  );
  test('a counted long span that has ended is not a truncated scan', () {
    final one = task('one', 21).copyWith(
      dueDate: DateTime(2001),
      endDate: DateTime(2012),
      repeatKind: TaskRepeatKind.daily,
      repeatConfig: const {'endType': 'count', 'endCount': 1},
    );
    final r = calc([one, task('alive', 23)]);
    expect(r.complete, isTrue);
    expect(r[StatMetric.scheduled].single.id, 'alive');
    expect(r[StatMetric.follow].single.id, 'alive');
    final active = one.copyWith(endDate: DateTime(2026, 12, 25));
    final same = calc([active]);
    expect(same.complete, isTrue);
    expect(same[StatMetric.scheduled], hasLength(1));
  });
  test('a finished long-span series cannot invalidate unrelated schedules', () {
    final old = task('old', 21).copyWith(
      repeatKind: TaskRepeatKind.daily,
      dueDate: DateTime(1990),
      endDate: DateTime(2005),
      repeatUntil: DateTime(1991),
    );
    final active = task('active', 22);
    final result = calc([old, active]);
    expect(result.complete, isTrue);
    expect(result[StatMetric.scheduled].single.id, 'active');
    final ongoing = old.copyWith(repeatUntil: null, projectId: 'outside');
    final filtered = calc([ongoing, active], project: 'work');
    expect(filtered.complete, isTrue);
    expect(filtered.percent, 0);
  });
  test('F01 totals equal day, project and cross-period detail keys', () {
    final rows = <Task>[
      task(
        'series',
        21,
        project: 'study',
        created: DateTime(2026, 12, 13),
      ).copyWith(
        repeatKind: TaskRepeatKind.daily,
        repeatUntil: DateTime(2026, 12, 25),
        completedOccurrences: {for (var n = 21; n <= 25; n++) '2026-12-$n'},
      ),
    ];
    for (final (name, done, total) in [
      ('work', [1, 2, 1, 1, 1, 0, 0], [1, 3, 2, 1, 2, 0, 0]),
      ('study', [0, 0, 1, 0, 0, 0, 0], [0, 0, 1, 0, 0, 0, 1]),
      ('life', [1, 0, 0, 1, 0, 0, 0], [1, 0, 1, 1, 0, 1, 0]),
    ]) {
      for (var day = 0; day < 7; day++) {
        for (var n = 0; n < total[day]; n++) {
          rows.add(
            task(
              '$name-$day-$n',
              day + 21,
              project: name,
              done: n < done[day] ? day + 21 : null,
            ),
          );
        }
      }
    }
    final r = calc(rows);
    expect(r.percent, 70);
    expect(
      [for (final m in StatMetric.values.take(8)) r[m].length],
      [20, 14, 3, 3, 15, 9, 5, 0],
    );
    expect(r[StatMetric.follow], hasLength(6));
    expect(
      [
        for (final b in week.buckets)
          r[StatMetric.scheduled]
              .where((t) => b.contains(TaskStatistics.dayOf(t)))
              .length,
      ],
      [3, 4, 5, 3, 3, 1, 1],
    );
    expect(
      [
        for (final id in ['work', 'study', 'life'])
          calc(rows, project: id)[StatMetric.done].length,
      ],
      [6, 6, 2],
    );
    final index = rows.indexWhere((t) => t.id == 'work-1-2');
    rows[index] = rows[index].copyWith(dueDate: DateTime(2026, 12, 28));
    expect(calc(rows).percent, 74);
    expect(calc(rows)[StatMetric.overdue].length, 2);
    expect(calc(rows)[StatMetric.finished], hasLength(9));
  });
  test(
    'F02 and F05 separate unscheduled completions, follow-up and cross-year ownership',
    () {
      final rows = [
        task('old', 18, done: 22),
        task('no-day', null, done: 23),
        task('span', 27, end: 33),
        task('only', null, deadline: 29),
      ];
      final r = calc(rows);
      expect(r.percent, isNull);
      expect(r[StatMetric.finished], hasLength(2));
      expect(r[StatMetric.follow].single.id, 'span');
      expect(r[StatMetric.deadlines].single.id, 'only');
      expect(
        calc(
          rows,
          period: StatisticsPeriod.at(DateTime(2027, 1, 1), month: true),
        )[StatMetric.scheduled].single.id,
        'span',
      );
    },
  );
  test(
    'F03 F09 key, deadline and scope after moving onto another occurrence',
    () {
      final t = task('a', 21, deadline: 29).copyWith(
        repeatKind: TaskRepeatKind.daily,
        repeatUntil: DateTime(2026, 12, 25),
        completedOccurrences: {'2026-12-21', '2026-12-23'},
        repeatConfig: {
          'excludeDates': ['2026-12-25'],
          'instances': {
            '2026-12-22': {
              'date': '2026-12-24',
              'categoryId': 'study',
              'projectId': 'b',
              'deadlineDate': null,
            },
          },
        },
      );
      final r = calc([t]);
      expect(r[StatMetric.scheduled], hasLength(4));
      expect(r[StatMetric.repeated], hasLength(2));
      expect(r[StatMetric.overdue].map((t) => t.occurrenceDate), [
        '2026-12-22',
        '2026-12-24',
      ]);
      expect(r[StatMetric.finished], isEmpty);
      final match = calc([t], project: 'b', category: 'study');
      expect(match[StatMetric.scheduled].single.occurrenceDate, '2026-12-22');
      expect(match[StatMetric.deadlines], isEmpty);
      expect(r[StatMetric.deadlines].single.occurrenceDate, '2026-12-24');
    },
  );
  test('independent deadlines outside the schedule window are not dropped', () {
    final t = task('d', 1, deadline: 29).copyWith(
      repeatKind: TaskRepeatKind.daily,
      repeatUntil: DateTime(2026, 12, 2),
      repeatConfig: {
        'instances': {
          '2026-12-02': {'deadlineDate': '2026-12-22'},
        },
      },
    );
    final r = calc([t]);
    expect(r[StatMetric.follow].single.occurrenceDate, '2026-12-02');
    expect(r[StatMetric.deadlines].single.occurrenceDate, '2026-12-01');
  });
  test('F06 local day boundaries and future records', () {
    final rows = [
      for (final stamp in ['2026-12-27T15:59:59Z', '2026-12-27T16:00:00Z'])
        task(stamp, 21, done: 21).copyWith(completedAt: DateTime.parse(stamp)),
    ];
    final r = calc(rows, clock: DateTime(2026, 12, 29));
    expect(
      r[StatMetric.finished].length,
      rows.where((t) => t.completedAt!.toLocal().day == 27).length,
    );
    expect(calc(rows)[StatMetric.unknownFinished], hasLength(2));
    expect(calc(rows)[StatMetric.finished], isEmpty);
  });
  test('F07 standalone child counts, checklist and trash do not', () {
    final r = calc([
      task('a', 22).copyWith(
        checklistItems: const [
          TaskChecklistItem(id: '1', title: '勾选', completed: true),
        ],
      ),
      task('b', 22).copyWith(parentId: 'a'),
      task('trash', 22).copyWith(deletedAt: now),
      task('drop', 22).copyWith(status: TaskStatus.cancelled),
    ]);
    expect(r[StatMetric.scheduled], hasLength(2));
    expect(r[StatMetric.created], hasLength(2));
  });
  test(
    'F08 calendar buckets include leap day, partial weeks and local DST transitions',
    () {
      final feb = StatisticsPeriod.at(DateTime(2028, 2), month: true);
      expect(feb.last.day, 29);
      final march = StatisticsPeriod.at(DateTime(2026, 3), month: true);
      expect(march.buckets, hasLength(6));
      expect(march.buckets.first.last.day, 1);
      for (final d in [
        DateTime(2026, 3, 8),
        DateTime(2026, 11, 1),
        DateTime(2026, 1, 1),
      ]) {
        final p = StatisticsPeriod.at(d);
        expect(p.buckets, hasLength(7));
        expect(calendarDayDifference(p.start, p.next), 7);
      }
    },
  );
  test('legacy lunar rows stay editable without implying zero occurrences', () {
    final legacy = task('legacy', 21).copyWith(
      repeatKind: TaskRepeatKind.yearlyLunar,
      repeatConfig: const {'type': 'yearly_lunar', 'enabled': true},
    );
    expect(legacy.hasUnsupportedRule, isFalse);
    expect(calc([legacy]).complete, isFalse);
    expect(calc([legacy]).percent, isNull);
  });
  test('invalid and clipped rules never publish an exact partial count', () {
    final source = task('d', 21).copyWith(repeatKind: TaskRepeatKind.daily);
    for (final broken in [
      source.copyWith(repeatConfig: {'type': 'future'}),
      source.copyWith(
        dueDate: DateTime(1600),
        repeatConfig: {'endType': 'count', 'endCount': 500000},
      ),
    ]) {
      final r = calc([task('ok', 22), broken]);
      expect(r.complete, isFalse);
      expect(r.percent, isNull);
      expect(r[StatMetric.scheduled], isEmpty);
      expect(r[StatMetric.created], hasLength(2));
    }
  });
}

// A08 uses two file-backed replicas, a true close/reopen after each round,
// and the same statistics selectors used by the Flutter page. The callback
// is either the isolated Go fixture or two independent S3 profile stores.
import 'dart:io';

import 'package:qinghui_tasks/data/backup/backup_service.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/domain/models/task.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';
import 'package:qinghui_tasks/domain/services/task_statistics.dart';

/// Throws on any divergent counter, original key, state or date after reload.
Future<void> verifyStatisticsRoundTrip(
  Future<void> Function(TaskRepository repo, int device) sync,
) async {
  final tmp = Directory.systemTemp.createTempSync('qinghui-stats-');
  final now = DateTime(2026, 12, 25, 18);
  var clock = DateTime(2026, 12, 21, 10);
  final week = StatisticsPeriod.at(now);
  final next = StatisticsPeriod.at(week.next);
  Future<T> use<T>(
    int device,
    Future<T> Function(TaskRepository) action,
  ) async {
    final db = QhDatabase.open('${tmp.path}/$device.sqlite');
    try {
      return await action(TaskRepository(db, clock: () => clock));
    } finally {
      db.close();
    }
  }

  late String id;
  void check(TaskRepository repo, int phase) {
    final t = repo.findById(id, includeDeleted: false);
    if (t == null) throw StateError('Missing A08 row at phase $phase');
    final done = phase == 2;
    final scheduled = phase == 0;
    final a = TaskStatistics.build([t], period: week, now: now);
    final b = TaskStatistics.build([t], period: next, now: now);
    if (!a.complete ||
        !b.complete ||
        t.dueDate != DateTime(2026, 12, scheduled ? 22 : 28) ||
        t.completed != done ||
        a[StatMetric.scheduled].length != (scheduled ? 1 : 0) ||
        a[StatMetric.overdue].length != (scheduled ? 1 : 0) ||
        a[StatMetric.upcoming].isNotEmpty ||
        a[StatMetric.done].isNotEmpty ||
        a[StatMetric.created].single.id != id ||
        a[StatMetric.finished].length != (done ? 1 : 0) ||
        a[StatMetric.repeated].isNotEmpty ||
        a[StatMetric.follow].length != (scheduled ? 1 : 0) ||
        a[StatMetric.deadlines].isNotEmpty ||
        a.percent != (scheduled ? 0 : null) ||
        b[StatMetric.scheduled].length != (scheduled ? 0 : 1) ||
        b[StatMetric.done].length != (done ? 1 : 0)) {
      throw StateError('A08 statistics diverged at phase $phase');
    }
  }

  Future<void> round(int writer, int phase) async {
    for (final device in [writer, 1 - writer]) {
      await use(device, (repo) => sync(repo, device));
    }
    for (final device in [0, 1]) {
      await use(device, (repo) async => check(repo, phase));
    }
  }

  try {
    // Initial pull binds the clean database before synthetic mutations.
    for (final device in [0, 1]) {
      await use(device, (repo) => sync(repo, device));
    }
    id = await use(
      0,
      (a) async => a
          .createTask(TaskDraft(title: 'A08', dueDate: DateTime(2026, 12, 22)))
          .id,
    );
    await round(0, 0);
    clock = DateTime(2026, 12, 25, 9);
    await use(
      0,
      (a) async => a.rescheduleReview(a.findById(id)!, null, next.start),
    );
    await round(0, 1);
    clock = DateTime(2026, 12, 25, 12);
    await use(1, (b) async => b.setCompleted(id, true));
    await round(1, 2);
    final copy = await use(1, (b) async => BackupService(b).exportJson());
    clock = DateTime(2026, 12, 25, 14);
    await use(0, (a) async => a.setCompleted(id, false));
    await round(0, 3);
    await use(2, (fresh) async {
      BackupService(fresh).importJson(copy);
      check(fresh, 2);
    });
    await use(0, (a) async {
      BackupService(a).importJson(copy);
      check(a, 3);
    });
    // Explicitly reopened and cleared overrides must stay distinct from absence.
    final series = await use(0, (a) async {
      final t = a.createTask(
        TaskDraft(
          title: 'F04',
          dueDate: week.start,
          repeatKind: TaskRepeatKind.daily,
          repeatUntil: week.last,
        ),
      );
      a.setOccurrenceCompleted(t.id, '2026-12-21', true);
      a.setCompleted(t.id, true);
      a.setOccurrenceCompleted(t.id, '2026-12-22', false);
      return t.id;
    });
    for (final device in [0, 1]) {
      await use(device, (repo) => sync(repo, device));
      await use(device, (repo) async {
        final r = TaskStatistics.build(
          [repo.findById(series)!],
          period: week,
          now: now,
        );
        if (r[StatMetric.scheduled].length != 2 ||
            r[StatMetric.repeated].single.occurrenceDate != '2026-12-21' ||
            r[StatMetric.overdue].single.occurrenceDate != '2026-12-22') {
          throw StateError('F04 reopened exception lost');
        }
      });
    }
    final ids = <String>{};
    late String exceptionId, secondProject;
    await use(0, (a) async {
      clock = DateTime(2026, 12, 15, 12);
      final study = a.createProject(name: '练习清单').id;
      secondProject = study;
      final daily = a.createTask(
        TaskDraft(
          title: 'F01 练习',
          projectId: study,
          dueDate: week.start,
          repeatKind: TaskRepeatKind.daily,
          repeatUntil: DateTime(2026, 12, 25),
        ),
      );
      ids.add(daily.id);
      for (var day = 21; day <= 25; day++) {
        clock = DateTime(2026, 12, day, 12);
        a.setOccurrenceCompleted(daily.id, '2026-12-$day', true);
      }
      for (final (name, done, total) in [
        ('work', [1, 2, 1, 1, 1, 0, 0], [1, 3, 2, 1, 2, 0, 0]),
        ('study', [0, 0, 1, 0, 0, 0, 0], [0, 0, 1, 0, 0, 0, 1]),
        ('life', [1, 0, 0, 1, 0, 0, 0], [1, 0, 1, 1, 0, 1, 0]),
      ]) {
        final p = name == 'study'
            ? study
            : a.createProject(name: 'F01 $name').id;
        for (var day = 0; day < 7; day++) {
          for (var n = 0; n < total[day]; n++) {
            clock = DateTime(2026, 12, 21, 8);
            final t = a.createTask(
              TaskDraft(
                title: 'F01 $name-$day-$n',
                projectId: p,
                dueDate: DateTime(2026, 12, 21 + day),
              ),
            );
            ids.add(t.id);
            if (n < done[day]) {
              clock = DateTime(2026, 12, 21 + day, 12);
              a.setCompleted(t.id, true);
            }
          }
        }
      }
      clock = DateTime(2026, 12, 25, 16);
      final exception = a.createTask(
        TaskDraft(
          title: 'F03 F09',
          reminders: const [
            TaskReminder(id: 'instance-default', minuteOfDay: 480),
          ],
          dueDate: week.start,
          deadlineDate: DateTime(2026, 12, 29),
          repeatKind: TaskRepeatKind.daily,
          repeatUntil: DateTime(2026, 12, 25),
          repeatConfig: {
            'excludeDates': ['2026-12-25'],
            'instances': {
              '2026-12-21': {'reminderTimes': <String>[]},
              '2026-12-22': {
                'reminderTimes': ['0:00', '09:30', '23:59'],
                'projectId': study,
                'categoryId': 'study',
                'date': '2026-12-24',
                'deadlineDate': null,
                'dueTime': '17:25',
              },
            },
          },
        ),
      );
      exceptionId = exception.id;
      a.setOccurrenceCompleted(exceptionId, '2026-12-21', true);
      a.setOccurrenceCompleted(exceptionId, '2026-12-23', true);
    });
    void verifyExamples(TaskRepository repo) {
      final data = TaskStatistics.build(
        repo.listActive().where((row) => ids.contains(row.id)),
        period: week,
        now: now,
      );
      final values = [
        for (final m in StatMetric.values.take(7)) data[m].length,
      ];
      if (values.join(',') != '20,14,3,3,15,9,5' || data.percent != 70) {
        throw StateError('F01 mismatch $values');
      }
      final row = repo.findById(exceptionId)!;
      final result = TaskStatistics.build([row], period: week, now: now);
      final filtered = TaskStatistics.build(
        [row],
        period: week,
        now: now,
        projectId: secondProject,
        categoryId: 'study',
      );
      final moved = filtered[StatMetric.scheduled].single;
      final reminders = {
        for (final day in result[StatMetric.scheduled])
          day.occurrenceDate: day.reminders.map((r) => r.minuteOfDay).join(','),
      };
      if (reminders['2026-12-21'] != '' ||
          reminders['2026-12-22'] != '0,570,1439' ||
          reminders['2026-12-23'] != '480') {
        throw StateError(
          'Instance reminder clear, explicit list or inheritance was lost',
        );
      }
      if (result[StatMetric.scheduled].length != 4 ||
          result[StatMetric.done].length != 2 ||
          moved.occurrenceDate != '2026-12-22' ||
          moved.dueDate != DateTime(2026, 12, 24) ||
          moved.dueTimeMinutes != 17 * 60 + 25 ||
          moved.deadlineDate != null) {
        throw StateError('F03/F09 lost the moved instance or explicit null');
      }
    }

    for (final device in [0, 1]) {
      await use(device, (repo) => sync(repo, device));
      await use(device, (repo) async => verifyExamples(repo));
    }
    await use(1, (b) async {
      b.saveReviewedOccurrence(b.findById(exceptionId)!, '2026-12-22', {
        'title': '保留旧时间',
      });
      final token = b.rescheduleReview(
        b.findById(exceptionId)!,
        '2026-12-22',
        DateTime(2026, 12, 23),
      )!;
      if (!b.undoReview(token)) throw StateError('F09 undo failed');
    });
    for (final device in [1, 0]) {
      await use(device, (repo) => sync(repo, device));
      await use(device, (repo) async => verifyExamples(repo));
    }
    final archive = await use(0, (a) async => BackupService(a).exportJson());
    await use(3, (fresh) async {
      BackupService(fresh).importJson(archive);
      verifyExamples(fresh);
    });
  } finally {
    tmp.deleteSync(recursive: true);
  }
}

// Local-only synthetic workload for the schedule and review projections.
// This measures host SQLite and Dart, not device frames or rendering latency.
// The database is created under a fresh temporary directory and discarded.
import 'dart:io';

import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/domain/models/task.dart';
import 'package:qinghui_tasks/domain/services/local_date.dart';
import 'package:qinghui_tasks/domain/services/task_statistics.dart';

void main() {
  final dir = Directory.systemTemp.createTempSync('qh-stats-bench-');
  final path = '${dir.path}/bench.sqlite';
  final now = DateTime(2026, 12, 25, 18);
  final stamp = now.millisecondsSinceEpoch;
  try {
    final db = QhDatabase.open(path);
    try {
      final insert = db.raw.prepare(
        "INSERT INTO tasks(id,title,due_date,created_at,updated_at) VALUES (?,?,?, ?,?)",
      );
      try {
        db.transaction(() {
          for (int i = 0; i < 100000; i++) {
            insert.execute(['t$i', '计划 $i', '2026-12-22', stamp, stamp]);
          }
        });
      } finally {
        insert.dispose();
      }
    } finally {
      db.close();
    }
    final reader = QhDatabase.open(path);
    try {
      final timer = Stopwatch()..start();
      final rows = TaskRepository(reader).listActive();
      if (rows.length != 100000) throw StateError('file loading lost rows');
      stdout.writeln(
        'SQLite rows=${rows.length} readMs=${timer.elapsedMilliseconds}',
      );
      for (final (size, repeats, rounds) in [
        (1000, 50, 30),
        (10000, 500, 5),
        (100000, 0, 1),
      ]) {
        final tasks = [
          ...rows.take(size),
          for (var i = 0; i < repeats; i++)
            Task(
              id: 's$i',
              title: '练习',
              createdAt: DateTime(2016),
              updatedAt: now,
              dueDate: DateTime(2016),
              repeatKind: TaskRepeatKind.daily,
            ),
        ];
        for (final month in [false, true]) {
          final period = StatisticsPeriod.at(now, month: month);
          final elapsed = <int>[];
          for (var i = 0; i <= rounds; i++) {
            timer.reset();
            final result = TaskStatistics.build(
              tasks,
              period: period,
              now: now,
            );
            final ms = timer.elapsedMicroseconds;
            if (!result.complete ||
                result[StatMetric.scheduled].length !=
                    size + repeats * (month ? 31 : 7)) {
              throw StateError('incomplete schedule');
            }
            if (i > 0) elapsed.add(ms);
          }
          elapsed.sort();
          stdout.writeln(
            'counts=$size+$repeats month=$month samples=$rounds p95Ms=${elapsed[(rounds * .95).ceil() - 1] / 1000}',
          );
        }
      }
      final anchor = addCalendarDays(dateOnly(now), -4999);
      final keys = {
        for (int i = 0; i < 5000; i++) isoDate(addCalendarDays(anchor, i)),
      };
      final series = Task(
        id: 'closed',
        title: '已关闭',
        createdAt: anchor,
        updatedAt: now,
        status: TaskStatus.completed,
        repeatKind: TaskRepeatKind.daily,
        dueDate: anchor,
        completedOccurrences: keys,
        repeatConfig: {
          'endType': 'count',
          'endCount': 5000,
          'instances': {
            for (final day in keys) day: {'completed': true},
          },
        },
      );
      timer.reset();
      final result = TaskStatistics.build(
        [series],
        period: StatisticsPeriod.at(now),
        now: now,
      );
      if (result[StatMetric.repeated].length != 5) {
        throw StateError('closed series mismatch');
      }
      stdout.writeln(
        '5000 overrides ms=${timer.elapsedMilliseconds} maxRSS=${ProcessInfo.maxRss}',
      );
    } finally {
      reader.close();
    }
  } finally {
    dir.deleteSync(recursive: true);
  }
}

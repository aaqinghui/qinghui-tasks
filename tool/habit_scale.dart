// Deterministic synthetic history. No devices, accounts or external traffic.
// The screen query is bounded to its week; full history is evaluated separately.
// Measures local host behavior, not rendered frame rates on a mobile device.
import 'dart:io';
import 'dart:convert';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/habit_repository.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/data/backup/backup_service.dart';
import 'package:qinghui_tasks/domain/models/habit.dart';
import 'package:qinghui_tasks/domain/services/local_date.dart';

void main() {
  final dir = Directory.systemTemp.createTempSync('qh_scale_');
  final path = '${dir.path}/habits.db';
  final first = DateTime(2022), last = DateTime(2026, 12, 31, 23);
  final initial = QhDatabase.open(path);
  try {
    final store = HabitRepository(initial, clock: () => last);
    final ids = List.generate(
      30,
      (n) => store.create(
        HabitDraft(
          name: '运动 $n',
          kind: HabitKind.minutes,
          target: 30,
          start: isoDate(first),
        ),
      ),
    );
    final insert = initial.raw.prepare(
      'INSERT INTO habit_entries (id,habit_id,day,value,stamp) VALUES(?,?,?,?,?)',
    );
    int n = 0;
    try {
      initial.transaction(() {
        for (
          var day = first;
          !day.isAfter(last);
          day = addCalendarDays(day, 1)
        ) {
          final d = isoDate(day);
          for (final id in ids) {
            final repeats = id == ids.first ? 2 : 1;
            final body = jsonEncode({
              'amount': 30 ~/ repeats,
              'recordedAt': day.millisecondsSinceEpoch,
              'zone': 'UTC',
              'offsetMinutes': 0,
              'backfilled': false,
              'voidedAt': null,
            });
            for (int k = 0; k < repeats; k++) {
              n++;
              insert.execute(['entry-$n', id, d, body, 'seed-$n']);
            }
          }
        }
      });
    } finally {
      insert.dispose();
    }
    initial.close();
    final timer = Stopwatch()..start();
    final opened = QhDatabase.open(path);
    try {
      final r = HabitRepository(opened, clock: () => last);
      final today = r.load(from: last, to: last);
      if (today.length != 30 || !today.every((p) => p.day(last).done)) {
        throw StateError('incomplete today');
      }
      final home = timer.elapsedMilliseconds;
      timer.reset();
      final count = r.load().fold<int>(
        0,
        (sum, p) => sum + p.stats(first, last).achievedDays,
      );
      if (count != 30 * (calendarDayDifference(first, last) + 1)) {
        throw StateError('missing history');
      }
      final total = timer.elapsedMilliseconds;
      stdout.writeln('rows=$n days=$count homeMs=$home historyMs=$total');
      final bytes = utf8
          .encode(BackupService(TaskRepository(opened)).exportJson())
          .length;
      stdout.writeln('backupBytes=$bytes');
    } finally {
      opened.close();
    }
  } finally {
    dir.deleteSync(recursive: true);
  }
}

// Read all four periods from a single SQLite snapshot. Long histories remain
// in the read isolate. Only titles, IDs and numeric summaries return to the UI.
// In-memory widget fixtures cannot open a separate connection.
import 'dart:isolate';
import '../database/qh_database.dart';
import '../../domain/models/habit.dart';
import '../../domain/services/local_date.dart';
import '../../domain/services/habit_projector.dart';
import 'habit_repository.dart';

typedef HabitReport = ({Habit habit, List<HabitStats> periods});
typedef HabitReportQuery = ({DateTime selected, int period, String? owner});

DateTime habitPeriodStart(HabitReportQuery q, int offset) => switch (q.period) {
  0 => addCalendarDays(habitMonday(q.selected), 7 * offset),
  1 => DateTime(q.selected.year, q.selected.month + offset),
  _ => DateTime(q.selected.year + offset),
};

List<HabitReport> _report(HabitRepository repo, HabitReportQuery q) {
  final starts = [for (int i = -3; i <= 1; i++) habitPeriodStart(q, i)];
  final models = repo.load(
    owner: q.owner,
    from: starts.first,
    to: addCalendarDays(starts.last, -1),
  );
  return [
    for (final p in models)
      if (p.habit.deleted == null)
        (
          habit: p.habit,
          periods: [
            for (int i = 0; i < 4; i++)
              p.stats(starts[i], addCalendarDays(starts[i + 1], -1)),
          ],
        ),
  ]..sort(
    (a, b) =>
        b.periods.last.achievedDays.compareTo(a.periods.last.achievedDays),
  );
}

Future<List<HabitReport>> _onFile(
  String path,
  String dataset,
  DateTime now,
  HabitReportQuery q,
) => Isolate.run(() {
  final db = QhDatabase.snapshot(path);
  try {
    final r = HabitRepository(db, clock: () => now);
    if (r.ledger.lease.dataset != dataset) throw StateError('数据空间已变化');
    return _report(r, q);
  } finally {
    db.close();
  }
});

/// Reader isolation is required for a four-year range on a real database.
Future<List<HabitReport>> habitReports(
  HabitRepository repo,
  HabitReportQuery query,
) async {
  if (repo.database.location == ':memory:' || query.period == 0) {
    return _report(repo, query);
  }
  return _onFile(
    repo.database.location,
    repo.ledger.lease.dataset,
    repo.clock(),
    query,
  );
}

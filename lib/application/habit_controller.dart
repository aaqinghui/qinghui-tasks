// The app observes committed rows only. A single invalidation refreshes all
// visible ranges, including imports, sync and notification registration.
// Transient UI selections are intentionally not part of the portable state.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'task_controller.dart';
import '../data/repositories/habit_repository.dart';
import '../data/repositories/habit_reports.dart';
import '../domain/services/habit_projector.dart';
import '../domain/models/habit.dart';
import '../domain/services/local_date.dart';

final habitRepositoryProvider = Provider(
  (ref) => HabitRepository(ref.watch(qhDatabaseProvider)),
);
final habitRevisionProvider = NotifierProvider<HabitController, int>(
  HabitController.new,
);

final habitReportProvider = FutureProvider.autoDispose
    .family<List<HabitReport>, HabitReportQuery>((ref, query) {
      ref.watch(habitRevisionProvider);
      return habitReports(ref.watch(habitRepositoryProvider), query);
    });

class HabitController extends Notifier<int> {
  bool requestReminderPermission = false;
  @override
  int build() {
    ref.watch(habitRepositoryProvider);
    return 0;
  }

  void refresh() => state++;
  T run<T>(T Function(HabitRepository) action) {
    final res = action(ref.read(habitRepositoryProvider));
    refresh();
    return res;
  }
}

final habitRangeProvider = Provider.autoDispose
    .family<List<HabitProjector>, (DateTime, DateTime)>((ref, range) {
      ref.watch(habitRevisionProvider);
      return ref
          .watch(habitRepositoryProvider)
          .load(from: range.$1, to: range.$2);
    });
final habitHistoryProvider = Provider.autoDispose
    .family<HabitProjector?, String>((ref, id) {
      ref.watch(habitRevisionProvider);
      return ref
          .watch(habitRepositoryProvider)
          .load(owner: id, includeNotes: true)
          .firstOrNull;
    });
final habitSettingProvider = Provider.family<bool, String>((ref, name) {
  ref.watch(habitRevisionProvider);
  return ref.watch(habitRepositoryProvider).setting(name) == true;
});
List<HabitProjector> visibleHabits(
  List<HabitProjector> all,
  DateTime date, {
  bool calendar = false,
}) {
  final key = isoDate(date);
  return all.where((p) {
    if (p.state == HabitState.deleted || p.state == HabitState.archived) {
      return false;
    }
    final d = p.day(date);
    if (!d.planned || d.rest && d.amount == 0) return false;
    if (calendar &&
        d.rule.weekly &&
        key != p.today &&
        d.amount == 0 &&
        !d.skipped) {
      return false;
    }
    return true;
  }).toList();
}

// One disposable query per active review scope. Async rebuilds cannot publish
// to another query, and no chart or filter state is persisted or uploaded.
// Only immutable domain values cross the isolate boundary.
import 'dart:async';
import 'dart:isolate';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../domain/models/task.dart';
import '../domain/services/task_statistics.dart';
import 'organizer_controller.dart';
import 'sync_controller.dart';
import 'task_controller.dart';

/// Sample one clock for the screen, queries and cross-year labels.
final statisticsClockProvider = Provider<DateTime Function()>(
  (ref) => DateTime.now,
);

/// The interval anchor and both optional filters apply to every metric.
typedef StatisticsQuery = ({
  DateTime anchor,
  bool month,
  String? project,
  String? category,
});

/// A refresh never reuses summaries from a prior data space or local day.
final statisticsProvider = FutureProvider.autoDispose
    .family<TaskStatistics, StatisticsQuery>((ref, query) async {
      ref.watch(
        syncControllerProvider.select(
          (s) => (s.serverUrl, s.workspaceId, s.email, s.authenticated),
        ),
      );
      final store = ref.watch(taskControllerProvider);
      ref.watch(organizerControllerProvider.select((s) => s.folders));
      final clock = ref.watch(statisticsClockProvider);
      final now = clock();
      final job = StatisticsCalculation();
      ref.onDispose(job.cancel);
      final result = await job.run(store.tasks, query, now);
      if (result == null) throw StateError('统计查询已取消');
      if (ref.mounted) {
        final midnight = DateTime(now.year, now.month, now.day + 1);
        final next = result.nextRefresh;
        final until = next != null && next.isBefore(midnight) ? next : midnight;
        final timer = Timer(
          until.difference(clock()),
          () => ref.invalidateSelf(),
        );
        ref.onDispose(timer.cancel);
      }
      return result;
    });

typedef _Work = ({List<Task> tasks, StatisticsQuery query, DateTime now});
TaskStatistics _project(_Work w) => TaskStatistics.build(
  w.tasks,
  period: StatisticsPeriod.at(w.query.anchor, month: w.query.month),
  now: w.now,
  projectId: w.query.project,
  categoryId: w.query.category,
);

void _runIsolated((SendPort, _Work) input) {
  Isolate.exit(input.$1, _project(input.$2));
}

/// One disposable projection. Cancellation closes its reply port and terminates
/// the worker even if the owner released the query during isolate startup.
final class StatisticsCalculation {
  Isolate? _worker;
  ReceivePort? _port;
  bool _cancelled = false;

  /// True while a background projection is owned by this query.
  bool get running => _worker != null && !_cancelled;
  void cancel() {
    _cancelled = true;
    _worker?.kill(priority: Isolate.immediate);
    _port?.close();
  }

  /// Returns null only when the consumer explicitly cancels this query.
  Future<TaskStatistics?> run(
    List<Task> rows,
    StatisticsQuery query,
    DateTime now,
  ) async {
    if (_cancelled) return null;
    final work = (tasks: rows, query: query, now: now);
    final large =
        rows.length > 1000 ||
        rows.any(
          (t) =>
              t.repeats &&
              (t.repeatConfig['endType'] == 'count' ||
                  t.completedOccurrences.length > 500),
        );
    if (!large) return _project(work);
    // Avoid copying a large task graph for a query already superseded.
    await Future<void>.delayed(Duration.zero);
    if (_cancelled) return null;
    final port = ReceivePort();
    _port = port;
    try {
      final isolate = await Isolate.spawn(
        _runIsolated,
        (port.sendPort, work),
        paused: true,
        onError: port.sendPort,
        onExit: port.sendPort,
      );
      _worker = isolate;
      if (_cancelled) return null;
      isolate.resume(isolate.pauseCapability!);
      await for (final reply in port) {
        if (_cancelled) return null;
        if (reply is TaskStatistics) return reply;
        throw StateError('统计计算未能完成');
      }
      return null;
    } finally {
      port.close();
      _port = null;
      _worker?.kill(priority: Isolate.immediate);
      _worker = null;
    }
  }
}

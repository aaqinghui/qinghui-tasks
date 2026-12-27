// Exercise cancellation against a real isolate and rapidly replaced queries.
// All inputs are synthetic. No provider or database handles cross the port.
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/application/statistics_controller.dart';
import 'package:qinghui_tasks/domain/models/task.dart';
import 'package:qinghui_tasks/domain/services/task_statistics.dart';

void main() {
  final today = DateTime(2026, 12, 25, 18);
  final rows = List.generate(
    2500,
    (i) => Task(
      id: 'item-$i',
      title: '任务',
      projectId: i.isEven ? 'work' : 'study',
      dueDate: today,
      createdAt: today,
      updatedAt: today,
    ),
  );
  StatisticsQuery query(int i) => (
    anchor: today,
    month: i.isOdd,
    project: i.isEven ? 'work' : 'study',
    category: null,
  );
  test(
    'twenty quick switches discard stale work and index the current scope only',
    () async {
      final pending = <Future<TaskStatistics?>>[];
      StatisticsCalculation? last;
      for (var i = 0; i < 20; i++) {
        last?.cancel();
        last = StatisticsCalculation();
        pending.add(last.run(rows, query(i), today));
      }
      final results = await Future.wait(pending);
      expect(results.take(19).every((r) => r == null), isTrue);
      final result = results.last!;
      expect(result.period.month, isTrue);
      expect(result.byProject.keys, ['study']);
      expect(result.byProject['study'], hasLength(1250));
      expect(result.buckets.expand((b) => b.scheduled).length, 1250);
      expect(
        result[StatMetric.scheduled].length,
        result.byCategory['life']!.length,
      );
      expect(last!.running, isFalse);
    },
  );
  test(
    'disposing an active worker stops the calculation and closes the port',
    () async {
      final job = StatisticsCalculation();
      final dense = List.generate(
        500,
        (i) => rows[i].copyWith(
          repeatKind: TaskRepeatKind.daily,
          dueDate: DateTime(1970),
          repeatConfig: const {'endType': 'count', 'endCount': 50000},
        ),
      );
      final pending = job.run(dense, query(1), today);
      final timeout = Stopwatch()..start();
      while (!job.running && timeout.elapsed < const Duration(seconds: 5)) {
        await Future<void>.delayed(const Duration(milliseconds: 1));
      }
      expect(job.running, isTrue);
      job.cancel();
      expect(await pending.timeout(const Duration(seconds: 3)), isNull);
      expect(job.running, isFalse);
    },
  );
}

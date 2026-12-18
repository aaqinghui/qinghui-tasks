import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/domain/models/task.dart';
import 'package:qinghui_tasks/domain/services/widget_snapshot.dart';
import 'package:qinghui_tasks/platform/native_surfaces.dart';

void main() {
  test('today widget snapshot contains urgent open tasks only', () {
    final now = DateTime(2026, 12, 19, 9);
    Task task(
      String id,
      String title,
      DateTime? date, {
      bool completed = false,
    }) {
      return Task(
        id: id,
        title: title,
        status: completed ? TaskStatus.completed : TaskStatus.open,
        dueDate: date,
        dueTimeMinutes: 9 * 60,
        createdAt: now,
        updatedAt: now,
      );
    }

    final snapshot = WidgetSnapshotPlanner.build(
      [
        task('overdue', '逾期任务', DateTime(2026, 12, 18)),
        task('today', '今天任务', DateTime(2026, 12, 19)),
        task('future', '明天任务', DateTime(2026, 12, 20)),
        task('done', '已完成', DateTime(2026, 12, 19), completed: true),
        task('unscheduled', '未安排', null),
      ],
      now: now,
      dataSpaceId: 'space-1',
      writerGeneration: 1,
    );

    expect(snapshot.tasks.map((item) => item.taskId), ['overdue', 'today']);
    expect(snapshot.tasks.first.timeLabel, '逾期 09:00');
    expect(snapshot.tasks.last.timeLabel, '09:00');
    expect(snapshot.dateLabel, '12月19日 周六');
    expect(snapshot.dataSpaceId, 'space-1');
    expect(snapshot.writerGeneration, 1);
    expect(
      snapshot.expiresAt,
      now.add(const Duration(hours: 36)).toUtc().millisecondsSinceEpoch,
    );
    final decoded = snapshot.toJson();
    expect(decoded['dataSpaceId'], 'space-1');
    expect(decoded['writerGeneration'], 1);
    expect(decoded['expiresAt'], snapshot.expiresAt);
  });

  test('native commands retain data-space identity for stale rejection', () {
    final command = NativeTaskCommand.fromJson(const {
      'commandId': 'command-1',
      'type': 'complete',
      'taskId': 'task-1',
      'expectedVersion': 3,
      'issuedAtMs': 1000,
      'dataSpaceId': 'old-space',
      'writerGeneration': 2,
    });

    expect(command.dataSpaceId, 'old-space');
    expect(command.writerGeneration, 2);
    expect(command.expectedVersion, 3);
  });
}

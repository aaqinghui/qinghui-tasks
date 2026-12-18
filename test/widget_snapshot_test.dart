import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/domain/models/task.dart';
import 'package:qinghui_tasks/domain/services/widget_snapshot.dart';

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

    final snapshot = WidgetSnapshotPlanner.build([
      task('overdue', '逾期任务', DateTime(2026, 12, 18)),
      task('today', '今天任务', DateTime(2026, 12, 19)),
      task('future', '明天任务', DateTime(2026, 12, 20)),
      task('done', '已完成', DateTime(2026, 12, 19), completed: true),
      task('unscheduled', '未安排', null),
    ], now: now);

    expect(snapshot.tasks.map((item) => item.taskId), ['overdue', 'today']);
    expect(snapshot.tasks.first.timeLabel, '逾期 09:00');
    expect(snapshot.tasks.last.timeLabel, '09:00');
    expect(snapshot.dateLabel, '12月19日 周六');
  });
}

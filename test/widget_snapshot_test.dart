import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/domain/models/task.dart';
import 'package:qinghui_tasks/domain/services/widget_snapshot.dart';
import 'package:qinghui_tasks/platform/native_surfaces.dart';

void main() {
  final now = DateTime(2026, 12, 19, 9);

  Task task(
    String id,
    String title,
    DateTime? date, {
    bool completed = false,
    int? dueTimeMinutes,
    int? endTimeMinutes,
    DateTime? endDate,
    TaskRepeatKind repeatKind = TaskRepeatKind.none,
  }) {
    return Task(
      id: id,
      title: title,
      status: completed ? TaskStatus.completed : TaskStatus.open,
      dueDate: date,
      dueTimeMinutes: dueTimeMinutes,
      endTimeMinutes: endTimeMinutes,
      endDate: endDate,
      repeatKind: repeatKind,
      createdAt: now,
      updatedAt: now,
    );
  }

  test('today widget contains today and latest overdue tasks with counts', () {
    final snapshot = WidgetSnapshotPlanner.build(
      [
        task('overdue', '逾期任务', DateTime(2026, 12, 18), dueTimeMinutes: 9 * 60),
        task('today', '今天任务', DateTime(2026, 12, 19), dueTimeMinutes: 9 * 60),
        task('future', '明天任务', DateTime(2026, 12, 20), dueTimeMinutes: 9 * 60),
        task(
          'done',
          '已完成',
          DateTime(2026, 12, 19),
          completed: true,
          dueTimeMinutes: 9 * 60,
        ),
        task('unscheduled', '未安排', null),
      ],
      now: now,
      dataSpaceId: 'space-1',
      writerGeneration: 1,
    );

    expect(snapshot.tasks.map((item) => item.taskId), ['overdue', 'today']);
    expect(snapshot.tasks.first.timeLabel, '逾期 · 12月18日 09:00');
    expect(snapshot.tasks.last.timeLabel, '今天 09:00');
    expect(snapshot.dateLabel, '12月19日 星期六');
    expect(snapshot.summaryLabel, '2 项待办');
    expect(snapshot.totalCount, 2);
    expect(snapshot.isUpcoming, isFalse);
    expect(snapshot.utcOffsetMinutes, now.timeZoneOffset.inMinutes);
    expect(snapshot.dataSpaceId, 'space-1');
    expect(snapshot.writerGeneration, 1);
    expect(
      snapshot.expiresAt,
      DateTime(2026, 12, 20).toUtc().millisecondsSinceEpoch,
    );
    final decoded = snapshot.toJson();
    expect(decoded['version'], 2);
    expect(decoded['dataSpaceId'], 'space-1');
    expect(decoded['writerGeneration'], 1);
    expect(decoded['summaryLabel'], '2 项待办');
    expect(decoded['utcOffsetMinutes'], now.timeZoneOffset.inMinutes);
    final tasks = decoded['tasks'] as List<Map<String, Object?>>;
    expect(tasks.first['definitionKey'], isNotEmpty);
  });

  test(
    'today widget falls back to the next seven days when today is empty',
    () {
      final snapshot = WidgetSnapshotPlanner.build(
        [
          task('tomorrow', '明天交付', DateTime(2026, 12, 20), dueTimeMinutes: 540),
          task('later', '本周整理', DateTime(2026, 12, 26)),
          task('outside', '范围外', DateTime(2026, 12, 27)),
        ],
        now: now,
        dataSpaceId: 'space-1',
        writerGeneration: 1,
      );

      expect(snapshot.isUpcoming, isTrue);
      expect(snapshot.summaryLabel, '接下来 2 项安排');
      expect(snapshot.totalCount, 2);
      expect(snapshot.tasks.map((item) => item.taskId), ['tomorrow', 'later']);
      expect(snapshot.tasks.first.timeLabel, '12月20日 09:00');
      expect(snapshot.tasks.last.timeLabel, '12月26日');
    },
  );

  test('keeps recent overdue, fallback overdue and long-running tasks', () {
    final snapshot = WidgetSnapshotPlanner.build(
      [
        task('old-overdue', '九十天前', DateTime(2026, 9, 20)),
        task(
          'yearly',
          '年度复盘',
          DateTime(2025, 6, 1),
          dueTimeMinutes: 9 * 60,
          repeatKind: TaskRepeatKind.yearly,
        ),
        task(
          'ongoing',
          '长期项目',
          DateTime(2026, 8, 1),
          endDate: DateTime(2027, 1, 1),
        ),
      ],
      now: now,
      dataSpaceId: 'space-1',
      writerGeneration: 1,
    );

    expect(snapshot.tasks.map((item) => item.taskId), [
      'yearly',
      'ongoing',
      'old-overdue',
    ]);
    expect(snapshot.tasks.first.timeLabel, '逾期 · 6月1日 09:00');
    expect(snapshot.tasks[1].timeLabel, '进行中 · 至 1月1日');
  });

  test(
    'repeating occurrences and week projection retain occurrence identity',
    () {
      final snapshot = WidgetSnapshotPlanner.build(
        [
          task(
            'repeat',
            '每日复盘',
            DateTime(2026, 12, 18),
            dueTimeMinutes: 10 * 60,
            repeatKind: TaskRepeatKind.daily,
          ),
          task(
            'span',
            '跨日旅行',
            DateTime(2026, 12, 19),
            endDate: DateTime(2026, 12, 20),
          ),
          task(
            'overlap-a',
            '会议 A',
            DateTime(2026, 12, 19),
            dueTimeMinutes: 9 * 60,
            endTimeMinutes: 10 * 60,
          ),
          task(
            'overlap-b',
            '会议 B',
            DateTime(2026, 12, 19),
            dueTimeMinutes: 9 * 60 + 30,
          ),
        ],
        now: now,
        dataSpaceId: 'space-1',
        writerGeneration: 1,
      );

      expect(snapshot.tasks.map((item) => item.taskId), [
        'repeat',
        'overlap-a',
        'overlap-b',
        'repeat',
        'span',
      ]);
      expect(
        snapshot.tasks
            .where((item) => item.taskId == 'repeat')
            .map((item) => item.occurrenceDate),
        ['2026-12-18', '2026-12-19'],
      );
      expect(snapshot.totalCount, 5);

      expect(snapshot.weekDays, hasLength(5));
      final today = snapshot.weekDays.first;
      final tomorrow = snapshot.weekDays[1];
      expect(today.dayLabel, '今天');
      expect(today.dateLabel, '19');
      expect(tomorrow.dayLabel, '周日');
      expect(today.totalCount, 4);
      expect(tomorrow.totalCount, 2);
      expect(tomorrow.dateLabel, '20');
      expect(
        tomorrow.tasks.map((item) => item.taskId),
        containsAll(['repeat', 'span']),
      );
      final spanTomorrow = tomorrow.tasks.firstWhere(
        (item) => item.taskId == 'span',
      );
      expect(spanTomorrow.timeLabel, '全天');
      final overlapA = today.tasks.firstWhere(
        (item) => item.taskId == 'overlap-a',
      );
      expect(overlapA.overlapping, isTrue);
    },
  );

  test(
    'native commands retain occurrence identity for stale-safe completion',
    () {
      final command = NativeTaskCommand.fromJson(const {
        'commandId': 'command-1',
        'type': 'complete',
        'taskId': 'task-1',
        'occurrenceDate': '2026-12-19',
        'expectedVersion': 3,
        'issuedAtMs': 1000,
        'dataSpaceId': 'old-space',
        'writerGeneration': 2,
      });

      expect(command.dataSpaceId, 'old-space');
      expect(command.writerGeneration, 2);
      expect(command.expectedVersion, 3);
      expect(command.occurrenceDate, '2026-12-19');
    },
  );
}

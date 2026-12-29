// Regression cases deliberately read back through the repository. Series IDs
// alone cannot distinguish moved or explicitly reopened occurrences.
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/domain/models/organizer.dart';
import 'package:qinghui_tasks/domain/models/task.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';
import 'package:qinghui_tasks/domain/services/board.dart';
import 'package:qinghui_tasks/domain/services/day_plan.dart';
import 'package:qinghui_tasks/domain/services/local_date.dart';
import 'package:qinghui_tasks/domain/services/matrix.dart';
import 'package:qinghui_tasks/domain/services/recurrence.dart';
import 'package:qinghui_tasks/domain/services/reminder_planner.dart';
import 'package:qinghui_tasks/domain/services/task_day_logic.dart';
import 'package:qinghui_tasks/domain/services/task_filter.dart';
import 'package:qinghui_tasks/domain/services/weekly_review.dart';
import 'package:qinghui_tasks/domain/services/widget_snapshot.dart';

void main() {
  final today = DateTime(2026, 12, 27);
  final tomorrow = addCalendarDays(today, 1);
  late TaskRepository repo;

  setUp(() {
    final db = QhDatabase.inMemory();
    addTearDown(db.close);
    repo = TaskRepository(db, clock: () => today);
  });

  test(
    'board, day plan, weekly review and cards track one task through undo and trash',
    () {
      final list = repo.createProject(name: '验收清单');
      final t = repo.createTask(
        TaskDraft(
          title: '验收卡片',
          projectId: list.id,
          dueDate: today,
          dueTimeMinutes: 540,
        ),
      );
      final item = DayPlanItem(taskId: t.id);
      final columns = [const BoardColumn(id: 'doing', name: '进行中')];
      List<String> board() => buildBoardGroups(repo.listActive(), columns)
          .where((g) => g.tasks.any((v) => v.id == t.id))
          .map((g) => g.column.id)
          .toList();
      List<Task> planned() => resolveDayPlanTasks(
        items: [item],
        tasks: repo.listActive(),
        date: today,
      );
      WeeklyReviewPlan review() => WeeklyReviewProjector.build(
        repo.listActive(),
        weekStart: today,
        now: today,
      );
      WidgetSnapshot cards() => WidgetSnapshotPlanner.build(
        repo.listActive(),
        now: today,
        dataSpaceId: 'fixture',
        writerGeneration: 1,
      );
      repo.moveTaskToColumn(t.id, 'doing', projectId: list.id);
      expect(board(), ['doing']);
      expect(planned().single.id, t.id);
      expect(review().groups.single.unfinished.single.task.id, t.id);
      expect(cards().tasks.single.taskId, t.id);
      repo.setCompleted(t.id, true);
      expect(board(), ['completed']);
      expect(cards().totalCount, 0);
      repo.setCompleted(t.id, false);
      expect(board(), ['doing']);
      repo.moveToTrash(t.id);
      expect(board(), isEmpty);
      expect(planned(), isEmpty);
      expect(review().isEmpty, isTrue);
      expect(cards().totalCount, 0);
      repo.restoreFromTrash(t.id);
      expect(board(), ['doing']);
      expect(planned().single.id, t.id);
      expect(cards().tasks.single.taskId, t.id);
    },
  );
  List<Task> filter(
    TaskFilterDateScope scope, {
    String priority = TaskFilterCriteria.all,
    DateTime? date,
  }) => TaskFilterProjector.project(
    repo.listActive(),
    TaskFilterCriteria(dateScope: scope, priority: priority),
    today: date ?? today,
  );

  test(
    'date filters match the displayed priority and leave the series intact',
    () {
      final series = repo.createTask(
        TaskDraft(
          title: '每日复盘',
          dueDate: today,
          priority: TaskPriority.low,
          repeatKind: TaskRepeatKind.daily,
        ),
      );
      repo.setOccurrenceOverride(series.id, isoDate(today), {
        'priority': 'high',
      });
      final saved = repo.findById(series.id)!;
      final calendar = RecurrenceProjector.projectRange(
        [saved],
        start: today,
        end: today,
      ).single;
      expect(calendar.priority, TaskPriority.high);
      expect(
        matrixQuadrant(matrixDisplayTask(saved, today)!, today),
        MatrixQuadrant.importantUrgent,
      );
      expect(
        filter(
          TaskFilterDateScope.today,
          priority: 'high',
        ).map((t) => t.occurrenceDate),
        [isoDate(today)],
      );
      expect(filter(TaskFilterDateScope.today, priority: 'low'), isEmpty);
      expect(
        filter(
          TaskFilterDateScope.today,
          priority: 'low',
          date: tomorrow,
        ).single.occurrenceDate,
        isoDate(tomorrow),
      );
      expect(
        filter(TaskFilterDateScope.all, priority: 'low').single.occurrenceDate,
        isNull,
      );
      expect(filter(TaskFilterDateScope.all, priority: 'high'), isEmpty);
    },
  );

  test(
    'a moved weekly plan item resolves by original date after a second move',
    () {
      final series = repo.createTask(
        TaskDraft(
          title: '周会',
          dueDate: today,
          repeatKind: TaskRepeatKind.weekly,
        ),
      );
      final original = isoDate(today);
      final item = DayPlanItem(taskId: series.id, occurrenceDate: original);
      List<Task> plan() => resolveDayPlanTasks(
        items: [item, item],
        tasks: repo.listActive(),
        date: tomorrow,
      );
      repo.setOccurrenceOverride(series.id, original, {
        'date': isoDate(tomorrow),
      });
      expect(plan().map((t) => t.dueDate), [tomorrow]);
      final moved = addCalendarDays(today, 3);
      repo.setOccurrenceOverride(series.id, original, {'date': isoDate(moved)});
      expect(plan().single.occurrenceDate, original);
      expect(plan().single.dueDate, moved);
      repo.setOccurrenceCompleted(series.id, original, true);
      expect(plan(), isEmpty);
      repo.setOccurrenceCompleted(series.id, original, false);
      expect(plan().single.dueDate, moved);
      repo.setOccurrenceOverride(series.id, original, {'deleted': true});
      expect(plan(), isEmpty);
    },
  );

  test('a spanning task is overdue only after its end day while open', () {
    final end = DateTime(2026, 12, 30);
    final task = repo.createTask(
      TaskDraft(title: '旅行', dueDate: DateTime(2026, 12, 26), endDate: end),
    );
    expect(TaskDayLogic.isOverdue(task, today), isFalse);
    expect(filter(TaskFilterDateScope.today).single.id, task.id);
    expect(filter(TaskFilterDateScope.overdue), isEmpty);
    expect(filter(TaskFilterDateScope.overdue, date: end), isEmpty);
    final next = addCalendarDays(end, 1);
    expect(filter(TaskFilterDateScope.overdue, date: next).single.id, task.id);
    repo.setCompleted(task.id, true);
    expect(
      TaskFilterProjector.project(
        repo.listActive(),
        const TaskFilterCriteria(
          dateScope: TaskFilterDateScope.overdue,
          includeCompleted: true,
        ),
        today: next,
      ),
      isEmpty,
    );
  });

  test(
    'upcoming covers starts today through six days later across New Year',
    () {
      for (var i = -1; i <= 8; i++) {
        repo.createTask(
          TaskDraft(title: 'D$i', dueDate: addCalendarDays(today, i)),
        );
      }
      repo.createTask(
        TaskDraft(title: '今天开始', dueDate: today, endDate: tomorrow),
      );
      repo.createTask(
        TaskDraft(
          title: '昨天开始',
          dueDate: addCalendarDays(today, -1),
          endDate: tomorrow,
        ),
      );
      final series = repo.createTask(
        TaskDraft(
          title: '跨日重复',
          dueDate: today,
          endDate: tomorrow,
          repeatKind: TaskRepeatKind.daily,
        ),
      );
      final matches = filter(TaskFilterDateScope.next7Days);
      expect(
        matches.where((t) => t.id != series.id).map((t) => t.title),
        unorderedEquals(['D0', 'D1', 'D2', 'D3', 'D4', 'D5', 'D6', '今天开始']),
      );
      expect(
        matches.where((t) => t.id == series.id).map((t) => t.occurrenceDate),
        [for (var i = 0; i <= 6; i++) isoDate(addCalendarDays(today, i))],
      );
    },
  );

  test(
    'a reopened day of a closed series returns to both cards and reminders',
    () {
      final series = repo.createTask(
        TaskDraft(
          title: '每日阅读',
          dueDate: addCalendarDays(today, -2),
          dueTimeMinutes: 540,
          repeatKind: TaskRepeatKind.daily,
        ),
      );
      repo.setCompleted(series.id, true);
      WidgetSnapshot snapshot() => WidgetSnapshotPlanner.build(
        repo.listActive(),
        now: today,
        dataSpaceId: 'fixture',
        writerGeneration: 1,
      );
      List<String?> alerts() => ReminderPlanner.upcoming(
        repo.listActive(),
        now: today,
        dataSpaceId: 'fixture',
        writerGeneration: 1,
      ).map((e) => e.occurrenceDate).toList();
      expect(snapshot().totalCount, 0);
      final day = isoDate(today);
      repo.setOccurrenceCompleted(series.id, day, false);
      final open = snapshot();
      expect(alerts(), [day]);
      expect(open.tasks.map((t) => t.occurrenceDate), [day]);
      expect(open.weekDays.first.tasks.single.occurrenceDate, day);
      expect(open.weekDays.map((d) => d.totalCount), [1, 0, 0, 0, 0]);
      repo.setOccurrenceCompleted(series.id, day, true);
      expect(snapshot().totalCount, 0);
      expect(snapshot().weekDays.every((d) => d.totalCount == 0), isTrue);
      expect(alerts(), isEmpty);
      repo.setOccurrenceCompleted(series.id, day, false);
      expect(snapshot().tasks.single.occurrenceDate, day);
    },
  );

  test('an open series never surfaces a completed day as an open card', () {
    final series = repo.createTask(
      TaskDraft(title: '阅读', dueDate: today, repeatKind: TaskRepeatKind.daily),
    );
    repo.setOccurrenceCompleted(series.id, isoDate(today), true);
    final snap = WidgetSnapshotPlanner.build(
      repo.listActive(),
      now: today,
      dataSpaceId: 'fixture',
      writerGeneration: 1,
    );
    expect(snap.weekDays.first.tasks, isEmpty);
    expect(snap.isUpcoming, isTrue);
    expect(snap.tasks.single.occurrenceDate, isoDate(tomorrow));
  });
}

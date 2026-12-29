// C21. Reuse the disposable HTTP, S3 and WebDAV replicas. A scheduled
// exception keeps its original occurrence key across a midnight boundary.
// No browsing state is part of the task transport or personal backup.
import 'package:qinghui_tasks/data/backup/backup_service.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/domain/models/task.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';
import 'package:qinghui_tasks/domain/services/recurrence.dart';

Future<void> checkCalendarViewRoundTrip(
  TaskRepository a,
  TaskRepository b,
  Future<void> Function() sendA,
  Future<void> Function() sendB,
) async {
  final original = DateTime(2027, 1, 1);
  const key = '2027-01-01';
  final series = a.createTask(
    TaskDraft(
      title: '五视图跨年排期',
      dueDate: original,
      repeatKind: TaskRepeatKind.daily,
    ),
  );
  final task = a.createTask(TaskDraft(title: '五视图当天任务', dueDate: original));
  final scheduled = a.scheduleTaskInterval(
    taskId: series.id,
    occurrenceDate: key,
    // The actual calendar receives a projected row from the SQLite snapshot.
    expected: RecurrenceProjector.occurrenceAt(
      a.findById(series.id)!,
      original,
    )!,
    start: DateTime(2027, 1, 2, 23, 30),
    durationMinutes: 90,
  );
  if (scheduled == null) {
    throw StateError('Calendar refused the current projected occurrence');
  }
  a.setOccurrenceCompleted(series.id, key, true);
  a.setCompleted(task.id, true);
  await sendA();
  await sendB();
  void verify(Task row, Task regular, {required bool done}) {
    final projection = RecurrenceProjector.occurrenceAt(row, original);
    final neighbour = RecurrenceProjector.occurrenceAt(
      row,
      DateTime(2027, 1, 2),
    );
    if (row.completed ||
        row.dueDate != original ||
        row.dueTimeMinutes != null ||
        row.completedOccurrences.contains(key) != done ||
        row.completedOccurrences.length != (done ? 1 : 0) ||
        projection == null ||
        projection.occurrenceDate != key ||
        projection.dueDate != DateTime(2027, 1, 2) ||
        projection.dueTimeMinutes != 1410 ||
        projection.endDate != DateTime(2027, 1, 3) ||
        projection.endTimeMinutes != 60 ||
        neighbour == null ||
        neighbour.completed ||
        neighbour.dueTimeMinutes != null ||
        regular.dueDate != original ||
        regular.completed != done) {
      throw StateError(
        'Expected original date and single-instance schedule. Series ${row.dueDate} ${row.repeatConfig} ${row.completedOccurrences}. '
        'Projection ${projection?.dueDate} ${projection?.dueTimeMinutes} ${projection?.endDate} ${projection?.endTimeMinutes}. '
        'Neighbour ${neighbour?.completed} ${neighbour?.dueTimeMinutes}. Regular ${regular.dueDate} ${regular.completed}.',
      );
    }
  }

  verify(a.findById(series.id)!, a.findById(task.id)!, done: true);
  verify(b.findById(series.id)!, b.findById(task.id)!, done: true);
  final db = QhDatabase.inMemory();
  try {
    final restored = TaskRepository(db);
    BackupService(restored).importJson(BackupService(b).exportJson());
    final rows = restored.listActive();
    verify(
      rows.singleWhere((r) => r.title == series.title),
      rows.singleWhere((r) => r.title == task.title),
      done: true,
    );
  } finally {
    db.close();
  }
  b.setOccurrenceCompleted(series.id, key, false);
  b.setCompleted(task.id, false);
  await sendB();
  await sendA();
  verify(a.findById(series.id)!, a.findById(task.id)!, done: false);
}

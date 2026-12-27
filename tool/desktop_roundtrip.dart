// A12 shared transaction exercise. Real HTTP and the S3 tests use two independent
// stores. Compare user-visible task state at both ends, not transport receipts.
import 'package:qinghui_tasks/application/desktop_input.dart';
import 'package:qinghui_tasks/data/backup/backup_service.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/domain/models/task.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';
import 'package:qinghui_tasks/domain/services/task_definition.dart';

Future<void> desktopRoundTrip(
  TaskRepository a,
  TaskRepository b,
  Future<void> Function() sendA,
  Future<void> Function() sendB,
) async {
  final project = a.createProject(name: '桌面录入');
  final tag = a.saveTag(projectId: project.id, name: '采购清单');
  final origin = DesktopInput(
    scope: 'widget-test-local-only',
    projectId: project.id,
    tagId: tag.id,
  );
  final task = origin.commit(
    a,
    TaskDraft(
      title: '小组件录入',
      projectId: project.id,
      dueDate: DateTime(2026, 12, 21),
      repeatKind: TaskRepeatKind.daily,
    ),
    origin.scope,
  );
  await sendA();
  await sendB();
  final onB = b.findById(task.id)!;
  if (onB.projectId != project.id ||
      !onB.labels.contains('采购清单') ||
      !onB.repeats) {
    throw StateError('Desktop-linked list, tag or recurrence was lost');
  }
  b.saveTask(onB.copyWith(title: '另一设备改名', updatedAt: DateTime.now()));
  await sendB();
  await sendA();
  final edited = a.findById(task.id)!;
  if (edited.title != '另一设备改名') {
    throw StateError('Missing desktop return update');
  }
  const date = '2026-12-22';
  for (var replay = 0; replay < 2; replay++) {
    final receipt = a.applyNativeCommand(
      commandId: 'widget-test-command',
      type: 'complete',
      taskId: task.id,
      expectedVersion: edited.version,
      issuedAt: 120,
      occurrenceDate: date,
      definitionKey: taskOccurrenceKeyFor(edited, date),
    );
    if (receipt.status != 'applied') {
      throw StateError('Invalid desktop receipt');
    }
  }
  await sendA();
  await sendB();
  final done = b.findById(task.id)!;
  if (done.completed || done.completedOccurrences.single != date) {
    throw StateError('Wrong desktop occurrence');
  }
  final backup = BackupService(b).exportJson();
  if ([
    'desktop.scopeEpoch',
    'widget-test-local-only',
    'widget-test-command',
    'bindingEpoch',
    'privacyEpoch',
  ].any(backup.contains)) {
    throw StateError('Desktop properties in backup');
  }
  final db = QhDatabase.inMemory();
  try {
    final restored = TaskRepository(db);
    BackupService(restored).importJson(backup);
    final copy = restored.listActive().singleWhere((e) => e.title == '另一设备改名');
    if (copy.completedOccurrences.single != date ||
        !copy.labels.contains('采购清单')) {
      throw StateError('Desktop backup mismatch');
    }
  } finally {
    db.close();
  }
  b.setOccurrenceCompleted(task.id, date, false);
  await sendB();
  await sendA();
  if (a.findById(task.id)!.completedOccurrences.isNotEmpty) {
    throw StateError('Desktop undo did not return');
  }
}

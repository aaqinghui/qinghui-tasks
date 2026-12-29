// Verify the values behind the management and board controls using real
// repositories. The caller supplies either HTTP loopback or isolated S3 sync.
// All fixture writes must stay inside the caller's disposable test replicas.
import 'package:qinghui_tasks/data/backup/backup_service.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/domain/models/organizer.dart';
import 'package:qinghui_tasks/domain/models/task.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';
import 'calendar_view_roundtrip.dart';

Future<void> checkInteractionRoundTrip(
  TaskRepository a,
  TaskRepository b,
  Future<void> Function() syncA,
  Future<void> Function() syncB,
) async {
  final tag = a.saveTag(projectId: 'inbox', name: '待校对', color: '#16A085');
  final filter = a.saveSavedFilter(
    name: '校对进度',
    criteria: TaskFilterCriteria(
      projectId: 'inbox',
      tagId: tag.id,
      priority: 'high',
      dateScope: TaskFilterDateScope.noDate,
      includeCompleted: true,
    ),
  );
  final task = a.createTask(
    TaskDraft(title: '清单交互往返', priority: TaskPriority.high, labels: [tag.id]),
  );
  final legacy = a.createTask(
    TaskDraft(
      title: '旧名称标签样本',
      labels: [tag.name],
      priority: TaskPriority.high,
    ),
  );
  a.moveTaskToColumn(task.id, 'doing', projectId: 'inbox');
  await syncA();
  await syncB();
  final other = b.findById(task.id);
  final criteria = b
      .listSavedFilters()
      .singleWhere((f) => f.id == filter.id)
      .criteria;
  if (other?.projectId != 'inbox' ||
      other?.kanbanColumnId != 'doing' ||
      other?.priority != TaskPriority.high ||
      !other!.labels.contains(tag.id) ||
      !b.listTags().any((t) => t.id == tag.id && t.color == tag.color) ||
      criteria.tagId != tag.id ||
      criteria.dateScope != TaskFilterDateScope.noDate ||
      criteria.priority != 'high' ||
      !criteria.includeCompleted) {
    throw StateError('The receiving list lost the column, tag or filter');
  }
  // Retain the filter during the backup. Both legacy names and IDs must
  // survive a rename from the other replica and a later restore.
  b.saveTag(id: tag.id, projectId: 'inbox', name: '已校对', color: tag.color);
  await syncB();
  await syncA();
  for (final repo in [a, b]) {
    if (!repo.listTags().any((t) => t.id == tag.id && t.name == '已校对') ||
        !repo.findById(task.id)!.labels.contains(tag.id) ||
        !repo.findById(legacy.id)!.labels.contains(tag.id)) {
      throw StateError(
        'Tag rename detached a task on replica ${repo == a ? 'A' : 'B'}',
      );
    }
  }
  final backup = QhDatabase.inMemory();
  try {
    final copy = TaskRepository(backup);
    BackupService(copy).importJson(BackupService(b).exportJson());
    copy.saveTag(id: tag.id, projectId: 'inbox', name: '再次改名');
    final restoredFilter = copy.listSavedFilters().singleWhere(
      (f) => f.name == filter.name,
    );
    final linked = copy.listActive().where(
      (t) => t.labels.contains(restoredFilter.criteria.tagId),
    );
    if (restoredFilter.criteria.tagId != tag.id ||
        !linked.any((t) => t.title == task.title) ||
        !linked.any((t) => t.title == legacy.title)) {
      throw StateError('Filter lost its tasks after restore and rename');
    }
  } finally {
    backup.close();
  }
  b.moveTaskToColumn(task.id, 'completed', projectId: 'inbox');
  b.saveSavedFilter(
    id: filter.id,
    name: '已核对',
    criteria: const TaskFilterCriteria(
      projectId: 'inbox',
      includeCompleted: true,
    ),
  );
  await syncB();
  await syncA();
  final back = a.findById(task.id)!;
  final edited = a.listSavedFilters().singleWhere((f) => f.id == filter.id);
  if (!back.completed ||
      back.completedAt == null ||
      back.kanbanColumnId.isNotEmpty ||
      edited.name != '已核对' ||
      edited.criteria.tagId != TaskFilterCriteria.all) {
    throw StateError(
      'Completion or cleared filter did not reach the first replica',
    );
  }
  a.moveTaskToColumn(task.id, 'long_term', projectId: 'inbox');
  await syncA();
  await syncB();
  if (b.findById(task.id)?.kanbanColumnId != 'long_term' ||
      !b.findById(task.id)!.isOpen) {
    throw StateError('Reopening in a different column did not sync');
  }
  final db = QhDatabase.inMemory();
  try {
    final restored = TaskRepository(db);
    BackupService(restored).importJson(BackupService(b).exportJson());
    final row = restored.listActive().singleWhere((t) => t.title == task.title);
    if (row.projectId != 'inbox' ||
        row.kanbanColumnId != 'long_term' ||
        !row.labels.contains(tag.id) ||
        !restored.listSavedFilters().any(
          (f) => f.name == '已核对' && f.criteria.includeCompleted,
        )) {
      throw StateError('Backup lost the restored inbox data');
    }
  } finally {
    db.close();
  }
  await checkCalendarViewRoundTrip(a, b, syncA, syncB);
}

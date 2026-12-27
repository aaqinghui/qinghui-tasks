// Verify the values behind the management and board controls using real
// repositories. The caller supplies either HTTP loopback or isolated S3 sync.
// All fixture writes must stay inside the caller's disposable test replicas.
import 'package:qinghui_tasks/data/backup/backup_service.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/domain/models/organizer.dart';
import 'package:qinghui_tasks/domain/models/task.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';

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
    TaskDraft(title: '清单交互往返', priority: TaskPriority.high, labels: [tag.name]),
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
      !other!.labels.contains(tag.name) ||
      !b.listTags().any((t) => t.id == tag.id && t.color == tag.color) ||
      criteria.tagId != tag.id ||
      criteria.dateScope != TaskFilterDateScope.noDate ||
      criteria.priority != 'high' ||
      !criteria.includeCompleted) {
    throw StateError('The receiving list lost the column, tag or filter');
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
        !row.labels.contains(tag.name) ||
        !restored.listSavedFilters().any(
          (f) => f.name == '已核对' && f.criteria.includeCompleted,
        )) {
      throw StateError('Backup lost the restored inbox data');
    }
  } finally {
    db.close();
  }
}

// Task store notifier and command facade for UI callers.
// All writes enter through TaskRepository and refresh the in-memory snapshot.
// Board moves and undo delegate to atomic repository transactions.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/database/qh_database.dart';
import '../data/repositories/task_repository.dart';
import '../domain/models/task.dart';
import '../domain/models/task_draft.dart';

final qhDatabaseProvider = Provider<QhDatabase>((ref) {
  throw StateError('qhDatabaseProvider must be overridden at startup');
});

final taskRepositoryProvider = Provider<TaskRepository>((ref) {
  return TaskRepository(ref.watch(qhDatabaseProvider));
});

class TaskStoreState {
  const TaskStoreState({
    required this.tasks,
    required this.trash,
    required this.projects,
    required this.archivedProjects,
    required this.categories,
  });

  final List<Task> tasks;
  final List<Task> trash;
  final List<TaskProject> projects;
  final List<TaskProject> archivedProjects;
  final List<TaskCategory> categories;

  TaskProject project(String id) {
    return projects.firstWhere(
      (project) => project.id == id,
      orElse: () => archivedProjects.firstWhere(
        (project) => project.id == id,
        orElse: () =>
            const TaskProject(id: 'inbox', name: '收集箱', color: '#4772FA'),
      ),
    );
  }

  TaskCategory category(String id) {
    return categories.firstWhere(
      (category) => category.id == id,
      orElse: () => const TaskCategory(
        id: 'life',
        name: '生活',
        color: '#27AE60',
        icon: '☘️',
      ),
    );
  }
}

class TaskController extends Notifier<TaskStoreState> {
  late TaskRepository _repository;

  @override
  TaskStoreState build() {
    _repository = ref.watch(taskRepositoryProvider);
    return _read();
  }

  TaskStoreState _read() {
    final allProjects = _repository.listProjects(includeArchived: true);
    return TaskStoreState(
      tasks: _repository.listActive(),
      trash: _repository.listTrash(),
      projects: allProjects.where((project) => !project.archived).toList(),
      archivedProjects: allProjects
          .where((project) => project.archived)
          .toList(growable: false),
      categories: _repository.listCategories(),
    );
  }

  void refresh() {
    state = _read();
  }

  Task createTask(TaskDraft draft) {
    final task = _repository.createTask(draft);
    state = _read();
    return task;
  }

  TaskProject createProject(
    String name, {
    String color = '#4D6EF5',
    String folderId = '',
  }) {
    final project = _repository.createProject(
      name: name,
      color: color,
      folderId: folderId,
    );
    state = _read();
    return project;
  }

  TaskProject updateProject(
    String id, {
    String? name,
    String? color,
    bool? archived,
    String? folderId,
  }) {
    final project = _repository.updateProject(
      id: id,
      name: name,
      color: color,
      archived: archived,
      folderId: folderId,
    );
    state = _read();
    return project;
  }

  TaskCategory createCategory({
    required String name,
    String color = '#4D6EF5',
    String icon = '📌',
  }) {
    final category = _repository.createCategory(
      name: name,
      color: color,
      icon: icon,
    );
    state = _read();
    return category;
  }

  TaskCategory updateCategory(
    String id, {
    String? name,
    String? color,
    String? icon,
  }) {
    final category = _repository.updateCategory(
      id,
      name: name,
      color: color,
      icon: icon,
    );
    state = _read();
    return category;
  }

  TaskCategory deleteCategory(String id) {
    final category = _repository.deleteCategory(id);
    state = _read();
    return category;
  }

  Task saveTask(Task task) {
    final saved = _repository.saveTask(task);
    state = _read();
    return saved;
  }

  /// Invert the captured command only while that task or instance is current.
  Task undoCompletion(Task saved, String? date, {Task? before}) {
    final row = _repository.checkedTaskWrite(saved, () {
      if (date != null) {
        return _repository.setOccurrenceCompleted(
          saved.id,
          date,
          before?.completed ?? false,
        );
      }
      // Undoing a restore must not move an old completion into today's statistics.
      if (before != null && before.completed) {
        return _repository.saveTask(
          saved.copyWith(
            status: TaskStatus.completed,
            completedAt: before.completedAt,
          ),
        );
      }
      return _repository.setCompleted(saved.id, false);
    }, occurrenceDate: date);
    state = _read();
    return row;
  }

  Task setCompleted(String id, bool completed) {
    final task = _repository.setCompleted(id, completed);
    state = _read();
    return task;
  }

  Task setOccurrenceCompleted(
    String id,
    String occurrenceDate,
    bool completed,
  ) {
    final task = _repository.setOccurrenceCompleted(
      id,
      occurrenceDate,
      completed,
    );
    state = _read();
    return task;
  }

  Task _boardWrite(
    String id,
    Task? expected,
    String? date,
    String? projectId,
    Task Function() write,
  ) {
    if (expected != null && expected.id != id) {
      throw const TaskValidationException('任务已不可用');
    }
    final result = expected == null
        ? write()
        : _repository.checkedTaskWrite(
            expected,
            write,
            occurrenceDate: date,
            boardProject: projectId,
          );
    state = _read();
    return result;
  }

  Task moveOccurrenceToColumn(
    String id,
    String occurrenceDate,
    String columnId, {
    Task? expected,
    String? projectId,
  }) => _boardWrite(
    id,
    expected,
    occurrenceDate,
    projectId,
    () => _repository.moveOccurrenceToColumn(id, occurrenceDate, columnId),
  );

  Task moveTaskToColumn(
    String id,
    String columnId, {
    required String projectId,
    Task? expected,
  }) => _boardWrite(
    id,
    expected,
    null,
    projectId,
    () => _repository.moveTaskToColumn(id, columnId, projectId: projectId),
  );

  Task restoreTaskBoardMove(
    String id, {
    required String projectId,
    required TaskStatus expectedStatus,
    required String expectedKanbanColumnId,
    required TaskStatus status,
    required String kanbanColumnId,
    required DateTime? completedAt,
    Task? expected,
  }) => _boardWrite(
    id,
    expected,
    null,
    projectId,
    () => _repository.restoreTaskBoardMove(
      id,
      projectId: projectId,
      expectedStatus: expectedStatus,
      expectedKanbanColumnId: expectedKanbanColumnId,
      status: status,
      kanbanColumnId: kanbanColumnId,
      completedAt: completedAt,
    ),
  );

  Task restoreOccurrenceBoardMove(
    String id,
    String occurrenceDate, {
    required Map<String, Object?> overrideFields,
    required bool inCompletionTable,
    Task? expected,
    String? projectId,
  }) => _boardWrite(
    id,
    expected,
    occurrenceDate,
    projectId,
    () => _repository.restoreOccurrenceBoardMove(
      id,
      occurrenceDate,
      overrideFields: overrideFields,
      inCompletionTable: inCompletionTable,
    ),
  );

  void saveReviewedOccurrence(
    Task opened,
    String original,
    Map<String, Object?> patch, {
    bool? completed,
  }) {
    _repository.saveReviewedOccurrence(
      opened,
      original,
      patch,
      completed: completed,
    );
    state = _read();
  }

  void saveReviewedTask(
    Task opened,
    Task draft, {
    required bool repeatEdited,
    String? original,
  }) {
    _repository.saveReviewedTask(
      opened,
      draft,
      repeatEdited: repeatEdited,
      original: original,
    );
    state = _read();
  }

  Task trashReviewedTask(Task opened, {String? original}) {
    final deleted = _repository.trashReviewedTask(opened, original: original);
    state = _read();
    return deleted;
  }

  void restoreReviewedTask(Task deleted, {String? original}) {
    if (!ref.mounted) return;
    _repository.restoreReviewedTask(deleted, original: original);
    state = _read();
  }

  ReviewChange? rescheduleReview(Task opened, String? original, DateTime day) {
    final undo = _repository.rescheduleReview(opened, original, day);
    if (undo != null) state = _read();
    return undo;
  }

  bool undoReview(ReviewChange undo) {
    final restored = _repository.undoReview(undo);
    state = _read();
    return restored;
  }

  Task setOccurrenceOverride(
    String id,
    String occurrenceDate,
    Map<String, Object?> patch,
  ) {
    final task = _repository.setOccurrenceOverride(id, occurrenceDate, patch);
    state = _read();
    return task;
  }

  Task setPinned(String id, bool pinned) {
    final task = _repository.setPinned(id, pinned);
    state = _read();
    return task;
  }

  int moveTasksToProject(Iterable<Task> tasks, String projectId) =>
      moveTasksToProjectWithUndo(tasks, projectId).changed;

  ({int changed, List<TaskOrganizationUndo> undo}) moveTasksToProjectWithUndo(
    Iterable<Task> tasks,
    String projectId,
  ) {
    final result = _repository.moveTasksToProjectWithUndo(
      tasks.map((task) => (id: task.id, occurrenceDate: task.occurrenceDate)),
      projectId,
    );
    if (result.changed > 0) state = _read();
    return result;
  }

  int undoTaskOrganization(List<TaskOrganizationUndo> undo) {
    if (undo.isEmpty) return 0;
    final restored = _repository.undoTaskOrganization(undo);
    if (restored > 0) state = _read();
    return restored;
  }

  int rescheduleTasks(Iterable<Task> tasks, DateTime date) =>
      rescheduleTasksWithUndo(tasks, date).changed;

  ({int changed, List<TaskOrganizationUndo> undo}) rescheduleTasksWithUndo(
    Iterable<Task> tasks,
    DateTime date,
  ) {
    final result = _repository.rescheduleTasksWithUndo(
      tasks.map((task) => (id: task.id, occurrenceDate: task.occurrenceDate)),
      date,
    );
    if (result.changed > 0) state = _read();
    return result;
  }

  int undoTaskSchedule(List<TaskScheduleUndo> undo) {
    if (undo.isEmpty) return 0;
    final restored = _repository.undoTaskSchedule(undo);
    state = _read();
    return restored;
  }

  ({Task task, TaskScheduleUndo undo})? scheduleTaskInterval({
    required String taskId,
    Task? expected,
    String? occurrenceDate,
    required DateTime start,
    required int durationMinutes,
  }) {
    final result = _repository.scheduleTaskInterval(
      expected: expected,
      taskId: taskId,
      occurrenceDate: occurrenceDate,
      start: start,
      durationMinutes: durationMinutes,
    );
    if (result != null) state = _read();
    return result;
  }

  void reorderTasks(Iterable<String> orderedIds) {
    _repository.reorderTasks(orderedIds);
    state = _read();
  }

  Task moveTaskRelative(
    String taskId,
    String targetId, {
    required bool before,
  }) => moveTaskRelativeWithUndo(taskId, targetId, before: before).task;

  ({Task task, List<TaskOrganizationUndo> undo}) moveTaskRelativeWithUndo(
    String taskId,
    String targetId, {
    required bool before,
  }) {
    final result = _repository.moveTaskRelativeWithUndo(
      taskId,
      targetId,
      before: before,
    );
    if (result.undo.isNotEmpty) state = _read();
    return result;
  }

  void reorderTaskGroup(Iterable<String> orderedIds) {
    _repository.reorderTaskGroup(orderedIds);
    state = _read();
  }

  Task moveToTrash(String id) {
    final task = _repository.moveToTrash(id);
    state = _read();
    return task;
  }

  Task restoreFromTrash(String id, {String? projectId}) {
    final task = _repository.restoreFromTrash(id, projectId: projectId);
    state = _read();
    return task;
  }

  Task purgeFromTrash(String id) {
    final task = _repository.purgeFromTrash(id);
    state = _read();
    return task;
  }

  List<Task> purgeTasksFromTrash(Iterable<String> ids) {
    final purged = _repository.purgeTasksFromTrash(ids);
    if (purged.isNotEmpty) state = _read();
    return purged;
  }

  void restorePurgedTasks(List<Task> rows) {
    if (rows.isEmpty) return;
    _repository.restorePurgedTasks(rows);
    state = _read();
  }

  int purgeExpiredTrash(int retentionDays) {
    final purged = _repository.purgeExpiredTrash(retentionDays);
    if (purged > 0) state = _read();
    return purged;
  }

  NativeCommandResult applyNativeCommand({
    required String commandId,
    required String type,
    required String taskId,
    required int? expectedVersion,
    required int issuedAt,
    String? occurrenceDate,
    String definitionKey = '',
  }) {
    final result = _repository.applyNativeCommand(
      commandId: commandId,
      type: type,
      taskId: taskId,
      expectedVersion: expectedVersion,
      issuedAt: issuedAt,
      occurrenceDate: occurrenceDate,
      definitionKey: definitionKey,
    );
    state = _read();
    return result;
  }
}

final taskControllerProvider = NotifierProvider<TaskController, TaskStoreState>(
  TaskController.new,
);

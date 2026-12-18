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

  void reorderTasks(Iterable<String> orderedIds) {
    _repository.reorderTasks(orderedIds);
    state = _read();
  }

  Task moveTaskRelative(
    String taskId,
    String targetId, {
    required bool before,
  }) {
    final task = _repository.moveTaskRelative(taskId, targetId, before: before);
    state = _read();
    return task;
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

  Task restoreFromTrash(String id) {
    final task = _repository.restoreFromTrash(id);
    state = _read();
    return task;
  }

  Task purgeFromTrash(String id) {
    final task = _repository.purgeFromTrash(id);
    state = _read();
    return task;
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

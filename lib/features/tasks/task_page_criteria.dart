// Task criteria persistence and legal filters for the current workspace.
// Shares the parent library so private state and callbacks stay private.
// Existing layout, action order and navigation semantics are preserved.
part of 'task_page.dart';

extension _TaskPageCriteria on _TaskPageState {
  TaskFilterCriteria _readCriteria(String? raw) {
    if (raw == null || raw.trim().isEmpty) {
      return const TaskFilterCriteria();
    }
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map
          ? TaskFilterCriteria.fromJson(Map<String, dynamic>.from(decoded))
          : const TaskFilterCriteria();
    } on FormatException {
      return const TaskFilterCriteria();
    }
  }

  void _persistCriteria() {
    final preferences = ref.read(sharedPreferencesProvider);
    preferences.setString(
      _TaskPageState._inboxCriteriaKey,
      jsonEncode(_inboxCriteria.toJson()),
    );
    preferences.setString(
      _TaskPageState._listCriteriaKey,
      jsonEncode(_listCriteria.toJson()),
    );
  }

  bool _sameCriteria(TaskFilterCriteria left, TaskFilterCriteria right) {
    return jsonEncode(left.toJson()) == jsonEncode(right.toJson());
  }

  TaskFilterCriteria _sanitizeCriteria(
    TaskFilterCriteria value,
    TaskStoreState store,
    OrganizerStoreState organizer,
  ) {
    final projects = {for (final project in store.projects) project.id};
    final categories = {for (final category in store.categories) category.id};
    final projectId =
        value.projectId == TaskFilterCriteria.all ||
            projects.contains(value.projectId)
        ? value.projectId
        : TaskFilterCriteria.all;
    final droppedProject = projectId != value.projectId;
    final categoryId =
        value.categoryId == TaskFilterCriteria.all ||
            categories.contains(value.categoryId)
        ? value.categoryId
        : TaskFilterCriteria.all;
    final tag = value.tagId == TaskFilterCriteria.all
        ? null
        : organizer.tags
              .where((tag) => !tag.deleted && tag.id == value.tagId)
              .firstOrNull;
    final tagId =
        value.tagId == TaskFilterCriteria.all ||
            (tag != null &&
                !droppedProject &&
                (projectId == TaskFilterCriteria.all ||
                    tag.projectId == projectId))
        ? value.tagId
        : TaskFilterCriteria.all;
    final priority =
        value.priority == TaskFilterCriteria.all ||
            TaskPriority.values.any((item) => item.wireValue == value.priority)
        ? value.priority
        : TaskFilterCriteria.all;
    return TaskFilterCriteria(
      projectId: projectId,
      categoryId: categoryId,
      tagId: tagId,
      priority: priority,
      dateScope: value.dateScope,
      includeCompleted: value.includeCompleted,
    );
  }
}

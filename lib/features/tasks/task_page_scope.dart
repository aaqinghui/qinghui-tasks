// Task list filter scoping across inbox, projects and categories.
// Shares the parent library so private state and callbacks stay private.
// Existing layout, action order and navigation semantics are preserved.
part of 'task_page.dart';

extension _TaskPageScope on _TaskPageState {
  bool _manualSortAllowed(TaskLocation location) {
    return location.view == TaskView.inbox ||
        (location.view == TaskView.project &&
            (location.projectId ?? 'inbox') != 'inbox');
  }

  TaskFilterCriteria _effectiveCriteria(TaskLocation location) {
    final base = location.view == TaskView.inbox
        ? _inboxCriteria
        : _listCriteria;
    return switch (location.view) {
      TaskView.inbox => _criteria(
        base,
        projectId: 'inbox',
        includeCompleted: true,
      ),
      TaskView.project => _criteria(
        base,
        projectId: location.projectId ?? 'inbox',
        includeCompleted: true,
      ),
      TaskView.category => _criteria(
        base,
        categoryId: location.categoryId ?? TaskFilterCriteria.all,
        includeCompleted: true,
      ),
      _ => _criteria(base, includeCompleted: true),
    };
  }

  TaskFilterCriteria _criteria(
    TaskFilterCriteria value, {
    String? projectId,
    String? categoryId,
    String? tagId,
    String? priority,
    TaskFilterDateScope? dateScope,
    bool? includeCompleted,
  }) {
    return TaskFilterCriteria(
      projectId: projectId ?? value.projectId,
      categoryId: categoryId ?? value.categoryId,
      tagId: tagId ?? value.tagId,
      priority: priority ?? value.priority,
      dateScope: dateScope ?? value.dateScope,
      includeCompleted: includeCompleted ?? value.includeCompleted,
    );
  }
}

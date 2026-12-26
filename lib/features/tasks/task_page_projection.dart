// Task windows, overdue and recurrence projections, matching and ordering.
// Shares the parent library so private state and callbacks stay private.
// Existing layout, action order and navigation semantics are preserved.
part of 'task_page.dart';

extension _TaskPageProjection on _TaskPageState {
  List<Task> _viewTasks({
    required TaskStoreState store,
    required OrganizerStoreState organizer,
    required TaskLocation location,
    required DateTime today,
    required List<Task> plannedTasks,
    required Map<String, String> tagNames,
    required SavedTaskFilter? activeFilter,
  }) {
    final tasks = store.tasks;
    switch (location.view) {
      case TaskView.today:
        final todayOccurrences = RecurrenceProjector.projectRange(
          tasks,
          start: today,
          end: today,
          maxPerTask: 64,
        ).where((task) => task.status != TaskStatus.cancelled);
        final openToday = <Task>[
          ...plannedTasks,
          ...todayOccurrences,
        ].where((task) => task.isOpen).toList(growable: false);
        final plannedIds = plannedTasks.map((task) => task.id).toSet();
        final overdue = TaskDayLogic.overdueOccurrences(tasks, today)
            .where((task) => !plannedIds.contains(task.id))
            .toList(growable: false);
        final completedToday = <Task>[
          ...todayOccurrences.where((task) => task.completed),
          ...tasks.where(
            (task) =>
                task.completed &&
                ((task.dueDate != null && dateOnly(task.dueDate!) == today) ||
                    (task.completedAt != null &&
                        dateOnly(task.completedAt!.toLocal()) == today)),
          ),
        ];
        return _dedupeTasks([...openToday, ...overdue, ...completedToday]);
      case TaskView.upcoming:
        return RecurrenceProjector.projectRange(
          tasks,
          start: addCalendarDays(today, 1),
          end: addCalendarDays(today, 7),
          maxPerTask: 64,
          occurrencesStartInRange: true,
        ).where((task) => task.status != TaskStatus.cancelled).toList();
      case TaskView.inbox:
        return TaskFilterProjector.project(
          tasks,
          _effectiveCriteria(location),
          today: today,
          tagNames: tagNames,
        );
      case TaskView.project:
        return TaskFilterProjector.project(
          tasks,
          _effectiveCriteria(location),
          includeCancelled: !_searchOpen && ref.watch(taskBoardModeProvider),
          today: today,
          tagNames: tagNames,
        );
      case TaskView.category:
        final archivedProjects = store.archivedProjects
            .map((project) => project.id)
            .toSet();
        return TaskFilterProjector.project(
          tasks.where((task) => !archivedProjects.contains(task.projectId)),
          _effectiveCriteria(location),
          today: today,
          tagNames: tagNames,
        );
      case TaskView.all:
        final archivedProjects = store.archivedProjects
            .map((project) => project.id)
            .toSet();
        return TaskFilterProjector.project(
          tasks.where((task) => !archivedProjects.contains(task.projectId)),
          _effectiveCriteria(location),
          today: today,
          tagNames: tagNames,
        );
      case TaskView.filter:
        if (activeFilter == null) return const [];
        return TaskFilterProjector.project(
          tasks,
          activeFilter.criteria,
          today: today,
          tagNames: tagNames,
        );
    }
  }

  List<Task> _allSearchableTasks(
    TaskStoreState store,
    List<Task> plannedTasks,
  ) {
    return _dedupeTasks([...plannedTasks, ...store.tasks]);
  }

  List<Task> _dedupeTasks(List<Task> tasks) {
    final seen = <String>{};
    final result = <Task>[];
    for (final task in tasks) {
      if (seen.add(_taskKey(task))) result.add(task);
    }
    return result;
  }

  String _taskKey(Task task) => '${task.id}:${task.occurrenceDate ?? ''}';

  bool _matchesQuery(
    Task task,
    String query,
    OrganizerStoreState organizer,
    Map<String, String> tagNames,
  ) {
    final normalized = query.toLowerCase();
    if (task.title.toLowerCase().contains(normalized) ||
        taskNoteText(task.note).toLowerCase().contains(normalized) ||
        task.url.toLowerCase().contains(normalized) ||
        task.checklistItems.any(
          (item) => item.title.toLowerCase().contains(normalized),
        )) {
      return true;
    }
    final tagQuery = normalized.startsWith('#')
        ? normalized.substring(1)
        : normalized;
    if (tagQuery.isNotEmpty &&
        task.labels.any((label) {
          final name = tagNames[label] ?? label;
          return name.toLowerCase().contains(tagQuery);
        })) {
      return true;
    }
    final status = _kanbanLabel(organizer, task).toLowerCase();
    return status.isNotEmpty && status.contains(normalized);
  }

  List<Task> _sortTasks(
    Iterable<Task> input, {
    required _TaskSort sort,
    required TaskLocation location,
    required DateTime today,
    required Map<String, int> planOrder,
    required bool manualAllowed,
    required List<Task> manualPool,
  }) {
    final tasks = input.toList(growable: true);
    if (manualAllowed) {
      return manualPool.isEmpty
          ? tasksInManualOrder(tasks)
          : tasksInManualOrderForVisible(manualPool, tasks);
    }
    final mode = switch (sort) {
      _TaskSort.date => TaskSortMode.date,
      _TaskSort.priority => TaskSortMode.priority,
      _TaskSort.created => TaskSortMode.created,
      _TaskSort.title => TaskSortMode.title,
      _TaskSort.manual => TaskSortMode.manual,
    };
    final roots = {for (final task in tasks) task.id: task};
    final ordered = sortTasks(tasks, mode: mode, roots: roots);
    if (location.view != TaskView.today || planOrder.isEmpty) {
      return ordered;
    }
    final planned =
        tasks
            .where((task) => planOrder.containsKey(_taskKey(task)))
            .toList(growable: false)
          ..sort(
            (left, right) => planOrder[_taskKey(left)]!.compareTo(
              planOrder[_taskKey(right)]!,
            ),
          );
    final plannedKeys = planned.map(_taskKey).toSet();
    return [
      ...planned,
      ...ordered.where((task) => !plannedKeys.contains(_taskKey(task))),
    ];
  }

  bool _criteriaIsDefault(
    TaskFilterCriteria criteria, {
    bool ignoreProject = false,
    bool ignoreCategory = false,
  }) {
    return (ignoreProject || criteria.projectId == TaskFilterCriteria.all) &&
        (ignoreCategory || criteria.categoryId == TaskFilterCriteria.all) &&
        criteria.tagId == TaskFilterCriteria.all &&
        criteria.priority == TaskFilterCriteria.all &&
        criteria.dateScope == TaskFilterDateScope.all &&
        !criteria.includeCompleted;
  }

  String _criteriaSummary(
    TaskFilterCriteria criteria,
    TaskStoreState store,
    OrganizerStoreState organizer, {
    bool ignoreProject = false,
    bool ignoreCategory = false,
  }) {
    final parts = <String>[];
    if (!ignoreProject && criteria.projectId != TaskFilterCriteria.all) {
      parts.add(store.project(criteria.projectId).name);
    }
    if (!ignoreCategory && criteria.categoryId != TaskFilterCriteria.all) {
      parts.add(store.category(criteria.categoryId).name);
    }
    if (criteria.tagId != TaskFilterCriteria.all) {
      final name = organizer.tags
          .where((tag) => tag.id == criteria.tagId)
          .map((tag) => tag.name)
          .firstOrNull;
      parts.add('#${name ?? criteria.tagId}');
    }
    if (criteria.priority != TaskFilterCriteria.all) {
      parts.add('${TaskPriority.fromWire(criteria.priority).label}优先级');
    }
    if (criteria.dateScope != TaskFilterDateScope.all) {
      parts.add(criteria.dateScope.label);
    }
    if (criteria.includeCompleted) parts.add('显示已完成');
    return parts.isEmpty ? '全部任务' : parts.join(' · ');
  }
}

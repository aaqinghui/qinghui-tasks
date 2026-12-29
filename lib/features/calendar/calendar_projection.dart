// Task and external event projections for visible calendar ranges.
// Shares the parent library so private state and callbacks stay private.
// Existing layout, action order and navigation semantics are preserved.
part of 'calendar_page.dart';

extension _CalendarProjection on _CalendarPageState {
  bool _matchesCalendarFilter(
    Task task,
    AppPreferences preferences,
    Map<String, String> tagNames,
  ) {
    if (preferences.calendarCategoryIds.isNotEmpty &&
        !preferences.calendarCategoryIds.contains(task.categoryId)) {
      return false;
    }
    if (preferences.calendarProjectId != '全部' &&
        task.projectId != preferences.calendarProjectId) {
      return false;
    }
    if (preferences.calendarTagId != '全部') {
      final selectedTagName = tagNames[preferences.calendarTagId];
      final matchesTag =
          task.labels.contains(preferences.calendarTagId) ||
          (selectedTagName != null &&
              task.labels.any(
                (label) => label.toLowerCase() == selectedTagName.toLowerCase(),
              ));
      if (!matchesTag) return false;
    }
    if (preferences.calendarPriority != '全部' &&
        task.priority.wireValue != preferences.calendarPriority) {
      return false;
    }
    return true;
  }

  String _projectionFilterKeyFor(
    AppPreferences preferences,
    Map<String, String> tagNames,
  ) {
    final categories = [...preferences.calendarCategoryIds]..sort();
    final selectedTagName = preferences.calendarTagId == '全部'
        ? ''
        : tagNames[preferences.calendarTagId] ?? '';
    final completedScope =
        preferences.completedMode == CompletedDisplayMode.hide
        ? 'hide'
        : 'show';
    return '${categories.join(',')}|${preferences.calendarProjectId}|'
        '${preferences.calendarTagId}|$selectedTagName|'
        '${preferences.calendarPriority}|$completedScope';
  }

  List<Task> _projectedTasks({
    required TaskStoreState store,
    required AppPreferences preferences,
    required DateTime start,
    required DateTime end,
    required Map<String, String> tagNames,
    int maxPerTask = 1000,
  }) {
    final tagOwner = preferences.calendarTagId == '全部'
        ? null
        : ref
              .read(organizerControllerProvider)
              .tags
              .where((t) => !t.deleted && t.id == preferences.calendarTagId)
              .firstOrNull
              ?.projectId;
    final filterKey =
        '${_projectionFilterKeyFor(preferences, tagNames)}|$tagOwner';
    if (!identical(store.tasks, _projectionTasksSource) ||
        filterKey != _projectionFilterKey) {
      _projectionTasksSource = store.tasks;
      _projectionFilterKey = filterKey;
      _projectionGeneration++;
      _projectedTaskCache.clear();
      _tasksByDateCache.clear();
    }
    final rangeStart = dateOnly(start);
    final rangeEnd = dateOnly(end);
    final cacheKey =
        '$_projectionGeneration|${isoDate(rangeStart)}|'
        '${isoDate(rangeEnd)}|$maxPerTask';
    final cached = _projectedTaskCache[cacheKey];
    if (cached != null) return cached;
    final projected =
        RecurrenceProjector.projectRange(
              store.tasks,
              start: rangeStart,
              end: rangeEnd,
              maxPerTask: maxPerTask,
            )
            .where(
              (task) =>
                  task.status != TaskStatus.cancelled &&
                  !task.deleted &&
                  (preferences.calendarTagId == '全部' ||
                      tagOwner == task.projectId) &&
                  _matchesCalendarFilter(task, preferences, tagNames) &&
                  (preferences.completedMode != CompletedDisplayMode.hide ||
                      !task.completed),
            )
            .toList(growable: false);
    if (_projectedTaskCache.length >= 24) {
      _projectedTaskCache.remove(_projectedTaskCache.keys.first);
    }
    _projectedTaskCache[cacheKey] = projected;
    _projectedListKeys[projected] = cacheKey;
    return projected;
  }

  Map<DateTime, List<Task>> _tasksByDate(
    DateTime rangeStart,
    DateTime rangeEnd, {
    required List<Task> tasks,
    bool exclusiveMidnight = false,
  }) {
    final start = dateOnly(rangeStart);
    final end = dateOnly(rangeEnd);
    final listKey = _projectedListKeys[tasks];
    final cacheKey = listKey == null
        ? null
        : '$listKey|${isoDate(start)}|${isoDate(end)}|$exclusiveMidnight';
    final cached = cacheKey == null ? null : _tasksByDateCache[cacheKey];
    if (cached != null) return cached;
    final map = <DateTime, List<Task>>{};
    for (final task in tasks) {
      final rawStart = task.dueDate ?? task.endDate;
      if (rawStart == null) continue;
      final first = dateOnly(rawStart);
      final rawEnd = exclusiveMidnight
          ? (_lastCalendarDay(task) ?? first)
          : (task.endDate == null ? first : dateOnly(task.endDate!));
      final last = rawEnd.isBefore(first) ? first : rawEnd;
      var day = first.isBefore(start) ? start : first;
      final stop = last.isAfter(end) ? end : last;
      while (!day.isAfter(stop)) {
        (map[day] ??= []).add(task);
        day = addCalendarDays(day, 1);
      }
    }
    for (final list in map.values) {
      list.sort((left, right) {
        final time = (left.dueTimeMinutes ?? 1440).compareTo(
          right.dueTimeMinutes ?? 1440,
        );
        if (time != 0) return time;
        final pinned = (right.pinned ? 1 : 0).compareTo(left.pinned ? 1 : 0);
        if (pinned != 0) return pinned;
        return left.id.compareTo(right.id);
      });
    }
    if (cacheKey != null) {
      if (_tasksByDateCache.length >= 24) {
        _tasksByDateCache.remove(_tasksByDateCache.keys.first);
      }
      _tasksByDateCache[cacheKey] = map;
    }
    return map;
  }

  Map<DateTime, List<Task>> _tasksByDateForMonth(
    DateTime month, {
    required TaskStoreState store,
    required AppPreferences preferences,
    required Map<String, String> tagNames,
  }) {
    final first = DateTime(month.year, month.month);
    final gridStart = addCalendarDays(first, -(first.weekday - 1));
    final gridEnd = addCalendarDays(gridStart, 41);
    final tasks = _projectedTasks(
      store: store,
      preferences: preferences,
      start: gridStart,
      end: gridEnd,
      tagNames: tagNames,
      maxPerTask: 64,
    );
    return _tasksByDate(gridStart, gridEnd, tasks: tasks);
  }

  List<Task> _tasksOnDate(
    DateTime date, {
    required TaskStoreState store,
    required AppPreferences preferences,
    required Map<String, String> tagNames,
  }) {
    final normalized = dateOnly(date);
    final tasks = _projectedTasks(
      store: store,
      preferences: preferences,
      start: normalized,
      end: normalized,
      tagNames: tagNames,
      maxPerTask: 64,
    );
    final map = _tasksByDate(normalized, normalized, tasks: tasks);
    return map[normalized] ?? const <Task>[];
  }
}

// Calendar search matching, result presentation and workspace links.
// Shares the parent library so private state and callbacks stay private.
// Existing layout, action order and navigation semantics are preserved.
part of 'calendar_page.dart';

class _CalendarSearchResult {
  const _CalendarSearchResult({
    required this.tasks,
    required this.projects,
    required this.tags,
    required this.events,
  });

  final List<Task> tasks;
  final List<TaskProject> projects;
  final List<TaskTag> tags;
  final List<ExternalEvent> events;
}

extension _CalendarSearch on _CalendarPageState {
  void _onCalendarSearchChanged(String value) {
    _cancelCalendarSearchTimer();
    _updateState(() => _query = value);
  }

  void _onCalendarSearchScopeChanged(bool value) {
    _cancelCalendarSearchTimer();
    _updateState(() => _searchAllLists = value);
  }

  void _cancelCalendarSearchTimer() {
    _searchTimer?.cancel();
    _searchTimer = null;
    _scheduledSearchKey = null;
  }

  void _resetCalendarSearch() {
    _cancelCalendarSearchTimer();
    _activeSearchKey = null;
    _searchResultKey = null;
    _searchResult = null;
  }

  int _calendarSearchSourceToken({
    required TaskStoreState store,
    required OrganizerStoreState organizer,
    required List<ExternalEvent> events,
  }) {
    if (!identical(store, _searchStoreSource) ||
        !identical(organizer, _searchOrganizerSource) ||
        !identical(events, _searchEventsSource)) {
      _searchStoreSource = store;
      _searchOrganizerSource = organizer;
      _searchEventsSource = events;
      _searchSourceGeneration++;
    }
    return _searchSourceGeneration;
  }

  String _calendarSearchKey({
    required TaskStoreState store,
    required OrganizerStoreState organizer,
    required List<ExternalEvent> events,
    required AppPreferences preferences,
    required ({DateTime start, DateTime end}) range,
    required String query,
    required Map<String, String> tagNames,
  }) {
    final filterKey = _projectionFilterKeyFor(preferences, tagNames);
    final sourceToken = _calendarSearchSourceToken(
      store: store,
      organizer: organizer,
      events: events,
    );
    return '${_searchAllLists ? 'all' : 'scope'}|$query|'
        '${isoDate(dateOnly(range.start))}|${isoDate(dateOnly(range.end))}|'
        '$sourceToken|$filterKey';
  }

  void _ensureCalendarSearch({
    required String key,
    required TaskStoreState store,
    required OrganizerStoreState organizer,
    required List<Task> rangeTasks,
    required List<ExternalEvent> events,
    required ({DateTime start, DateTime end}) range,
    required String query,
    required Map<String, String> tagNames,
  }) {
    _activeSearchKey = key;
    if (_searchResultKey == key) {
      _cancelCalendarSearchTimer();
      return;
    }
    if (_scheduledSearchKey == key && _searchTimer != null) return;
    _cancelCalendarSearchTimer();
    _scheduledSearchKey = key;
    final allLists = _searchAllLists;
    _searchTimer = Timer(const Duration(milliseconds: 130), () {
      if (!mounted || _activeSearchKey != key) return;
      final result = _computeCalendarSearch(
        store: store,
        organizer: organizer,
        rangeTasks: rangeTasks,
        events: events,
        range: range,
        query: query,
        tagNames: tagNames,
        allLists: allLists,
      );
      if (!mounted || _activeSearchKey != key) return;
      _updateState(() {
        _searchResult = result;
        _searchResultKey = key;
        _scheduledSearchKey = null;
        _searchTimer = null;
      });
    });
  }

  Widget _buildCalendarSearchLoading(BuildContext context) {
    final palette = QhPalette.of(context);
    return Align(
      alignment: Alignment.topLeft,
      child: Padding(
        padding: const EdgeInsets.all(QhSpacing.md),
        child: Text(
          '正在查找…',
          key: const ValueKey('calendar-search-loading'),
          style: Theme.of(
            context,
          ).textTheme.bodyMedium?.copyWith(color: palette.mutedStrong),
        ),
      ),
    );
  }

  bool _matchesQuery(Task task, String query, Map<String, String> tagNames) {
    final normalized = query.toLowerCase();
    return task.title.toLowerCase().contains(normalized) ||
        taskNoteText(task.note).toLowerCase().contains(normalized) ||
        task.url.toLowerCase().contains(normalized) ||
        task.checklistItems.any(
          (item) => item.title.toLowerCase().contains(normalized),
        ) ||
        task.labels.any((label) {
          final name = tagNames[label] ?? label;
          return name.toLowerCase().contains(
            normalized.startsWith('#') ? normalized.substring(1) : normalized,
          );
        });
  }

  bool _externalEventMatchesRange(
    ExternalEvent event,
    DateTime rangeStart,
    DateTime rangeEnd,
  ) {
    final start = dateOnly(event.startDate);
    final rawEnd = dateOnly(event.endDate);
    final end = rawEnd.isBefore(start) ? start : rawEnd;
    return !end.isBefore(rangeStart) && !start.isAfter(rangeEnd);
  }

  bool _matchesExternalEventQuery(ExternalEvent event, String query) {
    final normalized = query.toLowerCase();
    final title = event.title.trim().isEmpty ? '未命名日程' : event.title;
    return title.toLowerCase().contains(normalized) ||
        event.location.toLowerCase().contains(normalized) ||
        event.description.toLowerCase().contains(normalized) ||
        event.url.toLowerCase().contains(normalized) ||
        event.sourceName.toLowerCase().contains(normalized);
  }

  _CalendarSearchResult _computeCalendarSearch({
    required TaskStoreState store,
    required OrganizerStoreState organizer,
    required List<Task> rangeTasks,
    required List<ExternalEvent> events,
    required ({DateTime start, DateTime end}) range,
    required String query,
    required Map<String, String> tagNames,
    required bool allLists,
  }) {
    final pool = allLists
        ? store.tasks
              .where((task) => !task.deleted && !task.purged)
              .toList(growable: false)
        : rangeTasks;
    final results =
        pool
            .where((task) => _matchesQuery(task, query, tagNames))
            .toList(growable: false)
          ..sort((left, right) {
            final leftDate = left.dueDate ?? left.endDate;
            final rightDate = right.dueDate ?? right.endDate;
            if (leftDate == null && rightDate == null) {
              return left.title.compareTo(right.title);
            }
            if (leftDate == null) return 1;
            if (rightDate == null) return -1;
            final date = leftDate.compareTo(rightDate);
            return date != 0 ? date : left.title.compareTo(right.title);
          });
    final normalized = query.toLowerCase();
    final tagQuery = normalized.startsWith('#')
        ? normalized.substring(1)
        : normalized;
    final projects = allLists
        ? [...store.projects, ...store.archivedProjects]
              .where(
                (project) => store
                    .project(project.id)
                    .name
                    .toLowerCase()
                    .contains(normalized),
              )
              .toList(growable: false)
        : const <TaskProject>[];
    final tags = allLists && tagQuery.isNotEmpty
        ? organizer.tags
              .where(
                (tag) =>
                    !tag.deleted && tag.name.toLowerCase().contains(tagQuery),
              )
              .toList(growable: false)
        : const <TaskTag>[];
    final rangeStart = dateOnly(range.start);
    final rangeEnd = dateOnly(range.end);
    final matchingEvents = allLists
        ? const <ExternalEvent>[]
        : ([
            for (final event in events)
              if (_externalEventMatchesRange(event, rangeStart, rangeEnd) &&
                  _matchesExternalEventQuery(event, query))
                event,
          ]..sort((left, right) {
            final leftDate = dateOnly(left.startDate);
            final rightDate = dateOnly(right.startDate);
            final date = leftDate.compareTo(rightDate);
            if (date != 0) return date;
            final time = (left.startTimeMinutes ?? 1440).compareTo(
              right.startTimeMinutes ?? 1440,
            );
            if (time != 0) return time;
            return left.title.compareTo(right.title);
          }));
    return _CalendarSearchResult(
      tasks: results,
      projects: projects,
      tags: tags,
      events: matchingEvents,
    );
  }

  Widget _buildSearchResults(
    BuildContext context, {
    required TaskStoreState store,
    required _CalendarSearchResult data,
  }) {
    final results = data.tasks;
    final projects = data.projects;
    final tags = data.tags;
    final events = data.events;
    if (results.isEmpty && projects.isEmpty && tags.isEmpty && events.isEmpty) {
      return const QhEmptyState(
        icon: Symbols.search_off_rounded,
        title: '没有找到结果',
        message: '换个关键词再试试',
      );
    }
    final palette = QhPalette.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        QhSpacing.md,
        QhSpacing.xs,
        QhSpacing.md,
        112,
      ),
      children: [
        if (results.isNotEmpty) ...[
          QhGroupHeading(
            title: '任务',
            count: results.length,
            dotColor: palette.primary,
          ),
          QhSectionCard(
            showDividers: true,
            children: [
              for (final task in results)
                ListTile(
                  title: Text(
                    task.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    store.project(task.projectId).name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  onTap: () => showTaskEntry(context, task),
                ),
            ],
          ),
          const SizedBox(height: QhSpacing.sm),
        ],
        if (events.isNotEmpty) ...[
          QhGroupHeading(
            title: '外部日程',
            count: events.length,
            dotColor: palette.primary,
          ),
          QhSectionCard(
            showDividers: true,
            children: [
              for (final event in events)
                ListTile(
                  leading: Icon(
                    Symbols.calendar_month_rounded,
                    color: colorFromHex(event.color, fallback: palette.violet),
                  ),
                  title: Text(
                    event.title.trim().isEmpty ? '未命名日程' : event.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    '${event.calendarName} · 只读外部日程',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  onTap: () => showExternalEventDetail(context, event),
                ),
            ],
          ),
          const SizedBox(height: QhSpacing.sm),
        ],
        if (projects.isNotEmpty) ...[
          QhGroupHeading(
            title: '清单',
            count: projects.length,
            dotColor: palette.primary,
          ),
          QhSectionCard(
            showDividers: true,
            children: [
              for (final project in projects)
                ListTile(
                  leading: const Icon(Symbols.folder_open_rounded),
                  title: Text(store.project(project.id).name),
                  subtitle: project.archived ? const Text('已归档') : null,
                  onTap: () => _openSearchProject(project),
                ),
            ],
          ),
          const SizedBox(height: QhSpacing.sm),
        ],
        if (tags.isNotEmpty) ...[
          QhGroupHeading(
            title: '标签',
            count: tags.length,
            dotColor: palette.primary,
          ),
          QhSectionCard(
            showDividers: true,
            children: [
              for (final tag in tags)
                ListTile(
                  leading: const Icon(Symbols.label_rounded),
                  title: Text('#${tag.name}'),
                  subtitle: Text(store.project(tag.projectId).name),
                  onTap: () => _openSearchTag(tag),
                ),
            ],
          ),
        ],
      ],
    );
  }

  void _openSearchProject(TaskProject project) {
    _resetCalendarSearch();
    _closeSearch();
    ref
        .read(taskLocationProvider.notifier)
        .select(
          project.id == 'inbox'
              ? const TaskLocation.inbox()
              : TaskLocation.project(project.id),
        );
    ref.read(mainTabProvider.notifier).select(MainTab.tasks);
  }

  void _openSearchTag(TaskTag tag) {
    _resetCalendarSearch();
    _closeSearch();
    ref
        .read(taskTagFilterRequestProvider.notifier)
        .request(tag.projectId, tag.id);
    ref.read(mainTabProvider.notifier).select(MainTab.tasks);
  }
}

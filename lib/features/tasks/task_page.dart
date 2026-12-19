// Task list page for today, inbox, upcoming, all tasks, lists, categories/filters.
// Uses domain projections for overdue and recurrence rules, persists sort and
// filter state, and keeps search/drawer back priority aligned with Android.
import 'dart:convert';

import 'package:qinghui_tasks/design/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../app/app_preferences.dart';
import '../../application/navigation_controller.dart';
import '../../application/organizer_controller.dart';
import '../../application/task_controller.dart';
import '../../design/generated/qh_tokens.dart';
import '../../design/qh_appearance.dart';
import '../../design/qh_components.dart';
import '../../design/qh_theme.dart';
import '../../domain/models/organizer.dart';
import '../../domain/models/task.dart';
import '../../domain/services/day_plan.dart';
import '../../domain/services/local_date.dart';
import '../../domain/services/manual_sort.dart';
import '../../domain/services/recurrence.dart';
import '../../domain/services/task_day_logic.dart';
import '../../domain/services/task_filter.dart';
import '../../domain/services/task_ordering.dart';
import '../templates/list_templates_page.dart';
import 'project_board.dart';
import 'task_editor_sheet.dart';
import 'task_row.dart';

enum _TaskSort { date, priority, created, title, manual }

class TaskPage extends ConsumerStatefulWidget {
  const TaskPage({super.key});

  @override
  ConsumerState<TaskPage> createState() => _TaskPageState();
}

class _TaskPageState extends ConsumerState<TaskPage> {
  static const _inboxCriteriaKey = 'tasks.inbox_criteria';
  static const _listCriteriaKey = 'tasks.list_criteria';

  bool _searchOpen = false;
  final _searchController = TextEditingController();
  String _query = '';
  bool _searchAllLists = true;
  _TaskSort _sort = _TaskSort.date;
  bool _completedExpanded = false;
  bool _projectBoard = false;
  TaskFilterCriteria _inboxCriteria = const TaskFilterCriteria();
  TaskFilterCriteria _listCriteria = const TaskFilterCriteria();
  TaskLocation? _lastLocation;

  @override
  void initState() {
    super.initState();
    final preferences = ref.read(sharedPreferencesProvider);
    final saved = preferences.getString('tasks.sort_mode');
    _sort = _TaskSort.values.firstWhere(
      (item) => item.name == saved,
      orElse: () => _TaskSort.date,
    );
    _inboxCriteria = _readCriteria(preferences.getString(_inboxCriteriaKey));
    _listCriteria = _readCriteria(preferences.getString(_listCriteriaKey));
  }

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
      _inboxCriteriaKey,
      jsonEncode(_inboxCriteria.toJson()),
    );
    preferences.setString(_listCriteriaKey, jsonEncode(_listCriteria.toJson()));
  }

  bool _sameCriteria(TaskFilterCriteria left, TaskFilterCriteria right) {
    return jsonEncode(left.toJson()) == jsonEncode(right.toJson());
  }

  TaskFilterCriteria _sanitizeCriteria(
    TaskFilterCriteria value,
    TaskStoreState store,
    OrganizerStoreState organizer,
  ) {
    final projects = {
      for (final project in [...store.projects, ...store.archivedProjects])
        project.id,
    };
    final categories = {for (final category in store.categories) category.id};
    final tags = {
      for (final tag in organizer.tags)
        if (!tag.deleted) tag.id,
    };
    final projectId =
        value.projectId == TaskFilterCriteria.all ||
            projects.contains(value.projectId)
        ? value.projectId
        : TaskFilterCriteria.all;
    final categoryId =
        value.categoryId == TaskFilterCriteria.all ||
            categories.contains(value.categoryId)
        ? value.categoryId
        : TaskFilterCriteria.all;
    final tagId =
        value.tagId == TaskFilterCriteria.all || tags.contains(value.tagId)
        ? value.tagId
        : TaskFilterCriteria.all;
    return TaskFilterCriteria(
      projectId: projectId,
      categoryId: categoryId,
      tagId: tagId,
      priority: value.priority,
      dateScope: value.dateScope,
      includeCompleted: value.includeCompleted,
    );
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _openSearch() {
    if (!mounted) return;
    ref.read(searchOverlayActiveProvider.notifier).setActive(true);
    setState(() => _searchOpen = true);
  }

  void _closeSearch() {
    _searchController.clear();
    ref.read(searchOverlayActiveProvider.notifier).setActive(false);
    setState(() {
      _searchOpen = false;
      _query = '';
      _searchAllLists = true;
    });
  }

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

  @override
  Widget build(BuildContext context) {
    ref.listen(taskSearchRequestProvider, (_, _) => _openSearch());
    ref.listen(searchCloseRequestProvider, (_, _) {
      if (_searchOpen) _closeSearch();
    });
    ref.listen(searchOriginRestoreRequestProvider, (_, _) {
      _restoreSearchOrigin();
    });
    ref.listen(taskTagFilterRequestProvider, (_, next) {
      if (next != null) _applyTagSearchRequest(next);
    });
    ref.listen(appPreferencesProvider.select((value) => value.completedMode), (
      _,
      next,
    ) {
      if (!mounted) return;
      setState(() {
        _completedExpanded = next == CompletedDisplayMode.show;
      });
    });
    final store = ref.watch(taskControllerProvider);
    final organizer = ref.watch(organizerControllerProvider);
    final location = ref.watch(taskLocationProvider);
    final sanitizedInbox = _sanitizeCriteria(_inboxCriteria, store, organizer);
    final sanitizedList = _sanitizeCriteria(_listCriteria, store, organizer);
    if (!_sameCriteria(sanitizedInbox, _inboxCriteria) ||
        !_sameCriteria(sanitizedList, _listCriteria)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        setState(() {
          _inboxCriteria = sanitizedInbox;
          _listCriteria = sanitizedList;
        });
        _persistCriteria();
      });
    }
    final selection = ref.watch(taskSelectionProvider);
    final preferences = ref.watch(appPreferencesProvider);
    final today = dateOnly(DateTime.now());
    if (_lastLocation != location) {
      _lastLocation = location;
      _projectBoard = false;
      if (selection.selecting) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) ref.read(taskSelectionProvider.notifier).exit();
        });
      }
    }
    final plannedTasks = location.view == TaskView.today
        ? resolveDayPlanTasks(
            items: organizer.dayPlanFor(today),
            tasks: store.tasks,
            date: today,
          )
        : const <Task>[];
    final tagNames = {for (final tag in organizer.tags) tag.id: tag.name};
    final activeFilter = location.view == TaskView.filter
        ? organizer.filters
              .where((filter) => filter.id == location.filterId)
              .firstOrNull
        : null;
    final locationValid = switch (location.view) {
      TaskView.project => store.projects.any(
        (project) => project.id == (location.projectId ?? 'inbox'),
      ),
      TaskView.category => store.categories.any(
        (category) => category.id == (location.categoryId ?? 'life'),
      ),
      TaskView.filter => activeFilter != null,
      _ => true,
    };
    if (!locationValid) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final current = ref.read(taskLocationProvider);
        if (current == location) {
          ref
              .read(taskLocationProvider.notifier)
              .select(const TaskLocation.today());
        }
      });
    }
    final base = _viewTasks(
      store: store,
      organizer: organizer,
      location: location,
      today: today,
      plannedTasks: plannedTasks,
      tagNames: tagNames,
      activeFilter: activeFilter,
    );
    final title = switch (location.view) {
      TaskView.today => '今天',
      TaskView.inbox => '收集箱',
      TaskView.upcoming => '未来 7 天',
      TaskView.all => '所有任务',
      TaskView.project => store.project(location.projectId ?? 'inbox').name,
      TaskView.category => store.category(location.categoryId ?? 'life').name,
      TaskView.filter => activeFilter?.name ?? '筛选器',
    };
    final query = _query.trim();
    final blankSearch = _searchOpen && _searchAllLists && query.isEmpty;
    final manualAllowed = _manualSortAllowed(location) && !selection.selecting;
    final effectiveSort = _sort == _TaskSort.manual && !manualAllowed
        ? _TaskSort.date
        : _sort;
    List<Task> scoped = const [];
    if (!blankSearch) {
      if (query.isNotEmpty) {
        final searchPool = _searchAllLists
            ? _allSearchableTasks(store, plannedTasks)
            : base;
        scoped = _sortTasks(
          searchPool.where(
            (task) => _matchesQuery(task, query, organizer, tagNames),
          ),
          sort: effectiveSort,
          location: location,
          today: today,
          planOrder: {
            for (var index = 0; index < plannedTasks.length; index++)
              _taskKey(plannedTasks[index]): index,
          },
          manualAllowed: false,
        );
      } else {
        scoped = _sortTasks(
          base,
          sort: effectiveSort,
          location: location,
          today: today,
          planOrder: {
            for (var index = 0; index < plannedTasks.length; index++)
              _taskKey(plannedTasks[index]): index,
          },
          manualAllowed: manualAllowed && effectiveSort == _TaskSort.manual,
        );
      }
    }
    final completed = scoped
        .where((task) => task.completed)
        .toList(growable: false);
    final open = scoped.where((task) => task.isOpen).toList(growable: false);
    final overdue = location.view == TaskView.today && query.isEmpty
        ? open
              .where((task) => TaskDayLogic.isOverdue(task, today))
              .toList(growable: false)
        : const <Task>[];
    final overdueKeys = overdue.map(_taskKey).toSet();
    final currentOpen = location.view == TaskView.today && query.isEmpty
        ? open
              .where((task) => !overdueKeys.contains(_taskKey(task)))
              .toList(growable: false)
        : open;
    final showCompleted =
        preferences.completedMode != CompletedDisplayMode.hide;
    final completedExpanded =
        preferences.completedMode == CompletedDisplayMode.show ||
        _completedExpanded;
    final pendingCount = (location.view == TaskView.today && query.isEmpty
        ? currentOpen.length + overdue.length
        : open.length);
    final isProjectView =
        location.view == TaskView.project &&
        (location.projectId ?? 'inbox') != 'inbox';
    final boardMode = isProjectView && _projectBoard && query.isEmpty;
    final rawCriteria = location.view == TaskView.inbox
        ? _criteria(_inboxCriteria, projectId: 'inbox')
        : _listCriteria;
    final ignoreProject =
        location.view == TaskView.inbox ||
        location.view == TaskView.project ||
        location.view == TaskView.category;
    final ignoreCategory = location.view == TaskView.category;
    final inboxFilterActive =
        location.view == TaskView.inbox &&
        !_criteriaIsDefault(rawCriteria, ignoreProject: true);
    final listFilterActive =
        location.view != TaskView.filter &&
        location.view != TaskView.inbox &&
        !_criteriaIsDefault(
          rawCriteria,
          ignoreProject: ignoreProject,
          ignoreCategory: ignoreCategory,
        );
    final filterActive = location.view == TaskView.filter
        ? activeFilter != null
        : location.view == TaskView.inbox
        ? inboxFilterActive
        : listFilterActive;
    final filterSummary = location.view == TaskView.inbox
        ? _criteriaSummary(rawCriteria, store, organizer, ignoreProject: true)
        : _criteriaSummary(
            rawCriteria,
            store,
            organizer,
            ignoreProject: ignoreProject,
            ignoreCategory: ignoreCategory,
          );
    final normalizedQuery = query.toLowerCase();
    final tagQuery = normalizedQuery.startsWith('#')
        ? normalizedQuery.substring(1)
        : normalizedQuery;
    final projectResults = _searchAllLists && normalizedQuery.isNotEmpty
        ? [...store.projects, ...store.archivedProjects]
              .where(
                (project) => store
                    .project(project.id)
                    .name
                    .toLowerCase()
                    .contains(normalizedQuery),
              )
              .toList(growable: false)
        : const <TaskProject>[];
    final tagResults =
        _searchAllLists && normalizedQuery.isNotEmpty && tagQuery.isNotEmpty
        ? organizer.tags
              .where(
                (tag) =>
                    !tag.deleted && tag.name.toLowerCase().contains(tagQuery),
              )
              .toList(growable: false)
        : const <TaskTag>[];
    Widget? headerFooter;
    if (!selection.selecting) {
      final footerChildren = <Widget>[];
      if (location.view == TaskView.today && !_searchOpen && query.isEmpty) {
        footerChildren.add(
          _TodaySummaryRow(
            dateLabel: todayDisplayLabel(today),
            pendingCount: pendingCount,
            onPlan: () => context.push('/day-plan'),
          ),
        );
      }
      if (location.view == TaskView.inbox && !_searchOpen) {
        footerChildren.add(
          _InboxFilterRail(
            summary: filterSummary,
            active: inboxFilterActive,
            onTap: () => _openFilterSheet(
              context,
              location: location,
              activeFilter: activeFilter,
              store: store,
              organizer: organizer,
            ),
          ),
        );
      }
      if (_searchOpen) {
        footerChildren.add(
          QhSearchScopeLayout(
            searchField: Padding(
              padding: const EdgeInsets.fromLTRB(
                QhSpacing.md,
                QhSpacing.xs,
                QhSpacing.md,
                QhSpacing.xs,
              ),
              child: TextField(
                key: const ValueKey('task-search-input'),
                controller: _searchController,
                autofocus: true,
                textInputAction: TextInputAction.search,
                style: Theme.of(context).textTheme.bodyLarge,
                decoration: InputDecoration(
                  hintText: _searchAllLists ? '任务、清单或标签' : '搜索当前范围',
                  prefixIcon: const Icon(Symbols.search_rounded),
                  suffixIcon: _query.isEmpty
                      ? null
                      : IconButton(
                          tooltip: '清空搜索',
                          onPressed: () {
                            _searchController.clear();
                            setState(() => _query = '');
                          },
                          icon: const Icon(Symbols.close_rounded),
                        ),
                ),
                onChanged: (value) => setState(() => _query = value),
              ),
            ),
            allLists: _searchAllLists,
            onChanged: (value) => setState(() => _searchAllLists = value),
          ),
        );
      }
      if (footerChildren.isNotEmpty) {
        headerFooter = Column(
          mainAxisSize: MainAxisSize.min,
          children: footerChildren,
        );
      }
    }

    return Column(
      children: [
        QhPageHeader(
          page: _searchOpen
              ? 'search'
              : switch (location.view) {
                  TaskView.today => 'today',
                  TaskView.inbox => 'inbox',
                  TaskView.upcoming => 'upcoming',
                  _ => 'work',
                },
          title: selection.selecting
              ? '已选 ${selection.selectedKeys.length} 项'
              : title,
          leading: IconButton(
            tooltip: selection.selecting ? '退出多选' : '打开清单导航',
            onPressed: selection.selecting
                ? () => ref.read(taskSelectionProvider.notifier).exit()
                : () => Scaffold.of(context).openDrawer(),
            icon: Icon(
              selection.selecting
                  ? Symbols.close_rounded
                  : Symbols.menu_rounded,
            ),
          ),
          actions: selection.selecting
              ? const []
              : [
                  IconButton(
                    tooltip: _searchOpen ? '关闭搜索' : '搜索任务',
                    onPressed: _searchOpen ? _closeSearch : _openSearch,
                    icon: Icon(
                      _searchOpen
                          ? Symbols.close_rounded
                          : Symbols.search_rounded,
                    ),
                  ),
                  _TaskOverflowMenu(
                    location: location,
                    activeFilter: activeFilter,
                    filterSummary: filterSummary,
                    sort: effectiveSort,
                    searchOpen: _searchOpen,
                    onStartSelection: scoped.isNotEmpty
                        ? () {
                            if (_searchOpen) _closeSearch();
                            ref.read(taskSelectionProvider.notifier).start();
                          }
                        : null,
                    onWeeklyReview: () => context.push('/weekly-review'),
                    onFilter:
                        location.view == TaskView.today ||
                            location.view == TaskView.upcoming
                        ? null
                        : () => _openFilterSheet(
                            context,
                            location: location,
                            activeFilter: activeFilter,
                            store: store,
                            organizer: organizer,
                          ),
                    onTemplates:
                        location.view == TaskView.inbox ||
                            location.view == TaskView.today ||
                            location.view == TaskView.upcoming
                        ? null
                        : () => context.push('/templates'),
                    onSaveTemplate:
                        location.view == TaskView.project &&
                            (location.projectId ?? 'inbox') != 'inbox'
                        ? () => showSaveProjectTemplateDialog(
                            context,
                            ref,
                            location.projectId!,
                          )
                        : null,
                    onSort: () => _showSortDialog(
                      context,
                      manualAllowed: manualAllowed,
                      selected: effectiveSort,
                    ),
                  ),
                ],
          footer: headerFooter,
        ),
        if (isProjectView && !_searchOpen && !selection.selecting)
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: QhSpacing.md,
              vertical: QhSpacing.xs,
            ),
            child: Align(
              alignment: Alignment.centerLeft,
              child: QhSegmented(
                labels: const ['列表', '看板'],
                selectedIndex: _projectBoard ? 1 : 0,
                onSelect: (index) {
                  setState(() => _projectBoard = index == 1);
                },
              ),
            ),
          ),
        Expanded(
          child: blankSearch && !selection.selecting
              ? ColoredBox(
                  color: QhPalette.of(context).canvas,
                  child: const SizedBox.expand(),
                )
              : boardMode && !selection.selecting
              ? ProjectBoard(
                  projectId: location.projectId!,
                  tasks: [...open, ...completed],
                  store: store,
                  today: today,
                  onOpen: _openTask,
                )
              : _buildBody(
                  context: context,
                  store: store,
                  organizer: organizer,
                  location: location,
                  today: today,
                  base: base,
                  open: open,
                  currentOpen: currentOpen,
                  overdue: overdue,
                  completed: completed,
                  query: query,
                  showCompleted: showCompleted,
                  completedExpanded: completedExpanded,
                  filterActive: filterActive,
                  filterTitle: activeFilter?.name,
                  manualAllowed:
                      manualAllowed &&
                      effectiveSort == _TaskSort.manual &&
                      query.isEmpty,
                  selecting: selection.selecting,
                  selectedKeys: selection.selectedKeys,
                  onToggleSelection: (task) =>
                      ref.read(taskSelectionProvider.notifier).toggle(task),
                  projectResults: projectResults,
                  tagResults: tagResults,
                  onOpenProjectResult: _openProjectSearchResult,
                  onOpenTagResult: _openTagSearchResult,
                  tagNames: tagNames,
                  onReorder: (orderedIds) {
                    ref
                        .read(taskControllerProvider.notifier)
                        .reorderTaskGroup(orderedIds);
                  },
                  onMoveRelative: (task, target, before) {
                    ref
                        .read(taskControllerProvider.notifier)
                        .moveTaskRelative(task.id, target.id, before: before);
                  },
                ),
        ),
      ],
    );
  }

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
        task.note.toLowerCase().contains(normalized) ||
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
  }) {
    final tasks = input.toList(growable: true);
    if (manualAllowed) {
      return tasksInManualOrder(tasks);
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

  Widget _buildBody({
    required BuildContext context,
    required TaskStoreState store,
    required OrganizerStoreState organizer,
    required TaskLocation location,
    required DateTime today,
    required List<Task> base,
    required List<Task> open,
    required List<Task> currentOpen,
    required List<Task> overdue,
    required List<Task> completed,
    required String query,
    required bool showCompleted,
    required bool completedExpanded,
    required bool filterActive,
    required String? filterTitle,
    required bool manualAllowed,
    required bool selecting,
    required Set<String> selectedKeys,
    required ValueChanged<Task> onToggleSelection,
    required List<TaskProject> projectResults,
    required List<TaskTag> tagResults,
    required ValueChanged<TaskProject> onOpenProjectResult,
    required ValueChanged<TaskTag> onOpenTagResult,
    required Map<String, String> tagNames,
    required ValueChanged<List<String>> onReorder,
    required void Function(Task task, Task target, bool before) onMoveRelative,
  }) {
    final palette = QhPalette.of(context);
    final completedVisible = showCompleted && completed.isNotEmpty;
    if (open.isEmpty &&
        !completedVisible &&
        projectResults.isEmpty &&
        tagResults.isEmpty) {
      final completedHidden =
          completed.isNotEmpty &&
          ref.read(appPreferencesProvider).completedMode ==
              CompletedDisplayMode.hide;
      final (title, message, icon) = query.isNotEmpty
          ? ('没有找到匹配任务', '换个关键词再试试', Symbols.search_off_rounded)
          : completedHidden
          ? ('待办都完成了', '可在已完成任务中查看', Symbols.task_alt_rounded)
          : filterActive
          ? ('这里暂时没有待办', '点「＋」记一件事，或换个筛选条件看看。', Symbols.tune_rounded)
          : switch (location.view) {
              TaskView.today => ('今天没有安排', '', Symbols.today_rounded),
              TaskView.upcoming => ('未来没有待办', '', Symbols.event_note_rounded),
              TaskView.inbox => ('收集箱是空的', '', Symbols.inbox_rounded),
              TaskView.project => ('这份清单还没有任务', '', Symbols.tune_rounded),
              TaskView.category => ('这个分类还没有任务', '', Symbols.tune_rounded),
              _ => ('这里还没有任务', '', Symbols.tune_rounded),
            };
      return QhEmptyState(icon: icon, title: title, message: message);
    }
    final children = <Widget>[];
    void addGroup({
      required String title,
      required List<Task> tasks,
      required Color dotColor,
      String? groupDate,
      String? actionLabel,
      VoidCallback? onAction,
      String? emptyText,
      VoidCallback? onToggleCompleted,
      bool? completedExpanded,
      int? count,
      bool reorderable = false,
      bool headerInCard = true,
    }) {
      children.add(
        Padding(
          padding: const EdgeInsets.only(bottom: QhSpacing.xs),
          child: _TaskGroupSection(
            title: title,
            dotColor: dotColor,
            tasks: tasks,
            emptyText: emptyText,
            actionLabel: actionLabel,
            onAction: onAction,
            expanded: completedExpanded,
            onToggleExpanded: onToggleCompleted,
            count: count,
            headerInCard: headerInCard,
            store: store,
            organizer: organizer,
            today: today,
            groupDate: groupDate,
            tagNames: tagNames,
            onOpen: _openTask,
            onToggle: _toggleTask,
            onLongPress: _showTaskActions,
            onSkipTask: _skipOccurrenceFromRow,
            selecting: selecting,
            selectedKeys: selectedKeys,
            onToggleSelection: onToggleSelection,
            onReorder: reorderable ? onReorder : null,
            onMoveRelative: reorderable ? onMoveRelative : null,
          ),
        ),
      );
    }

    if (query.isNotEmpty) {
      if (open.isNotEmpty) {
        addGroup(
          title: '任务',
          tasks: open,
          dotColor: palette.primary,
          reorderable: false,
        );
      }
      if (projectResults.isNotEmpty) {
        children.add(
          _SearchOrganizationGroup(
            title: '清单',
            children: [
              for (final project in projectResults)
                _SearchOrganizationRow(
                  title: store.project(project.id).name,
                  subtitle: project.archived ? '已归档' : '',
                  icon: Symbols.folder_open_rounded,
                  onTap: () => onOpenProjectResult(project),
                ),
            ],
          ),
        );
      }
      if (tagResults.isNotEmpty) {
        children.add(
          _SearchOrganizationGroup(
            title: '标签',
            children: [
              for (final tag in tagResults)
                _SearchOrganizationRow(
                  title: '#${tag.name}',
                  subtitle: store.project(tag.projectId).name,
                  icon: Symbols.label_rounded,
                  onTap: () => onOpenTagResult(tag),
                ),
            ],
          ),
        );
      }
    } else {
      switch (location.view) {
        case TaskView.today:
          if (overdue.isNotEmpty) {
            addGroup(
              title: '已过期',
              tasks: overdue,
              dotColor: palette.highRed,
              actionLabel: selecting ? null : '顺延',
              onAction: selecting
                  ? null
                  : () => _moveOverdueToToday(overdue, today),
            );
          }
          if (currentOpen.isNotEmpty ||
              overdue.isNotEmpty ||
              completedVisible) {
            addGroup(
              title: '今天',
              tasks: currentOpen,
              dotColor: palette.primary,
              groupDate: isoDate(today),
              emptyText: '这一天没有安排',
            );
          }
        case TaskView.upcoming:
          final tomorrow = addCalendarDays(today, 1);
          final tomorrowRows = open
              .where(
                (task) =>
                    task.dueDate != null && dateOnly(task.dueDate!) == tomorrow,
              )
              .toList(growable: false);
          final weekend = open
              .where(
                (task) =>
                    task.dueDate != null &&
                    dateOnly(task.dueDate!) != tomorrow &&
                    dateOnly(task.dueDate!).weekday >= 6,
              )
              .toList(growable: false);
          final other = open
              .where(
                (task) =>
                    task.dueDate == null ||
                    (dateOnly(task.dueDate!) != tomorrow &&
                        dateOnly(task.dueDate!).weekday < 6),
              )
              .toList(growable: false);
          if (tomorrowRows.isNotEmpty) {
            addGroup(
              title: calendarAgendaDateLabel(tomorrow, today),
              tasks: tomorrowRows,
              dotColor: palette.primary,
            );
          }
          if (weekend.isNotEmpty) {
            addGroup(title: '周末', tasks: weekend, dotColor: palette.primary);
          }
          if (other.isNotEmpty) {
            addGroup(title: '未来 7 天', tasks: other, dotColor: palette.primary);
          }
        case TaskView.inbox:
          if (open.isNotEmpty) {
            addGroup(
              title: '收集箱',
              tasks: open,
              dotColor: palette.primary,
              reorderable: manualAllowed,
            );
          }
        case TaskView.all:
        case TaskView.project:
        case TaskView.category:
        case TaskView.filter:
          if (manualAllowed) {
            addGroup(
              title: _workspaceSectionTitle(
                location,
                store,
                activeFilterName: filterTitle,
              ),
              tasks: open,
              dotColor: palette.primary,
              reorderable: true,
            );
          } else {
            final todayRows = open
                .where(
                  (task) =>
                      task.dueDate != null && dateOnly(task.dueDate!) == today,
                )
                .toList(growable: false);
            final todayKeys = todayRows.map(_taskKey).toSet();
            final later = open
                .where((task) => !todayKeys.contains(_taskKey(task)))
                .toList(growable: false);
            if (todayRows.isNotEmpty) {
              addGroup(
                title: '今天',
                tasks: todayRows,
                dotColor: palette.primary,
              );
            }
            if (later.isNotEmpty) {
              addGroup(title: '稍后', tasks: later, dotColor: palette.primary);
            }
          }
      }
    }
    if (completedVisible) {
      final collapsible =
          ref.read(appPreferencesProvider).completedMode ==
          CompletedDisplayMode.collapse;
      addGroup(
        title: '已完成',
        tasks: completedExpanded ? completed : const [],
        count: completed.length,
        dotColor: palette.green,
        completedExpanded: collapsible ? completedExpanded : null,
        headerInCard: true,
        onToggleCompleted: collapsible
            ? () => setState(() => _completedExpanded = !_completedExpanded)
            : null,
      );
    }
    return ListView(
      key: PageStorageKey(
        'task-list-${location.view.name}-${location.projectId ?? ''}-${location.categoryId ?? ''}-${location.filterId ?? ''}',
      ),
      padding: const EdgeInsets.only(top: QhSpacing.xs, bottom: 112),
      children: children,
    );
  }

  String _workspaceSectionTitle(
    TaskLocation location,
    TaskStoreState store, {
    String? activeFilterName,
  }) {
    return switch (location.view) {
      TaskView.inbox => '收集箱',
      TaskView.project => store.project(location.projectId ?? 'inbox').name,
      TaskView.category => store.category(location.categoryId ?? 'life').name,
      TaskView.filter => activeFilterName ?? '筛选结果',
      _ => '所有任务',
    };
  }

  String _kanbanLabel(OrganizerStoreState organizer, Task task) {
    if (task.kanbanColumnId.isEmpty) return '';
    final columns = organizer.columnsFor(task.projectId);
    final column = columns
        .where((item) => item.id == task.kanbanColumnId)
        .firstOrNull;
    return column?.name ??
        switch (task.kanbanColumnId) {
          'doing' => '进行中',
          'short_term' => '短期',
          'long_term' => '长期',
          'completed' => '已完成',
          'abandoned' => '放弃',
          _ => '自定义列 · ${task.kanbanColumnId}',
        };
  }

  void _openTask(Task task) {
    showTaskEntry(context, task);
  }

  void _openProjectSearchResult(TaskProject project) {
    final origin = TaskSearchOrigin(
      location: ref.read(taskLocationProvider),
      inboxCriteria: _inboxCriteria,
      listCriteria: _listCriteria,
      query: _query,
      allLists: _searchAllLists,
    );
    _closeSearch();
    setState(() {
      _inboxCriteria = const TaskFilterCriteria();
      _listCriteria = const TaskFilterCriteria();
    });
    _persistCriteria();
    ref
        .read(taskLocationProvider.notifier)
        .select(
          project.id == 'inbox'
              ? const TaskLocation.inbox()
              : TaskLocation.project(project.id),
        );
    ref.read(taskSearchOriginProvider.notifier).setOrigin(origin);
  }

  void _openTagSearchResult(TaskTag tag) {
    final origin = TaskSearchOrigin(
      location: ref.read(taskLocationProvider),
      inboxCriteria: _inboxCriteria,
      listCriteria: _listCriteria,
      query: _query,
      allLists: _searchAllLists,
    );
    _closeSearch();
    setState(() {
      _listCriteria = TaskFilterCriteria(
        projectId: tag.projectId,
        tagId: tag.id,
      );
    });
    _persistCriteria();
    ref
        .read(taskLocationProvider.notifier)
        .select(
          tag.projectId == 'inbox'
              ? const TaskLocation.inbox()
              : TaskLocation.project(tag.projectId),
        );
    ref.read(taskSearchOriginProvider.notifier).setOrigin(origin);
  }

  void _restoreSearchOrigin() {
    if (!mounted) return;
    final origin = ref.read(taskSearchOriginProvider);
    if (origin == null) return;
    ref.read(taskSearchOriginProvider.notifier).clear();
    ref.read(taskLocationProvider.notifier).select(origin.location);
    _searchController.text = origin.query;
    _searchController.selection = TextSelection.collapsed(
      offset: origin.query.length,
    );
    setState(() {
      _inboxCriteria = origin.inboxCriteria;
      _listCriteria = origin.listCriteria;
      _query = origin.query;
      _searchAllLists = origin.allLists;
      _searchOpen = true;
    });
    _persistCriteria();
    ref.read(searchOverlayActiveProvider.notifier).setActive(true);
  }

  void _applyTagSearchRequest(TaskTagFilterRequest request) {
    ref.read(taskTagFilterRequestProvider.notifier).clear();
    if (_searchOpen) _closeSearch();
    setState(() {
      _inboxCriteria = const TaskFilterCriteria();
      _listCriteria = TaskFilterCriteria(
        projectId: request.projectId,
        tagId: request.tagId,
      );
    });
    _persistCriteria();
    ref
        .read(taskLocationProvider.notifier)
        .select(
          request.projectId == 'inbox'
              ? const TaskLocation.inbox()
              : TaskLocation.project(request.projectId),
        );
    ref.read(mainTabProvider.notifier).select(MainTab.tasks);
  }

  void _toggleTask(Task task) {
    final completing = !task.completed;
    if (task.occurrenceDate == null) {
      ref
          .read(taskControllerProvider.notifier)
          .setCompleted(task.id, completing);
    } else {
      ref
          .read(taskControllerProvider.notifier)
          .setOccurrenceCompleted(task.id, task.occurrenceDate!, completing);
    }
    if (completing) {
      showQhMessage(
        ScaffoldMessenger.of(context),
        '已完成“${task.title}”',
        actionLabel: '撤销',
        onAction: () {
          if (task.occurrenceDate == null) {
            ref
                .read(taskControllerProvider.notifier)
                .setCompleted(task.id, false);
          } else {
            ref
                .read(taskControllerProvider.notifier)
                .setOccurrenceCompleted(task.id, task.occurrenceDate!, false);
          }
        },
      );
    }
  }

  void _skipOccurrenceFromRow(Task task) {
    final occurrence = task.occurrenceDate;
    if (occurrence == null) return;
    ref.read(taskControllerProvider.notifier).setOccurrenceOverride(
      task.id,
      occurrence,
      const {'deleted': true},
    );
    showQhMessage(
      ScaffoldMessenger.of(context),
      '已跳过本次',
      actionLabel: '撤销',
      onAction: () {
        ref.read(taskControllerProvider.notifier).setOccurrenceOverride(
          task.id,
          occurrence,
          {'deleted': null},
        );
      },
    );
  }

  void _moveOverdueToToday(List<Task> tasks, DateTime today) {
    if (tasks.isEmpty) return;
    final controller = ref.read(taskControllerProvider.notifier);
    final undo = controller.rescheduleTasksWithUndo(tasks, today);
    showQhMessage(
      ScaffoldMessenger.of(context),
      '已将 ${tasks.length} 项任务顺延到今天',
      actionLabel: '撤销',
      onAction: () => controller.undoTaskSchedule(undo),
    );
  }

  void _deleteTask(Task task) {
    ref.read(taskControllerProvider.notifier).moveToTrash(task.id);
    showQhMessage(
      ScaffoldMessenger.of(context),
      '已删除“${task.title}”',
      actionLabel: '撤销',
      onAction: () {
        ref.read(taskControllerProvider.notifier).restoreFromTrash(task.id);
      },
    );
  }

  void _showTaskActions(Task task) {
    final palette = QhPalette.of(context);
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      showDragHandle: false,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            QhSpacing.sm,
            QhSpacing.xs,
            QhSpacing.sm,
            QhSpacing.sm,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: palette.line,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  QhSpacing.md,
                  QhSpacing.sm,
                  QhSpacing.md,
                  QhSpacing.sm,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      task.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    if (task.occurrenceDate != null || task.repeats)
                      Text(
                        '重复任务',
                        style: Theme.of(context).textTheme.labelMedium
                            ?.copyWith(color: palette.mutedStrong),
                      ),
                  ],
                ),
              ),
              if (!task.completed)
                _QuickActionRow(
                  icon: Symbols.push_pin_rounded,
                  label: task.pinned ? '取消置顶' : '置顶任务',
                  color: palette.primary,
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    ref
                        .read(taskControllerProvider.notifier)
                        .setPinned(task.id, !task.pinned);
                  },
                ),
              _QuickActionRow(
                icon: Symbols.edit_rounded,
                label: '编辑任务',
                color: palette.ink,
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  _openTask(task);
                },
              ),
              if (task.occurrenceDate != null)
                _QuickActionRow(
                  icon: Symbols.skip_next_rounded,
                  label: '跳过本次',
                  color: palette.mutedStrong,
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    final occurrence = task.occurrenceDate!;
                    ref
                        .read(taskControllerProvider.notifier)
                        .setOccurrenceOverride(task.id, occurrence, {
                          'deleted': true,
                        });
                    showQhMessage(
                      ScaffoldMessenger.of(context),
                      '已跳过本次',
                      actionLabel: '撤销',
                      onAction: () {
                        ref
                            .read(taskControllerProvider.notifier)
                            .setOccurrenceOverride(task.id, occurrence, {
                              'deleted': null,
                            });
                      },
                    );
                  },
                ),
              _QuickActionRow(
                icon: Symbols.delete_outline_rounded,
                label: task.occurrenceDate != null || task.repeats
                    ? '删除重复系列'
                    : '删除任务',
                color: palette.highRed,
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  _confirmDeleteTask(task);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _confirmDeleteTask(Task task) async {
    final repeatingSeries = task.occurrenceDate != null || task.repeats;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(repeatingSeries ? '删除重复系列？' : '删除任务？'),
        content: Text(
          repeatingSeries
              ? '这会删除「${task.title}」的整个重复系列，其他日期也不会再出现。'
              : '删除后会从本机列表移除；已同步的任务会在下次同步时从云端清单移除。',
        ),
        actions: qhDialogActions(dialogContext, [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: TextButton.styleFrom(
              foregroundColor: QhPalette.of(context).highRed,
            ),
            child: const Text('删除'),
          ),
        ]),
      ),
    );
    if (confirmed == true && mounted) _deleteTask(task);
  }

  Future<void> _showSortDialog(
    BuildContext context, {
    required bool manualAllowed,
    required _TaskSort selected,
  }) async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('排序方式'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final sort in _TaskSort.values)
              if (manualAllowed || sort != _TaskSort.manual)
                InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () {
                    setState(() => _sort = sort);
                    ref
                        .read(sharedPreferencesProvider)
                        .setString('tasks.sort_mode', sort.name);
                    Navigator.of(dialogContext).pop();
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 12,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            _sortLabel(sort),
                            style: Theme.of(context).textTheme.bodyLarge,
                          ),
                        ),
                        if (sort == selected)
                          Icon(
                            Symbols.check_rounded,
                            size: 18,
                            color: QhPalette.of(context).primary,
                          ),
                      ],
                    ),
                  ),
                ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('完成'),
          ),
        ],
      ),
    );
  }

  Future<void> _openFilterSheet(
    BuildContext context, {
    required TaskLocation location,
    required SavedTaskFilter? activeFilter,
    required TaskStoreState store,
    required OrganizerStoreState organizer,
  }) async {
    final inboxOnly = location.view == TaskView.inbox;
    final initial =
        activeFilter?.criteria ??
        (inboxOnly
            ? _criteria(_inboxCriteria, projectId: 'inbox')
            : _effectiveCriteria(location));
    final result = await showModalBottomSheet<TaskFilterCriteria>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: false,
      isDismissible: false,
      builder: (sheetContext) => _TaskFilterSheet(
        title: activeFilter != null
            ? '编辑筛选器'
            : inboxOnly
            ? '筛选任务'
            : '筛选任务',
        initial: initial,
        inboxOnly: inboxOnly,
        fixedProjectId: location.view == TaskView.project
            ? location.projectId
            : null,
        fixedCategoryId: location.view == TaskView.category
            ? location.categoryId
            : null,
        allowProject:
            location.view == TaskView.all ||
            location.view == TaskView.category ||
            location.view == TaskView.filter,
        store: store,
        organizer: organizer,
      ),
    );
    if (result == null || !mounted) return;
    if (activeFilter != null) {
      ref
          .read(organizerControllerProvider.notifier)
          .saveFilter(
            id: activeFilter.id,
            name: activeFilter.name,
            criteria: result,
          );
      return;
    }
    setState(() {
      if (location.view == TaskView.inbox) {
        _inboxCriteria = result;
      } else {
        _listCriteria = result;
      }
    });
    _persistCriteria();
  }

  String _sortLabel(_TaskSort sort) {
    return switch (sort) {
      _TaskSort.date => '日期',
      _TaskSort.priority => '优先级',
      _TaskSort.created => '创建时间',
      _TaskSort.title => '标题',
      _TaskSort.manual => '手动排序',
    };
  }
}

class _TaskOverflowMenu extends StatelessWidget {
  const _TaskOverflowMenu({
    required this.location,
    required this.activeFilter,
    required this.filterSummary,
    required this.sort,
    required this.searchOpen,
    required this.onStartSelection,
    required this.onWeeklyReview,
    required this.onFilter,
    required this.onTemplates,
    required this.onSaveTemplate,
    required this.onSort,
  });

  final TaskLocation location;
  final SavedTaskFilter? activeFilter;
  final String filterSummary;
  final _TaskSort sort;
  final bool searchOpen;
  final VoidCallback? onStartSelection;
  final VoidCallback onWeeklyReview;
  final VoidCallback? onFilter;
  final VoidCallback? onTemplates;
  final VoidCallback? onSaveTemplate;
  final VoidCallback onSort;

  @override
  Widget build(BuildContext context) {
    return MenuAnchor(
      alignmentOffset: const Offset(0, 4),
      menuChildren: [
        if (location.view == TaskView.today && !searchOpen)
          MenuItemButton(
            onPressed: onWeeklyReview,
            leadingIcon: const Icon(Symbols.calendar_month_rounded, size: 20),
            child: const Text('每周回顾'),
          ),
        if (onFilter != null && !searchOpen) ...[
          const Divider(height: 1),
          MenuItemButton(
            onPressed: onFilter,
            leadingIcon: const Icon(Symbols.filter_alt_rounded, size: 20),
            child: Row(
              children: [
                Text(activeFilter != null ? '编辑筛选器' : '筛选'),
                const SizedBox(width: QhSpacing.sm),
                Text(
                  filterSummary,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: QhPalette.of(context).mutedStrong,
                  ),
                ),
              ],
            ),
          ),
          if (onTemplates != null)
            MenuItemButton(
              onPressed: onTemplates,
              leadingIcon: const Icon(Symbols.folder_open_rounded, size: 20),
              child: const Text('清单模板'),
            ),
          if (onSaveTemplate != null)
            MenuItemButton(
              onPressed: onSaveTemplate,
              leadingIcon: const Icon(Symbols.add_rounded, size: 20),
              child: const Text('保存为模板'),
            ),
        ],
        const Divider(height: 1),
        MenuItemButton(
          onPressed: onStartSelection,
          leadingIcon: const Icon(Symbols.checklist_rounded, size: 20),
          child: const Text('多选任务'),
        ),
        const Divider(height: 1),
        MenuItemButton(
          onPressed: onSort,
          leadingIcon: const Icon(Symbols.sort_rounded, size: 20),
          child: Row(
            children: [
              const Text('排序方式'),
              const SizedBox(width: QhSpacing.sm),
              Text(
                switch (sort) {
                  _TaskSort.date => '日期',
                  _TaskSort.priority => '优先级',
                  _TaskSort.created => '创建时间',
                  _TaskSort.title => '标题',
                  _TaskSort.manual => '手动排序',
                },
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: QhPalette.of(context).mutedStrong,
                ),
              ),
            ],
          ),
        ),
      ],
      builder: (context, controller, _) => IconButton(
        tooltip: '更多操作',
        onPressed: () {
          if (controller.isOpen) {
            controller.close();
          } else {
            controller.open();
          }
        },
        icon: const Icon(Symbols.more_vert_rounded),
      ),
    );
  }
}

class _TodaySummaryRow extends StatelessWidget {
  const _TodaySummaryRow({
    required this.dateLabel,
    required this.pendingCount,
    required this.onPlan,
  });

  final String dateLabel;
  final int pendingCount;
  final VoidCallback onPlan;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(QhSpacing.lg, 0, QhSpacing.xs, 0),
      child: Row(
        children: [
          Expanded(
            child: Wrap(
              spacing: QhSpacing.sm,
              runSpacing: QhSpacing.xxs,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  dateLabel,
                  style: Theme.of(
                    context,
                  ).textTheme.labelLarge?.copyWith(color: palette.mutedStrong),
                ),
                Text(
                  '$pendingCount 项待完成',
                  style: Theme.of(
                    context,
                  ).textTheme.labelMedium?.copyWith(color: palette.muted),
                ),
              ],
            ),
          ),
          TextButton(onPressed: onPlan, child: const Text('安排今天')),
        ],
      ),
    );
  }
}

class _InboxFilterRail extends StatelessWidget {
  const _InboxFilterRail({
    required this.summary,
    required this.active,
    required this.onTap,
  });

  final String summary;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    return SizedBox(
      height: 46,
      child: Align(
        alignment: Alignment.centerLeft,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: QhSpacing.sm),
          child: Material(
            color: active ? palette.primarySoft : palette.canvas,
            borderRadius: BorderRadius.circular(QhRadii.md),
            child: InkWell(
              key: const ValueKey('inbox-filter-chip'),
              borderRadius: BorderRadius.circular(QhRadii.md),
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: QhSpacing.sm,
                  vertical: QhSpacing.xs,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Symbols.tune_rounded,
                      size: 16,
                      color: palette.primary,
                    ),
                    const SizedBox(width: QhSpacing.xs),
                    Text(
                      '筛选 · $summary',
                      style: Theme.of(
                        context,
                      ).textTheme.labelLarge?.copyWith(color: palette.primary),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SearchOrganizationGroup extends StatelessWidget {
  const _SearchOrganizationGroup({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        QhSpacing.md,
        0,
        QhSpacing.md,
        QhSpacing.xs,
      ),
      child: Material(
        color: palette.surface,
        borderRadius: BorderRadius.circular(QhRadii.section),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            QhGroupHeading(
              title: title,
              count: children.length,
              dotColor: palette.primary,
            ),
            ...children,
          ],
        ),
      ),
    );
  }
}

class _SearchOrganizationRow extends StatelessWidget {
  const _SearchOrganizationRow({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: QhControl.minTouch),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
          child: Row(
            children: [
              Icon(icon, size: 20, color: palette.primary),
              const SizedBox(width: QhSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodyLarge,
                    ),
                    if (subtitle.isNotEmpty)
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: palette.mutedStrong,
                        ),
                      ),
                  ],
                ),
              ),
              Icon(
                Symbols.chevron_right_rounded,
                size: 18,
                color: palette.muted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TaskGroupSection extends StatelessWidget {
  const _TaskGroupSection({
    required this.title,
    required this.dotColor,
    required this.tasks,
    required this.store,
    required this.organizer,
    required this.today,
    required this.tagNames,
    required this.onOpen,
    required this.onToggle,
    required this.onLongPress,
    this.onSkipTask,
    required this.selecting,
    required this.selectedKeys,
    required this.onToggleSelection,
    this.groupDate,
    this.emptyText,
    this.actionLabel,
    this.onAction,
    this.expanded,
    this.onToggleExpanded,
    this.count,
    this.headerInCard = true,
    this.onReorder,
    this.onMoveRelative,
  });

  final String title;
  final Color dotColor;
  final List<Task> tasks;
  final TaskStoreState store;
  final OrganizerStoreState organizer;
  final DateTime today;
  final Map<String, String> tagNames;
  final ValueChanged<Task> onOpen;
  final ValueChanged<Task> onToggle;
  final ValueChanged<Task> onLongPress;
  final ValueChanged<Task>? onSkipTask;
  final bool selecting;
  final Set<String> selectedKeys;
  final ValueChanged<Task> onToggleSelection;
  final String? groupDate;
  final String? emptyText;
  final String? actionLabel;
  final VoidCallback? onAction;
  final bool? expanded;
  final VoidCallback? onToggleExpanded;
  final int? count;
  final bool headerInCard;
  final ValueChanged<List<String>>? onReorder;
  final void Function(Task task, Task target, bool before)? onMoveRelative;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    Widget rowFor(Task task, {bool handle = false, int? index}) {
      final row = TaskRow(
        key: ValueKey('task-row-${task.id}-${task.occurrenceDate ?? ''}'),
        task: task,
        category: store.category(task.categoryId),
        today: today,
        groupDate: groupDate,
        tagNames: tagNames,
        kanbanLabel: _kanbanLabel(organizer, task),
        kanbanColor: task.kanbanColumnId.isEmpty
            ? null
            : _kanbanColor(organizer, task),
        selecting: selecting,
        selected: selectedKeys.contains(taskSelectionKey(task)),
        onTap: () => selecting ? onToggleSelection(task) : onOpen(task),
        onToggle: () => selecting ? onToggleSelection(task) : onToggle(task),
        onLongPress: () =>
            selecting ? onToggleSelection(task) : onLongPress(task),
        onSkipInstance: task.occurrenceDate != null && onSkipTask != null
            ? () => onSkipTask!(task)
            : null,
        showDate: true,
      );
      if (!handle || index == null) return row;
      final canMoveUp = index > 0;
      final canMoveDown = index < tasks.length - 1;
      return Row(
        children: [
          Expanded(child: row),
          Semantics(
            button: true,
            label: '拖动排序',
            customSemanticsActions: {
              if (canMoveUp)
                const CustomSemanticsAction(label: '上移'): () =>
                    onMoveRelative?.call(task, tasks[index - 1], true),
              if (canMoveDown)
                const CustomSemanticsAction(label: '下移'): () =>
                    onMoveRelative?.call(task, tasks[index + 1], false),
            },
            child: ReorderableDragStartListener(
              index: index,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(4, 12, 10, 12),
                child: Icon(
                  Symbols.drag_indicator_rounded,
                  size: 20,
                  color: palette.mutedStrong,
                ),
              ),
            ),
          ),
        ],
      );
    }

    final heading = QhGroupHeading(
      title: title,
      count: count ?? tasks.length,
      dotColor: dotColor,
      actionLabel: actionLabel,
      onAction: onAction,
      expanded: expanded,
      onToggle: onToggleExpanded,
    );
    Widget content;
    if (expanded == false) {
      content = const SizedBox.shrink();
    } else if (tasks.isEmpty) {
      content = Padding(
        padding: EdgeInsets.zero,
        child: Material(
          color: palette.surface,
          borderRadius: BorderRadius.circular(QhRadii.section),
          child: SizedBox(
            width: double.infinity,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: QhSpacing.editorDocument,
                vertical: 22,
              ),
              child: Text(
                emptyText ?? '当前没有待办任务',
                style: Theme.of(
                  context,
                ).textTheme.bodyMedium?.copyWith(color: palette.mutedStrong),
              ),
            ),
          ),
        ),
      );
    } else if (onReorder != null) {
      content = Padding(
        padding: EdgeInsets.zero,
        child: Material(
          color: palette.surface,
          borderRadius: BorderRadius.circular(QhRadii.section),
          clipBehavior: Clip.antiAlias,
          child: ReorderableListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            buildDefaultDragHandles: false,
            itemCount: tasks.length,
            onReorderItem: (oldIndex, newIndex) {
              var adjusted = newIndex.clamp(0, tasks.length - 1);
              if (adjusted == oldIndex) return;
              final moved = tasks[oldIndex];
              if (onMoveRelative != null) {
                final reordered = [...tasks]
                  ..removeAt(oldIndex)
                  ..insert(adjusted, moved);
                final group = manualTaskGroup(moved);
                Task? previous;
                Task? next;
                for (var index = adjusted - 1; index >= 0; index--) {
                  if (manualTaskGroup(reordered[index]) == group) {
                    previous = reordered[index];
                    break;
                  }
                }
                for (
                  var index = adjusted + 1;
                  index < reordered.length;
                  index++
                ) {
                  if (manualTaskGroup(reordered[index]) == group) {
                    next = reordered[index];
                    break;
                  }
                }
                if (previous != null) {
                  onMoveRelative!(moved, previous, false);
                } else if (next != null) {
                  onMoveRelative!(moved, next, true);
                }
                return;
              }
              final groupIds = tasks
                  .map((task) => task.id)
                  .toList(growable: true);
              final movedId = groupIds.removeAt(oldIndex);
              groupIds.insert(adjusted, movedId);
              onReorder!(groupIds);
            },
            itemBuilder: (context, index) => Column(
              key: ValueKey(
                'reorder-${tasks[index].id}-${tasks[index].occurrenceDate ?? ''}',
              ),
              mainAxisSize: MainAxisSize.min,
              children: [rowFor(tasks[index], handle: true, index: index)],
            ),
          ),
        ),
      );
    } else {
      content = QhSectionCard(
        margin: EdgeInsets.zero,
        showDividers: false,
        children: [for (final task in tasks) rowFor(task)],
      );
    }
    if (headerInCard) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: QhSpacing.md),
        child: Material(
          color: palette.surface,
          borderRadius: BorderRadius.circular(QhRadii.section),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [heading, if (expanded != false) content],
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        heading,
        if (expanded != false)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: QhSpacing.md),
            child: content,
          ),
      ],
    );
  }

  String _kanbanLabel(OrganizerStoreState organizer, Task task) {
    if (task.kanbanColumnId.isEmpty) return '';
    final columns = organizer.columnsFor(task.projectId);
    final column = columns
        .where((item) => item.id == task.kanbanColumnId)
        .firstOrNull;
    return column?.name ??
        switch (task.kanbanColumnId) {
          'doing' => '进行中',
          'short_term' => '短期',
          'long_term' => '长期',
          'completed' => '已完成',
          'abandoned' => '放弃',
          _ => task.kanbanColumnId,
        };
  }

  Color _kanbanColor(OrganizerStoreState organizer, Task task) {
    final columns = organizer.columnsFor(task.projectId);
    final column = columns
        .where((item) => item.id == task.kanbanColumnId)
        .firstOrNull;
    if (column != null && column.color.isNotEmpty) {
      return colorFromHex(column.color, fallback: QhColors.qinghuiPrimary);
    }
    return task.kanbanColumnId == 'abandoned'
        ? const Color(0xFF7F8C8D)
        : QhColors.qinghuiPrimary;
  }
}

class _QuickActionRow extends StatelessWidget {
  const _QuickActionRow({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        child: Row(
          children: [
            Icon(icon, size: 21, color: color),
            const SizedBox(width: 13),
            Text(
              label,
              style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                color: color,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TaskFilterSheet extends StatefulWidget {
  const _TaskFilterSheet({
    required this.title,
    required this.initial,
    required this.inboxOnly,
    required this.fixedProjectId,
    required this.fixedCategoryId,
    required this.allowProject,
    required this.store,
    required this.organizer,
  });

  final String title;
  final TaskFilterCriteria initial;
  final bool inboxOnly;
  final String? fixedProjectId;
  final String? fixedCategoryId;
  final bool allowProject;
  final TaskStoreState store;
  final OrganizerStoreState organizer;

  @override
  State<_TaskFilterSheet> createState() => _TaskFilterSheetState();
}

class _TaskFilterSheetState extends State<_TaskFilterSheet> {
  late String _projectId;
  late String _categoryId;
  late String _tagId;
  late String _priority;
  late TaskFilterDateScope _dateScope;
  late bool _includeCompleted;

  @override
  void initState() {
    super.initState();
    final initial = widget.initial;
    _projectId = widget.inboxOnly
        ? 'inbox'
        : widget.fixedProjectId ?? initial.projectId;
    _categoryId = widget.fixedCategoryId ?? initial.categoryId;
    _tagId = initial.tagId;
    _priority = initial.priority;
    _dateScope = initial.dateScope;
    _includeCompleted = initial.includeCompleted;
  }

  TaskFilterCriteria get _criteria => TaskFilterCriteria(
    projectId: _projectId,
    categoryId: _categoryId,
    tagId: _tagId,
    priority: _priority,
    dateScope: _dateScope,
    includeCompleted: _includeCompleted,
  );

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final tags = widget.organizer.tags
        .where(
          (tag) =>
              !tag.deleted &&
              (_projectId == TaskFilterCriteria.all ||
                  tag.projectId == _projectId),
        )
        .toList(growable: false);
    final projects = widget.store.projects;
    final categories = widget.store.categories;
    final actionsAtTop =
        QhAppearanceScope.layoutOf(context, 'actions') == 'top';
    Widget footer() {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Divider(height: 1, color: palette.line),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              QhSpacing.md,
              QhSpacing.xs,
              QhSpacing.md,
              QhSpacing.sm,
            ),
            child: Row(
              children: [
                TextButton(
                  onPressed: () => setState(() {
                    _projectId = widget.inboxOnly
                        ? 'inbox'
                        : widget.fixedProjectId ?? TaskFilterCriteria.all;
                    _categoryId =
                        widget.fixedCategoryId ?? TaskFilterCriteria.all;
                    _tagId = TaskFilterCriteria.all;
                    _priority = TaskFilterCriteria.all;
                    _dateScope = TaskFilterDateScope.all;
                    _includeCompleted = false;
                  }),
                  child: const Text('重置'),
                ),
                const Spacer(),
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('取消'),
                ),
                const SizedBox(width: QhSpacing.xs),
                FilledButton(
                  onPressed: () => Navigator.of(context).pop(_criteria),
                  child: const Text('应用'),
                ),
              ],
            ),
          ),
        ],
      );
    }

    return SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.84,
        child: Column(
          children: [
            const SizedBox(height: QhSpacing.xs),
            Container(
              width: 38,
              height: 4,
              decoration: BoxDecoration(
                color: palette.line,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                QhSpacing.lg,
                QhSpacing.xs,
                QhSpacing.xs,
                QhSpacing.xs,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.title,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    tooltip: '关闭筛选',
                    autofocus: true,
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Symbols.close_rounded),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: palette.line),
            if (actionsAtTop) footer(),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(
                  QhSpacing.lg,
                  QhSpacing.md,
                  QhSpacing.lg,
                  QhSpacing.md,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (widget.allowProject && !widget.inboxOnly) ...[
                      QhFilterSection(
                        title: '清单',
                        children: [
                          ChoiceChip(
                            label: const Text('全部'),
                            selected: _projectId == TaskFilterCriteria.all,
                            onSelected: (_) => setState(() {
                              _projectId = TaskFilterCriteria.all;
                              _tagId = TaskFilterCriteria.all;
                            }),
                          ),
                          for (final project in projects)
                            ChoiceChip(
                              label: Text(project.name),
                              selected: _projectId == project.id,
                              onSelected: (_) => setState(() {
                                _projectId = project.id;
                                if (_tagId != TaskFilterCriteria.all &&
                                    !widget.organizer.tags.any(
                                      (tag) =>
                                          tag.id == _tagId &&
                                          tag.projectId == project.id,
                                    )) {
                                  _tagId = TaskFilterCriteria.all;
                                }
                              }),
                            ),
                        ],
                      ),
                      const SizedBox(height: 14),
                    ],
                    if (widget.fixedCategoryId == null) ...[
                      QhFilterSection(
                        title: '分类',
                        children: [
                          ChoiceChip(
                            label: const Text('全部'),
                            selected: _categoryId == TaskFilterCriteria.all,
                            onSelected: (_) => setState(
                              () => _categoryId = TaskFilterCriteria.all,
                            ),
                          ),
                          for (final category in categories)
                            ChoiceChip(
                              avatar: Text(category.icon),
                              label: Text(category.name),
                              selected: _categoryId == category.id,
                              onSelected: (_) =>
                                  setState(() => _categoryId = category.id),
                            ),
                        ],
                      ),
                      const SizedBox(height: 14),
                    ],
                    QhFilterSection(
                      title: '标签',
                      children: [
                        ChoiceChip(
                          label: const Text('全部'),
                          selected: _tagId == TaskFilterCriteria.all,
                          onSelected: (_) =>
                              setState(() => _tagId = TaskFilterCriteria.all),
                        ),
                        for (final tag in tags)
                          ChoiceChip(
                            label: Text('#${tag.name}'),
                            selected: _tagId == tag.id,
                            onSelected: (_) => setState(() => _tagId = tag.id),
                          ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    QhFilterSection(
                      title: '优先级',
                      children: [
                        ChoiceChip(
                          label: const Text('全部'),
                          selected: _priority == TaskFilterCriteria.all,
                          onSelected: (_) => setState(
                            () => _priority = TaskFilterCriteria.all,
                          ),
                        ),
                        for (final priority in TaskPriority.values)
                          ChoiceChip(
                            label: Text(priority.label),
                            selected: _priority == priority.wireValue,
                            onSelected: (_) =>
                                setState(() => _priority = priority.wireValue),
                          ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    QhFilterSection(
                      title: '日期',
                      children: [
                        for (final scope in TaskFilterDateScope.values)
                          ChoiceChip(
                            label: Text(scope.label),
                            selected: _dateScope == scope,
                            onSelected: (_) =>
                                setState(() => _dateScope = scope),
                          ),
                      ],
                    ),
                    const SizedBox(height: QhSpacing.xs),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('显示已完成'),
                      value: _includeCompleted,
                      onChanged: (value) =>
                          setState(() => _includeCompleted = value),
                    ),
                  ],
                ),
              ),
            ),
            if (!actionsAtTop) footer(),
          ],
        ),
      ),
    );
  }
}

// Task list page for today, inbox, upcoming, all tasks, lists, categories/filters.
// Uses domain projections for overdue and recurrence rules, persists sort and
// filter state, and keeps search/drawer back priority aligned with Android.
import 'dart:async';
import 'dart:convert';
import 'package:flutter/rendering.dart' show ScrollDirection;

import 'package:qinghui_tasks/design/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../app/app_preferences.dart';
import '../habits/habit_page.dart';
import '../../application/navigation_controller.dart';
import '../../application/habit_controller.dart';
import '../../application/organizer_controller.dart';
import '../../application/task_controller.dart';
import '../../data/repositories/task_repository.dart' show TaskHistory;
import '../../application/desktop_controller.dart';
import '../../application/sync_controller.dart';
import '../../design/generated/qh_tokens.dart';
import '../../design/qh_appearance.dart';
import '../../design/qh_components.dart';
import '../../design/qh_theme.dart';
import '../../domain/services/task_markdown.dart';
import '../../domain/models/organizer.dart';
import '../../domain/models/task.dart';
import '../../application/transfer_controller.dart';
import '../../domain/models/external_event.dart';
import '../calendar/external_event_detail.dart';
import '../../domain/services/day_plan.dart';
import '../../domain/services/interaction_rules.dart';
import '../../domain/services/board.dart';
import '../../domain/services/local_date.dart';
import '../../domain/services/manual_sort.dart';
import '../../domain/services/recurrence.dart';
import '../../domain/services/task_day_logic.dart';
import '../../domain/services/task_filter.dart';
import '../../domain/services/task_ordering.dart';
import '../templates/list_templates_page.dart';
import '../activity/activity_page.dart';
import 'project_board.dart';
import 'completion_feedback.dart';
import 'task_transfer.dart';
import 'task_delete_confirmation.dart';
import 'task_editor_sheet.dart';
import 'task_group_section.dart';
import 'task_pull_refresh.dart';

part 'task_filter_sheet.dart';
part 'task_page_actions.dart';
part 'task_page_chrome.dart';
part 'task_page_completion.dart';
part 'task_page_criteria.dart';
part 'task_page_filter_actions.dart';
part 'task_page_navigation.dart';
part 'task_page_projection.dart';
part 'task_page_scope.dart';
part 'task_page_search_state.dart';
part 'task_page_sections.dart';

enum _TaskSort { date, priority, created, title, manual }

class TaskPage extends ConsumerStatefulWidget {
  const TaskPage({super.key, this.drawerSearch = false, this.result});
  final bool drawerSearch;
  final ({String title, TaskFilterCriteria criteria})? result;

  @override
  ConsumerState<TaskPage> createState() => _TaskPageState();
}

class _TaskPageState extends ConsumerState<TaskPage>
    with TickerProviderStateMixin {
  void _updateState(VoidCallback change) => setState(change);

  Future<void> _refreshTasks() async {
    final outcome = await ref
        .read(syncControllerProvider.notifier)
        .pullToRefresh();
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    switch (outcome) {
      case SyncPullOutcome.completed:
        break;
      case SyncPullOutcome.needsAccount:
        showQhMessage(
          messenger,
          '登录服务器后可以同步任务',
          actionLabel: '同步设置',
          onAction: () {
            if (mounted) context.push('/sync');
          },
        );
      case SyncPullOutcome.failed:
        final error = ref.read(syncControllerProvider).error;
        showQhMessage(messenger, error.isEmpty ? '同步失败，请稍后重试' : error);
    }
  }

  static const _inboxCriteriaKey = 'tasks.inbox_criteria';
  static const _listCriteriaKey = 'tasks.list_criteria';

  bool _searchOpen = false;
  final _searchController = TextEditingController();
  String _query = '';
  bool _searchAllLists = true;
  TaskFilterCriteria _searchCriteria = const TaskFilterCriteria();
  bool get _hasSearchFilters => !_criteriaIsDefault(_searchCriteria);
  bool get _globalSearch => _searchAllLists && !_hasSearchFilters;

  _TaskSort _sort = _TaskSort.date;
  bool _completedExpanded = false;
  TaskFilterCriteria _inboxCriteria = const TaskFilterCriteria();
  TaskFilterCriteria _listCriteria = const TaskFilterCriteria();
  TaskLocation? _lastLocation;
  Object? _completionScope;
  final _completionTimers = <Timer>{};
  final _transfers = <String, TaskTransfer>{};
  final _completedHeader = GlobalKey();
  final _viewport = GlobalKey();
  final _taskScroll = ScrollController();
  String? _recent;
  int _locateGeneration = 0;
  ({ScrollPosition position, double origin})? _locating;
  void _cancelLocate({bool restore = true}) {
    ++_locateGeneration;
    final seek = _locating;
    _locating = null;
    // Invalidate the callback AND stop the driven scroll. A real user drag
    // takes ownership of the position and must never be snapped back.
    if (restore &&
        seek != null &&
        _taskScroll.positions.contains(seek.position)) {
      seek.position.jumpTo(
        seek.origin.clamp(
          seek.position.minScrollExtent,
          seek.position.maxScrollExtent,
        ),
      );
    }
  }

  Set<String> _completedKeys = const {};

  void _clearTransfers() {
    _cancelLocate(restore: false);
    _recent = null;
    for (final transfer in _transfers.values) {
      transfer.dispose();
    }
    _transfers.clear();
  }

  final _completionHolds =
      <String, ({Task row, int index, String? nextKey, Timer timer})>{};

  @override
  void initState() {
    super.initState();
    _searchOpen = widget.drawerSearch;
    _searchCriteria = widget.result?.criteria ?? const TaskFilterCriteria();
    final preferences = ref.read(sharedPreferencesProvider);
    final saved = preferences.getString('tasks.sort_mode');
    _sort = _TaskSort.values.firstWhere(
      (item) => item.name == saved,
      orElse: () => _TaskSort.date,
    );
    _inboxCriteria = _readCriteria(preferences.getString(_inboxCriteriaKey));
    _listCriteria = _readCriteria(preferences.getString(_listCriteriaKey));
  }

  @override
  void dispose() {
    for (final timer in _completionTimers) {
      timer.cancel();
    }
    _clearTransfers();
    _taskScroll.dispose();
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.drawerSearch) {
      ref.listen(mainTabProvider, (_, next) {
        if (next != MainTab.tasks) _cancelLocate();
      });
      ref.listen(searchCloseRequestProvider, (_, _) {
        if (_searchOpen) _closeSearch();
      });
      ref.listen(searchOriginRestoreRequestProvider, (_, _) {
        _restoreSearchOrigin();
      });
      ref.listen(taskTagFilterRequestProvider, (_, next) {
        if (next != null) _applyTagSearchRequest(next);
      });
    }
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
    if (!widget.drawerSearch &&
        (!_sameCriteria(sanitizedInbox, _inboxCriteria) ||
            !_sameCriteria(sanitizedList, _listCriteria))) {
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
      TaskView.project => [
        ...store.projects,
        ...store.archivedProjects,
      ].any((project) => project.id == (location.projectId ?? 'inbox')),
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
    final blankSearch = _searchOpen && _globalSearch && query.isEmpty;
    final manualAllowed =
        !_searchOpen && _manualSortAllowed(location) && !selection.selecting;
    final effectiveSort = _sort == _TaskSort.manual && !manualAllowed
        ? _TaskSort.date
        : _sort;
    final manualPool = manualAllowed && effectiveSort == _TaskSort.manual
        ? store.tasks
              .where(
                (task) =>
                    task.projectId ==
                    (location.view == TaskView.inbox
                        ? 'inbox'
                        : location.projectId ?? 'inbox'),
              )
              .toList(growable: false)
        : const <Task>[];
    List<Task> scoped = const [];
    if (!blankSearch) {
      if (_searchOpen) {
        final pool = _searchAllLists
            ? _allSearchableTasks(store, plannedTasks)
            : base;
        final searchPool = _hasSearchFilters
            ? _filterSearch(pool, organizer, tagNames, today)
            : pool;
        scoped = _sortTasks(
          searchPool.where(
            (task) =>
                query.isEmpty ||
                _matchesQuery(task, query, organizer, tagNames),
          ),
          sort: effectiveSort,
          location: location,
          today: today,
          planOrder: {
            for (var index = 0; index < plannedTasks.length; index++)
              _taskKey(plannedTasks[index]): index,
          },
          manualAllowed: false,
          manualPool: const [],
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
          manualPool: manualPool,
        );
      }
    }
    final projectBoard = ref.watch(taskBoardModeProvider);
    final scope = (
      location,
      query,
      _searchAllLists,
      _searchCriteria,
      blankSearch,
      projectBoard,
      _inboxCriteria,
      _listCriteria,
      effectiveSort,
      today,
      ref.watch(syncControllerProvider.select(_completionAccount)),
    );
    if (_completionScope != scope) {
      // Changing the view drops the old rows, but not an earned undo action.
      _completionHolds.clear();
      _clearTransfers();
      _completionScope = scope;
    }
    final completed = scoped
        .where(
          (task) =>
              task.completed &&
              (!_completionHolds.containsKey(_taskKey(task)) ||
                  _transfers[_taskKey(task)]?.moving == true),
        )
        .toList();
    final open = scoped
        .where(
          (task) =>
              task.isOpen && !_completionHolds.containsKey(_taskKey(task)),
        )
        .toList();
    // Flutter publishes the new list synchronously. Keep the original row at
    // its old index until the checked state and success color have been visible.
    final holds = _completionHolds.values.toList()
      ..sort((left, right) => left.index.compareTo(right.index));
    for (final hold in holds) {
      open.insert(hold.index.clamp(0, open.length), hold.row);
    }
    for (final hold in holds.reversed) {
      final index = open.indexWhere((task) => _taskKey(task) == hold.nextKey);
      if (index < 0) continue;
      final oldIndex = open.indexOf(hold.row);
      open.removeAt(oldIndex);
      open.insert(index > oldIndex ? index - 1 : index, hold.row);
    }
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
    final showCompleted = _searchOpen && _hasSearchFilters
        ? _searchCriteria.includeCompleted
        : preferences.completedMode != CompletedDisplayMode.hide;
    _completedKeys = showCompleted && _transfers.isNotEmpty
        ? completed.map(_taskKey).toSet()
        : const {};
    final completedExpanded =
        (_searchOpen && _searchCriteria.includeCompleted) ||
        preferences.completedMode == CompletedDisplayMode.show ||
        _completedExpanded;
    final pendingCount = (location.view == TaskView.today && query.isEmpty
        ? currentOpen.length + overdue.length
        : open.length);
    final isProjectView =
        location.view == TaskView.project || location.view == TaskView.inbox;
    final boardMode = isProjectView && projectBoard && !_searchOpen;
    // Only the dimension fixed by the current view is implicit. In a category
    // the project is still a user filter, and saved filters own their criteria.
    final criteria =
        activeFilter?.criteria ??
        (location.view == TaskView.inbox ? _inboxCriteria : _listCriteria);
    final ignoreProject =
        location.view == TaskView.inbox || location.view == TaskView.project;
    final ignoreCategory = location.view == TaskView.category;
    final filterActive = location.view == TaskView.filter
        ? activeFilter != null
        : !_criteriaIsDefault(
            criteria,
            ignoreProject: ignoreProject,
            ignoreCategory: ignoreCategory,
          );
    final filterSummary = _criteriaSummary(
      criteria,
      store,
      organizer,
      ignoreProject: ignoreProject,
      ignoreCategory: ignoreCategory,
    );
    final normalizedQuery = query.toLowerCase();
    final tagQuery = normalizedQuery.startsWith('#')
        ? normalizedQuery.substring(1)
        : normalizedQuery;
    final projectResults = _globalSearch && normalizedQuery.isNotEmpty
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
        _globalSearch && normalizedQuery.isNotEmpty && tagQuery.isNotEmpty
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
      if (footerChildren.isNotEmpty) {
        headerFooter = Column(
          mainAxisSize: MainAxisSize.min,
          children: footerChildren,
        );
      }
    }

    final pageName = switch (location.view) {
      TaskView.today => 'today',
      TaskView.inbox => 'inbox',
      TaskView.upcoming => 'upcoming',
      _ => 'work',
    };
    return QhAppearancePage(
      page: pageName,
      child: Column(
        children: [
          if (_searchOpen && !selection.selecting)
            _searchHeader(context, title, store, organizer, effectiveSort)
          else
            QhPageHeader(
              page: switch (location.view) {
                TaskView.today => 'today',
                TaskView.inbox => 'inbox',
                TaskView.upcoming => 'upcoming',
                _ => 'work',
              },
              titleAccessory: isProjectView && !selection.selecting
                  ? (MediaQuery.sizeOf(context).width <
                                QhControl.boardHeaderCompactWidth ||
                            MediaQuery.textScalerOf(context).scale(16) >= 24
                        ? TextButton(
                            onPressed: () => ref
                                .read(taskBoardModeProvider.notifier)
                                .select(!projectBoard),
                            child: Text(
                              projectBoard ? '列表' : '看板',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          )
                        : QhSegmented(
                            width: QhControl.boardHeaderWidth,
                            labels: const ['列表', '看板'],
                            selectedIndex: projectBoard ? 1 : 0,
                            onSelect: (i) => ref
                                .read(taskBoardModeProvider.notifier)
                                .select(i == 1),
                          ))
                  : null,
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
                        tooltip: '搜索任务',
                        onPressed: _openSearch,
                        icon: const Icon(Symbols.search_rounded),
                      ),
                      _TaskOverflowMenu(
                        location: location,
                        activeFilter: activeFilter,
                        filterSummary: filterSummary,
                        filterActive: filterActive,
                        sort: effectiveSort,
                        searchOpen: _searchOpen,
                        onStartSelection: scoped.isNotEmpty
                            ? () {
                                if (_searchOpen) _closeSearch();
                                ref
                                    .read(taskSelectionProvider.notifier)
                                    .start();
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
          Expanded(
            child: blankSearch && !selection.selecting
                ? ColoredBox(
                    color: QhPalette.of(context).canvas,
                    child: const SizedBox.expand(),
                  )
                : boardMode && !selection.selecting
                ? ProjectBoard(
                    key: ValueKey(location.projectId ?? 'inbox'),
                    projectId: location.projectId ?? 'inbox',
                    tasks: [
                      ...open,
                      ...completed,
                      ...scoped.where((t) => t.status == TaskStatus.cancelled),
                    ],
                    store: store,
                    today: today,
                    onOpen: _openTask,
                  )
                : Stack(
                    key: _viewport,
                    fit: StackFit.expand,
                    children: [
                      TaskPullRefresh(
                        enabled:
                            !selection.selecting &&
                            effectiveSort != _TaskSort.manual,
                        onRefresh: _refreshTasks,
                        child: _buildBody(
                          context: context,
                          store: store,
                          organizer: organizer,
                          location: location,
                          today: today,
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
                          onToggleSelection: (task) => ref
                              .read(taskSelectionProvider.notifier)
                              .toggle(task),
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
                            final controller = ref.read(
                              taskControllerProvider.notifier,
                            );
                            final result = controller.moveTaskRelativeWithUndo(
                              task.id,
                              target.id,
                              before: before,
                            );
                            if (result.undo.isEmpty) return;
                            final messenger = ScaffoldMessenger.of(context);
                            showQhMessage(
                              messenger,
                              '已调整顺序',
                              actionLabel: '撤销',
                              onAction: () {
                                final int restored;
                                try {
                                  restored = controller.undoTaskOrganization(
                                    result.undo,
                                  );
                                } on Exception {
                                  showQhMessage(messenger, '撤销失败，请重试');
                                  return;
                                }
                                showQhMessage(
                                  messenger,
                                  restored == 0 ? '任务已更新，无法撤销' : '已撤销本次操作',
                                );
                              },
                            );
                          },
                        ),
                      ),
                      for (final transfer in _transfers.values)
                        if (transfer.moving)
                          transfer.flight(context, _viewport, _completedHeader),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../app/app_preferences.dart';
import '../../application/navigation_controller.dart';
import '../../application/organizer_controller.dart';
import '../../application/task_controller.dart';
import '../../design/generated/qh_tokens.dart';
import '../../design/qh_components.dart';
import '../../design/qh_theme.dart';
import '../../domain/models/task.dart';
import '../../domain/services/local_date.dart';
import '../../domain/services/day_plan.dart';
import '../../domain/services/recurrence.dart';
import '../../domain/services/task_filter.dart';
import '../templates/list_templates_page.dart';
import 'quick_add_sheet.dart';
import 'project_board.dart';
import 'task_editor_sheet.dart';
import 'task_row.dart';

enum _TaskSort { manual, date, priority }

enum _TaskMenuAction {
  weeklyReview,
  templates,
  saveTemplate,
  sort,
  toggleCompleted,
  clearCompleted,
}

class TaskPage extends ConsumerStatefulWidget {
  const TaskPage({super.key});

  @override
  ConsumerState<TaskPage> createState() => _TaskPageState();
}

class _TaskPageState extends ConsumerState<TaskPage> {
  bool _searchOpen = false;
  final _searchController = TextEditingController();
  String _query = '';
  _TaskSort _sort = _TaskSort.manual;
  bool _completedExpanded = false;
  bool _projectBoard = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _closeSearch() {
    _searchController.clear();
    setState(() {
      _searchOpen = false;
      _query = '';
    });
  }

  @override
  Widget build(BuildContext context) {
    final store = ref.watch(taskControllerProvider);
    final organizer = ref.watch(organizerControllerProvider);
    final location = ref.watch(taskLocationProvider);
    final preferences = ref.watch(appPreferencesProvider);
    final today = dateOnly(DateTime.now());
    final plannedTasks = location.view == TaskView.today
        ? resolveDayPlanTasks(
            items: organizer.dayPlanFor(today),
            tasks: store.tasks,
            date: today,
          )
        : const <Task>[];
    final tappedScopedTasks = _mergePlanned(
      _scopeTasks(store.tasks, location, today),
      plannedTasks,
    );
    final activeFilter = location.view == TaskView.filter
        ? organizer.filters
              .where((filter) => filter.id == location.filterId)
              .firstOrNull
        : null;
    final scopedTasks = activeFilter == null
        ? tappedScopedTasks
        : TaskFilterProjector.project(
            tappedScopedTasks,
            activeFilter.criteria,
            today: today,
            tagNames: {for (final tag in organizer.tags) tag.id: tag.name},
          );
    final planOrder = {
      for (var index = 0; index < plannedTasks.length; index++)
        _taskKey(plannedTasks[index]): index,
    };
    final title = switch (location.view) {
      TaskView.today => '今天',
      TaskView.inbox => '收集箱',
      TaskView.upcoming => '未来7天',
      TaskView.all => '所有任务',
      TaskView.project => store.project(location.projectId ?? 'inbox').name,
      TaskView.filter => activeFilter?.name ?? '筛选器',
    };
    final pendingCount = scopedTasks.where((task) => task.isOpen).length;
    final scoped = _filterAndSort(
      scopedTasks,
      query: _query,
      sort: _sort,
      planOrder: location.view == TaskView.today ? planOrder : null,
    );
    final open = scoped
        .where((task) => task.status == TaskStatus.open)
        .toList();
    final completed = scoped
        .where((task) => task.status == TaskStatus.completed)
        .toList();
    final showCompleted =
        preferences.completedMode != CompletedDisplayMode.hide;
    final expanded =
        preferences.completedMode == CompletedDisplayMode.show ||
        _completedExpanded;
    final isProjectView =
        location.view == TaskView.project &&
        (location.projectId ?? 'inbox') != 'inbox';
    final boardMode = isProjectView && _projectBoard;

    return Column(
      children: [
        QhPageHeader(
          title: title,
          subtitle: location.view == TaskView.today
              ? '${_todayLabel(today)} · $pendingCount 项待完成'
              : null,
          leading: IconButton(
            tooltip: '打开清单导航',
            onPressed: () => Scaffold.of(context).openDrawer(),
            icon: const Icon(Symbols.menu_rounded),
          ),
          actions: [
            IconButton(
              tooltip: _searchOpen ? '关闭搜索' : '搜索任务',
              onPressed: () {
                if (_searchOpen) {
                  _closeSearch();
                } else {
                  setState(() => _searchOpen = true);
                }
              },
              icon: Icon(
                _searchOpen ? Symbols.close_rounded : Symbols.search_rounded,
              ),
            ),
            PopupMenuButton<_TaskMenuAction>(
              tooltip: '更多操作',
              onSelected: (action) {
                switch (action) {
                  case _TaskMenuAction.weeklyReview:
                    context.push('/weekly-review');
                  case _TaskMenuAction.templates:
                    context.push('/templates');
                  case _TaskMenuAction.saveTemplate:
                    final projectId = location.projectId;
                    if (projectId != null) {
                      showSaveProjectTemplateDialog(context, ref, projectId);
                    }
                  case _TaskMenuAction.sort:
                    _showSortSheet();
                  case _TaskMenuAction.toggleCompleted:
                    setState(() => _completedExpanded = !_completedExpanded);
                  case _TaskMenuAction.clearCompleted:
                    _clearCompleted(completed);
                }
              },
              itemBuilder: (context) => [
                if (location.view == TaskView.today)
                  const PopupMenuItem(
                    value: _TaskMenuAction.weeklyReview,
                    child: Row(
                      children: [
                        Icon(Symbols.calendar_month_rounded, size: 20),
                        SizedBox(width: QhSpacing.sm),
                        Text('每周回顾'),
                      ],
                    ),
                  ),
                if (isProjectView)
                  const PopupMenuItem(
                    value: _TaskMenuAction.templates,
                    child: Row(
                      children: [
                        Icon(Symbols.folder_copy_rounded, size: 20),
                        SizedBox(width: QhSpacing.sm),
                        Text('清单模板'),
                      ],
                    ),
                  ),
                if (isProjectView)
                  const PopupMenuItem(
                    value: _TaskMenuAction.saveTemplate,
                    child: Row(
                      children: [
                        Icon(Symbols.save_rounded, size: 20),
                        SizedBox(width: QhSpacing.sm),
                        Text('保存为模板'),
                      ],
                    ),
                  ),
                PopupMenuItem(
                  value: _TaskMenuAction.sort,
                  child: Row(
                    children: [
                      const Icon(Symbols.sort_rounded, size: 20),
                      const SizedBox(width: QhSpacing.sm),
                      Text('排序方式：${_sortLabel(_sort)}'),
                    ],
                  ),
                ),
                if (showCompleted)
                  PopupMenuItem(
                    value: _TaskMenuAction.toggleCompleted,
                    child: Row(
                      children: [
                        const Icon(Symbols.expand_more_rounded, size: 20),
                        const SizedBox(width: QhSpacing.sm),
                        Text(expanded ? '收起已完成' : '展开已完成'),
                      ],
                    ),
                  ),
                if (completed.isNotEmpty)
                  const PopupMenuItem(
                    value: _TaskMenuAction.clearCompleted,
                    child: Row(
                      children: [
                        Icon(Symbols.delete_sweep_rounded, size: 20),
                        SizedBox(width: QhSpacing.sm),
                        Text('清除已完成'),
                      ],
                    ),
                  ),
              ],
              icon: const Icon(Symbols.more_vert_rounded),
            ),
          ],
        ),
        if (location.view == TaskView.today && !_searchOpen)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              QhSpacing.lg,
              0,
              QhSpacing.sm,
              2,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    pendingCount == 0 ? '今天还没有待办' : '把重要的事放在今天',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: QhPalette.of(context).mutedStrong,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () => context.push('/day-plan'),
                  child: const Text('安排今天'),
                ),
              ],
            ),
          ),
        if (_searchOpen)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              QhSpacing.md,
              2,
              QhSpacing.md,
              QhSpacing.xs,
            ),
            child: TextField(
              key: const ValueKey('task-search-input'),
              controller: _searchController,
              autofocus: true,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: '搜索任务、描述或标签',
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
        if (isProjectView)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              QhSpacing.md,
              0,
              QhSpacing.md,
              QhSpacing.xs,
            ),
            child: SegmentedButton<bool>(
              segments: const [
                ButtonSegment(
                  value: false,
                  icon: Icon(Symbols.list_rounded, size: 18),
                  label: Text('列表'),
                ),
                ButtonSegment(
                  value: true,
                  icon: Icon(Symbols.view_kanban_rounded, size: 18),
                  label: Text('看板'),
                ),
              ],
              selected: {boardMode},
              onSelectionChanged: (selection) {
                setState(() => _projectBoard = selection.first);
              },
            ),
          ),
        Expanded(
          child: boardMode
              ? ProjectBoard(
                  projectId: location.projectId!,
                  tasks: scoped,
                  store: store,
                  today: today,
                  onOpen: _openTask,
                )
              : _buildBody(
                  store: store,
                  location: location,
                  today: today,
                  open: open,
                  completed: completed,
                  showCompleted: showCompleted,
                  completedExpanded: expanded,
                ),
        ),
      ],
    );
  }

  Widget _buildBody({
    required TaskStoreState store,
    required TaskLocation location,
    required DateTime today,
    required List<Task> open,
    required List<Task> completed,
    required bool showCompleted,
    required bool completedExpanded,
  }) {
    ValueChanged<List<String>>? reorderFor(List<Task> items) {
      if (_sort != _TaskSort.manual ||
          _query.isNotEmpty ||
          location.view == TaskView.filter ||
          items.length < 2 ||
          items.any((task) => task.occurrenceDate != null) ||
          items.map((task) => task.projectId).toSet().length != 1 ||
          items.map((task) => task.pinned).toSet().length != 1) {
        return null;
      }
      return (orderedIds) => ref
          .read(taskControllerProvider.notifier)
          .reorderTaskGroup(orderedIds);
    }

    if (open.isEmpty && (!showCompleted || completed.isEmpty)) {
      return QhEmptyState(
        icon: Symbols.task_alt_rounded,
        title: _query.isNotEmpty ? '没有匹配的任务' : _emptyTitle(location),
        message: _query.isNotEmpty
            ? '换一个关键词，或清空搜索后继续查找。'
            : '点右下角的加号，把脑中的事情记下来。',
        action: _query.isEmpty
            ? FilledButton.icon(
                onPressed: () => showQuickAddSheet(context),
                icon: const Icon(Symbols.add_rounded, size: 18),
                label: const Text('添加任务'),
              )
            : null,
      );
    }

    final sections = <Widget>[];
    if (open.isNotEmpty) {
      if (location.view == TaskView.upcoming ||
          location.view == TaskView.all ||
          location.view == TaskView.filter ||
          _query.isNotEmpty) {
        final groups = <DateTime?, List<Task>>{};
        for (final task in open) {
          final key = task.dueDate == null ? null : dateOnly(task.dueDate!);
          (groups[key] ??= []).add(task);
        }
        final keys = groups.keys.toList()
          ..sort((left, right) {
            if (left == null) return 1;
            if (right == null) return -1;
            return left.compareTo(right);
          });
        for (final key in keys) {
          sections.add(
            _TaskGroupCard(
              title: key == null ? '未安排' : taskDateLabel(key, today),
              dotColor: QhPalette.of(context).primary,
              tasks: groups[key]!,
              store: store,
              today: today,
              onTap: _openTask,
              onToggle: _toggleTask,
              onDelete: _deleteTask,
              onLongPress: _showTaskActions,
              onReorder: reorderFor(groups[key]!),
              showDate: false,
            ),
          );
        }
      } else {
        final overdue = open
            .where(
              (task) =>
                  task.dueDate != null &&
                  dateOnly(task.dueDate!).isBefore(today),
            )
            .toList();
        final current = open.where((task) => !overdue.contains(task)).toList();
        if (overdue.isNotEmpty) {
          sections.add(
            _TaskGroupCard(
              title: '已逾期',
              dotColor: QhPalette.of(context).highRed,
              tasks: overdue,
              store: store,
              today: today,
              onTap: _openTask,
              onToggle: _toggleTask,
              onDelete: _deleteTask,
              onLongPress: _showTaskActions,
              onReorder: reorderFor(overdue),
            ),
          );
        }
        if (current.isNotEmpty) {
          sections.add(
            _TaskGroupCard(
              title: _openGroupTitle(location, store),
              dotColor: QhPalette.of(context).primary,
              tasks: current,
              store: store,
              today: today,
              onTap: _openTask,
              onToggle: _toggleTask,
              onDelete: _deleteTask,
              onLongPress: _showTaskActions,
              onReorder: reorderFor(current),
              showDate: location.view == TaskView.inbox,
            ),
          );
        }
      }
    }
    if (showCompleted && completed.isNotEmpty) {
      sections.add(
        _TaskGroupCard(
          title: '已完成',
          dotColor: QhPalette.of(context).green,
          tasks: completedExpanded ? completed : const [],
          countOverride: completed.length,
          store: store,
          today: today,
          onTap: _openTask,
          onToggle: _toggleTask,
          onDelete: _deleteTask,
          onLongPress: _showTaskActions,
          onReorder: reorderFor(completedExpanded ? completed : const <Task>[]),
          onToggleExpanded: () {
            setState(() => _completedExpanded = !_completedExpanded);
          },
          showDate: true,
        ),
      );
    }
    return ListView(
      key: PageStorageKey('task-list-${location.view}-${location.projectId}'),
      padding: const EdgeInsets.only(top: QhSpacing.xs, bottom: 112),
      children: sections,
    );
  }

  void _openTask(Task task) {
    showTaskEntry(context, task);
  }

  void _toggleTask(Task task) {
    final completed = !task.completed;
    if (task.occurrenceDate == null) {
      ref
          .read(taskControllerProvider.notifier)
          .setCompleted(task.id, completed);
    } else {
      ref
          .read(taskControllerProvider.notifier)
          .setOccurrenceCompleted(task.id, task.occurrenceDate!, completed);
    }
    if (completed) {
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

  void _clearCompleted(List<Task> completed) {
    if (completed.isEmpty) return;
    final ids = completed.map((task) => task.id).toList(growable: false);
    for (final id in ids) {
      ref.read(taskControllerProvider.notifier).moveToTrash(id);
    }
    showQhMessage(
      ScaffoldMessenger.of(context),
      '已将 ${ids.length} 项已完成任务移到最近删除',
      actionLabel: '撤销',
      onAction: () {
        for (final id in ids.reversed) {
          ref.read(taskControllerProvider.notifier).restoreFromTrash(id);
        }
      },
    );
  }

  void _showSortSheet() {
    showModalBottomSheet<void>(
      context: context,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.only(bottom: QhSpacing.sm),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  QhSpacing.md,
                  QhSpacing.xs,
                  QhSpacing.md,
                  QhSpacing.xs,
                ),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    '排序方式',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
              ),
              for (final sort in _TaskSort.values)
                ListTile(
                  leading: Icon(
                    sort == _sort
                        ? Symbols.radio_button_checked_rounded
                        : Symbols.radio_button_unchecked_rounded,
                    color: sort == _sort ? QhPalette.of(context).primary : null,
                  ),
                  title: Text(_sortLabel(sort)),
                  onTap: () {
                    setState(() => _sort = sort);
                    Navigator.of(context).pop();
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _showTaskActions(Task task) {
    final store = ref.read(taskControllerProvider);
    final location = ref.read(taskLocationProvider);
    final today = dateOnly(DateTime.now());
    final plannedTasks = location.view == TaskView.today
        ? resolveDayPlanTasks(
            items: ref.read(organizerControllerProvider).dayPlanFor(today),
            tasks: store.tasks,
            date: today,
          )
        : const <Task>[];
    final planOrder = {
      for (var index = 0; index < plannedTasks.length; index++)
        _taskKey(plannedTasks[index]): index,
    };
    final scoped = _filterAndSort(
      _mergePlanned(_scopeTasks(store.tasks, location, today), plannedTasks),
      query: _query,
      sort: _sort,
      planOrder: location.view == TaskView.today ? planOrder : null,
    );
    final visibleOpen = scoped
        .where((item) => item.status == TaskStatus.open)
        .toList(growable: false);
    final sectionKey = _visibleSectionKey(location, today, task);
    final siblings =
        task.occurrenceDate != null || planOrder.containsKey(_taskKey(task))
        ? const <Task>[]
        : visibleOpen
              .where(
                (item) =>
                    item.occurrenceDate == null &&
                    item.projectId == task.projectId &&
                    !planOrder.containsKey(_taskKey(item)) &&
                    item.pinned == task.pinned &&
                    _visibleSectionKey(location, today, item) == sectionKey,
              )
              .toList(growable: false);
    final siblingIndex = siblings.indexWhere((item) => item.id == task.id);
    void move(int delta) {
      final target = siblingIndex + delta;
      if (siblingIndex < 0 || target < 0 || target >= siblings.length) return;
      ref
          .read(taskControllerProvider.notifier)
          .moveTaskRelative(task.id, siblings[target].id, before: delta < 0);
    }

    showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.only(bottom: QhSpacing.sm),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  QhSpacing.md,
                  QhSpacing.xs,
                  QhSpacing.md,
                  QhSpacing.xs,
                ),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    task.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
              ),
              ListTile(
                leading: const Icon(Symbols.edit_rounded),
                title: const Text('编辑任务'),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  _openTask(task);
                },
              ),
              ListTile(
                leading: Icon(
                  task.completed
                      ? Symbols.undo_rounded
                      : Symbols.check_circle_rounded,
                ),
                title: Text(task.completed ? '标记为未完成' : '完成任务'),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  _toggleTask(task);
                },
              ),
              ListTile(
                leading: Icon(
                  task.pinned ? Symbols.keep_off_rounded : Symbols.keep_rounded,
                ),
                title: Text(task.pinned ? '取消置顶' : '置顶任务'),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  ref
                      .read(taskControllerProvider.notifier)
                      .setPinned(task.id, !task.pinned);
                },
              ),
              if (_sort == _TaskSort.manual) ...[
                ListTile(
                  enabled: siblingIndex > 0,
                  leading: const Icon(Symbols.arrow_upward_rounded),
                  title: const Text('上移'),
                  onTap: siblingIndex > 0
                      ? () {
                          Navigator.of(sheetContext).pop();
                          move(-1);
                        }
                      : null,
                ),
                ListTile(
                  enabled:
                      siblingIndex >= 0 && siblingIndex < siblings.length - 1,
                  leading: const Icon(Symbols.arrow_downward_rounded),
                  title: const Text('下移'),
                  onTap: siblingIndex >= 0 && siblingIndex < siblings.length - 1
                      ? () {
                          Navigator.of(sheetContext).pop();
                          move(1);
                        }
                      : null,
                ),
              ],
              ListTile(
                leading: Icon(
                  Symbols.delete_rounded,
                  color: QhPalette.of(context).highRed,
                ),
                title: Text(
                  '删除任务',
                  style: TextStyle(color: QhPalette.of(context).highRed),
                ),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  _deleteTask(task);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Object _visibleSectionKey(TaskLocation location, DateTime today, Task task) {
    if (location.view == TaskView.upcoming ||
        location.view == TaskView.all ||
        location.view == TaskView.filter ||
        _query.isNotEmpty) {
      return task.dueDate == null
          ? 'unscheduled'
          : dateOnly(task.dueDate!).millisecondsSinceEpoch;
    }
    final overdue =
        task.dueDate != null && dateOnly(task.dueDate!).isBefore(today);
    return overdue ? 'overdue' : 'current';
  }

  List<Task> _scopeTasks(
    List<Task> tasks,
    TaskLocation location,
    DateTime today,
  ) {
    final tomorrow = addCalendarDays(today, 1);
    final horizon = addCalendarDays(today, 7);
    if (location.view == TaskView.today) {
      final projected = RecurrenceProjector.projectRange(
        tasks,
        start: addCalendarDays(today, -30),
        end: today,
      );
      final nonRepeating = <Task>[];
      final latestBySeries = <String, Task>{};
      for (final task in projected) {
        final due = task.dueDate == null ? null : dateOnly(task.dueDate!);
        if (due == null || due.isAfter(today)) continue;
        if (task.completed && due != today) continue;
        if (task.occurrenceDate == null) {
          nonRepeating.add(task);
        } else {
          final previous = latestBySeries[task.id];
          if (previous == null || task.dueDate!.isAfter(previous.dueDate!)) {
            latestBySeries[task.id] = task;
          }
        }
      }
      return [...nonRepeating, ...latestBySeries.values];
    }
    if (location.view == TaskView.upcoming) {
      return RecurrenceProjector.projectRange(
        tasks,
        start: tomorrow,
        end: horizon,
      ).where((task) => task.isOpen).toList(growable: false);
    }
    return tasks.where((task) {
      final due = task.dueDate == null ? null : dateOnly(task.dueDate!);
      return switch (location.view) {
        TaskView.today => false,
        TaskView.inbox =>
          task.projectId == 'inbox' &&
              (!task.completed || due == today || due == null),
        TaskView.upcoming => false,
        TaskView.all => !task.completed || due != null,
        TaskView.project => task.projectId == location.projectId,
        TaskView.filter => true,
      };
    }).toList();
  }

  List<Task> _filterAndSort(
    List<Task> tasks, {
    required String query,
    required _TaskSort sort,
    Map<String, int>? planOrder,
  }) {
    final normalized = query.trim().toLowerCase();
    final filtered = normalized.isEmpty
        ? List<Task>.of(tasks)
        : tasks.where((task) {
            return task.title.toLowerCase().contains(normalized) ||
                task.note.toLowerCase().contains(normalized) ||
                task.labels.any(
                  (label) => label.toLowerCase().contains(normalized),
                );
          }).toList();
    filtered.sort((left, right) {
      if (left.pinned != right.pinned) return left.pinned ? -1 : 1;
      if (left.completed != right.completed) return left.completed ? 1 : -1;
      final primary = switch (sort) {
        _TaskSort.manual => _compareManual(left, right, planOrder),
        _TaskSort.date => _compareDate(left, right),
        _TaskSort.priority => _comparePriority(left, right),
      };
      if (primary != 0) return primary;
      return left.id.compareTo(right.id);
    });
    return filtered;
  }

  int _compareManual(Task left, Task right, Map<String, int>? planOrder) {
    if (planOrder != null) {
      final leftPlan = planOrder[_taskKey(left)];
      final rightPlan = planOrder[_taskKey(right)];
      if (leftPlan != null && rightPlan != null) {
        return leftPlan.compareTo(rightPlan);
      }
      if (leftPlan != null) return -1;
      if (rightPlan != null) return 1;
    }
    final leftOrder = left.sortOrder == 0 ? 1 << 62 : left.sortOrder;
    final rightOrder = right.sortOrder == 0 ? 1 << 62 : right.sortOrder;
    final order = leftOrder.compareTo(rightOrder);
    if (order != 0) return order;
    return right.createdAt.compareTo(left.createdAt);
  }

  List<Task> _mergePlanned(List<Task> scoped, List<Task> planned) {
    if (planned.isEmpty) return scoped;
    final seen = planned.map(_taskKey).toSet();
    return [
      ...planned,
      ...scoped.where((task) => !seen.contains(_taskKey(task))),
    ];
  }

  String _taskKey(Task task) => '${task.id}:${task.occurrenceDate ?? ''}';

  int _compareDate(Task left, Task right) {
    if (left.dueDate == null && right.dueDate == null) {
      return _comparePriority(left, right);
    }
    if (left.dueDate == null) return 1;
    if (right.dueDate == null) return -1;
    final date = left.dueDate!.compareTo(right.dueDate!);
    if (date != 0) return date;
    final time = (left.dueTimeMinutes ?? 1440).compareTo(
      right.dueTimeMinutes ?? 1440,
    );
    if (time != 0) return time;
    return _comparePriority(left, right);
  }

  int _comparePriority(Task left, Task right) {
    final priority = right.priority.index.compareTo(left.priority.index);
    if (priority != 0) return priority;
    return _compareDateWithoutPriority(left, right);
  }

  int _compareDateWithoutPriority(Task left, Task right) {
    if (left.dueDate == null) return right.dueDate == null ? 0 : 1;
    if (right.dueDate == null) return -1;
    return left.dueDate!.compareTo(right.dueDate!);
  }

  String _openGroupTitle(TaskLocation location, TaskStoreState store) {
    return switch (location.view) {
      TaskView.today => '今天',
      TaskView.inbox => '收集箱',
      TaskView.all => '待完成',
      TaskView.upcoming => '未来',
      TaskView.project => store.project(location.projectId ?? 'inbox').name,
      TaskView.filter => '筛选结果',
    };
  }

  String _emptyTitle(TaskLocation location) {
    return switch (location.view) {
      TaskView.today => '今天很清净',
      TaskView.inbox => '收集箱是空的',
      TaskView.upcoming => '未来七天没有安排',
      TaskView.all => '还没有任务',
      TaskView.project => '这个清单还没有任务',
      TaskView.filter => '没有匹配的任务',
    };
  }

  String _sortLabel(_TaskSort sort) {
    return switch (sort) {
      _TaskSort.manual => '手动',
      _TaskSort.date => '日期',
      _TaskSort.priority => '优先级',
    };
  }

  String _todayLabel(DateTime today) {
    const weekdays = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];
    return '${today.month}月${today.day}日 ${weekdays[today.weekday - 1]}';
  }
}

class _TaskGroupCard extends StatelessWidget {
  const _TaskGroupCard({
    required this.title,
    required this.dotColor,
    required this.tasks,
    required this.store,
    required this.today,
    required this.onTap,
    required this.onToggle,
    required this.onDelete,
    required this.onLongPress,
    this.onReorder,
    this.countOverride,
    this.onToggleExpanded,
    this.showDate = true,
  });

  final String title;
  final Color dotColor;
  final List<Task> tasks;
  final TaskStoreState store;
  final DateTime today;
  final ValueChanged<Task> onTap;
  final ValueChanged<Task> onToggle;
  final ValueChanged<Task> onDelete;
  final ValueChanged<Task> onLongPress;
  final ValueChanged<List<String>>? onReorder;
  final int? countOverride;
  final VoidCallback? onToggleExpanded;
  final bool showDate;

  @override
  Widget build(BuildContext context) {
    Widget rowFor(Task task, {bool draggable = false, int? index}) {
      final row = TaskRow(
        task: task,
        category: store.category(task.categoryId),
        today: today,
        onTap: () => onTap(task),
        onToggle: () => onToggle(task),
        onDelete: () => onDelete(task),
        onLongPress: () => onLongPress(task),
        showDate: showDate,
      );
      return draggable && index != null
          ? ReorderableDelayedDragStartListener(index: index, child: row)
          : row;
    }

    final heading = InkWell(
      onTap: onToggleExpanded,
      child: QhGroupHeading(
        title: title,
        count: countOverride ?? tasks.length,
        dotColor: dotColor,
        trailing: onToggleExpanded == null
            ? null
            : Icon(
                tasks.isEmpty
                    ? Symbols.expand_more_rounded
                    : Symbols.expand_less_rounded,
                size: 20,
                color: QhPalette.of(context).muted,
              ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        QhSpacing.md,
        0,
        QhSpacing.md,
        QhSpacing.sm,
      ),
      child: Material(
        color: QhPalette.of(context).surface,
        borderRadius: BorderRadius.circular(QhRadii.lg),
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            heading,
            if (tasks.isNotEmpty && onReorder != null)
              ReorderableListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                buildDefaultDragHandles: false,
                itemCount: tasks.length,
                onReorder: (oldIndex, newIndex) {
                  if (newIndex > oldIndex) newIndex -= 1;
                  if (oldIndex == newIndex) return;
                  final ids = tasks.map((task) => task.id).toList();
                  final moved = ids.removeAt(oldIndex);
                  ids.insert(newIndex, moved);
                  onReorder!(ids);
                },
                itemBuilder: (context, index) {
                  final task = tasks[index];
                  return Column(
                    key: ValueKey('reorder-task-${task.id}'),
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (index > 0)
                        Divider(
                          height: 1,
                          indent: 64,
                          color: QhPalette.of(context).line,
                        ),
                      rowFor(task, draggable: true, index: index),
                    ],
                  );
                },
              )
            else if (tasks.isNotEmpty)
              for (var index = 0; index < tasks.length; index++) ...[
                if (index > 0)
                  Divider(
                    height: 1,
                    indent: 64,
                    color: QhPalette.of(context).line,
                  ),
                rowFor(tasks[index]),
              ],
          ],
        ),
      ),
    );
  }
}

// App shell navigation, drawer, global search overlays and nested-back priority.
// Owns the shared visible-tab policy and the Android-parity drawer gestures.
// Keep navigation/state rules here aligned with navigation_controller.dart.
import 'package:qinghui_tasks/design/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../application/navigation_controller.dart';
import '../application/organizer_controller.dart';
import '../application/task_controller.dart';
import '../design/generated/qh_tokens.dart';
import '../design/qh_appearance.dart';
import '../design/qh_components.dart';
import '../design/qh_theme.dart';
import '../domain/models/task.dart';
import '../domain/services/local_date.dart';
import '../domain/services/generated/qh_control_policy.dart';
import '../domain/services/recurrence.dart';
import '../domain/services/task_filter.dart';
import '../features/assistant/assistant_page.dart';
import '../features/calendar/calendar_page.dart';
import '../features/matrix/matrix_page.dart';
import '../features/settings/settings_home_page.dart';
import '../features/tasks/task_editor_sheet.dart';
import '../features/tasks/task_page.dart';
import 'app_preferences.dart';

class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key});

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  final _scaffoldKey = GlobalKey<ScaffoldState>();
  bool _drawerOpen = false;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final topInset = MediaQuery.paddingOf(context).top;
    final preferences = ref.watch(appPreferencesProvider);
    final visibleTabs = preferences.mainTabs.isEmpty
        ? const [MainTab.tasks]
        : preferences.mainTabs;
    final activeTab = ref.watch(mainTabProvider);
    final keyboardVisible = MediaQuery.viewInsetsOf(context).bottom > 0;
    final searchActive = ref.watch(searchOverlayActiveProvider);
    final calendarExpanded = ref.watch(calendarExpandedActiveProvider);
    final taskSearchOrigin = ref.watch(taskSearchOriginProvider);
    final drawerGestureEnabled =
        ref.watch(drawerGestureEnabledProvider) &&
        !searchActive &&
        (activeTab != MainTab.calendar ||
            !ref.watch(calendarDrawerBlockedProvider));
    final selection = ref.watch(taskSelectionProvider);
    final selecting = activeTab == MainTab.tasks && selection.selecting;
    final calendarFabCircle = ref.watch(calendarFabCircleProvider);
    final profileRoot = ref.watch(profileRootProvider);
    final fullScreenSettings =
        activeTab == MainTab.mine && profileRoot.settingsMode;
    if (!visibleTabs.contains(activeTab) && !fullScreenSettings) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!context.mounted) return;
        final currentTabs = ref.read(appPreferencesProvider).mainTabs;
        final tabs = currentTabs.isEmpty ? const [MainTab.tasks] : currentTabs;
        if (tabs.contains(ref.read(mainTabProvider))) return;
        final target = tabs.contains(MainTab.tasks)
            ? MainTab.tasks
            : tabs.first;
        ref.read(mainTabProvider.notifier).select(target);
      });
    }
    final hasNestedBack =
        _drawerOpen ||
        selecting ||
        fullScreenSettings ||
        searchActive ||
        (activeTab == MainTab.calendar && calendarExpanded) ||
        (activeTab == MainTab.tasks && taskSearchOrigin != null);
    Widget pageFor(MainTab tab) {
      return switch (tab) {
        MainTab.tasks => const TaskPage(),
        MainTab.matrix => const MatrixPage(),
        MainTab.calendar => const CalendarPage(),
        MainTab.mine => const SettingsHomePage(),
        MainTab.assistant => const AssistantPage(),
      };
    }

    return PopScope(
      canPop: !hasNestedBack,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_drawerOpen) {
          _scaffoldKey.currentState?.closeDrawer();
        } else if (selecting) {
          ref.read(taskSelectionProvider.notifier).exit();
        } else if (fullScreenSettings) {
          final target = ref.read(profileRootProvider.notifier).closeSettings();
          ref.read(mainTabProvider.notifier).select(target);
        } else if (searchActive) {
          ref.read(searchCloseRequestProvider.notifier).close();
          ref.read(searchOverlayActiveProvider.notifier).setActive(false);
        } else if (activeTab == MainTab.calendar && calendarExpanded) {
          ref.read(calendarCollapseRequestProvider.notifier).close();
          ref.read(calendarExpandedActiveProvider.notifier).setActive(false);
        } else if (activeTab == MainTab.tasks && taskSearchOrigin != null) {
          ref.read(searchOriginRestoreRequestProvider.notifier).restore();
        }
      },
      child: Scaffold(
        key: _scaffoldKey,
        onDrawerChanged: (isOpened) {
          if (_drawerOpen != isOpened) {
            setState(() => _drawerOpen = isOpened);
          }
        },
        drawer: const _QinghuiDrawer(),
        drawerEdgeDragWidth: QhControlPolicy.gesturesDrawerEdge.toDouble(),
        drawerEnableOpenDragGesture:
            drawerGestureEnabled && !selecting && !fullScreenSettings,
        body: Stack(
          children: [
            if (topInset > 0)
              Positioned(
                left: 0,
                right: 0,
                top: 0,
                height: topInset,
                child: ColoredBox(color: palette.surface),
              ),
            Positioned.fill(
              child: SafeArea(
                bottom: false,
                child: IndexedStack(
                  index: MainTab.values.indexOf(activeTab),
                  children: [
                    for (final tab in MainTab.values)
                      KeyedSubtree(key: ValueKey(tab), child: pageFor(tab)),
                  ],
                ),
              ),
            ),
            const Positioned(
              left: -2,
              top: -2,
              width: 1,
              height: 1,
              child: AgentRuntimeSurface(),
            ),
          ],
        ),
        floatingActionButton:
            selecting ||
                keyboardVisible ||
                (activeTab == MainTab.calendar && calendarExpanded)
            ? null
            : switch (activeTab) {
                MainTab.tasks ||
                MainTab.matrix ||
                MainTab.calendar => FloatingActionButton(
                  tooltip: '添加任务',
                  shape: activeTab == MainTab.calendar && calendarFabCircle
                      ? const CircleBorder()
                      : RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(QhRadii.fab),
                        ),
                  onPressed: () {
                    final now = DateTime.now();
                    DateTime? initialDate;
                    String? initialProjectId;
                    if (activeTab == MainTab.calendar) {
                      initialDate = ref.read(calendarSelectedDateProvider);
                    } else if (activeTab == MainTab.tasks) {
                      final location = ref.read(taskLocationProvider);
                      if (location.view == TaskView.project) {
                        initialProjectId = location.projectId;
                      } else if (location.view == TaskView.inbox) {
                        initialProjectId = 'inbox';
                      }
                      initialDate = switch (location.view) {
                        TaskView.today => DateTime(
                          now.year,
                          now.month,
                          now.day,
                        ),
                        TaskView.upcoming => DateTime(
                          now.year,
                          now.month,
                          now.day + 1,
                        ),
                        _ => null,
                      };
                    }
                    showTaskEditor(
                      context,
                      null,
                      initialDate: initialDate,
                      initialProjectId: initialProjectId,
                    );
                  },
                  child: const Icon(Symbols.add_rounded),
                ),
                _ => null,
              },
        bottomNavigationBar: selecting
            ? const _TaskSelectionBar()
            : keyboardVisible || fullScreenSettings || visibleTabs.length <= 1
            ? null
            : QhBottomBar(
                tabs: visibleTabs,
                selected: activeTab,
                onSelected: (tab) {
                  if (tab == MainTab.mine) {
                    ref.read(profileRootProvider.notifier).selectProfile();
                  }
                  ref.read(mainTabProvider.notifier).select(tab);
                },
              ),
      ),
    );
  }
}

class _TaskSelectionBar extends ConsumerWidget {
  const _TaskSelectionBar();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selection = ref.watch(taskSelectionProvider);
    final enabled = selection.selectedTasks.isNotEmpty;
    final palette = QhPalette.of(context);
    return Material(
      color: palette.surface,
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Divider(height: 1, thickness: 1, color: palette.line),
            Padding(
              padding: const EdgeInsets.all(QhSpacing.sm),
              child: Row(
                children: [
                  Expanded(
                    child: FilledButton(
                      key: const ValueKey('task-selection-reschedule'),
                      onPressed: enabled
                          ? () => _rescheduleSelected(context, ref)
                          : null,
                      child: const Text('改期'),
                    ),
                  ),
                  const SizedBox(width: QhSpacing.sm),
                  Expanded(
                    child: FilledButton(
                      key: const ValueKey('task-selection-move'),
                      onPressed: enabled
                          ? () => _moveSelected(context, ref)
                          : null,
                      child: const Text('移动清单'),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _rescheduleSelected(BuildContext context, WidgetRef ref) async {
    final selected = ref
        .read(taskSelectionProvider)
        .selectedTasks
        .values
        .toList();
    if (selected.isEmpty) return;
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: DateTime(now.year, now.month, now.day),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      helpText: '批量改期',
      cancelText: '取消',
      confirmText: '确定',
    );
    if (date == null || !context.mounted) return;
    if (!await _confirmRepeatingSeries(context, selected, '修改')) return;
    if (!context.mounted) return;
    final changed = ref
        .read(taskControllerProvider.notifier)
        .rescheduleTasks(selected, date);
    ref.read(taskSelectionProvider.notifier).exit();
    showQhMessage(
      ScaffoldMessenger.of(context),
      changed == 0 ? '所选任务无需更改' : '已改期 $changed 项任务',
    );
  }

  Future<void> _moveSelected(BuildContext context, WidgetRef ref) async {
    final selected = ref
        .read(taskSelectionProvider)
        .selectedTasks
        .values
        .toList();
    if (selected.isEmpty) return;
    final projects = ref.read(taskControllerProvider).projects;
    final projectId = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('移动到清单'),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final project in projects)
                  InkWell(
                    borderRadius: BorderRadius.circular(QhRadii.md),
                    onTap: () => Navigator.of(dialogContext).pop(project.id),
                    child: SizedBox(
                      width: double.infinity,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: QhSpacing.sm,
                          vertical: QhSpacing.md,
                        ),
                        child: Text(project.name),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('取消'),
          ),
        ],
      ),
    );
    if (projectId == null || !context.mounted) return;
    if (!await _confirmRepeatingSeries(context, selected, '修改')) return;
    if (!context.mounted) return;
    final changed = ref
        .read(taskControllerProvider.notifier)
        .moveTasksToProject(selected, projectId);
    ref.read(taskSelectionProvider.notifier).exit();
    showQhMessage(
      ScaffoldMessenger.of(context),
      changed == 0 ? '所选任务无需更改' : '已移动 $changed 项任务',
    );
  }

  Future<bool> _confirmRepeatingSeries(
    BuildContext context,
    List<Task> selected,
    String action,
  ) async {
    final count = selected
        .where((task) => task.occurrenceDate == null && task.repeats)
        .length;
    if (count == 0) return true;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('修改重复系列？'),
        content: Text('所选包含 $count 个重复系列，确认后将$action这些系列。所选的单次重复事项只$action本次。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('确认修改'),
          ),
        ],
      ),
    );
    return confirmed ?? false;
  }
}

class QhBottomBar extends StatelessWidget {
  const QhBottomBar({
    super.key,
    required this.tabs,
    required this.selected,
    required this.onSelected,
  });

  final List<MainTab> tabs;
  final MainTab selected;
  final ValueChanged<MainTab> onSelected;

  IconData _iconFor(MainTab tab) {
    return switch (tab) {
      MainTab.tasks => Symbols.checklist_rounded,
      MainTab.matrix => Symbols.grid_view_rounded,
      MainTab.calendar => Symbols.calendar_month_rounded,
      MainTab.mine => Symbols.person_outline_rounded,
      MainTab.assistant => Symbols.auto_awesome_rounded,
    };
  }

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final largeFont = MediaQuery.textScalerOf(context).scale(16) / 16 >= 1.4;
    final inline =
        QhAppearanceScope.layoutOf(context, 'nav') == 'inline' &&
        !largeFont &&
        MediaQuery.sizeOf(context).width >= 144 * tabs.length;
    return Material(
      color: palette.surface,
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              height: 0.75,
              color: palette.line.withValues(alpha: 0.55),
            ),
            ConstrainedBox(
              constraints: const BoxConstraints(
                minHeight: QhControl.bottomBarHeight,
              ),
              child: Row(
                children: [
                  for (final tab in tabs)
                    Expanded(
                      child: _QhBottomBarItem(
                        label: tab.title,
                        icon: _iconFor(tab),
                        selected: tab == selected,
                        inline: inline,
                        onTap: () => onSelected(tab),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _QhBottomBarItem extends StatelessWidget {
  const _QhBottomBarItem({
    required this.label,
    required this.icon,
    required this.selected,
    required this.inline,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final bool inline;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final foreground = selected ? palette.primary : palette.mutedStrong;
    final indicator = AnimatedContainer(
      duration: const Duration(milliseconds: QhMotionMs.standardMs),
      width: inline ? 30 : QhControl.bottomIndicatorWidth,
      height: QhControl.bottomIndicatorHeight,
      decoration: BoxDecoration(
        color: selected ? palette.primarySoft : Colors.transparent,
        borderRadius: BorderRadius.circular(QhRadii.pill),
      ),
      child: Icon(
        icon,
        size: inline ? 18 : QhControl.bottomBarIcon,
        color: foreground,
      ),
    );
    final labelText = Text(
      label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: Theme.of(context).textTheme.labelMedium?.copyWith(
        color: foreground,
        fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
      ),
    );
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: ExcludeSemantics(
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: QhControl.bottomBarHeight,
            ),
            child: inline
                ? Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      indicator,
                      const SizedBox(width: QhSpacing.xxs),
                      Flexible(child: labelText),
                    ],
                  )
                : Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      indicator,
                      const SizedBox(height: QhSpacing.xxs),
                      labelText,
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

class _QinghuiDrawer extends ConsumerWidget {
  const _QinghuiDrawer();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final store = ref.watch(taskControllerProvider);
    final organizer = ref.watch(organizerControllerProvider);
    final location = ref.watch(taskLocationProvider);
    final preferences = ref.watch(appPreferencesProvider);
    final hiddenFilters = preferences.hiddenFilterKeys;
    final visibleCategories = store.categories
        .where((category) => !hiddenFilters.contains('category:${category.id}'))
        .toList(growable: false);
    final visibleFilters = organizer.filters
        .where((filter) => !hiddenFilters.contains('custom:${filter.id}'))
        .toList(growable: false);
    final showAllShortcut = !hiddenFilters.contains('system:all');
    final shortcutCount = visibleCategories.length + (showAllShortcut ? 1 : 0);
    final palette = QhPalette.of(context);
    final today = dateOnly(DateTime.now());
    final activeTasks = store.tasks
        .where(
          (task) =>
              !task.completed &&
              !task.deleted &&
              !task.purged &&
              task.status == TaskStatus.open,
        )
        .toList(growable: false);
    final todayCount = activeTasks
        .where(
          (task) =>
              task.dueDate != null && !dateOnly(task.dueDate!).isAfter(today),
        )
        .length;
    final inboxCount = activeTasks
        .where((task) => task.projectId == 'inbox')
        .length;
    final upcomingCount = RecurrenceProjector.projectRange(
      activeTasks,
      start: addCalendarDays(today, 1),
      end: addCalendarDays(today, 7),
      maxPerTask: 64,
    ).where((task) => task.isOpen).length;
    final visibleProjects =
        store.projects
            .where((project) => project.id != 'inbox')
            .toList(growable: false)
          ..sort((left, right) {
            final order = left.sortOrder.compareTo(right.sortOrder);
            return order != 0 ? order : left.name.compareTo(right.name);
          });
    final largeFont = MediaQuery.textScalerOf(context).scale(14) >= 18;
    final router = GoRouter.of(context);
    final tagNames = {for (final tag in organizer.tags) tag.id: tag.name};
    final filterCounts = {
      for (final filter in organizer.filters)
        filter.id: TaskFilterProjector.project(
          store.tasks,
          filter.criteria,
          today: today,
          tagNames: tagNames,
        ).where((task) => !task.completed).length,
    };

    void select(TaskLocation next) {
      ref.read(searchCloseRequestProvider.notifier).close();
      ref.read(searchOverlayActiveProvider.notifier).setActive(false);
      ref.read(taskLocationProvider.notifier).select(next);
      ref.read(mainTabProvider.notifier).select(MainTab.tasks);
      Navigator.of(context).pop();
    }

    void openSearch() {
      ref.read(searchCloseRequestProvider.notifier).close();
      ref.read(searchOverlayActiveProvider.notifier).setActive(false);
      ref.read(mainTabProvider.notifier).select(MainTab.tasks);
      ref.read(taskSearchRequestProvider.notifier).request();
      Navigator.of(context).pop();
    }

    void push(String path) {
      ref.read(searchCloseRequestProvider.notifier).close();
      ref.read(searchOverlayActiveProvider.notifier).setActive(false);
      Navigator.of(context).pop();
      router.push(path);
    }

    return Drawer(
      width: QhControl.drawerWidth,
      backgroundColor: palette.surface,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.horizontal(
          right: Radius.circular(QhRadii.drawer),
        ),
      ),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(
            horizontal: QhSpacing.md,
            vertical: QhSpacing.xs,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: palette.primary,
                        borderRadius: BorderRadius.circular(QhRadii.input),
                      ),
                      child: Text(
                        '清',
                        style: Theme.of(
                          context,
                        ).textTheme.titleLarge?.copyWith(color: Colors.white),
                      ),
                    ),
                    const SizedBox(width: QhSpacing.sm),
                    Expanded(
                      child: Text(
                        '清辉清单',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                    IconButton(
                      tooltip: '搜索任务',
                      onPressed: openSearch,
                      icon: Icon(
                        Symbols.search_rounded,
                        color: palette.mutedStrong,
                      ),
                    ),
                  ],
                ),
              ),
              if (shortcutCount > 0)
                SizedBox(
                  height: largeFont
                      ? QhControl.drawerShortcutLargeHeight
                      : QhControl.drawerShortcutHeight,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: shortcutCount,
                    separatorBuilder: (_, _) =>
                        const SizedBox(width: QhSpacing.xs),
                    itemBuilder: (context, index) {
                      final shortcutWidth = largeFont
                          ? QhControl.drawerShortcutLargeWidth
                          : QhControl.drawerShortcutWidth;
                      if (showAllShortcut &&
                          index == visibleCategories.length) {
                        final selected = location.view == TaskView.all;
                        return SizedBox(
                          width: shortcutWidth,
                          child: _DrawerShortcutCard(
                            selected: selected,
                            background: selected
                                ? palette.primarySoft
                                : palette.canvas,
                            onTap: () => select(const TaskLocation.all()),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Symbols.tune_rounded,
                                  size: 21,
                                  color: palette.primary,
                                ),
                                const SizedBox(height: QhSpacing.xxs),
                                Text(
                                  '所有任务',
                                  maxLines: 2,
                                  textAlign: TextAlign.center,
                                  style: Theme.of(context).textTheme.labelSmall
                                      ?.copyWith(color: palette.ink),
                                ),
                              ],
                            ),
                          ),
                        );
                      }
                      final category = visibleCategories[index];
                      final color = colorFromHex(category.color);
                      final selected =
                          location.view == TaskView.category &&
                          location.categoryId == category.id;
                      return SizedBox(
                        width: shortcutWidth,
                        child: _DrawerShortcutCard(
                          selected: selected,
                          background: selected
                              ? color.withValues(alpha: 0.13)
                              : palette.canvas,
                          onTap: () =>
                              select(TaskLocation.category(category.id)),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                category.icon.isEmpty ? '•' : category.icon,
                                style: const TextStyle(fontSize: 24),
                              ),
                              const SizedBox(height: QhSpacing.xxs),
                              Text(
                                category.name,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.center,
                                style: Theme.of(context).textTheme.labelSmall
                                    ?.copyWith(
                                      color: selected ? color : palette.ink,
                                    ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Divider(height: 1, color: palette.line),
              ),
              if (!hiddenFilters.contains('system:inbox'))
                _DrawerEntry(
                  icon: Symbols.inbox_rounded,
                  label: '收集箱',
                  count: inboxCount,
                  selected: location.view == TaskView.inbox,
                  onTap: () => select(const TaskLocation.inbox()),
                ),
              if (!hiddenFilters.contains('system:today'))
                _DrawerEntry(
                  icon: Symbols.today_rounded,
                  label: '今天',
                  count: todayCount,
                  selected: location.view == TaskView.today,
                  onTap: () => select(const TaskLocation.today()),
                ),
              if (!hiddenFilters.contains('system:upcoming'))
                _DrawerEntry(
                  icon: Symbols.event_note_rounded,
                  label: '未来 7 天',
                  count: upcomingCount,
                  selected: location.view == TaskView.upcoming,
                  onTap: () => select(const TaskLocation.upcoming()),
                ),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Divider(height: 1, color: palette.line),
              ),
              if (visibleFilters.isNotEmpty) ...[
                const _DrawerSectionLabel('我的筛选器'),
                for (final filter in visibleFilters)
                  _DrawerEntry(
                    icon: Symbols.filter_alt_rounded,
                    label: filter.name,
                    count: filterCounts[filter.id] ?? 0,
                    selected:
                        location.view == TaskView.filter &&
                        location.filterId == filter.id,
                    onTap: () => select(TaskLocation.filter(filter.id)),
                  ),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Divider(height: 1, color: palette.line),
                ),
              ],
              if (visibleProjects.isNotEmpty) ...[
                const _DrawerSectionLabel('我的清单'),
                for (final project in visibleProjects)
                  _DrawerProjectEntry(
                    project: project,
                    count: activeTasks
                        .where((task) => task.projectId == project.id)
                        .length,
                    selected:
                        location.view == TaskView.project &&
                        location.projectId == project.id,
                    onTap: () => select(TaskLocation.project(project.id)),
                  ),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Divider(height: 1, color: palette.line),
                ),
              ],
              const _DrawerSectionLabel('历史记录'),
              if (!hiddenFilters.contains('system:completed'))
                _DrawerEntry(
                  icon: Symbols.check_circle_rounded,
                  label: '已完成',
                  count: store.tasks.where((task) => task.completed).length,
                  selected: false,
                  onTap: () => push('/completed'),
                ),
              _DrawerEntry(
                icon: Symbols.delete_outline_rounded,
                label: '最近删除',
                selected: false,
                onTap: () => push('/trash'),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Divider(height: 1, color: palette.line),
              ),
              _DrawerEntry(
                icon: Symbols.settings_rounded,
                label: '设置',
                selected: false,
                onTap: () {
                  ref.read(searchCloseRequestProvider.notifier).close();
                  ref
                      .read(searchOverlayActiveProvider.notifier)
                      .setActive(false);
                  ref
                      .read(profileRootProvider.notifier)
                      .openSettingsFromDrawer();
                  ref.read(mainTabProvider.notifier).select(MainTab.mine);
                  Navigator.of(context).pop();
                },
              ),
              _DrawerEntry(
                icon: Symbols.tune_rounded,
                label: '管理',
                selected: false,
                onTap: () => push('/manage'),
              ),
              const SizedBox(height: QhSpacing.xs),
            ],
          ),
        ),
      ),
    );
  }
}

class _DrawerShortcutCard extends StatelessWidget {
  const _DrawerShortcutCard({
    required this.selected,
    required this.background,
    required this.onTap,
    required this.child,
  });

  final bool selected;
  final Color background;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: background,
        borderRadius: BorderRadius.circular(QhRadii.input),
        child: InkWell(
          borderRadius: BorderRadius.circular(QhRadii.input),
          onTap: onTap,
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(QhRadii.input),
              border: Border.all(
                color: selected ? Colors.transparent : palette.line,
                width: 0.7,
              ),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

class _DrawerSectionLabel extends StatelessWidget {
  const _DrawerSectionLabel(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(11, 2, 11, 2),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
          color: QhPalette.of(context).mutedStrong,
        ),
      ),
    );
  }
}

class _DrawerEntry extends StatelessWidget {
  const _DrawerEntry({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.count = 0,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final int count;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected
            ? palette.primary.withValues(alpha: 0.11)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(QhRadii.md),
        child: InkWell(
          borderRadius: BorderRadius.circular(QhRadii.md),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: QhControl.minTouch),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
              child: Row(
                children: [
                  Icon(
                    icon,
                    size: QhSpacing.lg,
                    color: selected ? palette.primary : palette.mutedStrong,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                        color: selected ? palette.primary : palette.ink,
                        fontSize: 14,
                        fontWeight: selected
                            ? FontWeight.w600
                            : FontWeight.w400,
                      ),
                    ),
                  ),
                  if (count > 0)
                    Text(
                      '$count',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: palette.mutedStrong,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DrawerProjectEntry extends StatelessWidget {
  const _DrawerProjectEntry({
    required this.project,
    required this.count,
    required this.selected,
    required this.onTap,
  });

  final TaskProject project;
  final int count;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final color = colorFromHex(project.color);
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected ? color.withValues(alpha: 0.10) : Colors.transparent,
        borderRadius: BorderRadius.circular(QhRadii.md),
        child: InkWell(
          borderRadius: BorderRadius.circular(QhRadii.md),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: QhControl.minTouch),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              child: Row(
                children: [
                  Container(
                    width: 9,
                    height: 9,
                    decoration: BoxDecoration(
                      color: color,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      project.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                        color: selected ? color : palette.ink,
                        fontSize: 14,
                      ),
                    ),
                  ),
                  if (count > 0)
                    Text(
                      '$count',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: palette.mutedStrong,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

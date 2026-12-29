// App shell navigation, drawer, global search overlays and nested-back priority.
// Owns the shared visible-tab policy and the Android-parity drawer gestures.
// Keep navigation/state rules here aligned with navigation_controller.dart.
import 'package:flutter/services.dart';
import '../design/main_drawer.dart';
import '../application/agent_controller.dart';
import 'package:qinghui_tasks/design/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../application/navigation_controller.dart';
import '../application/s3_controller.dart';
import '../platform/native_identity.dart';
import '../application/organizer_controller.dart';
import '../application/task_controller.dart';
import '../design/generated/qh_tokens.dart';
import '../design/qh_appearance.dart';
import '../design/qh_components.dart';
import '../design/qh_theme.dart';
import '../domain/models/task.dart';
import '../domain/services/local_date.dart';
import '../domain/services/generated/qh_control_policy.dart';
import '../domain/services/task_filter.dart';
import '../features/assistant/assistant_page.dart';
import '../features/habits/habit_page.dart';
import '../features/calendar/calendar_page.dart';
import '../features/matrix/matrix_page.dart';
import '../features/settings/settings_home_page.dart';
import '../features/tasks/task_editor_sheet.dart';
import '../features/tasks/task_page.dart';
import '../features/tasks/completion_feedback.dart';
import 'app_preferences.dart';

part 'app_drawer.dart';
part 'main_more_panel.dart';

class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key});

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  final _scaffoldKey = GlobalKey<ScaffoldState>();
  final _drawerKey = GlobalKey<DrawerControllerState>();
  final _drawerContent = GlobalKey();
  final _moreKey = GlobalKey<MainMorePanelState>();
  bool _drawerOpen = false;
  bool _more = false;
  bool _editing = false;
  int? _pointer;
  bool _startedOpen = false;
  void _dismissMore() {
    if (mounted && _more) setState(() => _more = false);
  }

  void _openDrawer() {
    if (!_more && ModalRoute.of(context)?.isCurrent == true) {
      FocusManager.instance.primaryFocus?.unfocus();
      _drawerKey.currentState?.open();
    }
  }

  Future<void> _editTabs() async {
    if (_editing || !_more) return;
    _editing = true;
    _dismissMore();
    try {
      await context.push('/settings/tabs');
    } finally {
      _editing = false;
    }
  }

  void _choose(MainTab tab) {
    if (!ref.read(appPreferencesProvider).mainTabs.contains(tab)) return;
    if (_more) {
      _dismissMore();
      if (tab == ref.read(mainTabProvider)) return;
    }
    if (tab == MainTab.mine) {
      ref.read(profileRootProvider.notifier).selectProfile();
    }
    ref.read(mainTabProvider.notifier).select(tab);
  }

  void _cancelPointer(PointerCancelEvent event) {
    if (event.pointer != _pointer) return;
    _pointer = null;
    final restore = _startedOpen;
    // A cancelled drag can still settle by velocity after the raw event.
    Future.microtask(() {
      if (!mounted || _pointer != null) return;
      final drawer = _drawerKey.currentState;
      if (restore) {
        drawer?.open();
      } else if (_drawerContent.currentContext != null || _drawerOpen) {
        drawer?.close();
      }
    });
  }

  bool _visitedHabits = false;

  Future<void> _openDrawerPage(String path) async {
    if (!mounted || !_drawerOpen || ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    final settings = path == '/settings';
    if (settings) {
      ref.read(profileRootProvider.notifier).openSettingsFromDrawer();
    }
    try {
      await context.push(path);
    } finally {
      if (mounted && settings && ref.read(profileRootProvider).settingsMode) {
        ref.read(profileRootProvider.notifier).closeSettings();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final topInset = MediaQuery.paddingOf(context).top;
    final preferences = ref.watch(appPreferencesProvider);
    final visibleTabs = preferences.mainTabs.isEmpty
        ? const [MainTab.tasks]
        : preferences.mainTabs;
    final activeTab = ref.watch(mainTabProvider);
    if (activeTab == MainTab.habits) _visitedHabits = true;
    final navigation = preferences.navigation;
    ref.listen(mainTabProvider, (_, _) => _dismissMore());
    ref.listen(appPreferencesProvider, (old, next) {
      if (old?.mainTabs != next.mainTabs ||
          old?.bottomMode != next.bottomMode) {
        _dismissMore();
      }
    });
    ref.listen(syncDestinationProvider, (_, _) => _dismissMore());
    final native = ref.watch(nativeIdentityProvider);
    final habitKey = ValueKey((
      native.dataSpaceId,
      native.writerGeneration,
      ref.watch(syncDestinationProvider.select((s) => s.lease)),
    ));
    // Most tabs begin with a surface header. Chat starts directly on the canvas.
    // Paint behind the system icons without consuming the inset twice.
    final topColor = activeTab == MainTab.assistant
        ? palette.canvas
        : palette.surface;
    final taskLocation = ref.watch(taskLocationProvider);
    final scenePage = switch (activeTab) {
      MainTab.tasks => switch (taskLocation.view) {
        TaskView.today => 'today',
        TaskView.inbox => 'inbox',
        TaskView.upcoming => 'upcoming',
        _ => 'work',
      },
      MainTab.matrix => 'matrix',
      MainTab.calendar => 'calendar',
      MainTab.mine => 'settings',
      MainTab.assistant => 'assistant',
      MainTab.habits => 'today',
    };
    // Keep the conversation bar mounted behind the IME. Scaffold already
    // reserves max(IME, bar); removing the bar at the first pixel reverses
    // the viewport movement at both ends of the keyboard transition.
    final keyboardVisible =
        activeTab != MainTab.assistant &&
        MediaQuery.viewInsetsOf(context).bottom > 0;
    final searchActive = ref.watch(searchOverlayActiveProvider);
    final calendarExpanded = ref.watch(calendarExpandedActiveProvider);
    final taskSearchOrigin = ref.watch(taskSearchOriginProvider);
    final selection = ref.watch(taskSelectionProvider);
    final selecting = activeTab == MainTab.tasks && selection.selecting;
    final approval =
        activeTab == MainTab.assistant &&
        ref.watch(
          agentHostControllerProvider.select((s) => s.approval != null),
        );
    final range = activeTab.policy(
      blocked:
          !ref.watch(drawerGestureEnabledProvider) ||
          searchActive ||
          selecting ||
          approval ||
          _more,
      board: ref.watch(taskBoardModeProvider),
      calendarBlocked:
          calendarExpanded || ref.watch(calendarDrawerBlockedProvider),
    );
    final showMore =
        _more &&
        navigation.folded &&
        !selecting &&
        MediaQuery.viewInsetsOf(context).bottom == 0;
    if (_more && (!showMore || ModalRoute.isCurrentOf(context) != true)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _dismissMore();
      });
    }
    final calendarFabCircle = ref.watch(calendarFabCircleProvider);
    if (!visibleTabs.contains(activeTab)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!context.mounted) return;
        final currentTabs = ref.read(appPreferencesProvider).mainTabs;
        final tabs = currentTabs.isEmpty ? const [MainTab.tasks] : currentTabs;
        final current = ref.read(mainTabProvider);
        if (tabs.contains(current)) return;
        final profile = ref.read(profileRootProvider);
        final target = ref
            .read(appPreferencesProvider)
            .navigation
            .resolve(
              current,
              origin: profile.settingsMode ? profile.returnTab : null,
            );
        if (profile.settingsMode) {
          ref.read(profileRootProvider.notifier).closeSettings();
        } else {
          ref.read(profileRootProvider.notifier).reset();
        }
        ref.read(mainTabProvider.notifier).select(target);
      });
    }
    final hasNestedBack =
        showMore ||
        _drawerOpen ||
        selecting ||
        searchActive ||
        (activeTab == MainTab.calendar && calendarExpanded) ||
        (activeTab == MainTab.tasks && taskSearchOrigin != null);
    Widget pageFor(MainTab tab) {
      return switch (tab) {
        MainTab.tasks => CompletionSurface(
          active: activeTab == MainTab.tasks && !selecting,
          child: const TaskPage(),
        ),
        MainTab.matrix => const MatrixPage(),
        MainTab.calendar => CompletionSurface(
          active: activeTab == MainTab.calendar,
          child: const CalendarPage(),
        ),
        MainTab.mine => const SettingsHomePage(),
        MainTab.habits =>
          _visitedHabits && visibleTabs.contains(MainTab.habits)
              ? HabitPage(key: habitKey, embedded: true)
              : const SizedBox.shrink(),
        MainTab.assistant => QhAppearancePage(
          page: 'assistant',
          child: AssistantPage(
            foreground:
                activeTab == MainTab.assistant && !showMore && !_drawerOpen,
            openDrawer: _openDrawer,
          ),
        ),
      };
    }

    return PopScope(
      canPop: !hasNestedBack,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (showMore) {
          _dismissMore();
        } else if (_drawerOpen || _drawerContent.currentContext != null) {
          _drawerKey.currentState?.close();
        } else if (selecting) {
          ref.read(taskSelectionProvider.notifier).exit();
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
      child: CallbackShortcuts(
        bindings: {
          if (showMore)
            const SingleActivator(LogicalKeyboardKey.escape): _dismissMore,
        },
        child: MainDrawerScope(
          open: _openDrawer,
          covered: () =>
              _more || _drawerOpen || _drawerContent.currentContext != null,
          child: Listener(
            onPointerDown: (event) {
              if (_pointer == null) {
                _pointer = event.pointer;
                _startedOpen = _drawerOpen;
              }
            },
            onPointerCancel: _cancelPointer,
            onPointerUp: (event) {
              if (event.pointer == _pointer) _pointer = null;
            },
            child: Stack(
              fit: StackFit.expand,
              children: [
                Scaffold(
                  key: _scaffoldKey,
                  body: Stack(
                    children: [
                      const Positioned(
                        left: 0,
                        top: 0,
                        width: 1,
                        height: 1,
                        child: AgentRuntimeSurface(),
                      ),
                      if (topInset > 0)
                        Positioned(
                          left: 0,
                          right: 0,
                          top: 0,
                          height: topInset,
                          child: AnnotatedRegion<SystemUiOverlayStyle>(
                            value:
                                (ThemeData.estimateBrightnessForColor(
                                              topColor,
                                            ) ==
                                            Brightness.dark
                                        ? SystemUiOverlayStyle.light
                                        : SystemUiOverlayStyle.dark)
                                    .copyWith(
                                      statusBarColor: Colors.transparent,
                                    ),
                            child: ColoredBox(
                              key: const ValueKey('shell-top-inset'),
                              color: topColor,
                            ),
                          ),
                        ),
                      Positioned.fill(
                        child: SafeArea(
                          bottom: false,
                          child: ExcludeFocus(
                            excluding: showMore,
                            child: ExcludeSemantics(
                              excluding: showMore,
                              child: IndexedStack(
                                index: MainTab.values.indexOf(activeTab),
                                children: [
                                  for (final tab in MainTab.values)
                                    KeyedSubtree(
                                      key: ValueKey(tab),
                                      child: pageFor(tab),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                      if (showMore)
                        Positioned.fill(
                          child: MainMorePanel(
                            key: _moreKey,
                            tabs: navigation.extra,
                            active: activeTab,
                            dismiss: _dismissMore,
                            edit: _editTabs,
                            choose: _choose,
                          ),
                        ),
                    ],
                  ),
                  floatingActionButton:
                      showMore ||
                          selecting ||
                          keyboardVisible ||
                          searchActive ||
                          (activeTab == MainTab.calendar && calendarExpanded)
                      ? null
                      : switch (activeTab) {
                          MainTab.tasks ||
                          MainTab.matrix ||
                          MainTab.calendar => DrawerShield(
                            child: QhButtonMotion(
                              key: const ValueKey('task-add-motion'),
                              icon: true,
                              child: FloatingActionButton(
                                tooltip: '添加任务',
                                shape:
                                    activeTab == MainTab.calendar &&
                                        calendarFabCircle
                                    ? const CircleBorder()
                                    : RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(
                                          QhRadii.fab,
                                        ),
                                      ),
                                onPressed: () {
                                  final now = DateTime.now();
                                  DateTime? initialDate;
                                  String? initialProjectId;
                                  if (activeTab == MainTab.calendar) {
                                    initialDate = ref.read(
                                      calendarSelectedDateProvider,
                                    );
                                  } else if (activeTab == MainTab.tasks) {
                                    final location = ref.read(
                                      taskLocationProvider,
                                    );
                                    if (location.view == TaskView.project) {
                                      initialProjectId = location.projectId;
                                    } else if (location.view ==
                                        TaskView.inbox) {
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
                            ),
                          ),
                          _ => null,
                        },
                  bottomNavigationBar: selecting
                      ? const _TaskSelectionBar()
                      : keyboardVisible || visibleTabs.length <= 1
                      ? null
                      : DrawerShield(
                          child: QhAppearancePage(
                            page: scenePage,
                            child: QhBottomBar(
                              tabs: visibleTabs,
                              selected: activeTab,
                              mode: navigation.mode,
                              expanded: showMore,
                              onMore: () {
                                if (showMore) {
                                  _moreKey.currentState?.close();
                                  return;
                                }
                                if (MediaQuery.viewInsetsOf(context).bottom >
                                    0) {
                                  FocusManager.instance.primaryFocus?.unfocus();
                                  return;
                                }
                                if (!navigation.folded ||
                                    _drawerOpen ||
                                    _editing) {
                                  return;
                                }
                                FocusManager.instance.primaryFocus?.unfocus();
                                setState(() => _more = true);
                              },
                              onSelected: _choose,
                            ),
                          ),
                        ),
                ),
                DrawerHitGate(
                  protectedAt: (point) {
                    if (_drawerContent.currentContext != null || _drawerOpen) {
                      return false;
                    }
                    if (activeTab == MainTab.assistant &&
                        FocusManager.instance.primaryFocus?.context
                                ?.findAncestorWidgetOfExactType<
                                  EditableText
                                >() !=
                            null) {
                      return true;
                    }
                    return DrawerHitGate.protected(_scaffoldKey, point);
                  },
                  child: DrawerController(
                    key: _drawerKey,
                    alignment: DrawerAlignment.start,
                    drawerCallback: (open) {
                      if (open != _drawerOpen) {
                        setState(() => _drawerOpen = open);
                      }
                    },
                    enableOpenDragGesture: range != DrawerRange.disabled,
                    edgeDragWidth: range == DrawerRange.full
                        ? MediaQuery.sizeOf(context).width
                        : QhControlPolicy.gesturesDrawerEdge.toDouble(),
                    child: KeyedSubtree(
                      key: _drawerContent,
                      child: _QinghuiDrawer(onNavigate: _openDrawerPage),
                    ),
                  ),
                ),
              ],
            ),
          ),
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
    final controller = ref.read(taskControllerProvider.notifier);
    final messenger = ScaffoldMessenger.of(context);
    final result = controller.rescheduleTasksWithUndo(selected, date);
    ref.read(taskSelectionProvider.notifier).exit();
    if (result.changed == 0) {
      showQhMessage(messenger, '所选任务无需更改');
      return;
    }
    showQhMessage(
      messenger,
      '已改期 ${result.changed} 项任务',
      actionLabel: '撤销',
      onAction: () {
        final int restored;
        try {
          restored = controller.undoTaskOrganization(result.undo);
        } on Exception {
          showQhMessage(messenger, '撤销失败，请重试');
          return;
        }
        showQhMessage(messenger, restored == 0 ? '任务已更新，无法撤销' : '已撤销本次操作');
      },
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
    final controller = ref.read(taskControllerProvider.notifier);
    final messenger = ScaffoldMessenger.of(context);
    final result = controller.moveTasksToProjectWithUndo(selected, projectId);
    ref.read(taskSelectionProvider.notifier).exit();
    if (result.changed == 0) {
      showQhMessage(messenger, '所选任务无需更改');
      return;
    }
    showQhMessage(
      messenger,
      '已移动 ${result.changed} 项任务',
      actionLabel: '撤销',
      onAction: () {
        final int restored;
        try {
          restored = controller.undoTaskOrganization(result.undo);
        } on Exception {
          showQhMessage(messenger, '撤销失败，请重试');
          return;
        }
        showQhMessage(messenger, restored == 0 ? '任务已更新，无法撤销' : '已撤销本次操作');
      },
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
    this.mode = BottomMode.scroll,
    this.expanded = false,
    this.onMore,
  });

  final BottomMode mode;
  final bool expanded;
  final VoidCallback? onMore;
  final List<MainTab> tabs;
  final MainTab selected;
  final ValueChanged<MainTab> onSelected;

  static IconData iconFor(MainTab tab) {
    return switch (tab) {
      MainTab.tasks => Symbols.checklist_rounded,
      MainTab.matrix => Symbols.grid_view_rounded,
      MainTab.calendar => Symbols.calendar_month_rounded,
      MainTab.mine => Symbols.person_outline_rounded,
      MainTab.assistant => Symbols.auto_awesome_rounded,
      MainTab.habits => Icons.track_changes_rounded,
    };
  }

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final layout = NavigationLayout(tabs, mode);
    final direct = layout.direct;
    final count = direct.length + (layout.folded ? 1 : 0);
    final moreActive = layout.extra.contains(selected);
    final moreLabel = moreActive ? '更多，当前为${selected.title}' : '更多';
    final largeFont = MediaQuery.textScalerOf(context).scale(16) / 16 >= 1.4;
    final inline =
        QhAppearanceScope.layoutOf(context, 'nav') == 'inline' &&
        !largeFont &&
        MediaQuery.sizeOf(context).width >= 144 * count;
    if (!inline) {
      // The shell may briefly retain a hidden tab until the post-frame fallback.
      // Resolve against visible order, never the enum index.
      final index = layout.index(selected);
      final bar = NavigationBar(
        maintainBottomViewPadding: selected == MainTab.assistant,
        selectedIndex: index,
        // The SDK normally animates outgoing and incoming indicators together.
        animationDuration: Duration.zero,
        onDestinationSelected: (index) {
          if (index == direct.length) {
            onMore?.call();
          } else {
            onSelected(direct[index]);
          }
        },
        destinations: [
          for (final tab in direct)
            NavigationDestination(icon: Icon(iconFor(tab)), label: tab.title),
          if (layout.folded)
            NavigationDestination(
              tooltip: moreLabel,
              icon: Semantics(
                expanded: expanded,
                label: moreActive ? '当前为${selected.title}' : null,
                child: const Icon(Icons.more_horiz_rounded),
              ),
              label: '更多',
            ),
        ],
      );
      if (layout.folded || tabs.length < 6) return bar;
      final width = MediaQuery.sizeOf(context).width;
      final extent = largeFont ? QhSpacing.xxl * 3 : QhSpacing.xxl * 2;
      if (width >= extent * tabs.length) return bar;
      return _ScrollableTabs(
        key: ValueKey(('habit-nav', index, width, extent)),
        offset: (extent * (index + 0.5) - width / 2).clamp(
          0.0,
          extent * tabs.length - width,
        ),
        child: SizedBox(width: extent * tabs.length, child: bar),
      );
    }
    // NavigationBar stacks labels below icons. Keep the user's wide layout.
    return Material(
      color: palette.surface,
      child: SafeArea(
        top: false,
        maintainBottomViewPadding: selected == MainTab.assistant,
        child: Row(
          children: [
            for (final tab in direct)
              Expanded(
                child: _InlineTab(
                  label: tab.title,
                  icon: iconFor(tab),
                  selected: tab == selected,
                  onTap: () => onSelected(tab),
                ),
              ),
            if (layout.folded)
              Expanded(
                child: Semantics(
                  expanded: expanded,
                  label: moreActive ? '当前为${selected.title}' : null,
                  child: _InlineTab(
                    label: '更多',
                    icon: Icons.more_horiz_rounded,
                    selected: moreActive,
                    onTap: () => onMore?.call(),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _ScrollableTabs extends StatefulWidget {
  const _ScrollableTabs({super.key, required this.offset, required this.child});
  final double offset;
  final Widget child;
  @override
  State<_ScrollableTabs> createState() => _ScrollableTabsState();
}

class _ScrollableTabsState extends State<_ScrollableTabs> {
  late final controller = ScrollController(
    initialScrollOffset: widget.offset,
    keepScrollOffset: false,
  );
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    controller: controller,
    scrollDirection: Axis.horizontal,
    child: widget.child,
  );
}

class _InlineTab extends StatelessWidget {
  const _InlineTab({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final foreground = selected ? palette.primary : palette.mutedStrong;
    final indicator = Container(
      width: QhControl.bottomIndicatorHeight,
      height: QhControl.bottomIndicatorHeight,
      decoration: BoxDecoration(
        color: selected ? palette.primarySoft : Colors.transparent,
        borderRadius: BorderRadius.circular(QhRadii.pill),
      ),
      child: Icon(icon, size: QhControl.bottomBarIcon, color: foreground),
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
          splashFactory: NoSplash.splashFactory,
          highlightColor: Colors.transparent,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: QhControl.bottomBarHeight,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                indicator,
                const SizedBox(width: QhSpacing.xxs),
                Flexible(child: labelText),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// Navigation drawer and its task/location entries.
// Mirroring Android, badges summarize task projections without writing them.
// The shell owns open/close gestures and back priority.
part of 'app_shell.dart';

class _QinghuiDrawer extends ConsumerStatefulWidget {
  const _QinghuiDrawer({required this.onNavigate});
  final Future<void> Function(String) onNavigate;

  @override
  ConsumerState<_QinghuiDrawer> createState() => _QinghuiDrawerState();
}

class _QinghuiDrawerState extends ConsumerState<_QinghuiDrawer> {
  bool _navigating = false;

  @override
  Widget build(BuildContext context) {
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
    final showToday = !hiddenFilters.contains('system:today');
    final showUpcoming = !hiddenFilters.contains('system:upcoming');
    final showInbox = !hiddenFilters.contains('system:inbox');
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
    final upcomingCount = TaskFilterProjector.upcoming(
      store.tasks,
      today,
    ).where((task) => task.isOpen).length;
    final visibleProjects =
        store.projects
            .where((project) => project.id != 'inbox')
            .toList(growable: false)
          ..sort((left, right) {
            final order = left.sortOrder.compareTo(right.sortOrder);
            return order != 0 ? order : left.name.compareTo(right.name);
          });
    final largeFont =
        MediaQuery.textScalerOf(context).scale(QhSpacing.md) >= QhSpacing.xl;

    final tagNames = {for (final tag in organizer.tags) tag.id: tag.name};
    final tagProjects = {
      for (final t in organizer.tags)
        if (!t.deleted) t.id: t.projectId,
    };
    final filterCounts = {
      for (final filter in visibleFilters)
        filter.id: TaskFilterProjector.project(
          store.tasks,
          filter.criteria,
          today: today,
          tagNames: tagNames,
          tagProjects: tagProjects,
        ).where((task) => !task.completed).length,
    };

    void select(TaskLocation next) {
      if (!preferences.mainTabs.contains(MainTab.tasks)) {
        showQhMessage(ScaffoldMessenger.of(context), '请先在底栏页面添加任务');
        return;
      }
      if (_navigating) return;
      ref.read(searchCloseRequestProvider.notifier).close();
      ref.read(searchOverlayActiveProvider.notifier).setActive(false);
      ref.read(taskLocationProvider.notifier).select(next);
      ref.read(mainTabProvider.notifier).select(MainTab.tasks);
      Navigator.of(context).pop();
    }

    Future<void> push(String path) async {
      if (_navigating) return;
      _navigating = true;
      ref.read(searchCloseRequestProvider.notifier).close();
      ref.read(searchOverlayActiveProvider.notifier).setActive(false);
      // Push above the open drawer. Its scroll position and local history
      // entry must survive both the incoming slide and the back gesture.
      try {
        await widget.onNavigate(path);
      } finally {
        _navigating = false;
      }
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
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  horizontal: QhSpacing.md,
                  vertical: QhSpacing.xs,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: QhSpacing.xs,
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: QhControl.minTouch,
                            height: QhControl.minTouch,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: palette.primary,
                              borderRadius: BorderRadius.circular(
                                QhRadii.input,
                              ),
                            ),
                            child: Text(
                              '清',
                              style: Theme.of(context).textTheme.titleLarge
                                  ?.copyWith(
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.onPrimary,
                                  ),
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
                            onPressed: () => push('/search'),
                            icon: Icon(
                              Symbols.search_rounded,
                              color: palette.mutedStrong,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const _DrawerSectionLabel('快捷视图'),
                    if (showAllShortcut)
                      _DrawerEntry(
                        icon: Symbols.list_rounded,
                        label: '所有任务',
                        selected: location.view == TaskView.all,
                        onTap: () => select(const TaskLocation.all()),
                      ),
                    if (showToday)
                      _DrawerEntry(
                        icon: Symbols.today_rounded,
                        label: '今天',
                        count: todayCount,
                        selected: location.view == TaskView.today,
                        onTap: () => select(const TaskLocation.today()),
                      ),
                    if (showUpcoming)
                      _DrawerEntry(
                        icon: Symbols.event_note_rounded,
                        label: '未来 7 天',
                        count: upcomingCount,
                        selected: location.view == TaskView.upcoming,
                        onTap: () => select(const TaskLocation.upcoming()),
                      ),
                    _DrawerEntry(
                      icon: Icons.track_changes_rounded,
                      label: '习惯',
                      selected: false,
                      onTap: () {
                        if (preferences.mainTabs.contains(MainTab.habits)) {
                          ref
                              .read(mainTabProvider.notifier)
                              .select(MainTab.habits);
                          Navigator.of(context).pop();
                        } else {
                          push('/habits');
                        }
                      },
                    ),
                    if (showInbox || visibleProjects.isNotEmpty)
                      const _DrawerSectionLabel('我的清单'),
                    if (showInbox)
                      _DrawerEntry(
                        icon: Symbols.inbox_rounded,
                        label: '收集箱',
                        count: inboxCount,
                        selected: location.view == TaskView.inbox,
                        onTap: () => select(const TaskLocation.inbox()),
                      ),
                    for (final project in visibleProjects)
                      _DrawerEntry(
                        key: ValueKey('drawer-project-${project.id}'),
                        icon: Symbols.circle_rounded,
                        dot: colorFromHex(project.color),
                        label: project.name,
                        count: activeTasks
                            .where((task) => task.projectId == project.id)
                            .length,
                        selected:
                            location.view == TaskView.project &&
                            location.projectId == project.id,
                        onTap: () => select(TaskLocation.project(project.id)),
                      ),
                    if (visibleCategories.isNotEmpty) ...[
                      const _DrawerSectionLabel('分类'),
                      Wrap(
                        spacing: QhSpacing.xs,
                        runSpacing: QhSpacing.xs,
                        children: [
                          for (final category in visibleCategories)
                            _DrawerCategory(
                              category: category,
                              largeFont: largeFont,
                              selected:
                                  location.view == TaskView.category &&
                                  location.categoryId == category.id,
                              onTap: () =>
                                  select(TaskLocation.category(category.id)),
                            ),
                        ],
                      ),
                    ],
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
                    ],
                    const _DrawerSectionLabel('历史记录'),
                    _DrawerEntry(
                      icon: Symbols.bar_chart_rounded,
                      label: '统计与回顾',
                      selected: false,
                      onTap: () => push('/statistics'),
                    ),
                    if (!hiddenFilters.contains('system:completed'))
                      _DrawerEntry(
                        icon: Symbols.check_circle_rounded,
                        label: '已完成',
                        count: store.tasks
                            .where((task) => task.completed)
                            .length,
                        selected: false,
                        onTap: () => push('/completed'),
                      ),
                    _DrawerEntry(
                      icon: Symbols.history_rounded,
                      label: '全部动态',
                      selected: false,
                      onTap: () => push('/activity'),
                    ),
                    _DrawerEntry(
                      icon: Symbols.delete_outline_rounded,
                      label: '最近删除',
                      selected: false,
                      onTap: () => push('/trash'),
                    ),
                  ],
                ),
              ),
            ),
            Divider(height: 1, color: palette.line),
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: QhSpacing.md,
                vertical: QhSpacing.xs,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _DrawerEntry(
                      icon: Symbols.settings_rounded,
                      label: '设置',
                      selected: false,
                      onTap: () => push('/settings'),
                    ),
                  ),
                  Expanded(
                    child: _DrawerEntry(
                      icon: Symbols.tune_rounded,
                      label: '管理',
                      selected: false,
                      onTap: () => push('/manage'),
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

class _DrawerCategory extends StatelessWidget {
  const _DrawerCategory({
    required this.category,
    required this.largeFont,
    required this.selected,
    required this.onTap,
  });
  final TaskCategory category;
  final bool largeFont;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final color = colorFromHex(category.color);
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? palette.primarySoft : palette.canvas,
        borderRadius: BorderRadius.circular(QhRadii.md),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: QhControl.minTouch,
              minWidth: largeFont
                  ? QhControl.drawerShortcutLargeWidth
                  : QhControl.drawerShortcutWidth,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: QhSpacing.sm,
                vertical: QhSpacing.xs,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ExcludeSemantics(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        maxWidth: QhControl.settingsIconTile,
                      ),
                      child: Text(
                        category.icon.isEmpty ? '●' : category.icon,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(
                          context,
                        ).textTheme.bodyMedium?.copyWith(color: color),
                      ),
                    ),
                  ),
                  const SizedBox(width: QhSpacing.xxs),
                  Flexible(
                    child: Text(
                      category.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: selected ? palette.primary : palette.ink,
                      ),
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

class _DrawerSectionLabel extends StatelessWidget {
  const _DrawerSectionLabel(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        QhSpacing.sm,
        QhSpacing.md,
        QhSpacing.sm,
        QhSpacing.xxs,
      ),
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
    super.key,
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.count = 0,
    this.dot,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final int count;
  final Color? dot;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected ? palette.primarySoft : Colors.transparent,
        borderRadius: BorderRadius.circular(QhRadii.md),
        child: InkWell(
          borderRadius: BorderRadius.circular(QhRadii.md),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: QhControl.minTouch),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: QhSpacing.sm,
                vertical: QhSpacing.xs,
              ),
              child: Row(
                children: [
                  if (dot != null)
                    SizedBox.square(
                      dimension: QhSpacing.lg,
                      child: Center(
                        child: Icon(icon, size: QhSpacing.sm, color: dot),
                      ),
                    )
                  else
                    Icon(
                      icon,
                      size: QhSpacing.lg,
                      color: selected ? palette.primary : palette.mutedStrong,
                    ),
                  const SizedBox(width: QhSpacing.sm),
                  Expanded(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: selected ? palette.primary : palette.ink,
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

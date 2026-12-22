// Navigation drawer and its task/location entries.
// Mirroring Android, badges summarize task projections without writing them.
// The shell owns open/close gestures and back priority.
part of 'app_shell.dart';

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
      occurrencesStartInRange: true,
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

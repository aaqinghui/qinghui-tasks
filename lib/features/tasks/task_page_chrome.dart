// Task page header controls, search result rows and quick action widgets.
// Shares the parent library so private state and callbacks stay private.
// Existing layout, action order and navigation semantics are preserved.
part of 'task_page.dart';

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

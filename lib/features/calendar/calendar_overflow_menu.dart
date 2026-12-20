// Calendar view switching and filter menu options.
// Shares the parent library so private state and callbacks stay private.
// Existing layout, action order and navigation semantics are preserved.
part of 'calendar_page.dart';

class _CalendarOverflowMenu extends StatefulWidget {
  const _CalendarOverflowMenu({
    required this.mode,
    required this.monthStyle,
    required this.weekGrid,
    required this.searchOpen,
    required this.filterActive,
    required this.onToday,
    required this.onPickDate,
    required this.onToggleSearch,
    required this.onOpenFilter,
    required this.onMode,
    required this.onMonthStyle,
    required this.onWeekGrid,
  });

  final _CalendarMode mode;
  final _CalendarMonthStyle monthStyle;
  final bool weekGrid;
  final bool searchOpen;
  final bool filterActive;
  final VoidCallback onToday;
  final VoidCallback onPickDate;
  final VoidCallback onToggleSearch;
  final VoidCallback onOpenFilter;
  final ValueChanged<_CalendarMode> onMode;
  final ValueChanged<_CalendarMonthStyle> onMonthStyle;
  final ValueChanged<bool> onWeekGrid;

  @override
  State<_CalendarOverflowMenu> createState() => _CalendarOverflowMenuState();
}

class _CalendarOverflowMenuState extends State<_CalendarOverflowMenu> {
  final _controller = MenuController();

  String _modeTitle(_CalendarMode mode) {
    return switch (mode) {
      _CalendarMode.agenda => '列表',
      _CalendarMode.year => '年',
      _CalendarMode.month => '月',
      _CalendarMode.week => '周',
      _CalendarMode.threeDay => '3日',
      _CalendarMode.day => '日',
    };
  }

  void _run(VoidCallback callback) {
    _controller.close();
    callback();
  }

  Widget _modeItem(
    BuildContext context,
    _CalendarMode mode,
    String keyName, {
    bool? selected,
  }) {
    final active = selected ?? widget.mode == mode;
    return MenuItemButton(
      key: ValueKey('calendar-action-$keyName'),
      onPressed: () => _run(() => widget.onMode(mode)),
      leadingIcon: SizedBox(
        width: 18,
        child: active ? const Icon(Symbols.check_rounded, size: 18) : null,
      ),
      child: Text('${_modeTitle(mode)}视图'),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        MenuAnchor(
          controller: _controller,
          alignmentOffset: const Offset(-188, 4),
          menuChildren: [
            if (!widget.searchOpen) ...[
              MenuItemButton(
                key: const ValueKey('calendar-menu-today'),
                onPressed: () => _run(widget.onToday),
                leadingIcon: const Icon(Symbols.today_rounded, size: 20),
                child: const Text('回到今天'),
              ),
              MenuItemButton(
                key: const ValueKey('calendar-menu-pick-date'),
                onPressed: () => _run(widget.onPickDate),
                leadingIcon: const Icon(
                  Symbols.calendar_month_rounded,
                  size: 20,
                ),
                child: const Text('选择日期'),
              ),
            ],
            MenuItemButton(
              key: const ValueKey('calendar-menu-search'),
              onPressed: () => _run(widget.onToggleSearch),
              leadingIcon: Icon(
                widget.searchOpen
                    ? Symbols.close_rounded
                    : Symbols.search_rounded,
                size: 20,
              ),
              child: Text(widget.searchOpen ? '关闭搜索' : '搜索任务'),
            ),
            if (!widget.searchOpen) ...[
              MenuItemButton(
                key: const ValueKey('calendar-filter-menu-item'),
                onPressed: () => _run(widget.onOpenFilter),
                leadingIcon: const Icon(Symbols.filter_alt_rounded, size: 20),
                child: Row(
                  children: [
                    const Text('筛选'),
                    if (widget.filterActive) ...[
                      const SizedBox(width: QhSpacing.sm),
                      Text(
                        '已启用',
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: palette.mutedStrong,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const Divider(height: 1),
              SubmenuButton(
                key: const ValueKey('calendar-view-display-menu'),
                leadingIcon: const Icon(Symbols.tune_rounded, size: 20),
                trailingIcon: const Icon(
                  Symbols.chevron_right_rounded,
                  size: 18,
                ),
                menuChildren: [
                  _modeItem(context, _CalendarMode.agenda, 'list'),
                  _modeItem(context, _CalendarMode.year, 'year'),
                  _modeItem(context, _CalendarMode.month, 'month'),
                  if (widget.mode == _CalendarMode.month) ...[
                    const Divider(height: 1),
                    MenuItemButton(
                      key: const ValueKey('calendar-style-compact'),
                      onPressed: () => _run(
                        () => widget.onMonthStyle(_CalendarMonthStyle.compact),
                      ),
                      leadingIcon: SizedBox(
                        width: 18,
                        child: widget.monthStyle == _CalendarMonthStyle.compact
                            ? const Icon(Symbols.check_rounded, size: 18)
                            : null,
                      ),
                      child: const Text('简约月历'),
                    ),
                    MenuItemButton(
                      key: const ValueKey('calendar-style-schedule'),
                      onPressed: () => _run(
                        () => widget.onMonthStyle(_CalendarMonthStyle.schedule),
                      ),
                      leadingIcon: SizedBox(
                        width: 18,
                        child: widget.monthStyle == _CalendarMonthStyle.schedule
                            ? const Icon(Symbols.check_rounded, size: 18)
                            : null,
                      ),
                      child: const Text('日程月历'),
                    ),
                  ],
                  if (widget.mode == _CalendarMode.week) ...[
                    const Divider(height: 1),
                    MenuItemButton(
                      key: const ValueKey('calendar-action-weekGrid'),
                      onPressed: () => _run(() {
                        widget.onMode(_CalendarMode.week);
                        widget.onWeekGrid(true);
                      }),
                      leadingIcon: SizedBox(
                        width: 18,
                        child: widget.weekGrid
                            ? const Icon(Symbols.check_rounded, size: 18)
                            : null,
                      ),
                      child: const Text('周网格'),
                    ),
                    MenuItemButton(
                      key: const ValueKey('calendar-action-weekList'),
                      onPressed: () => _run(() {
                        widget.onMode(_CalendarMode.week);
                        widget.onWeekGrid(false);
                      }),
                      leadingIcon: SizedBox(
                        width: 18,
                        child: !widget.weekGrid
                            ? const Icon(Symbols.check_rounded, size: 18)
                            : null,
                      ),
                      child: const Text('周列表'),
                    ),
                  ],
                  const Divider(height: 1),
                  _modeItem(context, _CalendarMode.week, 'week'),
                  _modeItem(context, _CalendarMode.threeDay, 'threeDay'),
                  _modeItem(context, _CalendarMode.day, 'day'),
                ],
                child: Row(
                  children: [
                    const Text('视图与显示'),
                    const SizedBox(width: QhSpacing.sm),
                    Text(
                      '${_modeTitle(widget.mode)}视图',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: palette.mutedStrong,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
          builder: (context, controller, _) => IconButton(
            key: const ValueKey('calendar-overflow-menu'),
            tooltip: widget.filterActive && !widget.searchOpen
                ? '日历视图与更多，筛选已启用'
                : '日历视图与更多',
            onPressed: () {
              if (controller.isOpen) {
                controller.close();
              } else {
                controller.open();
              }
            },
            icon: const Icon(Symbols.more_vert_rounded),
          ),
        ),
        if (widget.filterActive && !widget.searchOpen)
          Positioned(
            right: 7,
            top: 7,
            child: IgnorePointer(
              child: Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  color: palette.primary,
                  shape: BoxShape.circle,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

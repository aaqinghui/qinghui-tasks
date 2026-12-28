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
  final _trigger = FocusNode();

  @override
  void dispose() {
    _trigger.dispose();
    super.dispose();
  }

  Future<void> _open(BuildContext button) async {
    final panel = _CalendarMenuPanel(widget);
    final bottom = QhAppearanceScope.layoutOf(context, 'menupos') == 'bottom';
    // Compute in the navigator overlay, not screen coordinates. Re-evaluate
    // on rotation and let Material measure each level and clamp to safe bounds.
    final overlay =
        Navigator.of(button).overlay!.context.findRenderObject()! as RenderBox;
    RelativeRect position() {
      final box = button.findRenderObject()! as RenderBox;
      final origin = box.localToGlobal(
        Offset(0, box.size.height + QhSpacing.xxs),
        ancestor: overlay,
      );
      return RelativeRect.fromRect(
        origin & Size(box.size.width, 0),
        Offset.zero & overlay.size,
      );
    }

    var lastPosition = position();
    final action = bottom
        ? await showModalBottomSheet<VoidCallback>(
            sheetAnimationStyle: qhSheetMotion(context),
            context: context,
            useSafeArea: true,
            builder: (_) => SafeArea(
              top: false,
              child: SingleChildScrollView(
                child: SizedBox(width: double.infinity, child: panel),
              ),
            ),
          )
        : await showMenu<VoidCallback>(
            context: context,
            popUpAnimationStyle: qhMenuMotion(context),
            positionBuilder: (_, _) {
              if (button.mounted) lastPosition = position();
              return lastPosition;
            },
            constraints: const BoxConstraints(
              minWidth: QhControl.menuWidth,
              maxWidth: QhControl.menuMaxWidth,
            ),
            items: [panel],
          );
    if (!mounted) return;
    _trigger.requestFocus();
    action?.call();
  }

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Builder(
          builder: (button) => IconButton(
            key: const ValueKey('calendar-overflow-menu'),
            focusNode: _trigger,
            tooltip: widget.filterActive && !widget.searchOpen
                ? '日历视图与更多，筛选已启用'
                : '日历视图与更多',
            onPressed: () => _open(button),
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

// A single popup entry keeps both levels on the same route. Only the second
// level owns local history so Back returns to the root before dismissal.
class _CalendarMenuPanel extends PopupMenuEntry<VoidCallback> {
  const _CalendarMenuPanel(this.menu);
  final _CalendarOverflowMenu menu;
  @override
  double get height => QhControl.minTouch;
  @override
  bool represents(VoidCallback? value) => false;
  @override
  State<_CalendarMenuPanel> createState() => _CalendarMenuPanelState();
}

class _CalendarMenuPanelState extends State<_CalendarMenuPanel> {
  LocalHistoryEntry? _displayEntry;
  bool get _display => _displayEntry != null;
  final _levelFocus = FocusNode();
  late final _CalendarOverflowMenu menu = widget.menu;

  @override
  void dispose() {
    _levelFocus.dispose();
    super.dispose();
  }

  void _openDisplay() {
    if (!mounted || _display) return;
    final entry = LocalHistoryEntry(
      onRemove: () {
        if (!mounted) return;
        setState(() => _displayEntry = null);
        _levelFocus.requestFocus();
      },
    );
    ModalRoute.of(context)!.addLocalHistoryEntry(entry);
    setState(() => _displayEntry = entry);
    _levelFocus.requestFocus();
  }

  void _back() {
    if (_display) {
      _displayEntry?.remove();
    } else {
      Navigator.of(context).pop();
    }
  }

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
    if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
    // Remove the submenu entry first, otherwise pop would consume only Back.
    _displayEntry?.remove();
    Navigator.of(context).pop<VoidCallback>(callback);
  }

  Widget _modeItem(
    BuildContext context,
    _CalendarMode mode,
    String keyName, {
    bool? selected,
  }) {
    final active = selected ?? menu.mode == mode;
    return MenuItemButton(
      overflowAxis: Axis.vertical,
      key: ValueKey('calendar-action-$keyName'),
      onPressed: () => _run(() => menu.onMode(mode)),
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
    // Let the modal barrier dismiss both levels on an outside tap. Otherwise
    // its pop would consume only the submenu's local history entry.
    return TapRegion(
      onTapOutside: _display ? (_) => _displayEntry?.remove() : null,
      child: Focus(
        canRequestFocus: false,
        onKeyEvent: (_, event) {
          if (event.logicalKey != LogicalKeyboardKey.escape) {
            return KeyEventResult.ignored;
          }
          if (event is KeyDownEvent) _back();
          return KeyEventResult.handled;
        },
        child: IntrinsicWidth(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_display) ...[
                MenuItemButton(
                  overflowAxis: Axis.vertical,
                  key: const ValueKey('calendar-display-back'),
                  focusNode: _levelFocus,
                  closeOnActivate: false,
                  onPressed: _back,
                  leadingIcon: const Icon(Symbols.arrow_back_rounded),
                  child: const Text('视图与显示'),
                ),
                const Divider(height: 1),

                _modeItem(context, _CalendarMode.agenda, 'list'),
                _modeItem(context, _CalendarMode.year, 'year'),
                _modeItem(context, _CalendarMode.month, 'month'),
                _modeItem(context, _CalendarMode.week, 'week'),
                _modeItem(context, _CalendarMode.threeDay, 'threeDay'),
                _modeItem(context, _CalendarMode.day, 'day'),
                if (menu.mode == _CalendarMode.month) ...[
                  const Divider(height: 1),
                  MenuItemButton(
                    overflowAxis: Axis.vertical,
                    key: const ValueKey('calendar-style-compact'),
                    onPressed: () => _run(
                      () => menu.onMonthStyle(_CalendarMonthStyle.compact),
                    ),
                    leadingIcon: SizedBox(
                      width: 18,
                      child: menu.monthStyle == _CalendarMonthStyle.compact
                          ? const Icon(Symbols.check_rounded, size: 18)
                          : null,
                    ),
                    child: const Text('简约月历'),
                  ),
                  MenuItemButton(
                    overflowAxis: Axis.vertical,
                    key: const ValueKey('calendar-style-schedule'),
                    onPressed: () => _run(
                      () => menu.onMonthStyle(_CalendarMonthStyle.schedule),
                    ),
                    leadingIcon: SizedBox(
                      width: 18,
                      child: menu.monthStyle == _CalendarMonthStyle.schedule
                          ? const Icon(Symbols.check_rounded, size: 18)
                          : null,
                    ),
                    child: const Text('日程月历'),
                  ),
                ],
                if (menu.mode == _CalendarMode.week) ...[
                  const Divider(height: 1),
                  MenuItemButton(
                    overflowAxis: Axis.vertical,
                    key: const ValueKey('calendar-action-weekGrid'),
                    onPressed: () => _run(() {
                      menu.onMode(_CalendarMode.week);
                      menu.onWeekGrid(true);
                    }),
                    leadingIcon: SizedBox(
                      width: 18,
                      child: menu.weekGrid
                          ? const Icon(Symbols.check_rounded, size: 18)
                          : null,
                    ),
                    child: const Text('周网格'),
                  ),
                  MenuItemButton(
                    overflowAxis: Axis.vertical,
                    key: const ValueKey('calendar-action-weekList'),
                    onPressed: () => _run(() {
                      menu.onMode(_CalendarMode.week);
                      menu.onWeekGrid(false);
                    }),
                    leadingIcon: SizedBox(
                      width: 18,
                      child: !menu.weekGrid
                          ? const Icon(Symbols.check_rounded, size: 18)
                          : null,
                    ),
                    child: const Text('周列表'),
                  ),
                ],
              ] else ...[
                if (!menu.searchOpen) ...[
                  MenuItemButton(
                    overflowAxis: Axis.vertical,
                    onPressed: () {
                      final router = GoRouter.of(context);
                      _run(() => router.push('/external-calendars'));
                    },
                    leadingIcon: const Icon(
                      Symbols.calendar_month_rounded,
                      size: 20,
                    ),
                    child: const Text('管理日历'),
                  ),
                  MenuItemButton(
                    overflowAxis: Axis.vertical,
                    key: const ValueKey('calendar-menu-today'),
                    onPressed: () => _run(menu.onToday),
                    leadingIcon: const Icon(Symbols.today_rounded, size: 20),
                    child: const Text('回到今天'),
                  ),
                  MenuItemButton(
                    overflowAxis: Axis.vertical,
                    key: const ValueKey('calendar-menu-pick-date'),
                    onPressed: () => _run(menu.onPickDate),
                    leadingIcon: const Icon(
                      Symbols.calendar_month_rounded,
                      size: 20,
                    ),
                    child: const Text('选择日期'),
                  ),
                ],
                MenuItemButton(
                  overflowAxis: Axis.vertical,
                  key: const ValueKey('calendar-menu-search'),
                  onPressed: () => _run(menu.onToggleSearch),
                  leadingIcon: Icon(
                    menu.searchOpen
                        ? Symbols.close_rounded
                        : Symbols.search_rounded,
                    size: 20,
                  ),
                  child: Text(menu.searchOpen ? '关闭搜索' : '搜索任务'),
                ),
                if (!menu.searchOpen) ...[
                  MenuItemButton(
                    overflowAxis: Axis.vertical,
                    onPressed: () {
                      final router = GoRouter.of(context);
                      _run(() => router.push('/external-calendars'));
                    },
                    leadingIcon: const Icon(
                      Symbols.calendar_month_rounded,
                      size: 20,
                    ),
                    child: const Text('管理日历'),
                  ),
                  MenuItemButton(
                    overflowAxis: Axis.vertical,
                    key: const ValueKey('calendar-filter-menu-item'),
                    onPressed: () => _run(menu.onOpenFilter),
                    leadingIcon: const Icon(
                      Symbols.filter_alt_rounded,
                      size: 20,
                    ),
                    child: Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        const Text('筛选'),
                        if (menu.filterActive) ...[
                          const SizedBox(width: QhSpacing.sm),
                          Text(
                            '已启用',
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(color: palette.mutedStrong),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const Divider(height: 1),
                  MenuItemButton(
                    overflowAxis: Axis.vertical,
                    closeOnActivate: false,
                    focusNode: _levelFocus,
                    onPressed: _openDisplay,
                    key: const ValueKey('calendar-view-display-menu'),
                    leadingIcon: const Icon(Symbols.tune_rounded, size: 20),
                    trailingIcon: const Icon(
                      Symbols.chevron_right_rounded,
                      size: 18,
                    ),

                    child: Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        const Text('视图与显示'),
                        const SizedBox(width: QhSpacing.sm),
                        Text(
                          '${_modeTitle(menu.mode)}视图',
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(color: palette.mutedStrong),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }
}

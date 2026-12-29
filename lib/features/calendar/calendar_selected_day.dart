// Selected-day detail panel, task completion and quick actions.
// Shares the parent library so private state and callbacks stay private.
// Existing layout, action order and navigation semantics are preserved.
part of 'calendar_page.dart';

class _CalendarSelectedDayPanel extends ConsumerStatefulWidget {
  const _CalendarSelectedDayPanel({
    required this.date,
    required this.tasks,
    required this.events,
    required this.store,
    required this.today,
    required this.completedMode,
    required this.tagNames,
    required this.showClose,
    required this.inline,
    required this.onAdd,
    required this.onClose,
  });

  final DateTime date;
  final List<Task> tasks;
  final List<ExternalEvent> events;
  final TaskStoreState store;
  final DateTime today;
  final CompletedDisplayMode completedMode;
  final Map<String, String> tagNames;
  final bool showClose;
  final bool inline;
  final VoidCallback onAdd;
  final VoidCallback onClose;

  @override
  ConsumerState<_CalendarSelectedDayPanel> createState() =>
      _CalendarSelectedDayPanelState();
}

class _CalendarSelectedDayPanelState
    extends ConsumerState<_CalendarSelectedDayPanel>
    with _CalendarCompletion<_CalendarSelectedDayPanel> {
  @override
  List<Task> get _calendarRows => widget.tasks;
  late bool _completedExpanded;

  @override
  void initState() {
    super.initState();
    _completedExpanded = widget.completedMode == CompletedDisplayMode.show;
  }

  @override
  void didUpdateWidget(covariant _CalendarSelectedDayPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.date != widget.date) _resetCompletions();
    if (oldWidget.completedMode != widget.completedMode) {
      _completedExpanded = widget.completedMode == CompletedDisplayMode.show;
    }
  }

  Future<void> _showQuickActions(Task task) async {
    final palette = QhPalette.of(context);
    await showModalBottomSheet<void>(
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
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  QhSpacing.md,
                  QhSpacing.xs,
                  QhSpacing.md,
                  QhSpacing.sm,
                ),
                child: Text(
                  task.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              if (!task.completed)
                ListTile(
                  leading: Icon(
                    Symbols.push_pin_rounded,
                    color: palette.primary,
                  ),
                  title: Text(task.pinned ? '取消置顶' : '置顶任务'),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    ref
                        .read(taskControllerProvider.notifier)
                        .setPinned(task.id, !task.pinned);
                  },
                ),
              ListTile(
                leading: const Icon(Symbols.edit_rounded),
                title: const Text('编辑任务'),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  showTaskEntry(context, task);
                },
              ),
              if (task.occurrenceDate != null)
                ListTile(
                  leading: Icon(
                    Symbols.skip_next_rounded,
                    color: palette.mutedStrong,
                  ),
                  title: const Text('跳过本次'),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    ref
                        .read(taskControllerProvider.notifier)
                        .setOccurrenceOverride(
                          task.id,
                          task.occurrenceDate!,
                          const {'deleted': true},
                        );
                  },
                ),
              ListTile(
                leading: Icon(
                  Symbols.delete_outline_rounded,
                  color: palette.highRed,
                ),
                title: Text(
                  task.occurrenceDate != null || task.repeats
                      ? '删除重复系列'
                      : '删除任务',
                  style: TextStyle(color: palette.highRed),
                ),
                onTap: () async {
                  Navigator.of(sheetContext).pop();
                  if (!await confirmTaskDeletion(context, task) || !mounted) {
                    return;
                  }
                  ref
                      .read(taskControllerProvider.notifier)
                      .moveToTrash(task.id);
                  showQhMessage(
                    ScaffoldMessenger.of(context),
                    '已删除“${task.title}”',
                    actionLabel: '撤销',
                    onAction: () {
                      ref
                          .read(taskControllerProvider.notifier)
                          .restoreFromTrash(task.id);
                    },
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final active = _visibleTasks(
      widget.tasks,
    ).where((task) => !task.completed).toList(growable: false);
    final completed = _visibleTasks(
      widget.tasks,
    ).where((task) => task.completed).toList(growable: false);
    final showCompleted =
        widget.completedMode != CompletedDisplayMode.hide &&
        completed.isNotEmpty;
    final completedVisible =
        widget.completedMode == CompletedDisplayMode.show || _completedExpanded;
    final habits = habitSectionRows(ref, widget.date, calendar: true);
    final content = <Widget>[
      for (final task in active)
        TaskRow(
          key: ValueKey(
            'calendar-task-${task.id}-${task.occurrenceDate ?? ''}',
          ),
          task: task,
          category: widget.store.category(task.categoryId),
          today: widget.today,
          tagNames: widget.tagNames,
          onTap: () => showTaskEntry(context, task),
          onToggle: () => _toggleCalendar(task),
          completing: _holding(task),
          arrived: task.completed && _latest == taskSelectionKey(task),
          onLongPress: () => _showQuickActions(task),
        ),
      if (habits.isNotEmpty)
        HabitSection(rows: habits, date: widget.date, calendar: true),
      if (showCompleted) ...[
        QhGroupHeading(
          title: '已完成',
          animateCount: true,
          count: completed.length,
          dotColor: palette.green,
          expanded: widget.completedMode == CompletedDisplayMode.collapse
              ? completedVisible
              : null,
          onToggle: widget.completedMode == CompletedDisplayMode.collapse
              ? () => setState(() => _completedExpanded = !_completedExpanded)
              : null,
        ),
        if (completedVisible)
          for (final task in completed)
            TaskRow(
              key: ValueKey(
                'calendar-completed-${task.id}-${task.occurrenceDate ?? ''}',
              ),
              task: task,
              category: widget.store.category(task.categoryId),
              today: widget.today,
              tagNames: widget.tagNames,
              onTap: () => showTaskEntry(context, task),
              onToggle: () => _toggleCalendar(task),
              completing: _holding(task),
              arrived: task.completed && _latest == taskSelectionKey(task),
              onLongPress: () => _showQuickActions(task),
            ),
      ],
      for (final event in widget.events)
        Padding(
          padding: const EdgeInsets.fromLTRB(
            QhSpacing.xs,
            QhSpacing.xs,
            QhSpacing.xs,
            0,
          ),
          child: _ExternalEventCard(event: event),
        ),
    ];
    return Padding(
      padding: widget.inline
          ? EdgeInsets.zero
          : const EdgeInsets.fromLTRB(
              QhSpacing.xs,
              0,
              QhSpacing.xs,
              QhSpacing.xs,
            ),
      child: Material(
        key: const ValueKey('month-day-panel'),
        color: palette.canvas,
        borderRadius: BorderRadius.circular(QhRadii.lg),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 6, 6),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          calendarAgendaDateLabel(widget.date, widget.today),
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        Text(
                          '${active.length} 项待完成',
                          style: Theme.of(context).textTheme.labelMedium
                              ?.copyWith(color: palette.mutedStrong),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: '在当天添加任务',
                    onPressed: widget.onAdd,
                    icon: Icon(
                      Symbols.add_rounded,
                      size: 20,
                      color: palette.primary,
                    ),
                  ),
                  if (widget.showClose)
                    IconButton(
                      tooltip: '收起当天日程',
                      onPressed: widget.onClose,
                      icon: Icon(
                        Symbols.close_rounded,
                        size: 18,
                        color: palette.mutedStrong,
                      ),
                    ),
                ],
              ),
            ),
            Divider(height: 1, color: palette.line),
            Expanded(
              child: _DayContents(
                date: widget.date,
                inline: widget.inline,
                child:
                    widget.tasks.isEmpty &&
                        widget.events.isEmpty &&
                        habits.isEmpty
                    ? Center(
                        child: Text(
                          '当天没有安排',
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(color: palette.mutedStrong),
                        ),
                      )
                    : ListView(
                        padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
                        children: content,
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// Swap just the day contents. The surrounding expansion owns the week
// anchor, and an outgoing task must never remain clickable or readable.
class _DayContents extends StatelessWidget {
  const _DayContents({
    required this.date,
    required this.inline,
    required this.child,
  });
  final DateTime date;
  final bool inline;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!inline) return child;
    return AnimatedSwitcher(
      duration: Duration(
        milliseconds: MediaQuery.disableAnimationsOf(context)
            ? 0
            : QhMotionMs.standardMs,
      ),
      switchInCurve: Curves.easeOut,
      layoutBuilder: (current, previous) => current!,
      transitionBuilder: _transition,
      child: KeyedSubtree(key: ValueKey(date), child: child),
    );
  }

  static Widget _transition(Widget child, Animation<double> progress) =>
      AnimatedBuilder(
        animation: progress,
        child: child,
        builder: (_, body) => Opacity(
          key: const ValueKey('month-content-entry'),
          opacity: .28 + .72 * progress.value,
          child: Transform.translate(
            offset: Offset(
              0,
              QhControl.calendarDayTravel * (1 - progress.value),
            ),
            transformHitTests: false,
            child: body,
          ),
        ),
      );
}

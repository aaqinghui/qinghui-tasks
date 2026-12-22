// Date-grouped calendar agenda rows with separated completed section.
// Shares the parent library so private state and callbacks stay private.
// Keeps date grouping, entry ordering and completed modes aligned with Android.
part of 'calendar_page.dart';

class _CalendarAgendaEntry {
  const _CalendarAgendaEntry.task(Task this.task) : event = null;
  const _CalendarAgendaEntry.event(ExternalEvent this.event) : task = null;

  final Task? task;
  final ExternalEvent? event;

  String get key => task != null
      ? 'task-${task!.id}-${task!.occurrenceDate ?? ''}'
      : 'event-${event!.id}';
  int get timeMinutes =>
      task?.dueTimeMinutes ??
      task?.endTimeMinutes ??
      event?.startTimeMinutes ??
      -1;
  int get parentRank {
    final parent = task?.parentId;
    return parent == null || parent.isEmpty ? 0 : 1;
  }

  String get title => task?.title ?? event!.title;
}

int _compareAgendaEntries(
  _CalendarAgendaEntry left,
  _CalendarAgendaEntry right,
) {
  final time = left.timeMinutes.compareTo(right.timeMinutes);
  if (time != 0) return time;
  final parent = left.parentRank.compareTo(right.parentRank);
  if (parent != 0) return parent;
  final title = left.title.compareTo(right.title);
  if (title != 0) return title;
  return left.key.compareTo(right.key);
}

class _CalendarAgendaList extends ConsumerStatefulWidget {
  const _CalendarAgendaList({
    super.key,
    required this.tasks,
    required this.events,
    required this.rangeStart,
    required this.rangeEnd,
    required this.today,
    required this.store,
    required this.tagNames,
    required this.completedMode,
    required this.emptyTitle,
    required this.emptyMessage,
    this.expansionResetKey,
  });

  final List<Task> tasks;
  final List<ExternalEvent> events;
  final DateTime rangeStart;
  final DateTime rangeEnd;
  final DateTime today;
  final TaskStoreState store;
  final Map<String, String> tagNames;
  final CompletedDisplayMode completedMode;
  final String emptyTitle;
  final String emptyMessage;
  final Object? expansionResetKey;

  @override
  ConsumerState<_CalendarAgendaList> createState() =>
      _CalendarAgendaListState();
}

class _CalendarAgendaListState extends ConsumerState<_CalendarAgendaList> {
  late bool _completedExpanded;

  @override
  void initState() {
    super.initState();
    _completedExpanded = widget.completedMode == CompletedDisplayMode.show;
  }

  @override
  void didUpdateWidget(covariant _CalendarAgendaList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.completedMode != widget.completedMode ||
        oldWidget.expansionResetKey != widget.expansionResetKey) {
      _completedExpanded = widget.completedMode == CompletedDisplayMode.show;
    }
  }

  void _toggleTask(Task task) {
    final completing = !task.completed;
    if (task.occurrenceDate == null) {
      ref
          .read(taskControllerProvider.notifier)
          .setCompleted(task.id, completing);
    } else {
      ref
          .read(taskControllerProvider.notifier)
          .setOccurrenceCompleted(task.id, task.occurrenceDate!, completing);
    }
    if (!completing) return;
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

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final rangeStart = dateOnly(widget.rangeStart);
    final rangeEnd = dateOnly(widget.rangeEnd);
    final groups = <DateTime, List<_CalendarAgendaEntry>>{};
    final completed = <({DateTime date, Task task})>[];
    for (final task in widget.tasks) {
      final rawStart = task.dueDate ?? task.endDate;
      var date = rawStart == null ? DateTime(9999) : dateOnly(rawStart);
      if (rawStart != null && date.isBefore(rangeStart)) date = rangeStart;
      if (task.completed) {
        completed.add((date: date, task: task));
        continue;
      }
      if (rawStart == null || date.isAfter(rangeEnd)) continue;
      (groups[date] ??= []).add(_CalendarAgendaEntry.task(task));
    }
    completed.sort((left, right) {
      final byDate = left.date.compareTo(right.date);
      if (byDate != 0) return byDate;
      return _compareAgendaEntries(
        _CalendarAgendaEntry.task(left.task),
        _CalendarAgendaEntry.task(right.task),
      );
    });
    for (final event in widget.events) {
      final start = dateOnly(event.startDate);
      final rawEnd = dateOnly(event.endDate);
      final end = rawEnd.isBefore(start) ? start : rawEnd;
      if (end.isBefore(rangeStart) || start.isAfter(rangeEnd)) continue;
      final date = start.isBefore(rangeStart) ? rangeStart : start;
      (groups[date] ??= []).add(_CalendarAgendaEntry.event(event));
    }
    for (final entries in groups.values) {
      entries.sort(_compareAgendaEntries);
    }
    final dates = groups.keys.toList()..sort();
    final showCompleted =
        completed.isNotEmpty &&
        widget.completedMode != CompletedDisplayMode.hide;
    if (dates.isEmpty && !showCompleted) {
      return QhEmptyState(
        icon: Symbols.event_note_rounded,
        title: widget.emptyTitle,
        message: widget.emptyMessage,
      );
    }
    final completedCollapsible =
        widget.completedMode == CompletedDisplayMode.collapse;
    final completedVisible =
        widget.completedMode == CompletedDisplayMode.show || _completedExpanded;
    return ListView(
      key: const ValueKey('calendar-agenda-list'),
      padding: const EdgeInsets.fromLTRB(
        QhSpacing.xs,
        QhSpacing.xxs,
        QhSpacing.xs,
        112,
      ),
      children: [
        for (final date in dates) ...[
          _CalendarAgendaCard(
            child: Column(
              children: [
                _CalendarAgendaHeader(
                  title: calendarAgendaDateLabel(date, widget.today),
                  count: groups[date]!.length,
                ),
                Divider(height: 1, color: palette.line),
                for (var index = 0; index < groups[date]!.length; index++) ...[
                  if (index > 0) Divider(height: 1, color: palette.line),
                  _entryRow(context, date, groups[date]![index]),
                ],
              ],
            ),
          ),
          const SizedBox(height: QhSpacing.sm),
        ],
        if (showCompleted)
          _CalendarAgendaCard(
            child: Column(
              children: [
                QhGroupHeading(
                  title: '已完成',
                  count: completed.length,
                  dotColor: palette.green,
                  expanded: completedCollapsible ? completedVisible : null,
                  onToggle: completedCollapsible
                      ? () => setState(
                          () => _completedExpanded = !_completedExpanded,
                        )
                      : null,
                ),
                if (completedVisible) ...[
                  Divider(height: 1, color: palette.line),
                  for (var index = 0; index < completed.length; index++) ...[
                    if (index > 0) Divider(height: 1, color: palette.line),
                    _taskRow(context, completed[index].task, null),
                  ],
                ],
              ],
            ),
          ),
      ],
    );
  }

  Widget _entryRow(
    BuildContext context,
    DateTime date,
    _CalendarAgendaEntry entry,
  ) {
    final task = entry.task;
    if (task != null) return _taskRow(context, task, date);
    return _CalendarAgendaExternalRow(event: entry.event!);
  }

  Widget _taskRow(BuildContext context, Task task, DateTime? date) {
    return TaskRow(
      key: ValueKey(
        'calendar-agenda-task-${task.id}-${task.occurrenceDate ?? ''}',
      ),
      task: task,
      category: widget.store.category(task.categoryId),
      today: widget.today,
      showDate: true,
      groupDate: date == null ? null : isoDate(date),
      tagNames: widget.tagNames,
      onTap: () => showTaskEntry(context, task),
      onToggle: () => _toggleTask(task),
      onLongPress: () => showTaskEntry(context, task),
    );
  }
}

class _CalendarAgendaCard extends StatelessWidget {
  const _CalendarAgendaCard({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    return Material(
      color: palette.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(QhRadii.lg),
        side: BorderSide(color: palette.line, width: 0.6),
      ),
      clipBehavior: Clip.antiAlias,
      child: child,
    );
  }
}

class _CalendarAgendaHeader extends StatelessWidget {
  const _CalendarAgendaHeader({required this.title, required this.count});

  final String title;
  final int count;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: QhControl.taskCheckTouch),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: QhSpacing.sm),
        child: Row(
          children: [
            Expanded(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: palette.ink,
                ),
              ),
            ),
            const SizedBox(width: QhSpacing.xs),
            Text(
              '$count',
              style: Theme.of(
                context,
              ).textTheme.labelMedium?.copyWith(color: palette.muted),
            ),
          ],
        ),
      ),
    );
  }
}

class _CalendarAgendaExternalRow extends StatelessWidget {
  const _CalendarAgendaExternalRow({required this.event});

  final ExternalEvent event;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final color = colorFromHex(event.color, fallback: palette.violet);
    final time = event.allDay || event.startTimeMinutes == null
        ? '全天'
        : formatWallTime(event.startTimeMinutes!);
    final source =
        '${event.calendarName}'
        '${event.location.isEmpty ? '' : ' · ${event.location}'}'
        ' · 只读外部日程';
    final largeFont = MediaQuery.textScalerOf(context).scale(16) / 16 >= 1.4;
    return Semantics(
      button: true,
      label: '外部日程：${event.title}',
      child: InkWell(
        key: ValueKey('calendar-agenda-event-${event.id}'),
        onTap: () => showExternalEventDetail(context, event),
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: QhControl.taskRowMinHeight,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: QhSpacing.sm,
              vertical: QhSpacing.xs,
            ),
            child: Row(
              children: [
                Container(
                  width: QhControl.taskCheckTouch,
                  height: QhControl.taskCheckTouch,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.14),
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: Icon(
                    Symbols.calendar_month_rounded,
                    size: 20,
                    color: color,
                  ),
                ),
                const SizedBox(width: QhSpacing.xs),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        event.title,
                        maxLines: largeFont ? 4 : 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                          color: palette.ink,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Wrap(
                        spacing: 7,
                        runSpacing: 2,
                        children: [
                          Text(
                            time,
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(color: palette.mutedStrong),
                          ),
                          Text(
                            source,
                            style: Theme.of(
                              context,
                            ).textTheme.labelSmall?.copyWith(color: color),
                          ),
                        ],
                      ),
                    ],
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

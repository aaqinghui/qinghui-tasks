// Date-grouped calendar agenda rows with separated completed section.
// Shares the parent library so private state and callbacks stay private.
// The same TaskRow and original instance entry point serve both lists.
part of 'calendar_page.dart';

class _CalendarAgendaEntry {
  const _CalendarAgendaEntry.task(Task this.task) : event = null;
  const _CalendarAgendaEntry.event(ExternalEvent this.event) : task = null;

  final Task? task;
  final ExternalEvent? event;

  String get key => task != null
      ? 'task-${task!.id}-${task!.occurrenceDate ?? ''}'
      : 'event-${event!.subscriptionId}-${event!.id}';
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
    required this.owner,
    required this.selected,
    required this.revision,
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
    this.week = false,
    this.sourcePending = false,
    this.onOpen,
  });
  final _CalendarPageState owner;
  final ValueChanged<Task>? onOpen;
  final DateTime selected;
  final int revision;
  final bool week, sourcePending;
  final List<Task> tasks;
  final List<ExternalEvent> events;
  final DateTime rangeStart, rangeEnd, today;
  final TaskStoreState store;
  final Map<String, String> tagNames;
  final CompletedDisplayMode completedMode;
  final String emptyTitle, emptyMessage;
  @override
  ConsumerState<_CalendarAgendaList> createState() =>
      _CalendarAgendaListState();
}

class _AgendaDay {
  final rows = <_CalendarAgendaEntry>[];
  final completed = <_CalendarAgendaEntry>[];
  final continuing = <_CalendarAgendaEntry>[];
}

class _CalendarAgendaListState extends ConsumerState<_CalendarAgendaList>
    with TickerProviderStateMixin, _AgendaScroll, _AgendaCompletion {
  @override
  void initState() {
    super.initState();
    _requested = widget.week ? null : widget.selected;
    if (!widget.week && widget.owner._resumeAgendaDay == widget.selected) {
      locate(
        widget.selected,
        animated: false,
        within: widget.owner._resumeAgendaOffset,
      );
    }
  }

  @override
  void didUpdateWidget(_CalendarAgendaList old) {
    super.didUpdateWidget(old);
    if (old.rangeStart != widget.rangeStart ||
        old.revision != widget.revision ||
        old.completedMode != widget.completedMode) {
      _cancelMoves();
    }
    _restoreWindow(old);
  }

  Map<DateTime, _AgendaDay> _groups() {
    final result = <DateTime, _AgendaDay>{};
    final start = widget.rangeStart, end = widget.rangeEnd;
    void put(_CalendarAgendaEntry item, DateTime? raw, DateTime? until) {
      if (raw == null) return;
      final date = dateOnly(raw);
      final first = date.isBefore(start) ? start : date;
      final last = until == null || until.isBefore(date)
          ? date
          : dateOnly(until);
      if (last.isBefore(start) || first.isAfter(end)) return;
      final group = result.putIfAbsent(first, _AgendaDay.new);
      if (item.task?.completed == true) {
        if (widget.completedMode != CompletedDisplayMode.hide) {
          group.completed.add(item);
        }
        return;
      }
      group.rows.add(item);
      for (
        var d = addCalendarDays(first, 1);
        !d.isAfter(end) && !d.isAfter(last);
        d = addCalendarDays(d, 1)
      ) {
        result.putIfAbsent(d, _AgendaDay.new).continuing.add(item);
      }
    }

    for (final task in _agendaTasks()) {
      final raw = task.dueDate ?? task.endDate;
      put(_CalendarAgendaEntry.task(task), raw, _lastCalendarDay(task));
    }
    for (final event in widget.events) {
      put(_CalendarAgendaEntry.event(event), event.startDate, event.endDate);
    }
    for (final group in result.values) {
      group.rows.sort(_compareAgendaEntries);
      group.completed.sort(_compareAgendaEntries);
    }
    return result;
  }

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final groups = _groups();
    if (groups.isEmpty) {
      _dates = const [];
      return widget.sourcePending
          ? const SizedBox.expand()
          : QhEmptyState(
              icon: Symbols.event_note_rounded,
              title: widget.emptyTitle,
              message: widget.emptyMessage,
            );
    }
    final requested = _requested;
    if (requested != null &&
        !requested.isBefore(widget.rangeStart) &&
        !requested.isAfter(widget.rangeEnd)) {
      groups.putIfAbsent(requested, _AgendaDay.new);
    }
    _dates = groups.keys.toList()..sort();
    _sections.removeWhere((d, _) => !groups.containsKey(d));
    _headers.removeWhere((d, _) => !groups.containsKey(d));
    return Stack(
      key: _viewport,
      fit: StackFit.expand,
      children: [
        NotificationListener<ScrollNotification>(
          onNotification: _observe,
          child: CustomScrollView(
            key: const ValueKey('calendar-agenda-list'),
            controller: _scroll,
            slivers: [
              for (final d in _dates) _section(d, groups[d]!, palette),
              SliverLayoutBuilder(
                builder: (_, constraints) {
                  final height = constraints.viewportMainAxisExtent;
                  final remaining = height - _extent(_dates.last);
                  return SliverToBoxAdapter(
                    child: SizedBox(
                      height: widget.week && _requested == null
                          ? 112
                          : math.max(112.0, remaining),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
        for (final move in _moves.values)
          if (move.moving)
            move.flight(
              context,
              _viewport,
              _row(move.task, null, flight: true),
            ),
      ],
    );
  }

  Widget _section(DateTime date, _AgendaDay day, QhPalette palette) {
    final done = day.completed;
    final key = (widget.week, date);
    final canFold = widget.completedMode == CompletedDisplayMode.collapse;
    final expanded = !canFold || widget.owner._expandedDays.contains(key);
    final empty = day.rows.isEmpty && done.isEmpty && day.continuing.isEmpty;
    Widget rows(List<_CalendarAgendaEntry> items) {
      Widget buildRow(int index) {
        final entry = items[index];
        return Material(
          color: palette.surface,
          child: QhRowRule(
            visible: index + 1 < items.length,
            start: QhSpacing.sm + QhControl.minTouch,
            end: QhSpacing.sm,
            child: entry.task == null
                ? _CalendarAgendaExternalRow(event: entry.event!)
                : _row(entry.task!, date),
          ),
        );
      }

      Widget slice(int start, int end) => SliverList.builder(
        itemCount: end - start,
        itemBuilder: (_, i) => buildRow(i + start),
      );
      // Only an explicit View request needs a mounted distant target.
      // Keep the rest of either section lazy, including variable-height rows.
      final id = _sought;
      final index = id == null
          ? -1
          : items.indexWhere(
              (e) => e.task != null && taskSelectionKey(e.task!) == id,
            );
      if (index < 0) return slice(0, items.length);
      return SliverMainAxisGroup(
        slivers: [
          if (index > 0) slice(0, index),
          SliverToBoxAdapter(child: buildRow(index)),
          if (index + 1 < items.length) slice(index + 1, items.length),
        ],
      );
    }

    return SliverMainAxisGroup(
      key: _sections.putIfAbsent(date, GlobalKey.new),
      slivers: [
        PinnedHeaderSliver(
          child: ColoredBox(
            color: palette.canvas,
            child: _CalendarAgendaHeader(
              title: calendarAgendaDateLabel(date, widget.today),
              count: day.rows.length,
            ),
          ),
        ),
        if (empty)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                '当天暂无安排',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ),
          ),
        if (day.continuing.isNotEmpty)
          SliverToBoxAdapter(
            child: TextButton(
              onPressed: () => showModalBottomSheet<void>(
                context: context,
                useSafeArea: true,
                builder: (ctx) => SafeArea(
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      for (final entry in day.continuing)
                        if (entry.task != null)
                          ListTile(
                            title: Text(entry.title),
                            onTap: () => showTaskEntry(ctx, entry.task!),
                          )
                        else
                          _CalendarAgendaExternalRow(event: entry.event!),
                    ],
                  ),
                ),
              ),
              child: Text('跨日安排 · ${day.continuing.length}'),
            ),
          ),
        if (day.rows.isNotEmpty) rows(day.rows),
        if (done.isNotEmpty) ...[
          SliverToBoxAdapter(
            child: Material(
              color: palette.surface,
              child: QhGroupHeading(
                key: _headers.putIfAbsent(date, GlobalKey.new),
                title: '已完成',
                count: done.length,
                dotColor: palette.green,
                recentTitle: _recentTitle(date),
                animateCount: true,
                expanded: canFold ? expanded : null,
                onToggle: canFold
                    ? () => setState(() {
                        if (expanded) {
                          widget.owner._expandedDays.remove(key);
                        } else {
                          widget.owner._expandedDays.add(key);
                        }
                      })
                    : null,
              ),
            ),
          ),
          if (expanded) rows(done),
        ],
      ],
    );
  }

  Widget _row(Task task, DateTime? date, {bool flight = false}) {
    final id = taskSelectionKey(task);
    final move = flight ? null : _moves[id];
    final landing = move != null && move.toCompleted == task.completed;
    final source = move != null && !landing;
    final row = TaskRow(
      key: flight
          ? null
          : ValueKey(
              'calendar-agenda-task-${task.id}-${task.occurrenceDate ?? ''}',
            ),
      task: task,
      category: widget.store.category(task.categoryId),
      today: widget.today,
      showDate: true,
      groupDate: date == null ? null : isoDate(date),
      tagNames: widget.tagNames,
      onTap: () => widget.onOpen != null
          ? widget.onOpen!(task)
          : showTaskEntry(context, task),
      onLongPress: () => showTaskEntry(context, task),
      onToggle: () => _toggle(task),
      completing: source && !task.completed,
      restoring: source && task.completed,
      flightCompleted: flight ? !task.completed : null,
    );
    return move == null ? row : move.slot(context, row, landing: landing);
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

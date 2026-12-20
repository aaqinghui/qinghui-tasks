// Timeline day columns, timed-block placement and task drag rendering.
// Shares the parent library so private state and callbacks stay private.
// Existing layout, action order and navigation semantics are preserved.
part of 'calendar_page.dart';

class _TimelineDayColumn extends StatelessWidget {
  const _TimelineDayColumn({
    required this.day,
    required this.hourHeight,
    required this.allDayHeight,
    required this.dateHeaderHeight,
    required this.firstHour,
    required this.lastHour,
    required this.tasks,
    required this.events,
    required this.today,
    required this.onOpenTask,
    required this.onAddSlot,
    required this.onExternalTap,
    this.schedulingEnabled = false,
    this.onScheduleDrop,
  });

  final DateTime day;
  final double hourHeight;
  final double allDayHeight;
  final double? dateHeaderHeight;
  final int firstHour;
  final int lastHour;
  final List<Task> tasks;
  final List<ExternalEvent> events;
  final DateTime today;
  final ValueChanged<Task> onOpenTask;
  final void Function(DateTime date, int minutes) onAddSlot;
  final ValueChanged<ExternalEvent> onExternalTap;
  final bool schedulingEnabled;
  final Future<void> Function(Task task, DateTime date, int minutes)?
  onScheduleDrop;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final largeFont = MediaQuery.textScalerOf(context).scale(16) / 16 >= 1.4;
    final theme = Theme.of(context).textTheme;
    final hours = List.generate(
      lastHour - firstHour + 1,
      (index) => firstHour + index,
    );
    final gridHeight = hours.length * hourHeight;
    final lineColor = palette.line.withValues(alpha: 0.4);
    final allDayTasks = tasks
        .where((task) => !_CalendarTimeline._isTimedOnDay(task, day))
        .toList(growable: false);
    final allDayEvents = events
        .where((event) => !_CalendarTimeline._eventStartsOn(event, day))
        .toList(growable: false);
    final allDayItems = <_TimelineAllDayItem>[
      for (final task in allDayTasks)
        _TimelineAllDayItem(
          title: task.title,
          tint: _taskPriorityTint(task, palette),
          onTap: () => onOpenTask(task),
          task: task,
        ),
      for (final event in allDayEvents)
        _TimelineAllDayItem(
          title: event.title,
          tint: colorFromHex(event.color, fallback: palette.violet),
          onTap: () => onExternalTap(event),
        ),
    ];
    final blocks = _placedBlocks();
    final isToday = dateOnly(day) == dateOnly(today);
    return SizedBox(
      key: ValueKey('timeline-day-${isoDate(day)}'),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (dateHeaderHeight != null)
            SizedBox(
              height: dateHeaderHeight,
              child: Center(
                child: Text(
                  '${day.month}/${day.day}',
                  maxLines: 1,
                  style: theme.labelMedium?.copyWith(
                    color: isToday ? palette.highRed : palette.ink,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          Container(
            height: allDayHeight,
            padding: const EdgeInsets.symmetric(
              horizontal: QhSpacing.xxs,
              vertical: 3,
            ),
            decoration: BoxDecoration(
              border: Border(
                top: BorderSide(color: lineColor, width: 0.7),
                left: BorderSide(color: lineColor, width: 0.7),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final item in allDayItems.take(2))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 2),
                    child: _allDayChip(item, largeFont),
                  ),
                if (allDayItems.length > 2)
                  Text(
                    '+${allDayItems.length - 2}',
                    maxLines: 1,
                    style: theme.labelSmall?.copyWith(color: palette.muted),
                  ),
              ],
            ),
          ),
          _timelineGrid(
            gridHeight,
            LayoutBuilder(
              builder: (context, constraints) {
                final width = constraints.maxWidth;
                return Stack(
                  children: [
                    Positioned.fill(
                      child: Column(
                        children: [
                          for (final hour in hours)
                            Container(
                              key: ValueKey(
                                'timeline-hour-${isoDate(day)}-$hour',
                              ),
                              height: hourHeight,
                              decoration: BoxDecoration(
                                border: Border(
                                  top: BorderSide(color: lineColor, width: 0.7),
                                  left: BorderSide(
                                    color: lineColor,
                                    width: 0.7,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    Positioned.fill(
                      child: GestureDetector(
                        key: ValueKey('timeline-slot-${isoDate(day)}'),
                        behavior: HitTestBehavior.translucent,
                        excludeFromSemantics: true,
                        onTapUp: (details) {
                          final totalMinutes = hours.length * 60;
                          final raw =
                              (details.localPosition.dy / hourHeight * 60)
                                  .floor()
                                  .clamp(0, totalMinutes - 1);
                          onAddSlot(
                            day,
                            (firstHour * 60 + (raw ~/ 60) * 60).clamp(
                              0,
                              23 * 60,
                            ),
                          );
                        },
                      ),
                    ),
                    for (final block in blocks)
                      Positioned(
                        top:
                            (block.visibleStart - firstHour * 60) /
                            60 *
                            hourHeight,
                        left: 2 + (width - 4) * block.column / block.maxColumns,
                        width: math.max(
                          0,
                          (width - 4) / block.maxColumns -
                              (block.maxColumns > 1 ? 1 : 0),
                        ),
                        height:
                            ((block.visibleEnd - block.visibleStart) /
                                    60 *
                                    hourHeight)
                                .clamp(28.0, gridHeight)
                                .toDouble(),
                        child: _taskChip(
                          block.task,
                          _TimelineBlockChip(
                            block: block,
                            largeFont: largeFont,
                            onTap: () => block.task != null
                                ? onOpenTask(block.task!)
                                : onExternalTap(block.event!),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _allDayChip(_TimelineAllDayItem item, bool largeFont) {
    final chip = _TimelineAllDayChip(item: item, largeFont: largeFont);
    final task = item.task;
    if (task == null || !schedulingEnabled) return chip;
    return _draggable(task, chip);
  }

  Widget _taskChip(Task? task, Widget chip) {
    if (task == null || !schedulingEnabled) return chip;
    return _draggable(task, chip);
  }

  Widget _draggable(Task task, Widget child) {
    return LongPressDraggable<Task>(
      data: task,
      dragAnchorStrategy: pointerDragAnchorStrategy,
      feedback: CalendarScheduleDragFeedback(title: task.title),
      childWhenDragging: Opacity(opacity: 0.35, child: child),
      child: child,
    );
  }

  Widget _timelineGrid(double gridHeight, Widget child) {
    final onDrop = onScheduleDrop;
    if (onDrop == null) return SizedBox(height: gridHeight, child: child);
    return _TimelineDropGrid(
      day: day,
      hourHeight: hourHeight,
      firstHour: firstHour,
      lastHour: lastHour,
      onDrop: onDrop,
      child: child,
    );
  }

  Color _taskPriorityTint(Task task, QhPalette palette) {
    return switch (task.priority) {
      TaskPriority.high => palette.highRed,
      TaskPriority.medium => palette.amber,
      TaskPriority.low => palette.primary,
      TaskPriority.none => palette.green,
    };
  }

  List<_TimelineBlock> _placedBlocks() {
    final rangeStart = firstHour * 60;
    final rangeEnd = (lastHour + 1) * 60;
    final blocks = <_TimelineBlock>[];
    for (final task in tasks) {
      if (!_CalendarTimeline._isTimedOnDay(task, day)) continue;
      final start = task.dueTimeMinutes!;
      final endsOnStartDay =
          task.endDate == null || dateOnly(task.endDate!) == day;
      final end =
          endsOnStartDay &&
              task.endTimeMinutes != null &&
              task.endTimeMinutes! > start
          ? task.endTimeMinutes!
          : (start + 30).clamp(start, 1440);
      final visibleStart = math.max(start, rangeStart);
      final visibleEnd = math.min(end, rangeEnd);
      if (visibleEnd <= visibleStart) continue;
      blocks.add(
        _TimelineBlock(
          start: start,
          end: end,
          visibleStart: visibleStart,
          visibleEnd: visibleEnd,
          title: task.title,
          task: task,
        ),
      );
    }
    for (final event in events) {
      if (!_CalendarTimeline._eventStartsOn(event, day)) continue;
      final start = event.startTimeMinutes!;
      final end = event.endTimeMinutes != null && event.endTimeMinutes! > start
          ? event.endTimeMinutes!
          : (start + 30).clamp(start, 1440);
      final visibleStart = math.max(start, rangeStart);
      final visibleEnd = math.min(end, rangeEnd);
      if (visibleEnd <= visibleStart) continue;
      blocks.add(
        _TimelineBlock(
          start: start,
          end: end,
          visibleStart: visibleStart,
          visibleEnd: visibleEnd,
          title: event.title,
          event: event,
        ),
      );
    }
    blocks.sort((left, right) {
      final start = left.visibleStart.compareTo(right.visibleStart);
      if (start != 0) return start;
      final end = right.visibleEnd.compareTo(left.visibleEnd);
      return end != 0 ? end : left.title.compareTo(right.title);
    });
    var cursor = 0;
    while (cursor < blocks.length) {
      final clusterStart = cursor;
      var clusterEnd = blocks[cursor].visibleEnd;
      cursor++;
      while (cursor < blocks.length &&
          blocks[cursor].visibleStart < clusterEnd) {
        if (blocks[cursor].visibleEnd > clusterEnd) {
          clusterEnd = blocks[cursor].visibleEnd;
        }
        cursor++;
      }
      final cluster = blocks.sublist(clusterStart, cursor);
      final columnEnds = <int>[];
      var maxColumns = 1;
      for (final block in cluster) {
        var column = 0;
        while (column < columnEnds.length &&
            columnEnds[column] > block.visibleStart) {
          column++;
        }
        if (column == columnEnds.length) {
          columnEnds.add(block.visibleEnd);
        } else {
          columnEnds[column] = block.visibleEnd;
        }
        block.column = column;
        maxColumns = maxColumns < column + 1 ? column + 1 : maxColumns;
      }
      for (final block in cluster) {
        block.maxColumns = maxColumns;
      }
    }
    return blocks;
  }
}

class _TimelineAllDayItem {
  const _TimelineAllDayItem({
    required this.title,
    required this.tint,
    required this.onTap,
    this.task,
  });

  final String title;
  final Color tint;
  final VoidCallback onTap;
  final Task? task;
}

class _TimelineAllDayChip extends StatelessWidget {
  const _TimelineAllDayChip({required this.item, required this.largeFont});

  final _TimelineAllDayItem item;
  final bool largeFont;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final background = Color.alphaBlend(
      item.tint.withValues(alpha: 0.14),
      palette.surface,
    );
    return Material(
      color: background,
      borderRadius: BorderRadius.circular(5),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: item.onTap,
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: Border(left: BorderSide(color: item.tint, width: 2)),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(5, 3, 5, 3),
            child: Text(
              item.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: palette.ink,
                fontSize: largeFont ? 12 : 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TimelineBlockChip extends StatelessWidget {
  const _TimelineBlockChip({
    required this.block,
    required this.largeFont,
    required this.onTap,
  });

  final _TimelineBlock block;
  final bool largeFont;
  final VoidCallback onTap;

  Color _tint(QhPalette palette) {
    final task = block.task;
    if (task != null) {
      return switch (task.priority) {
        TaskPriority.high => palette.highRed,
        TaskPriority.medium => palette.amber,
        TaskPriority.low => palette.primary,
        TaskPriority.none => palette.green,
      };
    }
    return colorFromHex(block.event?.color ?? '', fallback: palette.violet);
  }

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final tint = _tint(palette);
    final background = Color.alphaBlend(
      tint.withValues(alpha: 0.14),
      palette.surface,
    );
    return Material(
      color: background,
      borderRadius: BorderRadius.circular(5),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: Border(left: BorderSide(color: tint, width: 2)),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(5, 4, 5, 4),
            child: Align(
              alignment: Alignment.topLeft,
              child: Text(
                block.title,
                maxLines: largeFont ? 4 : 1,
                overflow: largeFont ? TextOverflow.clip : TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: palette.ink,
                  fontSize: largeFont ? 12 : 11,
                  height: largeFont ? 16 / 12 : 13 / 11,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TimelineBlock {
  _TimelineBlock({
    required this.start,
    required this.end,
    required this.visibleStart,
    required this.visibleEnd,
    required this.title,
    this.task,
    this.event,
  });

  final int start;
  final int end;
  final int visibleStart;
  final int visibleEnd;
  final String title;
  final Task? task;
  final ExternalEvent? event;
  int column = 0;
  int maxColumns = 1;
}

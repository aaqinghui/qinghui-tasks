// Place real half-open intervals first. Extremely short or narrow intervals
// may share a visual target but never become scheduling conflicts.
// The drag grid receives local coordinates independent of the fixed header.
part of 'calendar_page.dart';

class _TimelineDayColumn extends StatelessWidget {
  const _TimelineDayColumn({
    required this.day,
    required this.hourHeight,
    required this.firstHour,
    required this.lastHour,
    required this.entries,
    required this.selected,
    required this.nowMinute,
    required this.onOpenTask,
    required this.onAddSlot,
    required this.onExternalTap,
    required this.onDetails,
    required this.onScheduleDrop,
  });
  final DateTime day;
  final double hourHeight;
  final int firstHour, lastHour;
  final List<_CalendarAgendaEntry> entries;
  final bool selected;
  final int? nowMinute;
  final ValueChanged<Task> onOpenTask;
  final void Function(DateTime date, int minutes) onAddSlot;
  final ValueChanged<ExternalEvent> onExternalTap;
  final _ShowItems onDetails;
  final ScheduleDrop? onScheduleDrop;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final hours = lastHour - firstHour + 1;
    final line = BorderSide(
      color: palette.line.withValues(alpha: .7),
      width: .7,
    );
    final large = MediaQuery.textScalerOf(context).scale(16) >= 22.4;
    final height = hourHeight * hours;
    final grid = LayoutBuilder(
      builder: (context, box) {
        final width = box.maxWidth;
        final blocks = _blocks(height, large);
        return Stack(
          children: [
            Positioned.fill(
              child: Column(
                children: [
                  for (int h = firstHour; h <= lastHour; h++)
                    Container(
                      key: ValueKey('timeline-hour-${isoDate(day)}-$h'),
                      height: hourHeight,
                      decoration: BoxDecoration(
                        color: selected
                            ? palette.primary.withValues(alpha: .035)
                            : null,
                        border: Border(top: line, left: line),
                      ),
                    ),
                ],
              ),
            ),
            Positioned.fill(
              child: GestureDetector(
                key: ValueKey('timeline-slot-${isoDate(day)}'),
                behavior: HitTestBehavior.opaque,
                excludeFromSemantics: true,
                onTapUp: (e) {
                  final h = (e.localPosition.dy / hourHeight).floor().clamp(
                    0,
                    hours - 1,
                  );
                  onAddSlot(day, (firstHour + h) * 60);
                },
              ),
            ),
            for (final group in blocks)
              ..._position(context, group, width, large, palette),
            if (nowMinute != null)
              Positioned(
                top: ((nowMinute! / 60 - firstHour) * hourHeight - 3.5).clamp(
                  0.0,
                  height - 7,
                ),
                left: 0,
                right: 0,
                child: IgnorePointer(
                  child: Semantics(
                    label: '现在 ${formatWallTime(nowMinute!)}',
                    child: Row(
                      children: [
                        Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            color: palette.highRed,
                            shape: BoxShape.circle,
                          ),
                        ),
                        Expanded(
                          child: Container(height: 1.5, color: palette.highRed),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
    return SizedBox(
      key: ValueKey('timeline-day-${isoDate(day)}'),
      height: height,
      child: onScheduleDrop == null
          ? grid
          : _TimelineDropGrid(
              day: day,
              hourHeight: hourHeight,
              firstHour: firstHour,
              lastHour: lastHour,
              onDrop: onScheduleDrop!,
              child: grid,
            ),
    );
  }

  List<List<_TimedItem>> _blocks(double height, bool large) {
    final items = <_TimedItem>[];
    for (final entry in entries) {
      final piece = entry.segment(day);
      if (piece == null) continue;
      final start = math.max(piece.start, firstHour * 60);
      final end = math.min(piece.end, (lastHour + 1) * 60);
      if (end <= start) continue;
      final h = math.max(
        large
            ? QhControl.timelineBlockMinHeightLarge
            : QhControl.timelineBlockMinHeight,
        (end - start) * hourHeight / 60,
      );
      final top = math.min(
        height - h,
        (start - firstHour * 60) * hourHeight / 60,
      );
      items.add(_TimedItem(entry, start, end, piece.label, top, h));
    }
    items.sort((a, b) {
      final time = a.top.compareTo(b.top);
      if (time != 0) return time;
      final duration = b.height.compareTo(a.height);
      return duration != 0 ? duration : a.entry.key.compareTo(b.entry.key);
    });
    final groups = <List<_TimedItem>>[];
    var bottom = -1.0;
    for (final item in items) {
      if (item.top >= bottom) groups.add([]);
      groups.last.add(item);
      bottom = math.max(bottom, item.top + item.height);
    }
    return groups;
  }

  Iterable<Widget> _position(
    BuildContext context,
    List<_TimedItem> group,
    double width,
    bool large,
    QhPalette palette,
  ) sync* {
    final slots = <double>[];
    for (final item in group) {
      int column = slots.indexWhere((end) => end <= item.top);
      if (column < 0) {
        column = slots.length;
        slots.add(0);
      }
      item.column = column;
      slots[column] = item.top + item.height;
    }
    final col = (width - 4) / slots.length;
    if (slots.length > 1 &&
        (col <
                (large
                    ? QhControl.timelineWeekColumnWidthLarge
                    : QhControl.timelineWeekColumnWidth) ||
            slots.length > 2)) {
      final first = group.first;
      yield Positioned(
        top: first.top,
        left: 2,
        right: 2,
        height: slots.reduce(math.max) - first.top - 1,
        child: Material(
          color: palette.primarySoft,
          borderRadius: BorderRadius.circular(QhRadii.sm),
          child: InkWell(
            key: ValueKey('timeline-stack-${isoDate(day)}-${first.start}'),
            onTap: () => onDetails(day, group.map((x) => x.entry).toList()),
            child: Center(
              child: Semantics(
                label: '${first.label}，${group.length} 项，查看全部',
                child: Text(
                  width < 44 || large ? '${group.length}' : '${group.length} 项',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: palette.primary),
                ),
              ),
            ),
          ),
        ),
      );
      return;
    }
    for (final item in group) {
      final task = item.entry.task;
      final chip = _block(context, item, col, palette);
      yield Positioned(
        top: item.top,
        left: 2 + item.column * col,
        width: math.max(0.0, col - 1),
        height: item.height - 1,
        child: task != null && onScheduleDrop != null
            ? calendarScheduleDraggable(context, task, chip)
            : chip,
      );
    }
  }

  Widget _block(
    BuildContext context,
    _TimedItem item,
    double width,
    QhPalette palette,
  ) {
    final entry = item.entry;
    final task = entry.task;
    final tint = task == null
        ? colorFromHex(entry.event!.color, fallback: palette.violet)
        : switch (task.priority) {
            TaskPriority.high => palette.highRed,
            TaskPriority.medium => palette.amber,
            TaskPriority.low => palette.primary,
            TaskPriority.none => palette.green,
          };
    final tight = width < QhControl.timelineBlockNarrowWidth;
    final scale = MediaQuery.textScalerOf(context);
    final font = tight
        ? QhType.bodySmallSize
        : width < QhControl.timelineBlockDetailWidth
        ? QhType.labelLargeSize
        : QhType.bodyLargeSize;
    final line = scale.scale(font) * 1.3;
    final showTime =
        item.height - 7 >= line + scale.scale(QhType.labelSmallSize) * 1.35 &&
        width >= 42;
    final lines =
        ((item.height -
                    6 -
                    (showTime
                        ? scale.scale(QhType.labelSmallSize) * 1.35
                        : 0)) /
                line)
            .floor()
            .clamp(1, 3);
    final color = Color.alphaBlend(
      tint.withValues(alpha: task?.completed == true ? .075 : .14),
      palette.surface,
    );
    return Material(
      color: color,
      borderRadius: BorderRadius.circular(QhControl.timelineBlockRadius),
      clipBehavior: Clip.antiAlias,
      child: Semantics(
        button: true,
        label: '${entry.title}，${item.label}${task == null ? '，只读外部日程' : ''}',
        child: InkWell(
          onTap: () =>
              task == null ? onExternalTap(entry.event!) : onOpenTask(task),
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: Border(left: BorderSide(color: tint, width: 2)),
            ),
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: tight ? 2 : 6,
                vertical: 2,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.start,
                children: [
                  Flexible(
                    child: Text(
                      entry.title,
                      maxLines: lines,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: palette.ink,
                        fontSize: font,
                        height: 1.3,
                        fontWeight: FontWeight.w600,
                        decoration: task?.completed == true
                            ? TextDecoration.lineThrough
                            : null,
                      ),
                    ),
                  ),
                  if (showTime)
                    Row(
                      children: [
                        if (task == null && !tight)
                          const Padding(
                            padding: EdgeInsets.only(right: 2),
                            child: Icon(Symbols.lock_rounded, size: 12),
                          ),
                        Expanded(
                          child: Text(
                            tight ? formatWallTime(item.start) : item.label,
                            overflow: TextOverflow.ellipsis,
                            maxLines: 1,
                            style: TextStyle(
                              fontSize: QhType.labelSmallSize,
                              height: 1.3,
                              color: palette.mutedStrong,
                            ),
                          ),
                        ),
                      ],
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

class _TimedItem {
  _TimedItem(
    this.entry,
    this.start,
    this.end,
    this.label,
    this.top,
    this.height,
  );
  final _CalendarAgendaEntry entry;
  final int start, end;
  final String label;
  final double top, height;
  int column = 0;
}

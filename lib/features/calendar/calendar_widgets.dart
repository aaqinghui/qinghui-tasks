part of 'calendar_page.dart';

class _ExternalEventCard extends StatelessWidget {
  const _ExternalEventCard({required this.event});

  final ExternalEvent event;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final color = colorFromHex(event.color, fallback: palette.violet);
    return Material(
      color: color.withValues(alpha: 0.1),
      borderRadius: BorderRadius.circular(QhRadii.md),
      child: InkWell(
        borderRadius: BorderRadius.circular(QhRadii.md),
        onTap: () => showExternalEventDetail(context, event),
        child: Padding(
          padding: const EdgeInsets.all(QhSpacing.sm),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 4,
                height: 42,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: QhSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      event.title,
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${event.allDay || event.startTimeMinutes == null ? '全天' : formatWallTime(event.startTimeMinutes!)}'
                      ' · ${event.calendarName}'
                      '${event.location.isEmpty ? '' : ' · ${event.location}'}',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: palette.mutedStrong,
                      ),
                    ),
                    Text(
                      '只读外部日程',
                      style: Theme.of(
                        context,
                      ).textTheme.labelSmall?.copyWith(color: color),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TimelineDropGrid extends StatefulWidget {
  const _TimelineDropGrid({
    required this.day,
    required this.hourHeight,
    required this.firstHour,
    required this.lastHour,
    required this.onDrop,
    required this.child,
  });

  final DateTime day;
  final double hourHeight;
  final int firstHour;
  final int lastHour;
  final ScheduleDrop onDrop;
  final Widget child;

  @override
  State<_TimelineDropGrid> createState() => _TimelineDropGridState();
}

class _TimelineDropGridState extends State<_TimelineDropGrid> {
  final _gridKey = GlobalKey();
  int? _preview;

  int? _minute(Offset offset) {
    final box = _gridKey.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.attached) return null;
    return snappedTimelineDropMinutes(
      localY: box.globalToLocal(offset).dy,
      hourHeight: widget.hourHeight,
      firstHour: widget.firstHour,
      totalHours: widget.lastHour - widget.firstHour + 1,
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final height = (widget.lastHour - widget.firstHour + 1) * widget.hourHeight;
    return SizedBox(
      key: _gridKey,
      height: height,
      child: DragTarget<CalendarScheduleDrag>(
        onMove: (details) {
          final minute = _minute(details.offset);
          if (minute != _preview) setState(() => _preview = minute);
        },
        onLeave: (_) => setState(() => _preview = null),
        onAcceptWithDetails: (details) {
          final minute = _minute(details.offset);
          setState(() => _preview = null);
          if (minute != null) widget.onDrop(details.data, widget.day, minute);
        },
        builder: (context, candidates, rejected) {
          final minute = _preview;
          return Stack(
            fit: StackFit.expand,
            children: [
              widget.child,
              if (candidates.isNotEmpty && minute != null)
                Positioned(
                  top:
                      ((minute / 60 - widget.firstHour) * widget.hourHeight -
                              46)
                          .clamp(0.0, height - 48),
                  left: 1,
                  right: 1,
                  child: IgnorePointer(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Material(
                        key: const ValueKey('calendar-drop-preview'),
                        borderRadius: BorderRadius.circular(QhRadii.row),
                        color: palette.primary,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 3,
                            vertical: 2,
                          ),
                          child: Text(
                            '${widget.day.month}/${widget.day.day}\n${formatWallTime(minute)}',
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(color: Colors.white),
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

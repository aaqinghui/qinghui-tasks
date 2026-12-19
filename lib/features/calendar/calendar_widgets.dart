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
  final Future<void> Function(Task task, DateTime date, int minutes) onDrop;
  final Widget child;

  @override
  State<_TimelineDropGrid> createState() => _TimelineDropGridState();
}

class _TimelineDropGridState extends State<_TimelineDropGrid> {
  final _gridKey = GlobalKey();

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final height = (widget.lastHour - widget.firstHour + 1) * widget.hourHeight;
    return SizedBox(
      key: _gridKey,
      height: height,
      child: DragTarget<Task>(
        onAcceptWithDetails: (details) {
          final renderObject = _gridKey.currentContext?.findRenderObject();
          if (renderObject is! RenderBox) return;
          final local = renderObject.globalToLocal(details.offset);
          final minutes = snappedTimelineDropMinutes(
            localY: local.dy,
            hourHeight: widget.hourHeight,
            firstHour: widget.firstHour,
            totalHours: widget.lastHour - widget.firstHour + 1,
          );
          widget.onDrop(details.data, widget.day, minutes);
        },
        builder: (context, candidates, rejected) {
          final active = candidates.isNotEmpty;
          return DecoratedBox(
            decoration: BoxDecoration(
              color: active
                  ? palette.primary.withValues(alpha: 0.08)
                  : Colors.transparent,
            ),
            child: widget.child,
          );
        },
      ),
    );
  }
}

part of 'calendar_page.dart';

class _CalendarDateStrip extends StatefulWidget {
  const _CalendarDateStrip({
    required this.days,
    required this.selectedDate,
    required this.tasksByDate,
    required this.onSelect,
    required this.onSwipeRange,
    this.eventsOn,
  });

  final List<DateTime> days;
  final DateTime selectedDate;
  final Map<DateTime, List<Task>> tasksByDate;
  final ValueChanged<DateTime> onSelect;
  final ValueChanged<int> onSwipeRange;
  final List<ExternalEvent> Function(DateTime)? eventsOn;

  @override
  State<_CalendarDateStrip> createState() => _CalendarDateStripState();
}

class _CalendarDateStripState extends State<_CalendarDateStrip> {
  double _dragTotal = 0;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final largeFont = MediaQuery.textScalerOf(context).scale(16) / 16 >= 1.4;
    const labels = ['一', '二', '三', '四', '五', '六', '日'];
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onHorizontalDragStart: (_) => _dragTotal = 0,
      onHorizontalDragUpdate: (details) {
        _dragTotal += details.primaryDelta ?? 0;
      },
      onHorizontalDragEnd: (_) {
        if (_dragTotal.abs() >= QhControl.calendarSwipe) {
          widget.onSwipeRange(_dragTotal < 0 ? 1 : -1);
        }
      },
      child: ColoredBox(
        color: palette.surface,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: QhSpacing.sm,
            vertical: QhSpacing.xxs,
          ),
          child: Row(
            children: [
              for (var index = 0; index < widget.days.length; index++) ...[
                if (index > 0)
                  const SizedBox(width: QhControl.calendarStripGap),
                Expanded(
                  child: Builder(
                    builder: (context) {
                      final date = widget.days[index];
                      final normalized = dateOnly(date);
                      final selected =
                          normalized == dateOnly(widget.selectedDate);
                      final hasTasks =
                          (widget.tasksByDate[normalized] ?? const <Task>[])
                              .isNotEmpty ||
                          (widget.eventsOn?.call(normalized).isNotEmpty ??
                              false);
                      final dotColor = !hasTasks
                          ? Colors.transparent
                          : selected
                          ? Colors.white
                          : palette.primary;
                      return Semantics(
                        button: true,
                        selected: selected,
                        label:
                            '${date.month}月${date.day}日，'
                            '${labels[date.weekday - 1]}',
                        child: GestureDetector(
                          key: ValueKey('calendar-strip-${isoDate(date)}'),
                          behavior: HitTestBehavior.opaque,
                          onTap: () => widget.onSelect(normalized),
                          child: AnimatedContainer(
                            duration: const Duration(
                              milliseconds: QhMotionMs.standardMs,
                            ),
                            constraints: BoxConstraints(
                              minHeight: largeFont
                                  ? QhControl.calendarStripLargeHeight
                                  : QhControl.calendarStripHeight,
                            ),
                            padding: const EdgeInsets.symmetric(
                              vertical: QhSpacing.xxs,
                            ),
                            decoration: BoxDecoration(
                              color: selected
                                  ? palette.primary
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(QhRadii.lg),
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  labels[date.weekday - 1],
                                  maxLines: 1,
                                  style: Theme.of(context).textTheme.labelMedium
                                      ?.copyWith(
                                        color: selected
                                            ? Colors.white
                                            : palette.mutedStrong,
                                      ),
                                ),
                                Text(
                                  '${date.day}',
                                  maxLines: 1,
                                  style: Theme.of(context).textTheme.titleSmall
                                      ?.copyWith(
                                        color: selected
                                            ? Colors.white
                                            : palette.ink,
                                        fontWeight: FontWeight.w600,
                                      ),
                                ),
                                const SizedBox(height: 1),
                                AnimatedContainer(
                                  duration: const Duration(
                                    milliseconds: QhMotionMs.standardMs,
                                  ),
                                  width: 3,
                                  height: 3,
                                  decoration: BoxDecoration(
                                    color: dotColor,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

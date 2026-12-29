// The agenda moves by whole day cells. Other date headers navigate a period.
// Only settle commits the window, so a drag cannot issue a stream of reads.
// Hit targets stay fixed while the inner date surface responds to a press.
part of 'calendar_page.dart';

class _CalendarDateStrip extends StatefulWidget {
  const _CalendarDateStrip({
    required this.days,
    required this.today,
    required this.selectedDate,
    required this.tasksByDate,
    required this.onSelect,
    required this.onSwipeRange,
    this.eventsOn,
    this.continuous = false,
    this.leading = 0,
  });

  final List<DateTime> days;
  final DateTime today;
  final DateTime selectedDate;
  final Map<DateTime, List<Task>> tasksByDate;
  final ValueChanged<DateTime> onSelect;
  final ValueChanged<int> onSwipeRange;
  final List<ExternalEvent> Function(DateTime)? eventsOn;
  final bool continuous;
  final double leading;

  @override
  State<_CalendarDateStrip> createState() => _CalendarDateStripState();
}

class _CalendarDateStripState extends State<_CalendarDateStrip>
    with SingleTickerProviderStateMixin {
  late final AnimationController _shift;

  @override
  void initState() {
    super.initState();
    // Fixed week/three-day strips never animate their own offset. Initialise
    // the ticker while mounted, not on its first access during disposal.
    _shift = AnimationController.unbounded(vsync: this);
  }

  double _origin = 0;
  double _travel = 0;
  bool _cancelled = false;
  int _generation = 0;

  @override
  void dispose() {
    _shift.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(_CalendarDateStrip old) {
    super.didUpdateWidget(old);
    if (old.days.first != widget.days.first ||
        old.days.length != widget.days.length) {
      _generation++;
      _shift.value = 0;
    }
  }

  Future<void> _settle(int days) async {
    final generation = ++_generation;
    final dest = widget.continuous ? -days.toDouble() : 0.0;
    if (!MediaQuery.disableAnimationsOf(context) && _shift.value != dest) {
      try {
        await _shift
            .animateTo(
              dest,
              duration: const Duration(milliseconds: QhMotionMs.quickMs),
              curve: Curves.easeOut,
            )
            .orCancel;
      } on TickerCanceled {
        return;
      }
    }
    if (!mounted || generation != _generation) return;
    _shift.value = 0;
    if (days != 0) widget.onSwipeRange(days);
  }

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final count = widget.days.length;
    final large = MediaQuery.textScalerOf(context).scale(16) >= 22.4;
    final size = math.max(
      QhControl.calendarDateSurface,
      MediaQuery.textScalerOf(context).scale(21) + 6,
    );
    Widget cell(DateTime date) {
      final selected = date == widget.selectedDate;
      final today = date == dateOnly(widget.today);
      final marked =
          (widget.tasksByDate[date]?.isNotEmpty ?? false) ||
          (widget.eventsOn?.call(date).isNotEmpty ?? false);
      return Semantics(
        label:
            '${date.year}年${todayDisplayLabel(date)}${today ? '，今天' : ''}${marked ? '，有安排' : ''}',
        selected: selected,
        button: true,
        child: QhLocalPress(
          key: ValueKey('calendar-strip-${isoDate(date)}'),
          highlightColor: Colors.transparent,
          onTap: () {
            _generation++;
            _shift.value = 0;
            widget.onSelect(date);
          },
          releaseCurve: const _DayRelease(),
          releaseMs: QhMotionMs.settleMs,
          builder: (pressure) => ExcludeSemantics(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  '一二三四五六日'[date.weekday - 1],
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: selected ? palette.primary : palette.mutedStrong,
                  ),
                ),
                AnimatedBuilder(
                  animation: pressure,
                  builder: (_, child) => Transform.scale(
                    scale:
                        1 - (1 - QhControl.calendarDatePress) * pressure.value,
                    transformHitTests: false,
                    child: child,
                  ),
                  child: Container(
                    width: size,
                    height: size,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: selected ? palette.primary : null,
                      border: today && !selected
                          ? Border.all(color: palette.primary, width: 1.5)
                          : null,
                    ),
                    child: Text(
                      '${date.day}',
                      maxLines: 1,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        color: selected
                            ? Colors.white
                            : today
                            ? palette.primary
                            : palette.ink,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 2),
                Container(
                  width: 4,
                  height: 4,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: marked ? palette.primary : Colors.transparent,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return ColoredBox(
      color: palette.surface,
      child: Padding(
        padding: EdgeInsets.only(left: widget.leading, top: 4, bottom: 5),
        child: SizedBox(
          height: math.max(
            large
                ? QhControl.calendarStripLargeHeight
                : QhControl.calendarStripHeight,
            size + MediaQuery.textScalerOf(context).scale(17) + 7,
          ),
          child: LayoutBuilder(
            builder: (context, box) {
              final width = box.maxWidth / count;
              if (!widget.continuous) {
                return Row(
                  children: [
                    for (final day in widget.days) Expanded(child: cell(day)),
                  ],
                );
              }
              // A recognizer which already won can receive dragEnd for a platform
              // pointer cancellation. Discard that velocity before committing.
              return Listener(
                onPointerCancel: (_) => _cancelled = true,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  dragStartBehavior: DragStartBehavior.down,
                  onHorizontalDragStart: (_) {
                    _cancelled = false;
                    _generation++;
                    _shift.stop();
                    _origin = _shift.value;
                    _travel = 0;
                  },
                  onHorizontalDragUpdate: (details) {
                    _travel += details.primaryDelta ?? 0;
                    if (widget.continuous) {
                      _shift.value = _origin + _travel / width;
                    }
                  },
                  onHorizontalDragCancel: () => _settle(0),
                  onHorizontalDragEnd: (details) {
                    if (_cancelled) {
                      _settle(0);
                      return;
                    }
                    final speed = details.primaryVelocity ?? 0;
                    final carry =
                        _travel.abs() > width * .35 && speed.abs() > 650
                        ? (speed * .095 / width).clamp(-7.0, 7.0)
                        : 0.0;
                    _settle(-(_shift.value + carry).round());
                  },
                  child: AnimatedBuilder(
                    animation: _shift,
                    builder: (_, _) {
                      final first = (-_shift.value).floor();
                      return Stack(
                        clipBehavior: Clip.hardEdge,
                        children: [
                          for (
                            int i = first;
                            i < first + count + (_shift.value % 1 == 0 ? 0 : 1);
                            i++
                          )
                            Positioned(
                              key: ValueKey(i),
                              left: (i + _shift.value) * width,
                              top: 0,
                              bottom: 0,
                              width: width,
                              child: cell(
                                addCalendarDays(widget.days.first, i),
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

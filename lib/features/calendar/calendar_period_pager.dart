// One drag recognizer owns the whole period, including the header.
// The neighbour is mounted only during a drag, with an independent scroll
// controller. It never publishes a focus date or participates in semantics.
part of 'calendar_page.dart';

class _CalendarPeriodPager extends StatefulWidget {
  const _CalendarPeriodPager({
    required this.period,
    required this.onChange,
    required this.child,
    required this.preview,
  });
  final Object period;
  final Widget child;
  final Widget Function(int direction) preview;
  final ValueChanged<int> onChange;
  @override
  State<_CalendarPeriodPager> createState() => _CalendarPeriodPagerState();
}

class _CalendarPeriodPagerState extends State<_CalendarPeriodPager>
    with SingleTickerProviderStateMixin {
  late final _slide = AnimationController.unbounded(vsync: this);
  int _generation = 0;
  int _direction = 0;
  int _released = 0;
  bool _continuing = false;
  Widget? _preview;
  double _travel = 0;
  bool _cancelled = false;

  @override
  void didUpdateWidget(_CalendarPeriodPager old) {
    super.didUpdateWidget(old);
    if (widget.period != old.period) {
      if (_continuing) {
        _continuing = false;
        return;
      }
      _released = 0;
      _generation++;
      _slide.value = 0;
      _preview = null;
      _direction = 0;
    }
  }

  @override
  void dispose() {
    _slide.dispose();
    super.dispose();
  }

  Future<void> _settle(int direction) async {
    _released = direction;
    final seq = ++_generation;
    if (!MediaQuery.disableAnimationsOf(context)) {
      try {
        await _slide
            .animateTo(
              -direction.toDouble(),
              duration: const Duration(milliseconds: QhMotionMs.standardMs),
              curve: Curves.easeOutCubic,
            )
            .orCancel;
      } on TickerCanceled {
        return;
      }
    }
    if (!mounted || seq != _generation) return;
    _slide.value = 0;
    _preview = null;
    _direction = 0;
    _released = 0;
    if (direction != 0) widget.onChange(direction);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final width = box.maxWidth;
      // A recognizer which already won can receive dragEnd for a platform
      // pointer cancellation. Discard that velocity before committing.
      return Listener(
        onPointerCancel: (_) => _cancelled = true,
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          dragStartBehavior: DragStartBehavior.down,
          onHorizontalDragStart: (_) {
            _cancelled = false;
            _generation++;
            _slide.stop();
            // A completed flick owns its page even when a second drag starts
            // before the settle animation has reached the far edge.
            if (_released != 0) {
              _continuing = true;
              _preview = null;
              _direction = 0;
              _slide.value = 0;
              widget.onChange(_released);
              _released = 0;
            }
            _travel = _slide.value * width;
          },
          onHorizontalDragUpdate: (d) {
            _travel += d.primaryDelta ?? 0;
            _slide.value = (_travel / width).clamp(-1.0, 1.0);
          },
          onHorizontalDragCancel: () => _settle(0),
          onHorizontalDragEnd: (d) {
            if (_cancelled) {
              _settle(0);
              return;
            }
            final speed = d.primaryVelocity ?? 0;
            final flick = speed.abs() > QhControl.calendarFlickSpeed;
            // A fast reversal cancels the remaining displacement until the
            // pointer actually crosses the starting point.
            final commit = flick
                ? speed * _travel > 0 &&
                      _travel.abs() > QhControl.calendarFlickTravel
                : _travel.abs() >= QhControl.calendarSwipe;
            _settle(commit ? (_travel < 0 ? 1 : -1) : 0);
          },
          child: ClipRect(
            child: AnimatedBuilder(
              animation: _slide,
              child: widget.child,
              builder: (_, page) {
                final x = _slide.value * width;
                final direction = x < 0 ? 1 : -1;
                final moving =
                    x != 0 && !MediaQuery.disableAnimationsOf(context);
                if (moving && direction != _direction) {
                  _direction = direction;
                  _preview = widget.preview(direction);
                }
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    Transform.translate(
                      offset: Offset(moving ? x : 0, 0),
                      child: page,
                    ),
                    if (moving)
                      Transform.translate(
                        key: ValueKey(direction),
                        offset: Offset(x + direction * width, 0),
                        child: IgnorePointer(
                          child: ExcludeSemantics(child: _preview!),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
      );
    },
  );
}

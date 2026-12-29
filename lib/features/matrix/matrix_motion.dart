// Measure only mounted, visible occurrences. Each flight paints a passive
// copy above the two independently scrolling lists; semantics and activation
// stay with the real destination. Off-screen moves never scroll the page.
part of 'matrix_page.dart';

typedef _RowId = (String, String?);
typedef _Flight = ({Rect start, Rect end, Widget child});

class _MatrixMotion {
  _MatrixMotion(TickerProvider owner)
    : controller = AnimationController(
        vsync: owner,
        duration: const Duration(
          milliseconds:
              QhMotionMs.settleMs +
              QhMotionMs.landingHoldMs +
              QhMotionMs.landingFadeMs,
        ),
        value: 1,
      );
  final AnimationController controller;
  final viewport = GlobalKey();
  final mounted = <_RowId, _MeasuredState>{};
  final flights = <_RowId, _Flight>{};
  Map<_RowId, _Quadrant> _zones = {};
  int generation = 0;
  int? revision;
  double get elapsed => controller.value * controller.duration!.inMilliseconds;
  double get progress => Curves.easeInOutCubic.transform(
    (elapsed / QhMotionMs.settleMs).clamp(0, 1),
  );
  double get highlight =>
      1 -
      ((elapsed - QhMotionMs.settleMs - QhMotionMs.landingHoldMs) /
              QhMotionMs.landingFadeMs)
          .clamp(0, 1);
  _RowId key(Task t) => (t.id, t.occurrenceDate);
  void dispose() {
    controller.dispose();
    mounted.clear();
  }

  Rect? bounds(_RowId id) {
    final target = mounted[id];
    if (target == null || !target.mounted) return null;
    final box = target.context.findRenderObject();
    final frame = viewport.currentContext?.findRenderObject();
    if (box is! RenderBox ||
        frame is! RenderBox ||
        !box.attached ||
        !box.hasSize ||
        !frame.hasSize) {
      return null;
    }
    final rect = box.localToGlobal(Offset.zero, ancestor: frame) & box.size;
    if (!rect.isFinite || !(Offset.zero & frame.size).contains(rect.center)) {
      return null;
    }
    final scroll = Scrollable.maybeOf(
      target.context,
    )?.context.findRenderObject();
    if (scroll is RenderBox &&
        scroll.hasSize &&
        !(scroll.localToGlobal(Offset.zero, ancestor: frame) & scroll.size)
            .contains(rect.center)) {
      return null;
    }
    return rect;
  }

  void update(int next, Map<_Quadrant, List<Task>> buckets, bool reduced) {
    final current = {
      for (final e in buckets.entries)
        for (final t in e.value) key(t): e.key,
    };
    final old = _zones;
    _zones = current;
    if (revision == next) return;
    revision = next;
    final token = ++generation;
    final changed = current.keys
        .where((k) => old[k] != null && old[k] != current[k])
        .take(7)
        .toList();
    final origins = <_RowId, Rect>{};
    if (!reduced && changed.length <= 6) {
      for (final id in changed) {
        final active = flights[id];
        final rect = active != null && controller.isAnimating
            ? Rect.lerp(active.start, active.end, progress)
            : bounds(id);
        if (rect != null) origins[id] = rect;
      }
    }
    flights.clear();
    if (origins.isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (token != generation || viewport.currentContext == null) return;
      for (final entry in origins.entries) {
        final end = bounds(entry.key);
        if (end == null) continue;
        flights[entry.key] = (
          start: entry.value,
          end: end,
          child: mounted[entry.key]!.widget.child,
        );
      }
      if (flights.isNotEmpty) controller.forward(from: 0);
    });
  }

  Widget wrap(Widget child) => Stack(
    key: viewport,
    fit: StackFit.expand,
    children: [
      NotificationListener<ScrollStartNotification>(
        onNotification: (n) {
          if (n.dragDetails != null && controller.isAnimating) {
            controller.value = 1;
          }
          return false;
        },
        child: child,
      ),
      AnimatedBuilder(
        animation: controller,
        builder: (_, _) => flights.isEmpty || progress >= 1
            ? const SizedBox.shrink()
            : IgnorePointer(
                child: ExcludeSemantics(
                  child: Stack(
                    key: const ValueKey('matrix-movement'),
                    children: [
                      for (final f in flights.values)
                        Positioned.fromRect(
                          rect: Rect.lerp(f.start, f.end, progress)!,
                          child: f.child,
                        ),
                    ],
                  ),
                ),
              ),
      ),
    ],
  );
}

class _Measured extends StatefulWidget {
  const _Measured({
    required super.key,
    required this.motion,
    required this.id,
    required this.child,
  });
  final _MatrixMotion motion;
  final _RowId id;
  final Widget child;
  @override
  State<_Measured> createState() => _MeasuredState();
}

class _MeasuredState extends State<_Measured> {
  @override
  void initState() {
    super.initState();
    widget.motion.mounted[widget.id] = this;
  }

  @override
  void dispose() {
    if (widget.motion.mounted[widget.id] == this) {
      widget.motion.mounted.remove(widget.id);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final motion = widget.motion;
    return AnimatedBuilder(
      animation: motion.controller,
      child: widget.child,
      builder: (context, child) {
        if (!motion.flights.containsKey(widget.id) ||
            motion.controller.isCompleted) {
          return child!;
        }
        if (motion.progress < 1) {
          return Opacity(
            opacity: 0,
            alwaysIncludeSemantics: true,
            child: child,
          );
        }
        return DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(QhRadii.md),
            color: QhPalette.of(
              context,
            ).primary.withValues(alpha: motion.highlight * .16),
          ),
          child: child,
        );
      },
    );
  }
}

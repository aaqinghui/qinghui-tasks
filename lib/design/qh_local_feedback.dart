// Keep pointer arbitration and accessibility in Material. A press changes
// only the painted part chosen by the caller, never its layout or hit box.
import 'generated/qh_tokens.dart';
import 'material.dart';

/// Exposes an ink press to a glyph or bar inside the original touch area.
class QhLocalPress extends StatefulWidget {
  const QhLocalPress({
    super.key,
    required this.onTap,
    required this.builder,
    this.radius,
    this.highlightColor,
    this.releaseCurve = Curves.easeOut,
    this.releaseMs = QhMotionMs.standardMs,
  });
  final VoidCallback? onTap;
  final Widget Function(Animation<double> pressure) builder;
  final BorderRadius? radius;
  final Color? highlightColor;
  final Curve releaseCurve;
  final int releaseMs;

  @override
  State<QhLocalPress> createState() => _LocalPressState();
}

class _LocalPressState extends State<QhLocalPress>
    with SingleTickerProviderStateMixin {
  late final _pressure = AnimationController.unbounded(vsync: this);
  bool _reduced = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduced = MediaQuery.disableAnimationsOf(context);
    if (_reduced) _pressure.value = 0;
  }

  @override
  void didUpdateWidget(QhLocalPress oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.onTap == null && oldWidget.onTap != null) _pressure.value = 0;
  }

  @override
  void dispose() {
    _pressure.dispose();
    super.dispose();
  }

  void _highlight(bool pressed) {
    if (_reduced || !mounted) return;
    _pressure.animateTo(
      pressed ? 1 : 0,
      duration: const Duration(milliseconds: QhMotionMs.pressMs),
      curve: Curves.easeOut,
    );
  }

  void _activate() {
    // A fast tap can resolve before the first frame of compression.
    if (!_reduced) {
      _pressure.value = 1;
      _pressure.animateTo(
        0,
        duration: Duration(milliseconds: widget.releaseMs),
        curve: widget.releaseCurve,
      );
    }
    widget.onTap?.call();
  }

  @override
  Widget build(BuildContext context) => InkWell(
    splashFactory: NoSplash.splashFactory,
    borderRadius: widget.radius,
    highlightColor: widget.highlightColor,
    onHighlightChanged: _highlight,
    onTap: widget.onTap == null ? null : _activate,
    child: widget.builder(_pressure.view),
  );
}

/// A committed UI event may cross a lazy list's mount boundary. Each event
/// can be presented only once, even when its destination is recycled.
class QhArrivalSignal {
  bool _presented = false;
}

/// A new signal marks one arrival. Ordinary rebuilds keep the same clock.
/// The overlay never handles input and never animates the child's geometry.
class QhArrival extends StatelessWidget {
  const QhArrival({
    super.key,
    required this.signal,
    required this.paintKey,
    required this.color,
    required this.radius,
    required this.child,
  });
  final QhArrivalSignal? signal;
  final Key paintKey;
  final Color color;
  final double radius;
  final Widget child;
  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.passthrough,
    children: [
      child,
      if (signal != null)
        Positioned.fill(
          child: IgnorePointer(
            child: _ArrivalPaint(
              key: ObjectKey(signal),
              signal: signal!,
              paintKey: paintKey,
              color: color,
              radius: radius,
            ),
          ),
        ),
    ],
  );
}

class _ArrivalPaint extends StatefulWidget {
  final QhArrivalSignal signal;
  const _ArrivalPaint({
    super.key,
    required this.signal,
    required this.paintKey,
    required this.color,
    required this.radius,
  });
  final Key paintKey;
  final Color color;
  final double radius;
  @override
  State<_ArrivalPaint> createState() => _ArrivalPaintState();
}

class _ArrivalPaintState extends State<_ArrivalPaint>
    with SingleTickerProviderStateMixin {
  static const total = QhMotionMs.landingHoldMs + QhMotionMs.landingFadeMs;
  late final _clock = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: total),
    animationBehavior: AnimationBehavior.preserve,
  );
  @override
  void initState() {
    super.initState();
    if (widget.signal._presented) {
      _clock.value = 1;
    } else {
      widget.signal._presented = true;
      _clock.forward();
    }
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    return AnimatedBuilder(
      animation: _clock,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: widget.color.withValues(alpha: QhControl.feedbackTint),
          borderRadius: BorderRadius.circular(widget.radius),
        ),
      ),
      builder: (_, child) {
        if (_clock.value >= 1) return const SizedBox.shrink();
        final fade =
            ((_clock.value * total - QhMotionMs.landingHoldMs) /
                    QhMotionMs.landingFadeMs)
                .clamp(0.0, 1.0);
        return Opacity(
          key: widget.paintKey,
          opacity: reduced ? 1 : 1 - fade,
          child: child,
        );
      },
    );
  }
}

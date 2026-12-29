// The painted face moves independently of the control's hit box. Every
// release can start a new ripple while the preceding one is still running.
// This layer never assumes that a repository write has succeeded.
import 'dart:async';
import 'dart:ui' show lerpDouble;
import '../../design/generated/qh_tokens.dart';
import '../../design/material.dart';
import '../../design/qh_theme.dart';

/// Immediate increment or check. A completed check opens the existing record.
class HabitAction extends StatefulWidget {
  const HabitAction({
    super.key,
    required this.tooltip,
    required this.onTap,
    required this.color,
    required this.done,
    this.step,
    this.water = false,
    this.readOnly = false,
  });
  final String tooltip;
  final VoidCallback? onTap;
  final Color color;
  final int? step;
  final bool done, water, readOnly;

  @override
  State<HabitAction> createState() => _HabitActionState();
}

class _HabitActionState extends State<HabitAction>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    value: 1,
  );
  Animation<double> _scale = const AlwaysStoppedAnimation(1);
  final List<Object> _waves = [];
  int? _pointer;
  bool _cancelled = false;
  bool _reduce = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduce = MediaQuery.disableAnimationsOf(context);
    if (_reduce) {
      _scale = const AlwaysStoppedAnimation(1);
      _controller.stop();
      _waves.clear();
    }
  }

  void _animate(Animatable<double> tween, int duration) {
    if (_reduce) return;
    _scale = tween.animate(_controller);
    _controller.duration = Duration(milliseconds: duration);
    _controller.forward(from: 0);
  }

  void _press(PointerDownEvent e) {
    if (widget.onTap == null || _pointer != null || e.buttons != 1) return;
    _pointer = e.pointer;
    _cancelled = false;
    _animate(
      Tween(
        begin: _scale.value,
        end: QhControl.habitPressScale,
      ).chain(CurveTween(curve: Curves.easeOut)),
      QhMotionMs.pressMs,
    );
  }

  void _cancel() {
    if (!mounted || _cancelled) return;
    _cancelled = true;
    _animate(
      Tween(
        begin: _scale.value,
        end: 1.0,
      ).chain(CurveTween(curve: Curves.easeOut)),
      QhMotionMs.pressMs,
    );
  }

  void _track(PointerEvent e) {
    if (!mounted || e.pointer != _pointer) return;
    if (e is PointerCancelEvent ||
        !(Offset.zero & context.size!).contains(e.localPosition)) {
      _cancel();
    }
    if (e is PointerUpEvent || e is PointerCancelEvent) {
      _pointer = null;
      // InkWell resolves this pointer after the listener. A later keyboard
      // activation must not inherit cancellation from a scroll.
      scheduleMicrotask(() {
        if (_pointer == null) _cancelled = false;
      });
    }
  }

  void _tap() {
    if (_cancelled || widget.onTap == null) return;
    if (!_reduce) {
      final start = _scale.value;
      _animate(
        TweenSequence<double>([
          TweenSequenceItem(
            tween: Tween(begin: start, end: QhControl.habitPressScale),
            weight: 13,
          ),
          TweenSequenceItem(
            tween: Tween(
              begin: QhControl.habitPressScale,
              end: QhControl.habitReleaseScale,
            ).chain(CurveTween(curve: Curves.easeOut)),
            weight: 42,
          ),
          TweenSequenceItem(
            tween: Tween(
              begin: QhControl.habitReleaseScale,
              end: 1.0,
            ).chain(CurveTween(curve: Curves.easeOut)),
            weight: 45,
          ),
        ]),
        QhMotionMs.emphasizedMs,
      );
      if (widget.water && widget.step != null && !widget.readOnly) {
        setState(() => _waves.add(Object()));
      }
    }
    widget.onTap!();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final step = widget.step;
    final color = widget.onTap == null
        ? palette.muted
        : widget.done
        ? palette.green
        : step == null
        ? palette.mutedStrong
        : widget.color;
    final large = MediaQuery.textScalerOf(context).scale(14) > 20;
    final width = step == null
        ? QhControl.minTouch
        : large || step >= 1000
        ? QhControl.habitActionLargeWidth
        : QhControl.habitActionWidth;
    final radius = BorderRadius.circular(QhRadii.icon);
    final face = widget.readOnly
        ? Icon(Icons.chevron_right, color: palette.mutedStrong)
        : step == null
        ? AnimatedSwitcher(
            duration: Duration(milliseconds: _reduce ? 0 : QhMotionMs.quickMs),
            child: Icon(
              widget.done ? Icons.check_circle_rounded : Icons.circle_outlined,
              key: ValueKey(widget.done),
              size: QhControl.habitCheckSize,
              color: color,
            ),
          )
        : AnimatedContainer(
            duration: Duration(
              milliseconds: _reduce ? 0 : QhMotionMs.standardMs,
            ),
            constraints: const BoxConstraints(
              minWidth: QhControl.habitFaceWidth,
              minHeight: QhControl.habitFaceHeight,
            ),
            padding: const EdgeInsets.symmetric(
              horizontal: QhSpacing.xxs,
              vertical: QhSpacing.xxs,
            ),
            decoration: BoxDecoration(
              color: widget.done
                  ? palette.greenSoft
                  : widget.color.withValues(alpha: .10),
              borderRadius: radius,
            ),
            child: Stack(
              alignment: Alignment.center,
              clipBehavior: Clip.none,
              children: [
                for (final wave in _waves)
                  Positioned.fill(
                    key: ObjectKey(wave),
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: 1),
                      duration: const Duration(
                        milliseconds: QhMotionMs.habitWaveMs,
                      ),
                      curve: Curves.easeOut,
                      onEnd: () {
                        if (mounted) setState(() => _waves.remove(wave));
                      },
                      builder: (_, v, _) => CustomPaint(
                        key: const ValueKey('habit-water-wave'),
                        painter: _WaterRipple(widget.color, v),
                      ),
                    ),
                  ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    '+$step',
                    maxLines: 1,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: color,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          );
    return Tooltip(
      message: widget.tooltip,
      excludeFromSemantics: true,
      child: Semantics(
        label: widget.tooltip,
        button: true,
        enabled: widget.onTap != null,
        child: Listener(
          onPointerDown: _press,
          onPointerMove: _track,
          onPointerUp: _track,
          onPointerCancel: _track,
          child: InkWell(
            onTap: widget.onTap == null ? null : _tap,
            onTapCancel: _cancel,
            splashFactory: NoSplash.splashFactory,
            highlightColor: Colors.transparent,
            borderRadius: radius,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: QhControl.minTouch,
                minWidth: width,
                maxWidth: width,
              ),
              child: Center(
                heightFactor: 1,
                child: AnimatedBuilder(
                  animation: _controller,
                  child: ExcludeSemantics(child: face),
                  builder: (_, child) => Transform.scale(
                    key: const ValueKey('habit-action-scale'),
                    transformHitTests: false,
                    scale: _scale.value,
                    child: child,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _WaterRipple extends CustomPainter {
  const _WaterRipple(this.color, this.progress);
  final Color color;
  final double progress;
  @override
  void paint(Canvas canvas, Size size) {
    final radius = lerpDouble(
      QhControl.habitWaveStart,
      QhControl.habitWaveEnd,
      progress,
    )!;
    final center = size.center(Offset.zero);
    final paint = Paint()
      ..color = color.withValues(alpha: .12 * (1 - progress));
    canvas.drawCircle(center, radius, paint);
    paint
      ..style = PaintingStyle.stroke
      ..strokeWidth = QhControl.taskCheckStroke
      ..color = color.withValues(alpha: .68 * (1 - progress));
    canvas.drawCircle(center, radius, paint);
  }

  @override
  bool shouldRepaint(_WaterRipple old) =>
      old.progress != progress || old.color != color;
}

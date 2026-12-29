// Motion and local action feedback for existing Material controls.
// The control continues to own tap recognition, focus and semantics.
// No timer initiates a write, and transforms never change the hit target.
import 'dart:async';

import 'package:material_symbols_icons/symbols.dart';

import 'generated/qh_tokens.dart';
import 'material.dart';
import 'qh_theme.dart' show QhPalette;

/// Applies the text button's pressure to its inner layer only.
Widget qhButtonLayer(
  BuildContext context,
  Set<WidgetState> states,
  Widget? child,
) => QhButtonMotion(
  enabled: !states.contains(WidgetState.disabled),
  pressed: states.contains(WidgetState.pressed),
  child: child ?? const SizedBox.shrink(),
);

/// Applies the icon button's shorter travel without shrinking its hit area.
Widget qhIconButtonLayer(
  BuildContext context,
  Set<WidgetState> states,
  Widget? child,
) => QhButtonMotion(
  icon: true,
  enabled: !states.contains(WidgetState.disabled),
  pressed: states.contains(WidgetState.pressed),
  child: child ?? const SizedBox.shrink(),
);

/// Feedback only. The surrounding Material button or InkWell owns activation.
class QhButtonMotion extends StatefulWidget {
  const QhButtonMotion({
    super.key,
    required this.child,
    this.icon = false,
    this.enabled = true,
    this.pressed = false,
    this.surface,
  });
  final Widget child;
  final bool icon;
  final bool enabled;
  final bool pressed;
  final Widget Function(bool down, Widget child)? surface;
  @override
  State<QhButtonMotion> createState() => _QhButtonMotionState();
}

class _QhButtonMotionState extends State<QhButtonMotion>
    with SingleTickerProviderStateMixin {
  late final _scale = AnimationController.unbounded(vsync: this, value: 1);
  double get _down =>
      widget.icon ? QhControl.iconPressScale : QhControl.buttonPressScale;
  int? _pointer;
  bool _cancelled = false;
  bool _reduce = false;
  bool _trackingInk = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduce = MediaQuery.disableAnimationsOf(context);
    if (_reduce) _scale.value = 1;
  }

  @override
  void didUpdateWidget(QhButtonMotion oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled) {
      _pointer = null;
      _trackingInk = false;
      _scale.value = 1;
    } else if (_pointer == null && widget.pressed != oldWidget.pressed) {
      // Material also presses on keyboard activation. A pointer already
      // handled by this listener must not get a second late rebound.
      if (widget.pressed && !_scale.isAnimating) {
        _trackingInk = true;
        _press();
      } else if (!widget.pressed && _trackingInk) {
        _trackingInk = false;
        _release();
      }
    }
  }

  void _press() {
    if (_reduce) return;
    _scale.animateTo(
      _down,
      duration: const Duration(milliseconds: QhMotionMs.pressMs),
      curve: Curves.easeOut,
    );
  }

  void _restore() {
    if (_reduce) return;
    _scale.animateTo(
      1,
      duration: const Duration(milliseconds: QhMotionMs.pressMs),
      curve: Curves.easeOut,
    );
  }

  void _release() {
    if (_reduce) return;
    // A quick tap may end before the first frame of compression.
    _scale.value = _down;
    _scale.animateTo(
      1,
      duration: const Duration(milliseconds: QhMotionMs.buttonReleaseMs),
      curve: _ReleaseCurve(_down),
    );
  }

  bool _outside(PointerEvent e) =>
      !(Offset.zero & context.size!).contains(e.localPosition);
  void _end(PointerEvent e) {
    if (!mounted || _pointer != e.pointer) return;
    _pointer = null;
    if (widget.surface != null) setState(() {});
    if (_cancelled || e is PointerCancelEvent || _outside(e)) {
      _restore();
    } else {
      _release();
    }
  }

  @override
  void dispose() {
    _scale.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Listener(
    behavior: HitTestBehavior.translucent,
    onPointerDown: (e) {
      if (!widget.enabled || _pointer != null || e.buttons != 1) return;
      _pointer = e.pointer;
      _cancelled = false;
      _trackingInk = false;
      if (widget.surface != null) setState(() {});
      _press();
    },
    onPointerMove: (e) {
      if (mounted && _pointer == e.pointer && !_cancelled && _outside(e)) {
        _cancelled = true;
        if (widget.surface != null) setState(() {});
        _restore();
      }
    },
    onPointerCancel: _end,
    onPointerUp: _end,
    child: AnimatedBuilder(
      animation: _scale,
      child:
          widget.surface?.call(_pointer != null && !_cancelled, widget.child) ??
          widget.child,
      builder: (_, child) => Transform.scale(
        key: const ValueKey('qh-button-motion'),
        scale: _scale.value,
        transformHitTests: false,
        child: child,
      ),
    ),
  );
}

class _ReleaseCurve extends Curve {
  const _ReleaseCurve(this.down);
  final double down;
  @override
  double transformInternal(double t) {
    const split = .53;
    final peak = (QhControl.buttonReleaseScale - down) / (1 - down);
    return t < split
        ? peak * Curves.easeOut.transform(t / split)
        : peak +
              (1 - peak) * Curves.easeOut.transform((t - split) / (1 - split));
  }
}

/// Changes only paint roles. Padding, label footprint and shape stay fixed.
ButtonStyle? qhResultStyle(BuildContext context, QhActionPhase phase) {
  final colors = Theme.of(context).colorScheme;
  if (phase == QhActionPhase.idle) return null;
  final (background, ink) = switch (phase) {
    QhActionPhase.success => (
      Theme.of(context).extension<QhPalette>()?.greenSoft ??
          colors.primaryContainer,
      Theme.of(context).extension<QhPalette>()?.green ??
          colors.onPrimaryContainer,
    ),
    QhActionPhase.retry => (colors.errorContainer, colors.onErrorContainer),
    _ => (colors.surfaceContainerHighest, colors.onSurface),
  };
  return ButtonStyle(
    backgroundColor: WidgetStatePropertyAll(background),
    foregroundColor: WidgetStatePropertyAll(ink),
    iconColor: WidgetStatePropertyAll(ink),
  );
}

/// Only a completed action may show success. Disabled controls have no action.
enum QhActionPhase { idle, working, success, retry }

/// Supplies an existing Material button with a guarded callback and a
/// same-size status slot. The owner handles its own validation and errors.
class QhButtonAction extends StatefulWidget {
  const QhButtonAction({
    super.key,
    required this.onPressed,
    required this.builder,
    required this.child,
    this.icon = false,
    this.resetKey,
  });
  final FutureOr<bool> Function()? onPressed;
  final Widget Function(
    VoidCallback? activate,
    Widget content,
    QhActionPhase phase,
  )
  builder;
  final Widget child;
  final bool icon;
  final Object? resetKey;
  @override
  State<QhButtonAction> createState() => _QhButtonActionState();
}

class _QhButtonActionState extends State<QhButtonAction> {
  QhActionPhase _phase = QhActionPhase.idle;
  Timer? _timer;
  int _generation = 0;
  bool _pending = false;

  @override
  void didUpdateWidget(QhButtonAction oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.resetKey != oldWidget.resetKey ||
        widget.onPressed == null && oldWidget.onPressed != null) {
      _reset();
    }
  }

  void _reset() {
    _generation++;
    _timer?.cancel();
    _pending = false;
    _phase = QhActionPhase.idle;
  }

  Future<void> _activate() async {
    final action = widget.onPressed;
    if (!mounted ||
        action == null ||
        _pending ||
        _phase == QhActionPhase.success) {
      return;
    }
    final generation = ++_generation;
    _pending = true;
    _timer?.cancel();
    // Fast local commits do not need an intermediate loading frame.
    _timer = Timer(const Duration(milliseconds: QhMotionMs.quickMs), () {
      if (mounted && _pending && generation == _generation) {
        setState(() => _phase = QhActionPhase.working);
      }
    });
    bool saved = false;
    try {
      final result = action();
      saved = result is Future<bool> ? await result : result;
    } on Exception {
      saved = false;
    } finally {
      if (mounted && generation == _generation) {
        _timer?.cancel();
        _pending = false;
        setState(
          () => _phase = saved ? QhActionPhase.success : QhActionPhase.retry,
        );
        if (saved) {
          _timer = Timer(
            const Duration(milliseconds: QhMotionMs.buttonSuccessMs),
            () {
              if (mounted && generation == _generation) setState(_reset);
            },
          );
        }
      }
    }
  }

  @override
  void dispose() {
    _reset();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final busy = _phase == QhActionPhase.working;
    final locked = busy || _phase == QhActionPhase.success;
    final idle = _phase == QhActionPhase.idle;
    final reduced = MediaQuery.disableAnimationsOf(context);
    final content = Stack(
      alignment: Alignment.center,
      children: [
        Visibility(
          visible: idle,
          maintainState: true,
          maintainAnimation: true,
          maintainSize: true,
          child: widget.child,
        ),
        if (!idle)
          Positioned.fill(
            child: Center(
              child: Semantics(
                liveRegion: true,
                label: busy
                    ? '处理中'
                    : _phase == QhActionPhase.success
                    ? '已完成'
                    : '重试',
                child: ExcludeSemantics(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: switch (_phase) {
                      QhActionPhase.working => SizedBox.square(
                        dimension: QhControl.buttonFeedbackIcon,
                        child: reduced
                            ? const Icon(Symbols.schedule_rounded)
                            : const CircularProgressIndicator(
                                strokeWidth: QhControl.taskCheckStroke,
                              ),
                      ),
                      QhActionPhase.success => const Icon(
                        Symbols.check_rounded,
                        size: QhControl.buttonFeedbackIcon,
                      ),
                      _ =>
                        widget.icon
                            ? const Icon(
                                Symbols.refresh_rounded,
                                size: QhControl.buttonFeedbackIcon,
                              )
                            : const Text('重试'),
                    },
                  ),
                ),
              ),
            ),
          ),
      ],
    );
    return widget.builder(
      locked || widget.onPressed == null ? null : _activate,
      content,
      _phase,
    );
  }
}

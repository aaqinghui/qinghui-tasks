// Material owns activation, accessibility and keyboard focus. The overlay
// thumb uses an independent preview and returns to the controlled value
// on cancellation. No pointer-down callback writes application state.
part of 'qh_components.dart';

/// Tracks local pressure without competing with scrolling or native gestures.
mixin _PressRegion<T extends StatefulWidget> on State<T> {
  int? _pointer;
  bool _pressed = false;
  bool _cancelled = false;

  Widget _region(
    Widget child, {
    bool enabled = true,
    ValueChanged<Offset>? begin,
    ValueChanged<Offset>? move,
    VoidCallback? finish,
  }) {
    return Builder(
      builder: (target) {
        bool inside(PointerEvent e) =>
            (Offset.zero & target.size!).contains(e.localPosition);
        void end(PointerEvent e) {
          if (!mounted || !target.mounted || e.pointer != _pointer) return;
          _cancelled = e is PointerCancelEvent || !inside(e);
          _pointer = null;
          setState(() => _pressed = false);
          finish?.call();
          // The recognizer dispatches the tap/drag after the pointer listeners.
          // Do not let cancellation suppress subsequent keyboard activation.
          scheduleMicrotask(() {
            if (_pointer == null) _cancelled = false;
          });
        }

        return Listener(
          onPointerDown: (e) {
            if (!enabled || _pointer != null || e.buttons != 1) return;
            _pointer = e.pointer;
            _cancelled = false;
            setState(() => _pressed = true);
            begin?.call(e.localPosition);
          },
          onPointerMove: (e) {
            if (!mounted || !target.mounted || e.pointer != _pointer) return;
            final over = inside(e);
            if (_pressed != over) setState(() => _pressed = over);
            _cancelled = !over;
            move?.call(e.localPosition);
          },
          onPointerUp: end,
          onPointerCancel: end,
          child: child,
        );
      },
    );
  }
}

/// A step remains editable and in place when marked in a draft.
TextStyle qhDraftTextStyle(BuildContext context, bool checked) {
  final palette = QhPalette.of(context);
  final style = Theme.of(context).textTheme.bodyLarge!;
  return WidgetStateTextStyle.resolveWith((states) {
    final strike = checked && !states.contains(WidgetState.focused);
    return style.copyWith(
      color: strike ? palette.mutedStrong : palette.ink,
      decoration: strike ? TextDecoration.lineThrough : TextDecoration.none,
    );
  });
}

/// A controlled Material switch with a compact rail and a full touch target.
class QhSwitch extends StatefulWidget {
  const QhSwitch({
    super.key,
    required this.value,
    required this.onChanged,
    this.semanticLabel,
    this.rowPressed = false,
  });
  final bool value;
  final ValueChanged<bool>? onChanged;
  final String? semanticLabel;
  final bool rowPressed;
  @override
  State<QhSwitch> createState() => _QhSwitchState();
}

class _QhSwitchState extends State<QhSwitch>
    with SingleTickerProviderStateMixin, _PressRegion {
  late final AnimationController _position = AnimationController.unbounded(
    vsync: this,
    value: widget.value ? 1 : 0,
  );
  bool _reduce = false;
  double _start = 0;
  Offset _down = Offset.zero;
  bool? _dragTarget;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduce = MediaQuery.disableAnimationsOf(context);
    if (_reduce) _position.value = widget.value ? 1 : 0;
  }

  @override
  void didUpdateWidget(QhSwitch oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value != oldWidget.value || widget.onChanged == null) {
      if (_pointer != null) _cancelled = true;
      _settle();
    }
  }

  void _settle() {
    final target = widget.value ? 1.0 : 0.0;
    if (_reduce || _position.value == target) {
      _position.value = target;
    } else {
      _position.animateTo(
        target,
        duration: const Duration(milliseconds: QhMotionMs.standardMs),
        curve: Curves.easeOutBack,
      );
    }
  }

  @override
  void dispose() {
    _position.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Standalone settings can use a stock Material theme.
    final theme = Theme.of(context);
    final colors = theme.extension<QhPalette>();
    final scheme = theme.colorScheme;
    final enabled = widget.onChanged != null;
    final pressed = enabled && !_reduce && (_pressed || widget.rowPressed);
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final restingTrack = Color.lerp(
      colors?.line ?? scheme.surfaceContainerHighest,
      colors?.muted ?? scheme.outline,
      .4,
    )!;
    const travel = QhControl.switchTrackWidth - QhControl.switchHeight;
    const pad = (QhControl.switchHeight - QhControl.switchThumb) / 2;
    void changed(bool value) {
      if (_cancelled || _dragTarget == widget.value) return;
      widget.onChanged?.call(value);
    }

    return _region(
      Semantics(
        label: widget.semanticLabel,
        child: SizedBox(
          key: const ValueKey('compact-switch'),
          height: QhControl.minTouch,
          width: QhControl.switchTouchWidth,
          child: TweenAnimationBuilder<double>(
            duration: Duration(milliseconds: _reduce ? 0 : QhMotionMs.pressMs),
            tween: Tween(
              end: pressed
                  ? QhControl.switchPressedThumb
                  : QhControl.switchThumb,
            ),
            curve: Curves.easeOut,
            builder: (context, width, _) => AnimatedBuilder(
              animation: _position,
              builder: (context, _) {
                final value = _position.value;
                final offset =
                    pad +
                    (QhControl.switchTrackWidth - width - 2 * pad) * value;
                final color = Color.lerp(
                  restingTrack,
                  colors?.primary ?? scheme.primary,
                  value.clamp(0.0, 1.0),
                )!;
                return Stack(
                  alignment: Alignment.center,
                  children: [
                    Transform.scale(
                      scaleX:
                          QhControl.switchTrackWidth /
                          QhControl.switchDefaultWidth,
                      scaleY:
                          QhControl.switchHeight /
                          QhControl.switchDefaultHeight,
                      transformHitTests: false,
                      child: Switch(
                        value: widget.value,
                        dragStartBehavior: DragStartBehavior.down,
                        onChanged: enabled ? changed : null,
                        thumbColor: const WidgetStatePropertyAll(
                          Colors.transparent,
                        ),
                        trackColor: WidgetStatePropertyAll(color),
                        trackOutlineColor: WidgetStateProperty.resolveWith(
                          (s) => s.contains(WidgetState.focused)
                              ? colors?.ink ?? scheme.onSurface
                              : Colors.transparent,
                        ),
                        materialTapTargetSize: MaterialTapTargetSize.padded,
                      ),
                    ),
                    IgnorePointer(
                      child: SizedBox(
                        width: QhControl.switchTrackWidth,
                        height: QhControl.switchHeight,
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            PositionedDirectional(
                              start: offset,
                              top: pad,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: enabled
                                      ? Colors.white
                                      : Colors.white.withValues(alpha: .65),
                                  borderRadius: BorderRadius.circular(
                                    QhRadii.pill,
                                  ),
                                  boxShadow: enabled
                                      ? [
                                          BoxShadow(
                                            color: Colors.black.withValues(
                                              alpha: .12,
                                            ),
                                            offset: const Offset(0, 1),
                                            blurRadius: 3,
                                          ),
                                        ]
                                      : null,
                                ),
                                child: SizedBox(
                                  key: const ValueKey('qh-switch-thumb'),
                                  width: width,
                                  height: QhControl.switchThumb,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
      enabled: enabled,
      begin: (point) {
        _start = _position.value;
        _down = point;
        _dragTarget = null;
      },
      move: (point) {
        final delta = point - _down;
        if (delta.dx.abs() < QhSpacing.xxs && _dragTarget == null) return;
        final next = (_start + (rtl ? -delta.dx : delta.dx) / travel).clamp(
          0.0,
          1.0,
        );
        _dragTarget = next >= .5;
        _position.value = next;
      },
      finish: () {
        _settle();
        scheduleMicrotask(() {
          if (_pointer == null) _dragTarget = null;
        });
      },
    );
  }
}

/// One row, one switch action, including for screen readers.
class QhSwitchTile extends StatefulWidget {
  const QhSwitchTile({
    super.key,
    required this.value,
    required this.onChanged,
    required this.title,
    this.subtitle,
    this.contentPadding,
    this.dense,
  });
  final bool value;
  final ValueChanged<bool>? onChanged;
  final Widget title;
  final Widget? subtitle;
  final EdgeInsetsGeometry? contentPadding;
  final bool? dense;
  @override
  State<QhSwitchTile> createState() => _QhSwitchTileState();
}

class _QhSwitchTileState extends State<QhSwitchTile> with _PressRegion {
  @override
  Widget build(BuildContext context) {
    final enabled = widget.onChanged != null;
    return _region(
      MergeSemantics(
        child: ListTile(
          title: widget.title,
          subtitle: widget.subtitle,
          contentPadding: widget.contentPadding,
          dense: widget.dense,
          enabled: enabled,
          enableFeedback: false,
          onTap: enabled
              ? () {
                  if (!_cancelled) widget.onChanged?.call(!widget.value);
                }
              : null,
          trailing: QhSwitch(
            value: widget.value,
            onChanged: widget.onChanged,
            rowPressed: _pressed,
          ),
        ),
      ),
      enabled: enabled,
    );
  }
}

/// A local editor toggle. The editor alone decides when to persist its draft.
class QhDraftCheck extends StatefulWidget {
  const QhDraftCheck({
    super.key,
    required this.value,
    required this.onChanged,
    this.title,
    this.secondary,
    this.semanticLabel,
  });
  final bool value;
  final ValueChanged<bool?> onChanged;
  final Widget? title;
  final Widget? secondary;
  final String? semanticLabel;
  @override
  State<QhDraftCheck> createState() => _QhDraftCheckState();
}

class _QhDraftCheckState extends State<QhDraftCheck>
    with SingleTickerProviderStateMixin, _PressRegion {
  late final _pulse = AnimationController(vsync: this, value: 1);
  bool? _requested;

  void _change(bool? value) {
    if (_cancelled || value == widget.value) return;
    _requested = value;
    widget.onChanged(value);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _requested = null;
    });
  }

  @override
  void didUpdateWidget(QhDraftCheck oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value == oldWidget.value) return;
    if (_requested == widget.value &&
        !MediaQuery.disableAnimationsOf(context)) {
      _pulse.duration = Duration(
        milliseconds: widget.value
            ? QhMotionMs.draftCheckMs
            : QhMotionMs.draftUncheckMs,
      );
      _pulse.forward(from: 0);
    } else {
      _pulse.value = 1;
    }
    _requested = null;
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = QhPalette.of(context);
    final reduced = MediaQuery.disableAnimationsOf(context);
    const factor = QhControl.taskCheckInner / QhControl.draftCheckBase;
    final peak = widget.value
        ? QhControl.draftCheckPop
        : QhControl.draftCheckReturn;
    final check = _region(
      SizedBox.square(
        dimension: QhControl.minTouch,
        child: TweenAnimationBuilder<double>(
          tween: Tween(
            end: !reduced && _pressed ? QhControl.taskPressScale : 1,
          ),
          duration: Duration(milliseconds: reduced ? 0 : QhMotionMs.pressMs),
          builder: (_, press, child) => AnimatedBuilder(
            animation: _pulse,
            child: child,
            builder: (_, box) {
              final t = _pulse.value;
              final scale = reduced || t >= 1
                  ? press
                  : t < .48
                  ? QhControl.taskPressScale +
                        (peak - QhControl.taskPressScale) *
                            Curves.easeOut.transform(t / .48)
                  : peak +
                        (1 - peak) * Curves.easeOut.transform((t - .48) / .52);
              return Transform.scale(
                scale: factor * scale,
                transformHitTests: false,
                child: box,
              );
            },
          ),
          child: Checkbox(
            value: widget.value,
            onChanged: _change,
            semanticLabel: widget.semanticLabel,
            materialTapTargetSize: MaterialTapTargetSize.padded,
            activeColor: colors.primary,
            checkColor: Theme.of(context).colorScheme.onPrimary,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(QhRadii.check / factor),
            ),
            side: BorderSide(
              color: colors.mutedStrong,
              width: QhControl.taskCheckStroke / factor,
            ),
            overlayColor: WidgetStateProperty.resolveWith(
              (s) => s.contains(WidgetState.focused)
                  ? colors.primarySoft
                  : Colors.transparent,
            ),
          ),
        ),
      ),
    );
    if (widget.title == null) return check;
    final editable = widget.title is TextFormField || widget.title is TextField;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: widget.title,
      leading: check,
      trailing: widget.secondary,
      onTap: editable ? null : () => _change(!widget.value),
    );
  }
}

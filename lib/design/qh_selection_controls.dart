// The track owns one interruptible thumb. Independent ink surfaces only own
// keyboard focus and activation. Keep tap targets larger than painted controls.
// Both segmented labels and the switch share the app's reduced motion policy.
part of 'qh_components.dart';

/// A Material switch with a compact track and unchanged padded hit testing.
class QhSwitch extends StatelessWidget {
  const QhSwitch({super.key, required this.value, required this.onChanged});
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) => Transform.scale(
    key: const ValueKey('compact-switch'),
    transformHitTests: false,
    scale: QhControl.switchTrackWidth / QhControl.switchDefaultWidth,
    child: Switch(
      value: value,
      onChanged: onChanged,
      materialTapTargetSize: MaterialTapTargetSize.padded,
    ),
  );
}

/// Keeps the row and the trailing switch under one accessible toggle action.
class QhSwitchTile extends StatelessWidget {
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
  Widget build(BuildContext context) => MergeSemantics(
    child: ListTile(
      title: title,
      subtitle: subtitle,
      contentPadding: contentPadding,
      dense: dense,
      enabled: onChanged != null,
      onTap: onChanged == null ? null : () => onChanged!(!value),
      trailing: QhSwitch(value: value, onChanged: onChanged),
    ),
  );
}

/// Equal segments with a single moving selection. Coordinates are in segments,
/// not pixels, so changing the viewport mid-animation keeps the selected index.
class QhSegmented extends StatefulWidget {
  const QhSegmented({
    super.key,
    required this.labels,
    required this.selectedIndex,
    required this.onSelect,
    this.width = QhControl.boardModeWidth,
  });
  final List<String> labels;
  final int selectedIndex;
  final ValueChanged<int> onSelect;
  final double width;
  @override
  State<QhSegmented> createState() => _QhSegmentedState();
}

class _QhSegmentedState extends State<QhSegmented>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: QhMotionMs.emphasizedMs),
    value: 1,
  );
  late double _from = widget.selectedIndex.toDouble();
  late double _to = widget.selectedIndex.toDouble();
  double? _drag;
  bool _reduce = false;
  double get _fraction => Curves.easeInOutCubic.transform(_controller.value);
  double get _position => _drag ?? _from + (_to - _from) * _fraction;
  @override
  void initState() {
    super.initState();
    _from = _to = widget.selectedIndex.toDouble();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduce = MediaQuery.disableAnimationsOf(context);
    if (_reduce) _controller.value = 1;
  }

  void _slide(int index) {
    _from = _position;
    _drag = null;
    _to = index.toDouble();
    if (_reduce || _from == _to) {
      _controller.value = 1;
    } else {
      _controller.forward(from: 0);
    }
  }

  @override
  void didUpdateWidget(QhSegmented oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selectedIndex != oldWidget.selectedIndex) {
      _slide(widget.selectedIndex);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    // Preserve the chosen accent as far as the actual surface allows.
    Color readable(Color text, Color surface) {
      final l = surface.computeLuminance();
      for (var i = 0; i <= 20; i++) {
        final candidate = Color.lerp(text, palette.ink, i / 20)!;
        final x = candidate.computeLuminance();
        final ratio = (x + .05) / (l + .05);
        if (ratio >= 4.6 || ratio <= 1 / 4.6) return candidate;
      }
      return palette.ink;
    }

    final selectedInk = readable(palette.primary, palette.surface);
    final idleInk = readable(palette.mutedStrong, palette.line);
    const inset = QhControl.segmentTrackPadding;
    final radius = BorderRadius.circular(QhRadii.pill);
    return SizedBox(
      width: widget.width,
      child: LayoutBuilder(
        builder: (context, box) {
          final step = (box.maxWidth - inset * 2) / widget.labels.length;
          void dragTo(double dx) {
            final x = Directionality.of(context) == TextDirection.rtl
                ? box.maxWidth - dx
                : dx;
            setState(
              () => _drag = ((x - inset) / step - .5).clamp(
                0.0,
                widget.labels.length - 1.0,
              ),
            );
          }

          return GestureDetector(
            onHorizontalDragStart: (d) {
              _controller.stop();
              dragTo(d.localPosition.dx);
            },
            onHorizontalDragUpdate: (d) => dragTo(d.localPosition.dx),
            onHorizontalDragEnd: (_) {
              final index = _position.round();
              if (index == widget.selectedIndex) {
                setState(() => _slide(index));
              } else {
                widget.onSelect(index);
              }
            },
            onHorizontalDragCancel: () {
              if (_drag != null) setState(() => _slide(widget.selectedIndex));
            },
            child: Stack(
              alignment: Alignment.center,
              children: [
                Positioned.fill(
                  top: inset / 2,
                  bottom: inset / 2,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: palette.line,
                      borderRadius: radius,
                    ),
                  ),
                ),
                AnimatedBuilder(
                  animation: _controller,
                  builder: (context, _) {
                    final p = _fraction;
                    final stretch = _drag != null
                        ? 0.0
                        : QhControl.segmentStretch *
                              4 *
                              p *
                              (1 - p) *
                              (_to - _from).abs().clamp(0.0, 1.0);
                    final left = (_position - stretch / 2).clamp(
                      0.0,
                      widget.labels.length - 1.0,
                    );
                    final right = (_position + 1 + stretch / 2).clamp(
                      1.0,
                      widget.labels.length.toDouble(),
                    );
                    return PositionedDirectional(
                      start: inset + step * left,
                      width: step * (right - left),
                      top: (QhControl.minTouch - QhControl.segmentHeight) / 2,
                      bottom:
                          (QhControl.minTouch - QhControl.segmentHeight) / 2,
                      child: DecoratedBox(
                        key: const ValueKey('segment-thumb'),
                        decoration: BoxDecoration(
                          color: palette.surface,
                          borderRadius: radius,
                        ),
                      ),
                    );
                  },
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: inset),
                  child: Row(
                    children: [
                      for (var i = 0; i < widget.labels.length; i++)
                        Expanded(
                          child: Semantics(
                            selected: i == widget.selectedIndex,
                            button: true,
                            child: Material(
                              color: Colors.transparent,
                              child: InkWell(
                                splashFactory: NoSplash.splashFactory,
                                highlightColor: Colors.transparent,
                                borderRadius: radius,
                                onTap: () => widget.onSelect(i),
                                child: ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    minHeight: QhControl.minTouch,
                                  ),
                                  child: Center(
                                    child: AnimatedDefaultTextStyle(
                                      duration: Duration(
                                        milliseconds: _reduce
                                            ? 0
                                            : QhMotionMs.quickMs,
                                      ),
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelLarge!
                                          .copyWith(
                                            color: i == widget.selectedIndex
                                                ? selectedInk
                                                : idleInk,
                                            fontWeight: FontWeight.w600,
                                          ),
                                      child: Text(
                                        widget.labels[i],
                                        textAlign: TextAlign.center,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// Only animate a user change to the draft. Editing a step never commits a task.
class QhDraftCheck extends StatefulWidget {
  const QhDraftCheck({
    super.key,
    required this.value,
    required this.onChanged,
    this.title,
    this.secondary,
  });
  final bool value;
  final ValueChanged<bool?> onChanged;
  final Widget? title;
  final Widget? secondary;
  @override
  State<QhDraftCheck> createState() => _QhDraftCheckState();
}

class _QhDraftCheckState extends State<QhDraftCheck>
    with SingleTickerProviderStateMixin {
  late final pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: QhMotionMs.emphasizedMs),
    value: 1,
  );
  @override
  void didUpdateWidget(QhDraftCheck oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value != oldWidget.value) {
      if (widget.value && !MediaQuery.disableAnimationsOf(context)) {
        pulse.forward(from: 0);
      } else {
        pulse.value = 1;
      }
    }
  }

  @override
  void dispose() {
    pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final check = AnimatedBuilder(
      animation: pulse,
      builder: (_, child) => Transform.scale(
        scale:
            1 +
            (QhControl.taskPopScale - 1) *
                Curves.easeOut.transform(1 - (2 * pulse.value - 1).abs()),
        child: child,
      ),
      child: Checkbox(
        value: widget.value,
        onChanged: widget.onChanged,
        activeColor: QhPalette.of(context).green,
        overlayColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
    );
    return widget.title == null
        ? check
        : ListTile(
            contentPadding: EdgeInsets.zero,
            title: widget.title,
            leading: widget.secondary,
            trailing: check,
            onTap: () => widget.onChanged(!widget.value),
          );
  }
}

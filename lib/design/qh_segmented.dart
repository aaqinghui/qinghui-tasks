// Each position is a logical segment index. Measuring labels once per layout
// keeps the visible thumb, taps and drag thresholds in the same coordinates.
// Preview never changes the selected semantics before a valid release.
part of 'qh_components.dart';

class _SegmentGeometry {
  _SegmentGeometry(this.labels, this.width, this.style, this.scaler, this.rtl) {
    final equal = width / labels.length;
    final sizes = <double>[];
    for (final label in labels) {
      final painter = TextPainter(
        text: TextSpan(text: label, style: style),
        textScaler: scaler,
        textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
      )..layout();
      sizes.add(
        painter.width.ceilToDouble().clamp(QhControl.minTouch, double.infinity),
      );
      painter.dispose();
    }
    final total = sizes.fold<double>(0, (sum, n) => sum + n);
    final flexible = total - labels.length * QhControl.minTouch;
    final fits = sizes.every((n) => n <= equal);
    final slack = width - total;
    for (final n in sizes) {
      final size = fits || flexible <= 0 || equal < QhControl.minTouch
          ? equal
          : slack >= 0
          ? n + slack / labels.length
          : QhControl.minTouch +
                (n - QhControl.minTouch) *
                    (width - QhControl.minTouch * labels.length) /
                    flexible;
      centers.add(edges.last + size / 2);
      edges.add(edges.last + size);
    }
    edges.last = width;
  }
  final List<String> labels;
  final double width;
  final TextStyle style;
  final TextScaler scaler;
  final bool rtl;
  final edges = <double>[0];
  final centers = <double>[];

  double at(double dx) {
    final x = (rtl ? width - dx : dx);
    for (var i = 1; i < centers.length; i++) {
      if (x <= centers[i]) {
        return i - 1 + (x - centers[i - 1]) / (centers[i] - centers[i - 1]);
      }
    }
    return centers.length -
        1.0 +
        (x - centers.last) / (centers.last - centers[centers.length - 2]);
  }

  double edge(double index) {
    final first = index.floor().clamp(0, edges.length - 2);
    return edges[first] + (edges[first + 1] - edges[first]) * (index - first);
  }
}

/// One interruptible indicator shared by all tabs. Indexes follow reading order.
class QhSegmented extends StatefulWidget {
  const QhSegmented({
    super.key,
    required this.labels,
    required this.selectedIndex,
    required this.onSelect,
    this.width = QhControl.boardModeWidth,
  }) : assert(labels.length > 0),
       assert(selectedIndex >= 0 && selectedIndex < labels.length);
  final List<String> labels;
  final int selectedIndex;
  final ValueChanged<int> onSelect;
  final double width;
  @override
  State<QhSegmented> createState() => _QhSegmentedState();
}

class _QhSegmentedState extends State<QhSegmented>
    with SingleTickerProviderStateMixin, _PressRegion {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: QhMotionMs.emphasizedMs),
    value: 1,
  );
  final _focus = <FocusNode>[];
  _SegmentGeometry? _measured;

  // Keep pointer updates free of text layout. A changed width, font or set
  // of labels invalidates both the measured edges and the drag thresholds.
  _SegmentGeometry _geometry(
    double width,
    TextStyle style,
    TextScaler scaler,
    bool rtl,
  ) {
    final last = _measured;
    if (last != null &&
        last.width == width &&
        last.style == style &&
        last.scaler == scaler &&
        last.rtl == rtl &&
        listEquals(last.labels, widget.labels)) {
      return last;
    }
    return _measured = _SegmentGeometry(
      List.of(widget.labels),
      width,
      style,
      scaler,
      rtl,
    );
  }

  late double _from = widget.selectedIndex.toDouble();
  late double _to = widget.selectedIndex.toDouble();
  double? _drag;
  double _grab = 0;
  bool _reduce = false;
  double get _fraction => Curves.easeOutCubic.transform(_controller.value);
  double get _position => _drag ?? _from + (_to - _from) * _fraction;

  @override
  void initState() {
    super.initState();
    _resizeFocus();
  }

  void _resizeFocus() {
    while (_focus.length < widget.labels.length) {
      _focus.add(FocusNode());
    }
    while (_focus.length > widget.labels.length) {
      _focus.removeLast().dispose();
    }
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
    if (oldWidget.labels.length != widget.labels.length) {
      _resizeFocus();
      _drag = null;
      _from = _to = widget.selectedIndex.toDouble();
      _controller.value = 1;
    } else if (widget.selectedIndex != oldWidget.selectedIndex) {
      _slide(widget.selectedIndex);
    }
  }

  @override
  void dispose() {
    for (final node in _focus) {
      node.dispose();
    }
    _controller.dispose();
    super.dispose();
  }

  void _choose(int index) {
    if (index != widget.selectedIndex) widget.onSelect(index);
  }

  KeyEventResult _key(int index, LogicalKeyboardKey key, bool rtl) {
    final next = switch (key) {
      LogicalKeyboardKey.arrowLeft => index + (rtl ? 1 : -1),
      LogicalKeyboardKey.arrowRight => index + (rtl ? -1 : 1),
      LogicalKeyboardKey.home => 0,
      LogicalKeyboardKey.end => widget.labels.length - 1,
      _ => null,
    };
    if (next == null) return KeyEventResult.ignored;
    if (next >= 0 && next < _focus.length && next != index) {
      _focus[next].requestFocus();
      _choose(next);
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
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
    final style = Theme.of(
      context,
    ).textTheme.labelLarge!.copyWith(fontWeight: FontWeight.w600);
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final scaler = MediaQuery.textScalerOf(context);
    const inset = QhControl.segmentTrackPadding;
    final radius = BorderRadius.circular(QhRadii.pill);
    final last = widget.labels.length - 1;
    return SizedBox(
      width: widget.width,
      child: LayoutBuilder(
        builder: (context, box) {
          final geo = _geometry(box.maxWidth - 2 * inset, style, scaler, rtl);
          void preview(double x) {
            if (last == 0) return;
            setState(
              () => _drag = (geo.at(x - inset) + _grab).clamp(
                0.0,
                last.toDouble(),
              ),
            );
          }

          void end(bool cancel) {
            if (_drag == null) return;
            final index = _drag!.round();
            setState(() => _slide(widget.selectedIndex));
            if (!cancel) _choose(index);
          }

          return _region(
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              excludeFromSemantics: true,
              dragStartBehavior: DragStartBehavior.down,
              onHorizontalDragStart: (d) {
                if (last == 0) return;
                _controller.stop();
                final touch = geo.at(d.localPosition.dx - inset);
                _grab = touch.round() == widget.selectedIndex
                    ? _position - touch
                    : 0;
                preview(d.localPosition.dx);
              },
              onHorizontalDragUpdate: (d) => preview(d.localPosition.dx),
              onHorizontalDragEnd: (_) => end(_cancelled),
              onHorizontalDragCancel: () => end(true),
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
                      final stretch = _drag != null || _reduce
                          ? 0.0
                          : QhControl.segmentStretch *
                                4 *
                                p *
                                (1 - p) *
                                (_to - _from).abs().clamp(0.0, 1.0);
                      final left = geo.edge(_position);
                      final w = geo.edge(_position + 1) - left;
                      final width = w * (1 + stretch);
                      final start = (left - (width - w) / 2).clamp(
                        0.0,
                        (geo.width - width).clamp(0.0, geo.width),
                      );
                      return PositionedDirectional(
                        start: inset + start,
                        width: width,
                        top: (QhControl.minTouch - QhControl.segmentHeight) / 2,
                        bottom:
                            (QhControl.minTouch - QhControl.segmentHeight) / 2,
                        child: TweenAnimationBuilder<double>(
                          tween: Tween(end: _pressed && !_reduce ? 1 : 0),
                          duration: Duration(
                            milliseconds: _reduce ? 0 : QhMotionMs.pressMs,
                          ),
                          builder: (_, factor, child) => Transform.scale(
                            scaleX: 1 - (1 - QhControl.segmentPressX) * factor,
                            scaleY: 1 - (1 - QhControl.segmentPressY) * factor,
                            child: child,
                          ),
                          child: DecoratedBox(
                            key: const ValueKey('segment-thumb'),
                            decoration: BoxDecoration(
                              color: palette.surface,
                              borderRadius: radius,
                              boxShadow: [
                                BoxShadow(
                                  color: palette.ink.withValues(alpha: .07),
                                  offset: const Offset(0, 1),
                                  blurRadius: QhSpacing.xxs,
                                ),
                              ],
                            ),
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
                          SizedBox(
                            width: geo.edges[i + 1] - geo.edges[i],
                            child: Focus(
                              canRequestFocus: false,
                              skipTraversal: true,
                              onKeyEvent: (_, event) => event is KeyDownEvent
                                  ? _key(i, event.logicalKey, rtl)
                                  : KeyEventResult.ignored,
                              child: Semantics(
                                selected: i == widget.selectedIndex,
                                button: true,
                                child: Material(
                                  color: Colors.transparent,
                                  child: InkWell(
                                    focusNode: _focus[i],
                                    splashFactory: NoSplash.splashFactory,
                                    highlightColor: Colors.transparent,
                                    focusColor: palette.primarySoft,
                                    borderRadius: radius,
                                    onTap: () {
                                      if (!_cancelled) _choose(i);
                                    },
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
                                          style: style.copyWith(
                                            color:
                                                i ==
                                                    (_drag?.round() ??
                                                        widget.selectedIndex)
                                                ? selectedInk
                                                : idleInk,
                                          ),
                                          child: Text(
                                            widget.labels[i],
                                            textAlign: TextAlign.center,
                                          ),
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
            ),
          );
        },
      ),
    );
  }
}

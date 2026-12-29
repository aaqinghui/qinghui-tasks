// Each task or original occurrence exchanges two measured slots. The flight
// reuses the row's visual content without hit testing or duplicate semantics.
// Landing color, the four-second undo and the locator have independent clocks.
import 'dart:async';
import '../../design/material.dart';
import '../../design/generated/qh_tokens.dart';
import '../../design/qh_theme.dart';
import '../../domain/models/task.dart';

Rect? _bounds(RenderObject? box) {
  if (box is! RenderBox || !box.attached || !box.hasSize) return null;
  final point = box.localToGlobal(Offset.zero);
  return point.isFinite ? point & box.size : null;
}

Rect? _frame(GlobalKey key) => _bounds(key.currentContext?.findRenderObject());

/// Transient geometry for one committed status change, keyed by occurrence.
class TaskTransfer {
  TaskTransfer(this.task, this.key, TickerProvider vsync, {this.initial = 0})
    : progress = AnimationController(
        vsync: vsync,
        value: initial,
        duration: const Duration(milliseconds: QhMotionMs.settleMs),
      ),
      _landing = AnimationController(
        vsync: vsync,
        value: 1,
        duration: const Duration(
          milliseconds: QhMotionMs.landingHoldMs + QhMotionMs.landingFadeMs,
        ),
      );

  final Task task;
  final String key;
  final double initial;
  final AnimationController progress;
  final AnimationController _landing;
  late final Animation<double> _opacity = TweenSequence<double>([
    TweenSequenceItem(
      tween: ConstantTween(1.0),
      weight: QhMotionMs.landingHoldMs.toDouble(),
    ),
    TweenSequenceItem(
      tween: Tween(
        begin: 1.0,
        end: 0.0,
      ).chain(CurveTween(curve: Curves.easeInOut)),
      weight: QhMotionMs.landingFadeMs.toDouble(),
    ),
  ]).animate(_landing);
  final origin = GlobalKey();
  final destination = GlobalKey();
  bool get toCompleted => !task.completed;
  bool moving = false;
  Rect? start;
  Rect? painted;
  Timer? hold;
  Timer? cleanup;
  Timer? summary;
  Timer? _staticHighlight;
  RenderObject? _destinationBox;
  RenderObject? _headerBox;
  Rect? get originRect => _frame(origin);
  // With the group folded the summary header is the visible endpoint.
  Rect? returnOrigin(GlobalKey header) =>
      _frame(destination) ?? (toCompleted ? _frame(header) : null);

  // Sliver elements may deactivate between layout and paint. Cache render
  // objects only after layout, and check attachment on every painted frame.
  void measure(GlobalKey header) {
    _destinationBox = destination.currentContext?.findRenderObject();
    _headerBox = toCompleted ? header.currentContext?.findRenderObject() : null;
  }

  void highlight({required bool reduced}) {
    _staticHighlight?.cancel();
    if (reduced) {
      _landing.value = 0;
      _staticHighlight = Timer(_landing.duration!, () => _landing.value = 1);
    } else {
      _landing.forward(from: 0);
    }
  }

  void dispose() {
    hold?.cancel();
    cleanup?.cancel();
    summary?.cancel();
    _staticHighlight?.cancel();
    _landing.dispose();
    progress.dispose();
  }

  bool visible(GlobalKey viewport) {
    final target = _bounds(_destinationBox), view = _frame(viewport);
    return target != null &&
        view != null &&
        target.top >= view.top &&
        target.top + QhControl.taskRowMinHeight <=
            view.bottom - QhControl.taskFeedbackInset;
  }

  Widget slot(BuildContext context, Widget child, {required bool landing}) {
    final colors = QhPalette.of(context);
    final content = landing
        ? Stack(
            children: [
              Positioned.fill(
                child: IgnorePointer(
                  child: FadeTransition(
                    key: ValueKey('task-arrival-$key'),
                    opacity: _opacity,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: toCompleted
                            ? colors.greenSoft
                            : colors.primarySoft,
                        borderRadius: BorderRadius.circular(QhRadii.input),
                      ),
                      child: Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: FractionallySizedBox(
                          heightFactor: .45,
                          child: Container(
                            width: QhControl.taskCheckStroke * 2,
                            decoration: BoxDecoration(
                              color: toCompleted
                                  ? colors.green
                                  : colors.primary,
                              borderRadius: BorderRadius.circular(
                                QhRadii.check,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              child,
            ],
          )
        : child;
    return KeyedSubtree(
      key: landing ? destination : origin,
      child: AnimatedBuilder(
        animation: progress,
        child: content,
        builder: (context, row) {
          if (!moving) return row!;
          final t = Curves.easeInOut.transform(progress.value);
          return ExcludeSemantics(
            excluding: !landing,
            child: IgnorePointer(
              child: ClipRect(
                child: Align(
                  alignment: Alignment.topCenter,
                  heightFactor: landing ? t : 1 - t,
                  child: Opacity(
                    opacity: landing && t >= 1 ? 1 : 0,
                    child: row,
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget flight(BuildContext context, GlobalKey viewport, Widget row) {
    final colors = QhPalette.of(context);
    return IgnorePointer(
      child: ExcludeSemantics(
        child: Flow(
          delegate: _FlightPainter(this, viewport),
          children: [
            Material(
              key: ValueKey('task-flight-$key'),
              color: toCompleted ? colors.greenSoft : colors.primarySoft,
              borderRadius: BorderRadius.circular(QhRadii.input),
              child: row,
            ),
          ],
        ),
      ),
    );
  }
}

class _FlightPainter extends FlowDelegate {
  _FlightPainter(this.transfer, this.viewport)
    : super(repaint: transfer.progress);
  final TaskTransfer transfer;
  final GlobalKey viewport;
  @override
  BoxConstraints getConstraintsForChild(int i, BoxConstraints box) =>
      BoxConstraints.tightFor(width: transfer.start?.width ?? box.maxWidth);
  @override
  void paintChildren(FlowPaintingContext context) {
    final start = transfer.start, view = _frame(viewport);
    if (start == null || view == null || !start.overlaps(view)) return;
    final target = _bounds(transfer._destinationBox);
    final header = _bounds(transfer._headerBox);
    final size = context.getChildSize(0)!;
    final onscreen =
        target != null && target.top >= view.top && target.top < view.bottom;
    final folded = target == null && header != null && header.overlaps(view);
    final p = transfer.progress.value;
    final t = Curves.easeInOut.transform(
      ((p - transfer.initial) / (1 - transfer.initial)).clamp(0.0, 1.0),
    );
    final end = onscreen
        ? target.topLeft
        : folded
        ? Offset(start.left, header.center.dy - size.height / 2)
        : Offset(
            start.left,
            (target?.top ??
                        (transfer.toCompleted ? view.bottom : view.top - 1)) <
                    view.top
                ? view.top - size.height
                : view.bottom,
          );
    final point = Offset.lerp(start.topLeft, end, t)!;
    transfer.painted = point & size;
    final xy = point - view.topLeft;
    context.paintChild(
      0,
      transform: Matrix4.translationValues(xy.dx, xy.dy, 0),
      opacity: onscreen ? 1 : 1 - t,
    );
  }

  @override
  bool shouldRepaint(_FlightPainter oldDelegate) =>
      oldDelegate.transfer != transfer || oldDelegate.viewport != viewport;
}

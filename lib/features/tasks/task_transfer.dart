// Each task (or individual occurrence) owns a short-lived pair of slots.
// They exchange height in the real groups while a noninteractive copy moves
// between their actual coordinates. Never scroll to an offscreen destination.
import '../../design/material.dart';
import '../../design/generated/qh_tokens.dart';
import '../../design/qh_theme.dart';
import '../../domain/models/task.dart';
import 'package:material_symbols_icons/symbols.dart';

Rect? _frame(GlobalKey key) {
  return _bounds(key.currentContext?.findRenderObject());
}

Rect? _bounds(RenderObject? box) {
  if (box is! RenderBox || !box.attached || !box.hasSize) return null;
  return box.localToGlobal(Offset.zero) & box.size;
}

class TaskTransfer {
  TaskTransfer(this.task, TickerProvider vsync)
    : progress = AnimationController(
        vsync: vsync,
        duration: const Duration(milliseconds: QhMotionMs.settleMs),
      );
  final Task task;
  final AnimationController progress;
  final origin = GlobalKey();
  final destination = GlobalKey();
  Rect? start;
  RenderObject? _destinationBox;
  RenderObject? _headerBox;
  // Slivers can deactivate a speculative child between layout and paint.
  // Resolve elements only after finalization and retain no detached geometry.
  void measure(GlobalKey header) {
    _destinationBox = destination.currentContext?.findRenderObject();
    _headerBox = header.currentContext?.findRenderObject();
  }

  bool moving = false;
  Rect? get originRect => _frame(origin);
  void dispose() => progress.dispose();

  bool visible(GlobalKey viewport) {
    final target = _bounds(_destinationBox), view = _frame(viewport);
    return target != null &&
        view != null &&
        target.top >= view.top &&
        target.top + QhControl.taskRowMinHeight <=
            view.bottom - QhControl.taskFeedbackInset;
  }

  Widget slot(Widget child, {required bool landing}) {
    final key = landing ? destination : origin;
    return KeyedSubtree(
      key: key,
      child: AnimatedBuilder(
        animation: progress,
        child: child,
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
                    opacity: landing ? ((t - .65) / .35).clamp(0.0, 1.0) : 0,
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

  Widget flight(BuildContext context, GlobalKey viewport, GlobalKey heading) {
    final colors = QhPalette.of(context);
    return IgnorePointer(
      child: ExcludeSemantics(
        child: Flow(
          delegate: _FlightPainter(this, viewport, heading),
          children: [
            Material(
              color: colors.greenSoft,
              borderRadius: BorderRadius.circular(QhRadii.input),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: QhSpacing.md,
                  vertical: QhSpacing.sm,
                ),
                child: Row(
                  children: [
                    Icon(Symbols.check_circle_rounded, color: colors.green),
                    const SizedBox(width: QhSpacing.sm),
                    Expanded(
                      child: Text(
                        task.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                          color: colors.mutedStrong,
                          decoration: TextDecoration.lineThrough,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Icon(
              Symbols.check_circle_rounded,
              color: colors.green,
              size: QhSpacing.xl,
            ),
          ],
        ),
      ),
    );
  }
}

class _FlightPainter extends FlowDelegate {
  _FlightPainter(this.transfer, this.viewport, this.heading)
    : super(repaint: transfer.progress);
  final TaskTransfer transfer;
  final GlobalKey viewport;
  final GlobalKey heading;
  @override
  BoxConstraints getConstraintsForChild(int i, BoxConstraints box) => i == 0
      ? BoxConstraints.tightFor(width: transfer.start?.width ?? box.maxWidth)
      : box.loosen();
  @override
  void paintChildren(FlowPaintingContext context) {
    final start = transfer.start, view = _frame(viewport);
    if (start == null || view == null || !start.overlaps(view)) return;
    final target = _bounds(transfer._destinationBox);
    final header = _bounds(transfer._headerBox);
    final visible = transfer.visible(viewport);
    final t = Curves.easeInOutCubic.transform(transfer.progress.value);
    final i = visible ? 0 : 1;
    final size = context.getChildSize(i)!;
    final begin = Offset(
      start.left + (visible ? 0 : QhSpacing.xl),
      start.center.dy - size.height / 2,
    );
    final end = visible
        ? target!.topLeft
        : header != null && header.overlaps(view)
        ? Offset(header.left + QhSpacing.md, header.center.dy - size.height / 2)
        : Offset(begin.dx, view.bottom - QhControl.taskFeedbackInset);
    final xy = Offset.lerp(begin, end, t)! - view.topLeft;
    context.paintChild(
      i,
      transform: Matrix4.translationValues(xy.dx, xy.dy, 0),
      opacity: visible ? ((1 - t) / .35).clamp(0.0, 1.0) : 1 - t,
    );
  }

  @override
  bool shouldRepaint(_FlightPainter oldDelegate) =>
      oldDelegate.transfer != transfer || oldDelegate.heading != heading;
}

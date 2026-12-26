// Material detail route with a shared progress value for the surface and scrim.
part of 'task_editor_sheet.dart';

class _TaskDetailRoute extends ModalBottomSheetRoute<bool> {
  _TaskDetailRoute({
    required BuildContext context,
    required this.canExpand,
    required super.builder,
  }) : super(
         capturedThemes: InheritedTheme.capture(
           from: context,
           to: Navigator.of(context).context,
         ),
         barrierLabel: MaterialLocalizations.of(context).scrimLabel,
         barrierOnTapHint: MaterialLocalizations.of(
           context,
         ).scrimOnTapHint(MaterialLocalizations.of(context).bottomSheetLabel),
         isScrollControlled: true,
         enableDrag: false,
         constraints: const BoxConstraints(),
         // The sheet applies horizontal safe insets and animated status padding.
         useSafeArea: false,
         showDragHandle: false,
         backgroundColor: Colors.transparent,
         modalBarrierColor: Colors.transparent,
       );

  final bool canExpand;
  late final AnimationController expansion;
  double statusTop = 0;

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    // Capture the system status inset before ModalBottomSheetRoute removes the
    // top padding for the full-height sheet content.
    statusTop = MediaQuery.viewPaddingOf(context).top;
    return super.buildPage(context, animation, secondaryAnimation);
  }

  @override
  void install() {
    // The route owns both listeners, so a pop during a drag or settle cannot
    // leave the barrier listening to a controller disposed by the editor.
    expansion = AnimationController.unbounded(vsync: navigator!, value: 0);
    super.install();
  }

  @override
  Widget buildModalBarrier() {
    final reveal = animation!;
    return AnimatedBuilder(
      animation: Listenable.merge([reveal, expansion]),
      // The real Material barrier still handles pointer hits and accessibility
      // even at zero tint. The painted layer covers the route's safe-area gaps.
      child: super.buildModalBarrier(),
      builder: (context, barrier) => Stack(
        fit: StackFit.expand,
        children: [
          IgnorePointer(
            child: ColoredBox(
              key: const ValueKey('task-detail-scrim'),
              color: Colors.black.withValues(
                alpha: QhInteractionRules.taskDetailScrimAlpha(
                  offstage ? 0 : barrierCurve.transform(reveal.value),
                  canExpand ? expansion.value.clamp(0.0, 1.0) : 0,
                ),
              ),
            ),
          ),
          barrier!,
        ],
      ),
    );
  }

  @override
  void dispose() {
    expansion.dispose();
    super.dispose();
  }
}

class _DetailDragRegion extends StatefulWidget {
  const _DetailDragRegion({
    required this.onStart,
    required this.onUpdate,
    required this.onEnd,
    required this.onCancel,
    required this.child,
  });

  final VoidCallback onStart;
  final GestureDragUpdateCallback onUpdate;
  final GestureDragEndCallback onEnd;
  final VoidCallback onCancel;
  final Widget child;

  @override
  State<_DetailDragRegion> createState() => _DetailDragRegionState();
}

class _DetailDragRegionState extends State<_DetailDragRegion> {
  bool _cancelled = false;

  @override
  Widget build(BuildContext context) => Listener(
    // Flutter can report cancel as drag-end after winning the gesture arena.
    // Record the raw event before that end handler decides whether to expand.
    onPointerCancel: (_) => _cancelled = true,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onVerticalDragStart: (_) {
        _cancelled = false;
        widget.onStart();
      },
      onVerticalDragUpdate: widget.onUpdate,
      onVerticalDragEnd: (details) {
        if (_cancelled) {
          widget.onCancel();
        } else {
          widget.onEnd(details);
        }
      },
      onVerticalDragCancel: widget.onCancel,
      child: widget.child,
    ),
  );
}

// Subscribe to insets below the editor state. Flutter already supplies each
// intermediate IME position, so no additional animation or timer is needed.
class _DetailViewport extends StatelessWidget {
  const _DetailViewport({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.paddingOf(context);
    return Padding(
      padding: EdgeInsets.only(
        left: padding.left,
        right: padding.right,
        bottom: MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: child,
    );
  }
}

class _SizeReporter extends SingleChildRenderObjectWidget {
  const _SizeReporter({required this.onSizeChanged, super.child});

  final ValueChanged<Size> onSizeChanged;

  @override
  _RenderSizeReporter createRenderObject(BuildContext context) {
    return _RenderSizeReporter(onSizeChanged);
  }

  @override
  void updateRenderObject(
    BuildContext context,
    covariant _RenderSizeReporter renderObject,
  ) {
    renderObject.onSizeChanged = onSizeChanged;
  }
}

class _RenderSizeReporter extends RenderProxyBox {
  _RenderSizeReporter(this.onSizeChanged);

  ValueChanged<Size> onSizeChanged;
  Size? _lastReported;

  @override
  void performLayout() {
    super.performLayout();
    final next = size;
    if (next != _lastReported) {
      _lastReported = next;
      onSizeChanged(next);
    }
  }
}

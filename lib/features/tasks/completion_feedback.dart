// Transient, page-local feedback sits beside the add button inside Scaffold's
// body. Regular snack bars still use ScaffoldMessenger and the existing theme.
// A newer completion replaces the old notice without delaying task writes.
import 'dart:async';
import 'package:flutter/services.dart';
import '../../design/material.dart';
import '../../design/generated/qh_tokens.dart';
import '../../design/qh_components.dart';
import '../../design/qh_theme.dart';
import '../../domain/services/interaction_rules.dart';

class CompletionSurface extends StatefulWidget {
  const CompletionSurface({
    super.key,
    required this.child,
    required this.active,
  });
  final Widget child;
  final bool active;
  @override
  State<CompletionSurface> createState() => _CompletionSurfaceState();
}

/// Notifications outlive inner date/agenda pages but never the tab host.
BuildContext completionHost(BuildContext context) =>
    context.findAncestorStateOfType<_CompletionSurfaceState>()?.context ??
    context;

void showCompletion(
  BuildContext context,
  String message, {
  required VoidCallback undo,
  VoidCallback? view,
  ValueNotifier<bool>? offerView,
}) {
  final duration = Duration(
    milliseconds: QhInteractionRules.completionFeedbackMillis,
  );
  final host = context.findAncestorStateOfType<_CompletionSurfaceState>();
  if (host == null) {
    showQhMessage(
      ScaffoldMessenger.of(context),
      message,
      duration: duration,
      actionLabel: '撤销',
      onAction: undo,
    );
    return;
  }
  // An earlier action (for example a sort) may still have an undo button.
  ScaffoldMessenger.maybeOf(context)?.removeCurrentSnackBar();
  host.show(message, duration, undo, view, offerView);
}

class _CompletionSurfaceState extends State<CompletionSurface> {
  Timer? timer;
  Widget? notice;
  ScaffoldMessengerState? owner;
  void _release() {
    timer?.cancel();
    final previous = owner;
    if (previous != null) releaseUndoSurface(previous, clear);
    owner = null;
  }

  void clear() {
    _release();
    if (mounted) setState(() => notice = null);
  }

  void show(
    String message,
    Duration duration,
    VoidCallback undo,
    VoidCallback? view,
    ValueNotifier<bool>? offerView,
  ) {
    if (!widget.active) return;
    _release();
    owner = ScaffoldMessenger.of(context);
    claimUndoSurface(owner!, clear);
    setState(
      () => notice = TaskCompletionNotice(
        key: UniqueKey(),
        duration: duration,
        message: message,
        undo: () {
          clear();
          undo();
        },
        view: view,
        offerView: offerView,
        close: MediaQuery.accessibleNavigationOf(context) ? clear : null,
      ),
    );
    if (!MediaQuery.accessibleNavigationOf(context)) {
      timer = Timer(duration, clear);
    }
  }

  @override
  void didUpdateWidget(CompletionSurface oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.active) {
      _release();
      notice = null;
    }
  }

  @override
  void dispose() {
    _release();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      widget.child,
      if (notice != null)
        PositionedDirectional(
          start: QhSpacing.sm,
          end: QhControl.taskFeedbackInset,
          bottom: QhSpacing.md,
          child: Dismissible(
            key: notice!.key!,
            direction: DismissDirection.down,
            resizeDuration: null,
            onDismissed: (_) => clear(),
            child: notice!,
          ),
        ),
    ],
  );
}

/// A lower, compact status strip. Preserve readable actions even at large text.
class TaskCompletionNotice extends StatelessWidget {
  const TaskCompletionNotice({
    super.key,
    required this.message,
    required this.duration,
    required this.undo,
    this.close,
    this.view,
    this.offerView,
  });
  final String message;
  final Duration duration;
  final VoidCallback undo;
  final VoidCallback? close;
  final VoidCallback? view;
  final ValueNotifier<bool>? offerView;
  @override
  Widget build(BuildContext context) {
    final colors = QhPalette.of(context);
    final actions = Wrap(
      alignment: WrapAlignment.end,
      children: [
        if (view != null)
          if (offerView == null)
            TextButton(onPressed: view, child: const Text('查看'))
          else
            ValueListenableBuilder<bool>(
              valueListenable: offerView!,
              builder: (_, enabled, button) =>
                  enabled ? button! : const SizedBox.shrink(),
              child: TextButton(onPressed: view, child: const Text('查看')),
            ),
        TextButton(onPressed: undo, child: const Text('撤销')),
        if (close != null)
          IconButton(
            onPressed: close,
            tooltip: '关闭',
            icon: const Icon(Icons.close),
          ),
      ],
    );
    final text = Text(
      message,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: Theme.of(context).textTheme.bodyMedium,
    );
    final large =
        close != null ||
        MediaQuery.textScalerOf(context).scale(16) >= 22 ||
        MediaQuery.sizeOf(context).width < 350;
    return Semantics(
      liveRegion: true,
      onDismiss: close,
      child: TweenAnimationBuilder<double>(
        duration: Duration(
          milliseconds: MediaQuery.disableAnimationsOf(context)
              ? 0
              : QhMotionMs.quickMs,
        ),
        tween: Tween(begin: 0, end: 1),
        builder: (_, v, child) => Opacity(opacity: v, child: child),
        child: Material(
          color: colors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(QhRadii.lg),
            side: BorderSide(color: colors.line),
          ),
          child: Padding(
            padding: EdgeInsetsDirectional.only(
              start: QhSpacing.sm,
              end: QhSpacing.xxs,
              top: large ? QhSpacing.xs : 0,
            ),
            child: large
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [text, actions],
                  )
                : Row(
                    children: [
                      Expanded(child: text),
                      actions,
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

void completionHaptic(BuildContext context) {
  if (!MediaQuery.disableAnimationsOf(context)) {
    unawaited(HapticFeedback.lightImpact());
  }
}

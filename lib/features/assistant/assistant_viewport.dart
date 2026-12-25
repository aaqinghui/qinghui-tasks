// Keep a following conversation pinned in the same layout pass as the IME.
// History uses the ordinary scroll offset and the shared end-of-drag threshold.
// Android counterpart: AgentConversationViewport.kt and QhAgentComposerAction.kt.
part of 'assistant_page.dart';

class _AssistantScrollPhysics extends ScrollPhysics {
  const _AssistantScrollPhysics(this.following, {super.parent});
  final bool Function() following;

  @override
  _AssistantScrollPhysics applyTo(ScrollPhysics? ancestor) =>
      _AssistantScrollPhysics(following, parent: buildParent(ancestor));

  @override
  double adjustPositionForNewDimensions({
    required ScrollMetrics oldPosition,
    required ScrollMetrics newPosition,
    required bool isScrolling,
    required double velocity,
  }) {
    // Do not restart an animation for each streamed token or inset frame.
    if (!isScrolling && following() && newPosition.maxScrollExtent.isFinite) {
      return newPosition.maxScrollExtent;
    }
    return super.adjustPositionForNewDimensions(
      oldPosition: oldPosition,
      newPosition: newPosition,
      isScrolling: isScrolling,
      velocity: velocity,
    );
  }
}

class _ComposerAction extends StatelessWidget {
  const _ComposerAction({required this.busy, required this.onPressed});
  final bool busy;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    const key = ValueKey('agent-send-stop');
    if (busy) {
      return TextButton(
        key: key,
        style: TextButton.styleFrom(
          foregroundColor: palette.ink,
          backgroundColor: palette.canvas,
          shape: const StadiumBorder(),
          minimumSize: const Size(64, QhControl.minTouch),
        ),
        onPressed: onPressed,
        child: const Text('停止'),
      );
    }
    final active = onPressed != null;
    return IconButton(
      key: key,
      tooltip: '发送',
      onPressed: onPressed,
      padding: EdgeInsets.zero,
      style: IconButton.styleFrom(
        tapTargetSize: MaterialTapTargetSize.padded,
        minimumSize: const Size.square(QhControl.minTouch),
      ),
      icon: SizedBox(
        key: const ValueKey('agent-send-visual'),
        width: QhSpacing.xl + QhSpacing.sm,
        height: QhSpacing.xl + QhSpacing.sm,
        child: DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: active ? palette.primary : palette.canvas,
            border: active ? null : Border.all(color: palette.line),
          ),
          child: Center(
            child: SvgPicture.asset(
              'design/icons/svg/arrow_up.svg',
              width: QhSpacing.lg,
              height: QhSpacing.lg,
              colorFilter: ColorFilter.mode(
                active
                    ? Theme.of(context).colorScheme.onPrimary
                    : palette.mutedStrong,
                BlendMode.srcIn,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

extension _ConversationPosition on _AssistantPageState {
  void _scrollToLatest({bool force = false}) {
    if (_scrollScheduled || !_followLatest) return;
    _scrollScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scrollScheduled = false;
      if (!mounted ||
          !_followLatest ||
          _dragging ||
          !_scrollController.hasClients) {
        return;
      }
      final position = _scrollController.position;
      if (!position.hasContentDimensions || position.extentAfter == 0) return;
      if (force) {
        _scrollController.animateTo(
          position.maxScrollExtent,
          duration: const Duration(milliseconds: QhMotionMs.standardMs),
          curve: Curves.easeOut,
        );
      } else if (!position.isScrollingNotifier.value) {
        _scrollController.jumpTo(position.maxScrollExtent);
      }
    });
  }
}

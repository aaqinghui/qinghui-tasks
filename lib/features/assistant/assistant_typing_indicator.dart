// Staggered three-dot progress indicator used while an assistant reply is due.
// Shares the parent library and honours reduced-motion without changing timing,
// transcript state or tool/approval semantics.
part of 'assistant_page.dart';

class _AssistantTypingIndicator extends StatefulWidget {
  const _AssistantTypingIndicator(this.label);
  final String label;

  @override
  State<_AssistantTypingIndicator> createState() =>
      _AssistantTypingIndicatorState();
}

class _AssistantTypingIndicatorState extends State<_AssistantTypingIndicator>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: QhMotionMs.typingMs),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat();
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
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      liveRegion: true,
      label: '助手${widget.label}',
      child: ExcludeSemantics(
        child: Row(
          key: const ValueKey('agent-typing-indicator'),
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!reduceMotion) ...[
              AnimatedBuilder(
                animation: _controller,
                builder: (context, child) {
                  return Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (var index = 0; index < 3; index++)
                        Padding(
                          padding: EdgeInsets.only(
                            right: index == 2 ? 0 : QhSpacing.xxs,
                          ),
                          child: _TypingDot(
                            key: ValueKey('agent-typing-dot-$index'),
                            progress: _phase(_controller.value, index),
                            color: palette.mutedStrong,
                          ),
                        ),
                    ],
                  );
                },
              ),
              const SizedBox(width: QhSpacing.xs),
            ],
            Text(
              widget.label,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: palette.mutedStrong),
            ),
          ],
        ),
      ),
    );
  }

  double _phase(double value, int index) => (value + index / 3).remainder(1);
}

class _TypingDot extends StatelessWidget {
  const _TypingDot({super.key, required this.progress, required this.color});

  final double progress;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final wave = 1 - (progress * 2 - 1).abs();
    return Transform.translate(
      offset: Offset(0, -QhSpacing.xxs / 2 * wave),
      child: Opacity(
        opacity: 0.28 + 0.6 * wave,
        child: Container(
          width: QhSpacing.xxs,
          height: QhSpacing.xxs,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
      ),
    );
  }
}

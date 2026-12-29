// Local feedback for provider details and manual TCP probes.
// The header owns its gesture; its content does not share the ink clipping
// boundary of the card, which changes during the height transition.
part of 'assistant_settings_pages.dart';

/// Manual connection test only. No model, credentials or provider state.
final agentAddressProbeProvider = Provider<Future<bool> Function(String)>(
  (_) =>
      const AgentConnectivityProbe(timeout: Duration(seconds: 8)).isReachable,
);

InputDecoration _connectionDecoration(BuildContext context) {
  final palette = QhPalette.of(context);
  return InputDecoration(
    filled: false,
    contentPadding: const EdgeInsets.symmetric(vertical: QhSpacing.xs),
    border: InputBorder.none,
    enabledBorder: InputBorder.none,
    focusedBorder: UnderlineInputBorder(
      borderSide: BorderSide(color: palette.primary),
    ),
  );
}

class _SubmissionGuard extends StatelessWidget {
  const _SubmissionGuard({required this.busy, required this.child});
  final bool busy;
  final Widget child;

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !busy,
    child: ExcludeFocus(
      excluding: busy,
      child: AbsorbPointer(absorbing: busy, child: child),
    ),
  );
}

class _ProtocolSection extends StatelessWidget {
  const _ProtocolSection({
    required this.expanded,
    required this.label,
    required this.onTap,
    required this.child,
  });
  final bool expanded;
  final String label;
  final VoidCallback onTap;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final palette = QhPalette.of(context);
    return Column(
      children: [
        Semantics(
          key: const ValueKey('agent-provider-advanced'),
          expanded: expanded,
          button: true,
          child: QhLocalPress(
            onTap: onTap,
            highlightColor: Colors.transparent,
            releaseCurve: Curves.easeOutBack,
            builder: (pressure) => ConstrainedBox(
              constraints: const BoxConstraints(minHeight: QhControl.minTouch),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: QhSpacing.md,
                  vertical: QhSpacing.sm,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('名称与接口协议', style: text.bodyLarge),
                          Text(
                            label,
                            style: text.bodySmall?.copyWith(
                              color: palette.mutedStrong,
                            ),
                          ),
                        ],
                      ),
                    ),
                    AnimatedBuilder(
                      animation: pressure,
                      builder: (_, arrow) => Transform.scale(
                        scale:
                            1 -
                            (1 - QhControl.settingPressScale) * pressure.value,
                        child: arrow,
                      ),
                      child: AnimatedRotation(
                        turns: expanded ? .5 : 0,
                        duration: MediaQuery.disableAnimationsOf(context)
                            ? Duration.zero
                            : const Duration(
                                milliseconds: QhMotionMs.standardMs,
                              ),
                        curve: Curves.easeInOut,
                        child: Icon(
                          Symbols.expand_more_rounded,
                          color: palette.mutedStrong,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        QhGroupReveal(
          expanded: expanded,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              QhSpacing.md,
              QhSpacing.xs,
              QhSpacing.md,
              QhSpacing.md,
            ),
            child: child,
          ),
        ),
      ],
    );
  }
}

class _AddressTest extends StatelessWidget {
  const _AddressTest({
    required this.probing,
    required this.reachable,
    required this.onTest,
  });
  final bool probing;
  final bool? reachable;
  final VoidCallback onTest;
  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: QhSpacing.sm,
      runSpacing: QhSpacing.xs,
      children: [
        FilledButton.tonalIcon(
          style: FilledButton.styleFrom(
            backgroundColor: palette.primarySoft,
            foregroundColor: palette.primary,
          ),
          onPressed: probing ? null : onTest,
          icon: const Icon(Symbols.link_rounded),
          label: Text(
            probing
                ? '正在检查…'
                : reachable == false
                ? '重试'
                : '测试地址',
          ),
        ),
        if (reachable != null)
          Semantics(
            liveRegion: true,
            child: Text(
              reachable! ? '地址可达，未验证密钥和模型' : '无法连接，请检查地址和网络',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: reachable! ? palette.mutedStrong : palette.highRed,
              ),
            ),
          ),
      ],
    );
  }
}

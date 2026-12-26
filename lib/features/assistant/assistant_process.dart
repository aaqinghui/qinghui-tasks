// Compact thinking and tool disclosures shared by live and historical messages.
// The approval overlay owns consent. Opening display details must never
// dispatch a tool or act as an approval.
part of 'assistant_page.dart';

class _ProcessRow extends StatelessWidget {
  const _ProcessRow({
    required this.storageKey,
    required this.label,
    required this.icon,
    required this.details,
    this.status = '',
    this.color,
    this.enabled = true,
  });
  final String storageKey;
  final String label;
  final Widget icon;
  final String status;
  final Color? color;
  final bool enabled;
  final List<Widget> details;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final theme = Theme.of(context).textTheme;
    final large = MediaQuery.textScalerOf(context).scale(1) >= 1.4;
    final statusText = Text(
      status,
      style: theme.labelSmall?.copyWith(color: color ?? palette.mutedStrong),
    );
    final labelText = Text(
      label,
      style: theme.labelLarge?.copyWith(color: palette.ink),
    );
    final detailStyle = theme.bodyMedium?.copyWith(
      color: palette.mutedStrong,
      height: 1.6,
    );
    return Theme(
      data: Theme.of(context).copyWith(
        splashFactory: NoSplash.splashFactory,
        splashColor: Colors.transparent,
        highlightColor: Colors.transparent,
        hoverColor: Colors.transparent,
      ),
      child: ExpansionTile(
        key: PageStorageKey(storageKey),
        enabled: enabled && details.isNotEmpty,
        showTrailingIcon: enabled && details.isNotEmpty,
        dense: true,
        tilePadding: EdgeInsets.zero,
        childrenPadding: EdgeInsets.zero,
        minTileHeight: QhControl.minTouch,
        splashColor: Colors.transparent,
        backgroundColor: Colors.transparent,
        collapsedBackgroundColor: Colors.transparent,
        shape: const Border(),
        collapsedShape: const Border(),
        iconColor: palette.mutedStrong,
        collapsedIconColor: palette.muted,
        title: Row(
          children: [
            icon,
            const SizedBox(width: QhSpacing.xs),
            Expanded(
              child: LayoutBuilder(
                builder: (context, box) {
                  if (large || box.maxWidth < QhControl.menuWidth) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        labelText,
                        if (status.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 1),
                            child: statusText,
                          ),
                      ],
                    );
                  }
                  return Row(
                    children: [
                      Expanded(child: labelText),
                      if (status.isNotEmpty) ...[
                        const SizedBox(width: QhSpacing.xs),
                        statusText,
                      ],
                    ],
                  );
                },
              ),
            ),
          ],
        ),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              QhSpacing.xl + QhSpacing.xxs,
              2,
              QhSpacing.xs,
              QhSpacing.sm,
            ),
            child: DefaultTextStyle.merge(
              style: detailStyle,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final item in details)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: QhSpacing.xxs,
                      ),
                      child: item,
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

bool _toolInProgress(AgentToolCallView call) =>
    !call.hasResult &&
    const {'running', 'sleeping', 'waiting', 'pending'}.contains(call.status);

class _ToolCallRow extends StatelessWidget {
  const _ToolCallRow(this.call, this.pendingId, {required this.awaiting});
  final bool awaiting;
  final AgentToolCallView call;
  final String pendingId;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final pending = QhInteractionRules.agentAwaitsApproval(
      call.status,
      AgentToolCatalog.isWrite(call.name),
      !call.hasResult && pendingId.isNotEmpty && pendingId == call.callId,
    );
    final running = awaiting && !pending && _toolInProgress(call);
    final (label, icon, color) = pending
        ? ('等待确认', Symbols.schedule_rounded, palette.amber)
        : switch (call.status) {
            'done' => ('已完成', Symbols.check_circle_rounded, palette.green),
            'failed' => ('失败', Symbols.error_rounded, palette.highRed),
            'rejected' => ('已拒绝', Symbols.block_rounded, palette.mutedStrong),
            'canceled' ||
            'cancelled' => ('已取消', Symbols.cancel_rounded, palette.mutedStrong),
            _ when running => (
              '',
              Symbols.progress_activity_rounded,
              palette.primary,
            ),
            _ => ('未完成', Symbols.info_rounded, palette.mutedStrong),
          };
    final summaryAsTitle =
        !running && call.name == 'task_list' && call.inputSummary.isNotEmpty;
    final action = call.name == 'task_list' ? '查询任务' : call.label;
    final displayLabel = running
        ? '正在$action…'
        : summaryAsTitle
        ? call.inputSummary
        : call.label;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _ProcessRow(
          storageKey: 'tool/${call.callId}',
          label: displayLabel,
          icon: Icon(icon, size: QhSpacing.editorDocument, color: color),
          status: label,
          color: call.status == 'done' ? palette.mutedStrong : color,
          enabled: !pending,
          details: [
            if (call.inputSummary.isNotEmpty && !summaryAsTitle)
              Text(call.inputSummary),
            if (call.resultSummary.isNotEmpty) Text(call.resultSummary),
            if (call.error.isNotEmpty)
              Text(call.error, style: TextStyle(color: palette.highRed)),
          ],
        ),
      ],
    );
  }
}

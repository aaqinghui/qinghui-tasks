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
    this.summary = '',
    this.status = '',
    this.color,
    this.enabled = true,
  });
  final String storageKey;
  final String label;
  final Widget icon;
  final String summary;
  final String status;
  final Color? color;
  final bool enabled;
  final List<Widget> details;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final theme = Theme.of(context).textTheme;
    final quiet = theme.bodySmall?.copyWith(color: palette.mutedStrong);
    final large = MediaQuery.textScalerOf(context).scale(1) >= 1.4;
    final statusText = Text(
      status,
      style: theme.labelSmall?.copyWith(color: color ?? palette.mutedStrong),
    );
    final labelText = Text(
      label,
      style: theme.labelMedium?.copyWith(color: palette.ink),
    );
    final summaryText = Text(
      summary,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: quiet,
    );
    return ExpansionTile(
      key: PageStorageKey(storageKey),
      enabled: enabled && details.isNotEmpty,
      showTrailingIcon: enabled && details.isNotEmpty,
      dense: true,
      tilePadding: EdgeInsets.zero,
      minTileHeight: QhControl.minTouch,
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
                      Wrap(
                        spacing: QhSpacing.xs,
                        children: [
                          labelText,
                          if (status.isNotEmpty) statusText,
                        ],
                      ),
                      if (summary.isNotEmpty) summaryText,
                    ],
                  );
                }
                return Row(
                  children: [
                    Flexible(flex: 2, child: labelText),
                    if (summary.isNotEmpty) ...[
                      const SizedBox(width: QhSpacing.xs),
                      Expanded(flex: 3, child: summaryText),
                    ] else
                      const Spacer(),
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
        Container(
          width: double.infinity,
          margin: const EdgeInsets.only(bottom: QhSpacing.xs),
          padding: const EdgeInsets.all(QhSpacing.sm),
          decoration: BoxDecoration(
            color: palette.surface,
            borderRadius: BorderRadius.circular(QhRadii.md),
          ),
          child: DefaultTextStyle.merge(
            style: quiet,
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
    );
  }
}

class _ToolCallRow extends StatelessWidget {
  const _ToolCallRow(this.call, this.pendingId);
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
    final (label, icon, color) = pending
        ? ('等待确认', Symbols.schedule_rounded, palette.amber)
        : switch (call.status) {
            'done' => ('已完成', Symbols.check_circle_rounded, palette.green),
            'failed' => ('失败', Symbols.error_rounded, palette.highRed),
            'rejected' => ('已拒绝', Symbols.block_rounded, palette.mutedStrong),
            'canceled' ||
            'cancelled' => ('已取消', Symbols.cancel_rounded, palette.mutedStrong),
            'running' || 'sleeping' || 'waiting' || 'pending' => (
              '执行中',
              Symbols.progress_activity_rounded,
              palette.primary,
            ),
            _ => ('未完成', Symbols.info_rounded, palette.mutedStrong),
          };
    final task = call.taskResult;
    // A short read result can fit next to its query. Never duplicate the
    // full business card or expose raw tool arguments in the transcript.
    final summary = [
      call.inputSummary,
      if (task == null && call.status == 'done') call.resultSummary,
    ].where((s) => s.isNotEmpty).join(' · ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _ProcessRow(
          storageKey: 'tool/${call.callId}',
          label: call.label,
          icon: Icon(icon, size: QhSpacing.editorDocument, color: color),
          summary: summary,
          status: label,
          color: call.status == 'done' ? palette.mutedStrong : color,
          enabled: !pending,
          details: [
            if (call.inputSummary.isNotEmpty) Text(call.inputSummary),
            if (call.resultSummary.isNotEmpty) Text(call.resultSummary),
            if (call.error.isNotEmpty)
              Text(call.error, style: TextStyle(color: palette.highRed)),
          ],
        ),
        if (task != null && !task.readOnly && !pending && call.status == 'done')
          _TaskResultCard(call: call, result: task, palette: palette),
      ],
    );
  }
}

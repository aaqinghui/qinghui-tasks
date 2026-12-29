// Assistant tool approval overlay, confirmation and rejection affordances.
// Shares the parent library so private state and callbacks stay private.
// Existing layout, action order and navigation semantics are preserved.
part of 'assistant_page.dart';

class _ApprovalOverlay extends StatelessWidget {
  const _ApprovalOverlay({required this.approval, required this.onDecision});

  final AgentApprovalRequest approval;
  final ValueChanged<bool> onDecision;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop &&
            !MainDrawerScope.covers(context) &&
            ModalRoute.isCurrentOf(context) != false) {
          onDecision(false);
        }
      },
      child: Stack(
        children: [
          ModalBarrier(
            color: Colors.black.withValues(alpha: 0.32),
            dismissible: true,
            onDismiss: () => onDecision(false),
          ),
          SafeArea(
            child: Align(
              alignment: Alignment.bottomCenter,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(context).height * 0.86,
                ),
                child: Material(
                  color: palette.surface,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(QhRadii.lg),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: _AgentApprovalSheet(
                    approval: approval,
                    onDecision: onDecision,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AgentApprovalSheet extends StatelessWidget {
  const _AgentApprovalSheet({required this.approval, required this.onDecision});

  final AgentApprovalRequest approval;
  final ValueChanged<bool> onDecision;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final destructive = _isDestructiveTool(approval.name);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
        QhSpacing.lg,
        QhSpacing.sm,
        QhSpacing.lg,
        QhSpacing.lg,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '确认${approval.label}',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              IconButton(
                tooltip: '拒绝本次操作',
                onPressed: () => onDecision(false),
                icon: const Icon(Symbols.close_rounded),
              ),
            ],
          ),
          if (approval.summary.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: QhSpacing.xs),
              child: Text(
                approval.summary,
                style: Theme.of(context).textTheme.bodyLarge,
              ),
            ),
          for (final field in approval.fields)
            Padding(
              padding: const EdgeInsets.only(top: QhSpacing.xs),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 80,
                    child: Text(
                      field.label,
                      style: TextStyle(color: palette.mutedStrong),
                    ),
                  ),
                  Expanded(child: Text(field.value)),
                ],
              ),
            ),
          if (approval.warning.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: QhSpacing.sm),
              child: Text(
                approval.warning,
                style: TextStyle(color: palette.highRed),
              ),
            ),
          if (approval.details.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: QhSpacing.xs),
              child: ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: Text('详情', style: TextStyle(color: palette.mutedStrong)),
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: SelectableText(
                      approval.details,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: QhSpacing.lg),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => onDecision(false),
                  child: const Text('拒绝'),
                ),
              ),
              const SizedBox(width: QhSpacing.sm),
              Expanded(
                child: FilledButton(
                  onPressed: () => _confirm(context, destructive),
                  child: Text(destructive ? '继续删除' : '允许一次'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _confirm(BuildContext context, bool destructive) async {
    if (!destructive) {
      onDecision(true);
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(approval.name == 'task_purge' ? '确认彻底删除？' : '确认删除？'),
        content: Text(
          approval.warning.isNotEmpty ? approval.warning : '此操作会立即生效，请再次确认。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(approval.name == 'task_purge' ? '彻底删除' : '确认删除'),
          ),
        ],
      ),
    );
    if (confirmed == true && context.mounted) {
      onDecision(true);
    }
  }
}

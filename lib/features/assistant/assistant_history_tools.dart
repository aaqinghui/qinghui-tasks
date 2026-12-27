// Assistant history cards grouped by local calendar date.
// Shares the parent library with conversation state and actions.
part of 'assistant_page.dart';

class _AgentHistoryPage extends ConsumerWidget {
  const _AgentHistoryPage({required this.local});
  final bool local;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(agentHostControllerProvider);
    final controller = ref.read(agentHostControllerProvider.notifier);
    final sections = groupAgentHistory(
      state.conversations,
      now: DateTime.now(),
    );
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: () => Navigator.of(context).pop()),
        title: const Text('历史记录'),
      ),
      body: sections.isEmpty
          ? const _EmptyHistory()
          : ListView(
              padding: const EdgeInsets.fromLTRB(
                QhSpacing.md,
                QhSpacing.xs,
                QhSpacing.md,
                QhSpacing.xxl,
              ),
              children: [
                for (final section in sections) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      QhSpacing.xxs,
                      QhSpacing.sm,
                      QhSpacing.xxs,
                      QhSpacing.xs,
                    ),
                    child: Text(
                      section.label,
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: QhPalette.of(context).muted,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  for (final entry in section.entries) ...[
                    _HistoryCard(
                      conversation: entry.conversation,
                      timeLabel: entry.timeLabel,
                      current: entry.conversation.id == state.conversationId,
                      onOpen: () async {
                        if (local) {
                          if (!controller.openLocalSnapshot(
                            entry.conversation.id,
                          )) {
                            return;
                          }
                        } else {
                          await controller.openConversation(
                            entry.conversation.id,
                          );
                        }
                        if (context.mounted) Navigator.of(context).pop();
                      },
                      onRename: () => _rename(context, ref, entry.conversation),
                      onDelete: () => _delete(context, ref, entry.conversation),
                    ),
                    const SizedBox(height: QhSpacing.xs),
                  ],
                ],
              ],
            ),
    );
  }

  Future<void> _rename(
    BuildContext context,
    WidgetRef ref,
    AgentConversation conversation,
  ) async {
    final text = TextEditingController(text: conversation.title);
    final title = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('重命名会话'),
        content: TextField(
          controller: text,
          autofocus: true,
          maxLength: 80,
          decoration: const InputDecoration(labelText: '会话名称'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(text.text),
            child: const Text('保存'),
          ),
        ],
      ),
    );
    text.dispose();
    if (title == null || title.trim().isEmpty || !context.mounted) return;
    await ref
        .read(agentHostControllerProvider.notifier)
        .renameConversation(conversation.id, title);
  }

  Future<void> _delete(
    BuildContext context,
    WidgetRef ref,
    AgentConversation conversation,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('删除会话？'),
        content: const Text('只会删除本机保存的会话记录。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (confirmed == true && context.mounted) {
      await ref
          .read(agentHostControllerProvider.notifier)
          .deleteConversation(conversation.id);
    }
  }
}

class _EmptyHistory extends StatelessWidget {
  const _EmptyHistory();

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(QhSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Symbols.chat_bubble_outline_rounded,
              size: 40,
              color: palette.muted,
            ),
            const SizedBox(height: QhSpacing.sm),
            Text('还没有会话记录', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: QhSpacing.xs),
            Text(
              '开始对话后会自动出现在这里',
              textAlign: TextAlign.center,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: palette.muted),
            ),
          ],
        ),
      ),
    );
  }
}

class _HistoryCard extends StatelessWidget {
  const _HistoryCard({
    required this.conversation,
    required this.timeLabel,
    required this.current,
    required this.onOpen,
    required this.onRename,
    required this.onDelete,
  });

  final AgentConversation conversation;
  final String timeLabel;
  final bool current;
  final VoidCallback onOpen;
  final VoidCallback onRename;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final title = conversation.title.trim().isEmpty
        ? '新会话'
        : conversation.title.trim();
    final themeShape = Theme.of(context).cardTheme.shape;
    final borderRadius = themeShape is RoundedRectangleBorder
        ? themeShape.borderRadius
        : BorderRadius.circular(QhRadii.section);
    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: borderRadius,
        side: BorderSide(
          color: current ? palette.primary : palette.line,
          width: current ? 2 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Semantics(
              button: true,
              label: '打开会话 $title，$timeLabel',
              child: ExcludeSemantics(
                child: InkWell(
                  onTap: onOpen,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(
                      QhSpacing.md,
                      QhSpacing.sm,
                      QhSpacing.xs,
                      QhSpacing.sm,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.titleSmall,
                              ),
                            ),
                            if (current) ...[
                              const SizedBox(width: QhSpacing.xs),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: QhSpacing.xs,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: palette.primarySoft,
                                  borderRadius: BorderRadius.circular(
                                    QhRadii.pill,
                                  ),
                                ),
                                child: Text(
                                  '当前',
                                  style: Theme.of(context).textTheme.labelSmall
                                      ?.copyWith(
                                        color: palette.primary,
                                        fontWeight: FontWeight.w700,
                                      ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          timeLabel,
                          style: Theme.of(
                            context,
                          ).textTheme.bodySmall?.copyWith(color: palette.muted),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(right: QhSpacing.xxs),
            child: QhMenuButton<String>(
              tooltip: '会话操作',
              onSelected: (value) {
                if (value == 'rename') {
                  onRename();
                } else if (value == 'delete') {
                  onDelete();
                }
              },
              itemBuilder: (context) => const [
                PopupMenuItem(value: 'rename', child: Text('重命名')),
                PopupMenuItem(value: 'delete', child: Text('删除会话')),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// Assistant transcript, streaming messages, tool results and task links.
// Shares the parent library so private state and callbacks stay private.
// Existing layout, action order and navigation semantics are preserved.
part of 'assistant_page.dart';

class _ContextResetNotice extends StatelessWidget {
  const _ContextResetNotice();

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: QhSpacing.sm),
      child: Column(
        children: [
          Divider(height: 1, color: palette.line),
          const SizedBox(height: QhSpacing.xs),
          Text(
            '已开启新的上下文，此前的记录仍保留在本机历史中',
            textAlign: TextAlign.center,
            style: Theme.of(
              context,
            ).textTheme.labelMedium?.copyWith(color: palette.mutedStrong),
          ),
          const SizedBox(height: QhSpacing.xs),
          Divider(height: 1, color: palette.line),
        ],
      ),
    );
  }
}

class _EmptyAssistant extends StatelessWidget {
  const _EmptyAssistant({
    required this.configured,
    required this.connecting,
    required this.hasKey,
    required this.onConfigure,
    required this.prompts,
    required this.onPrompt,
  });

  final bool configured;
  final bool connecting;
  final bool hasKey;
  final VoidCallback onConfigure;
  final List<AgentPromptItem> prompts;
  final ValueChanged<String> onPrompt;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(
          horizontal: QhSpacing.xl,
          vertical: QhSpacing.md,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (connecting) ...[
              const CircularProgressIndicator(),
              const SizedBox(height: QhSpacing.md),
              const Text('正在连接助手'),
            ] else ...[
              CircleAvatar(
                radius: QhSpacing.xxl,
                backgroundColor: palette.primarySoft,
                child: Icon(
                  Symbols.auto_awesome_rounded,
                  color: palette.primary,
                  size: QhSpacing.xxl,
                ),
              ),
              const SizedBox(height: QhSpacing.md),
              Text('清辉助手', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: QhSpacing.sm),
              Text(
                configured
                    ? '可以直接创建、整理和查询任务。'
                    : hasKey
                    ? '选择模型后开始对话'
                    : '先配置模型 API Key',
                textAlign: TextAlign.center,
                style: Theme.of(
                  context,
                ).textTheme.bodyMedium?.copyWith(color: palette.mutedStrong),
              ),
              const SizedBox(height: QhSpacing.md),
              if (!configured)
                FilledButton(onPressed: onConfigure, child: const Text('去设置')),
              if (configured && prompts.isEmpty)
                Text(
                  '还没有自定义提示词',
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: palette.mutedStrong),
                ),
              if (prompts.isNotEmpty)
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: QhSpacing.xs,
                  runSpacing: QhSpacing.xs,
                  children: [
                    for (final prompt in prompts)
                      Tooltip(
                        message: prompt.content,
                        child: ActionChip(
                          key: ValueKey('agent-empty-prompt-${prompt.id}'),
                          label: Text(
                            prompt.label,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          onPressed: () => onPrompt(prompt.content),
                        ),
                      ),
                  ],
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _MessageRow extends StatelessWidget {
  const _MessageRow({
    super.key,
    required this.message,
    required this.markdown,
    required this.pendingApprovalCallId,
    required this.awaiting,
    required this.anchor,
    required this.cardLookup,
    required this.fallbackCalls,
  });

  final AgentChatMessage message;
  final AgentMarkdownDocument? markdown;
  final String pendingApprovalCallId;
  final bool awaiting;
  final String anchor;
  final Map<String, _AgentCardEntry> cardLookup;
  final List<AgentToolCallView> fallbackCalls;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    if (message.user) {
      return Align(
        alignment: Alignment.centerRight,
        child: Container(
          constraints: const BoxConstraints(maxWidth: 560),
          margin: const EdgeInsets.only(bottom: QhSpacing.sm),
          padding: const EdgeInsets.symmetric(
            horizontal: QhSpacing.sm,
            vertical: QhSpacing.xs,
          ),
          decoration: BoxDecoration(
            color: palette.primarySoft,
            borderRadius: BorderRadius.circular(QhRadii.md),
          ),
          child: GestureDetector(
            onLongPress: () => _messageActions(context, message, markdown),
            child: Text(
              message.text,
              style: Theme.of(context).textTheme.bodyLarge,
            ),
          ),
        ),
      );
    }
    return _AssistantReply(
      anchor: anchor,
      message: message,
      markdown: markdown,
      pendingApprovalCallId: pendingApprovalCallId,
      awaiting: awaiting,
      cardLookup: cardLookup,
      fallbackCalls: fallbackCalls,
    );
  }
}

class _AssistantReply extends StatelessWidget {
  const _AssistantReply({
    super.key,
    required this.message,
    required this.markdown,
    required this.pendingApprovalCallId,
    required this.anchor,
    required this.cardLookup,
    required this.fallbackCalls,
    this.live = false,
    required this.awaiting,
  });
  final AgentChatMessage message;
  final AgentMarkdownDocument? markdown;
  final String pendingApprovalCallId;
  final String anchor;
  final Map<String, _AgentCardEntry> cardLookup;
  final List<AgentToolCallView> fallbackCalls;
  final bool live;
  final bool awaiting;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final hasBody =
        message.text.trim().isNotEmpty ||
        (markdown?.blocks.isNotEmpty ?? false);
    final hasCards = message.toolCalls.any(
      (call) =>
          call.card != null ||
          (call.taskResult != null &&
              !call.taskResult!.readOnly &&
              call.status == 'done'),
    );
    final thinking = message.thinking;
    // During execution Pi moves the call from the live message to the
    // transcript. Its row already describes progress or an approval request.
    final toolBusy =
        live &&
        (pendingApprovalCallId.isNotEmpty ||
            fallbackCalls.any(_toolInProgress));
    final waitingForText = live && awaiting && !hasBody && !toolBusy;
    final thinkingNow = waitingForText && message.toolCalls.isEmpty;
    final seconds = message.thinkingSeconds;
    return Padding(
      padding: const EdgeInsets.only(bottom: QhSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (thinking.isNotEmpty)
            _ProcessRow(
              storageKey: 'thinking/$anchor',
              label: thinkingNow
                  ? '正在思考…'
                  : seconds == null
                  ? '思考过程'
                  : '已思考 $seconds 秒',
              icon: Icon(
                Symbols.auto_awesome_rounded,
                size: QhSpacing.md,
                color: palette.mutedStrong,
              ),
              details: [Text(thinking)],
            ),
          if (hasBody || hasCards)
            GestureDetector(
              onLongPress: live || message.text.isEmpty
                  ? null
                  : () => _messageActions(context, message, markdown),
              child: _AssistantReplyBody(
                message: message,
                markdown: markdown,
                cardLookup: cardLookup,
                fallbackCalls: fallbackCalls,
              ),
            ),
          for (final call in message.toolCalls)
            if (call.name != 'current_time' || call.status != 'done')
              _ToolCallRow(call, pendingApprovalCallId, awaiting: awaiting),
          if (waitingForText && thinking.isEmpty)
            _AssistantTypingIndicator(
              fallbackCalls.isEmpty ? '正在思考…' : '正在整理结果…',
            ),
        ],
      ),
    );
  }
}

// Keep the original Markdown available without putting a permanent toolbar
// on each reply. Selection stays local to the chosen message.
Future<void> _messageActions(
  BuildContext context,
  AgentChatMessage message,
  AgentMarkdownDocument? markdown,
) async {
  final rawPlain =
      message.user ||
          markdown == null ||
          markdown.truncated ||
          markdown.blocks.isEmpty
      ? message.text
      : agentPlainText(markdown);
  final plain = _stripCardPlaceholders(rawPlain);
  final action = await showModalBottomSheet<String>(
    context: context,
    useSafeArea: true,
    builder: (context) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final label in [
            '复制文本',
            if (!message.user) '复制 Markdown',
            '选择文本',
          ])
            ListTile(
              title: Text(label),
              onTap: () => Navigator.pop(context, label),
            ),
        ],
      ),
    ),
  );
  if (!context.mounted || action == null) return;
  if (action == '选择文本') {
    await showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (_) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(QhSpacing.md),
          child: SelectableText(plain),
        ),
      ),
    );
    return;
  }
  await Clipboard.setData(
    ClipboardData(text: action == '复制文本' ? plain : message.text),
  );
}

class _TaskResultCard extends ConsumerWidget {
  const _TaskResultCard({
    required this.call,
    required this.result,
    required this.palette,
  });

  final AgentToolCallView call;
  final AgentTaskResultView result;
  final QhPalette palette;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final store = ref.watch(taskControllerProvider);
    final liveTask = result.title.isNotEmpty
        ? null
        : store.tasks
              .followedBy(store.trash)
              .where((task) => task.id == result.taskId)
              .firstOrNull;
    final title = result.title.isNotEmpty
        ? result.title
        : liveTask?.title ?? '任务';
    final schedule = _scheduleLabel(result);
    final project = result.projectId.isEmpty
        ? ''
        : store.project(result.projectId).name;
    final deleted =
        result.deleted ||
        call.name == 'task_delete' ||
        call.name == 'task_purge';
    final interactive =
        result.taskId.isNotEmpty &&
        !deleted &&
        !result.readOnly &&
        !call.name.contains('delete');
    final content = Padding(
      padding: const EdgeInsets.fromLTRB(0, QhSpacing.xs, 0, 2),
      child: Container(
        padding: const EdgeInsets.all(QhSpacing.xs),
        decoration: BoxDecoration(
          color: palette.canvas,
          borderRadius: BorderRadius.circular(QhRadii.sm),
        ),
        child: Row(
          children: [
            Icon(
              result.readOnly
                  ? Symbols.event_rounded
                  : deleted
                  ? Symbols.delete_outline_rounded
                  : Symbols.task_alt_rounded,
              size: 20,
              color: deleted ? palette.mutedStrong : palette.primary,
            ),
            const SizedBox(width: QhSpacing.xs),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  if (deleted)
                    Text(
                      call.name == 'task_purge' ? '已彻底删除' : '已移到最近删除',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: palette.mutedStrong,
                      ),
                    )
                  else if ([
                    schedule,
                    project,
                  ].where((v) => v.isNotEmpty).isNotEmpty)
                    Text(
                      [
                        if (schedule.isNotEmpty) schedule,
                        if (project.isNotEmpty) '清单：$project',
                      ].join(' · '),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: palette.mutedStrong,
                      ),
                    ),
                ],
              ),
            ),
            if (interactive)
              Icon(Symbols.chevron_right_rounded, color: palette.mutedStrong),
          ],
        ),
      ),
    );
    if (!interactive) return content;
    return InkWell(
      borderRadius: BorderRadius.circular(QhRadii.sm),
      onTap: () async {
        await showTaskEditor(context, result.taskId);
        if (context.mounted) {
          ref.read(taskControllerProvider.notifier).refresh();
        }
      },
      child: content,
    );
  }
}

String _scheduleLabel(AgentTaskResultView result) {
  final date = result.dueDate.trim();
  final time = result.dueTime.trim();
  if (date.isEmpty) return '';
  return time.isEmpty ? '$date · 全天' : '$date $time';
}

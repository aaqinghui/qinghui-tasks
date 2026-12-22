// Assistant transcript, streaming messages, tool results and task links.
// Shares the parent library so private state and callbacks stay private.
// Existing layout, action order and navigation semantics are preserved.
part of 'assistant_page.dart';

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
    required this.message,
    required this.markdown,
    required this.pendingApprovalCallId,
  });

  final AgentChatMessage message;
  final AgentMarkdownDocument? markdown;
  final String pendingApprovalCallId;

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
          child: SelectableText(
            message.text,
            style: Theme.of(context).textTheme.bodyLarge,
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: QhSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (message.thinking.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: QhSpacing.xs),
              child: ExpansionTile(
                tilePadding: EdgeInsets.zero,
                childrenPadding: const EdgeInsets.only(
                  left: QhSpacing.md,
                  bottom: QhSpacing.xs,
                ),
                title: Text(
                  '思考过程',
                  style: Theme.of(
                    context,
                  ).textTheme.labelLarge?.copyWith(color: palette.mutedStrong),
                ),
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      message.thinking,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: palette.mutedStrong,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          for (final call in message.toolCalls)
            _ToolCallCard(
              call: call,
              pendingApproval:
                  call.callId == pendingApprovalCallId &&
                  !const {'done', 'failed', 'rejected'}.contains(call.status),
            ),
          if (message.text.trim().isNotEmpty ||
              (markdown?.blocks.isNotEmpty ?? false))
            AgentMarkdownBody(document: markdown, fallbackText: message.text),
        ],
      ),
    );
  }
}

class _ToolCallCard extends ConsumerWidget {
  const _ToolCallCard({required this.call, required this.pendingApproval});

  final AgentToolCallView call;
  final bool pendingApproval;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = QhPalette.of(context);
    final failed = call.status == 'failed';
    final rejected = call.status == 'rejected';
    final done = call.status == 'done';
    final color = failed
        ? palette.highRed
        : rejected
        ? palette.mutedStrong
        : done
        ? palette.green
        : pendingApproval
        ? palette.amber
        : palette.primary;
    final icon = failed
        ? Symbols.error_rounded
        : rejected
        ? Symbols.block_rounded
        : done
        ? Symbols.check_circle_rounded
        : pendingApproval
        ? Symbols.pending_actions_rounded
        : Symbols.progress_activity_rounded;
    final statusLabel = pendingApproval
        ? '等待确认'
        : switch (call.status) {
            'done' => '已完成',
            'failed' => '失败',
            'rejected' => '已拒绝',
            'pending' => '等待中',
            'running' => '执行中',
            'sleeping' => '等待中',
            'waiting' => '等待中',
            _ => '等待中',
          };
    final summary = [
      call.inputSummary,
      call.resultSummary,
    ].where((value) => value.isNotEmpty).join(' · ');
    final result = call.taskResult;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: QhSpacing.xs),
      padding: const EdgeInsets.symmetric(
        horizontal: QhSpacing.sm,
        vertical: QhSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(QhRadii.md),
        border: pendingApproval ? Border.all(color: palette.amber) : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: color, size: 20),
              const SizedBox(width: QhSpacing.xs),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            AgentToolCatalog.labelOf(call.name),
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                        ),
                        Text(
                          statusLabel,
                          style: Theme.of(
                            context,
                          ).textTheme.labelMedium?.copyWith(color: color),
                        ),
                      ],
                    ),
                    if (summary.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          summary,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: palette.mutedStrong),
                        ),
                      ),
                    if (call.error.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          call.error,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: palette.highRed,
                            fontSize: 12,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          if (result != null)
            _TaskResultCard(call: call, result: result, palette: palette),
        ],
      ),
    );
  }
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
    final liveTask = [
      ...store.tasks,
      ...store.trash,
    ].where((task) => task.id == result.taskId).firstOrNull;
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
        !deleted && !result.readOnly && !call.name.contains('delete');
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

class _StreamingMessage extends StatelessWidget {
  const _StreamingMessage({
    required this.text,
    required this.thinking,
    required this.toolCalls,
    required this.markdown,
    required this.awaiting,
    required this.pendingApprovalCallId,
  });

  final String text;
  final String thinking;
  final List<AgentToolCallView> toolCalls;
  final AgentMarkdownDocument? markdown;
  final bool awaiting;
  final String pendingApprovalCallId;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final hasBody =
        text.trim().isNotEmpty || (markdown?.blocks.isNotEmpty ?? false);
    if (thinking.isEmpty && toolCalls.isEmpty && !hasBody) {
      if (!awaiting) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.only(bottom: QhSpacing.md),
        child: Semantics(
          label: '助手正在回复',
          child: Row(
            children: [
              Text(
                '● ● ●',
                style: TextStyle(
                  color: palette.primary,
                  fontSize: 9,
                  letterSpacing: 2,
                ),
              ),
              const SizedBox(width: QhSpacing.xs),
              Text(
                '正在回复…',
                style: Theme.of(
                  context,
                ).textTheme.bodyMedium?.copyWith(color: palette.mutedStrong),
              ),
            ],
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: QhSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (thinking.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: QhSpacing.xs),
              child: ExpansionTile(
                tilePadding: EdgeInsets.zero,
                childrenPadding: const EdgeInsets.only(
                  left: QhSpacing.md,
                  bottom: QhSpacing.xs,
                ),
                title: Text(
                  awaiting && !hasBody ? '正在思考…' : '思考过程',
                  style: Theme.of(
                    context,
                  ).textTheme.labelLarge?.copyWith(color: palette.mutedStrong),
                ),
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      thinking,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: palette.mutedStrong,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          for (final call in toolCalls)
            _ToolCallCard(
              call: call,
              pendingApproval:
                  call.callId == pendingApprovalCallId &&
                  !const {'done', 'failed', 'rejected'}.contains(call.status),
            ),
          if (hasBody)
            AgentMarkdownBody(
              document: markdown,
              fallbackText: text,
              selectable: false,
            ),
          if (awaiting && !hasBody && toolCalls.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: QhSpacing.xs),
              child: Text(
                '● ● ●  正在回复…',
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: palette.mutedStrong),
              ),
            ),
        ],
      ),
    );
  }
}

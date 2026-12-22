// Assistant prompt library and system prompt editing.
// Shares the parent library so private state and callbacks stay private.
// Existing layout, action order and navigation semantics are preserved.
part of 'assistant_settings_pages.dart';

class AgentPromptManagerPage extends ConsumerStatefulWidget {
  const AgentPromptManagerPage({super.key});

  @override
  ConsumerState<AgentPromptManagerPage> createState() =>
      _AgentPromptManagerPageState();
}

class _AgentPromptManagerPageState
    extends ConsumerState<AgentPromptManagerPage> {
  Future<void> _openEditor(AgentPromptItem? prompt) async {
    final controller = ref.read(agentHostControllerProvider.notifier);
    await showDialog<void>(
      context: context,
      builder: (_) => _PromptEditorDialog(
        initial: prompt,
        onSave: (label, content) => prompt == null
            ? controller.addPrompt(label, content)
            : controller.updatePrompt(prompt.id, label, content),
      ),
    );
  }

  Future<void> _delete(AgentPromptItem prompt) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('删除提示词？'),
        content: const Text('删除后不会再显示在助手空态。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      await ref
          .read(agentHostControllerProvider.notifier)
          .deletePrompt(prompt.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final prompts = ref.watch(agentHostControllerProvider).prompts;
    final palette = QhPalette.of(context);
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: () => Navigator.of(context).pop()),
        title: const Text(
          '自定义提示词',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          IconButton(
            tooltip: '新建提示词',
            onPressed: () => _openEditor(null),
            icon: const Icon(Symbols.add_rounded),
          ),
        ],
      ),
      body: prompts.isEmpty
          ? Center(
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
                    Text(
                      '暂无提示词',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: QhSpacing.md),
                    FilledButton(
                      onPressed: () => _openEditor(null),
                      child: const Text('新建提示词'),
                    ),
                  ],
                ),
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(
                QhSpacing.md,
                QhSpacing.sm,
                QhSpacing.md,
                QhSpacing.xl,
              ),
              itemCount: prompts.length,
              separatorBuilder: (_, _) => const SizedBox(height: QhSpacing.xs),
              itemBuilder: (context, index) {
                final prompt = prompts[index];
                return Material(
                  color: palette.surface,
                  borderRadius: BorderRadius.circular(QhRadii.lg),
                  clipBehavior: Clip.antiAlias,
                  child: ListTile(
                    key: ValueKey('agent-prompt-${prompt.id}'),
                    contentPadding: const EdgeInsets.only(
                      left: QhSpacing.md,
                      right: QhSpacing.xxs,
                    ),
                    title: Text(
                      prompt.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      prompt.content,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    onTap: () => _openEditor(prompt),
                    trailing: QhMenuButton<String>(
                      tooltip: '提示词 ${prompt.label} 的操作',
                      onSelected: (value) {
                        if (value == 'edit') {
                          _openEditor(prompt);
                        } else if (value == 'delete') {
                          _delete(prompt);
                        }
                      },
                      itemBuilder: (context) => const [
                        PopupMenuItem(value: 'edit', child: Text('编辑')),
                        PopupMenuItem(value: 'delete', child: Text('删除')),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}

class _PromptEditorDialog extends StatefulWidget {
  const _PromptEditorDialog({required this.initial, required this.onSave});

  final AgentPromptItem? initial;
  final Future<String?> Function(String label, String content) onSave;

  @override
  State<_PromptEditorDialog> createState() => _PromptEditorDialogState();
}

class _PromptEditorDialogState extends State<_PromptEditorDialog> {
  late final TextEditingController _label;
  late final TextEditingController _content;
  bool _saving = false;
  String _error = '';

  @override
  void initState() {
    super.initState();
    _label = TextEditingController(text: widget.initial?.label ?? '');
    _content = TextEditingController(text: widget.initial?.content ?? '');
  }

  @override
  void dispose() {
    _label.dispose();
    _content.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final validation = AgentPromptRules.validate(_label.text, _content.text);
    if (validation != null) {
      setState(() => _error = validation);
      return;
    }
    setState(() {
      _saving = true;
      _error = '';
    });
    final error = await widget.onSave(_label.text, _content.text);
    if (!mounted) return;
    if (error != null) {
      setState(() {
        _saving = false;
        _error = error;
      });
      return;
    }
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    return AlertDialog(
      title: Text(widget.initial == null ? '新建提示词' : '编辑提示词'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              key: const ValueKey('agent-prompt-label'),
              controller: _label,
              autofocus: widget.initial == null,
              maxLength: AgentPromptRules.labelMaxLength,
              decoration: const InputDecoration(
                labelText: '标签',
                hintText: '请输入提示词标签',
              ),
              onChanged: (_) => setState(() => _error = ''),
            ),
            const SizedBox(height: QhSpacing.xs),
            TextField(
              key: const ValueKey('agent-prompt-content'),
              controller: _content,
              minLines: 4,
              maxLines: 8,
              maxLength: AgentPromptRules.contentMaxLength,
              decoration: const InputDecoration(
                labelText: '内容',
                hintText: '请输入提示词内容',
              ),
              onChanged: (_) => setState(() => _error = ''),
            ),
            if (_error.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: QhSpacing.xs),
                child: Text(
                  _error,
                  style: TextStyle(color: palette.highRed, fontSize: 12),
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        TextButton(
          onPressed: _saving ? null : _save,
          child: Text(_saving ? '保存中…' : '保存'),
        ),
      ],
    );
  }
}

class AgentSystemPromptPage extends ConsumerStatefulWidget {
  const AgentSystemPromptPage({super.key});

  @override
  ConsumerState<AgentSystemPromptPage> createState() =>
      _AgentSystemPromptPageState();
}

class _AgentSystemPromptPageState extends ConsumerState<AgentSystemPromptPage> {
  late final TextEditingController _prompt;
  bool _saving = false;
  String _error = '';

  @override
  void initState() {
    super.initState();
    _prompt = TextEditingController(
      text: ref.read(agentHostControllerProvider).settings.promptTemplate,
    );
  }

  @override
  void dispose() {
    _prompt.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    if (value.length > AgentPromptTemplate.maxLength) {
      final truncated = value.substring(0, AgentPromptTemplate.maxLength);
      _prompt.value = TextEditingValue(
        text: truncated,
        selection: TextSelection.collapsed(offset: truncated.length),
      );
    }
    setState(() => _error = '');
  }

  void _insertVariable(String name) {
    final macro = '{{$name}}';
    final text = _prompt.text;
    final selection = _prompt.selection;
    final start = selection.isValid
        ? selection.start.clamp(0, text.length)
        : text.length;
    final end = selection.isValid
        ? selection.end.clamp(start, text.length)
        : start;
    final before = text.substring(0, start);
    final after = text.substring(end);
    final prefix = before.isNotEmpty && !RegExp(r'\s$').hasMatch(before)
        ? ' '
        : '';
    final suffix = after.isNotEmpty && !RegExp(r'^\s').hasMatch(after)
        ? ' '
        : '';
    final insertion = '$prefix$macro$suffix';
    final next = '$before$insertion$after';
    if (next.length > AgentPromptTemplate.maxLength) {
      setState(() => _error = '提示词不能超过 ${AgentPromptTemplate.maxLength} 个字符');
      return;
    }
    final cursor = before.length + insertion.length;
    _prompt.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: cursor),
    );
    setState(() => _error = '');
  }

  Future<void> _save() async {
    final validation = AgentPromptTemplate.validate(_prompt.text);
    if (validation != null) {
      setState(() => _error = validation);
      return;
    }
    setState(() {
      _saving = true;
      _error = '';
    });
    final saved = await ref
        .read(agentHostControllerProvider.notifier)
        .savePromptTemplate(_prompt.text);
    if (!mounted) return;
    if (!saved) {
      setState(() {
        _saving = false;
        _error = ref.read(agentHostControllerProvider).error;
      });
      return;
    }
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    return Scaffold(
      appBar: AppBar(
        leadingWidth: 76,
        leading: TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        title: const Text(
          '自定义系统提示词',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          TextButton(
            onPressed: _saving ? null : _save,
            child: Text(_saving ? '保存中…' : '保存'),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          QhSpacing.md,
          QhSpacing.sm,
          QhSpacing.md,
          QhSpacing.xl,
        ),
        children: [
          Text(
            '追加在系统规则之后，不能覆盖时间、审批和工具规则；仅保存在本机。',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: palette.mutedStrong),
          ),
          const SizedBox(height: QhSpacing.sm),
          QhSectionCard(
            margin: EdgeInsets.zero,
            children: [
              Padding(
                padding: const EdgeInsets.all(QhSpacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      key: const ValueKey('agent-system-prompt'),
                      controller: _prompt,
                      minLines: 6,
                      maxLines: 14,
                      decoration: InputDecoration(
                        labelText: '指令',
                        hintText: '例如：回答先给结论，再给必要步骤。',
                        helper: Text(
                          '${_prompt.text.length}/${AgentPromptTemplate.maxLength}',
                        ),
                      ),
                      onChanged: _onChanged,
                    ),
                    const SizedBox(height: QhSpacing.xs),
                    Wrap(
                      spacing: QhSpacing.xs,
                      runSpacing: QhSpacing.xs,
                      children: [
                        for (final variable in AgentPromptTemplate.variables)
                          ActionChip(
                            key: ValueKey(
                              'agent-system-variable-${variable.$1}',
                            ),
                            label: Text('{{${variable.$1}}}'),
                            onPressed: () => _insertVariable(variable.$1),
                          ),
                      ],
                    ),
                    const SizedBox(height: QhSpacing.sm),
                    for (final variable in AgentPromptTemplate.variables)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 2),
                        child: Text(
                          '{{${variable.$1}}}：${variable.$2}',
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(color: palette.muted),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          if (_error.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: QhSpacing.sm),
              child: Text(
                _error,
                style: TextStyle(color: palette.highRed, fontSize: 13),
              ),
            ),
        ],
      ),
    );
  }
}

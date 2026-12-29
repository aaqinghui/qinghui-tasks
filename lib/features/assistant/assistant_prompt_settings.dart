// Assistant prompt library and system prompt editing.
// Shares the parent library so private state and callbacks stay private.
// Drafts belong to each editor until the host acknowledges the write.
part of 'assistant_settings_pages.dart';

class AgentPromptManagerPage extends ConsumerStatefulWidget {
  const AgentPromptManagerPage({super.key});

  @override
  ConsumerState<AgentPromptManagerPage> createState() =>
      _AgentPromptManagerPageState();
}

class _AgentPromptManagerPageState
    extends ConsumerState<AgentPromptManagerPage> {
  bool _deleting = false;
  Future<void> _openEditor(AgentPromptItem? prompt) async {
    final controller = ref.read(agentHostControllerProvider.notifier);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      enableDrag: false,
      backgroundColor: QhPalette.of(context).surface,
      sheetAnimationStyle: qhSheetMotion(context),
      builder: (_) => _PromptEditorSheet(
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
        scrollable: true,
        content: Text('「${prompt.label}」将从新对话中移除。'),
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
    if (confirmed != true || !mounted || _deleting) return;
    setState(() => _deleting = true);
    final ok = await ref
        .read(agentHostControllerProvider.notifier)
        .deletePrompt(prompt.id);
    if (!mounted) return;
    setState(() => _deleting = false);
    if (!ok) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('删除失败，请重试')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final prompts = ref.watch(agentHostControllerProvider).prompts;
    final palette = QhPalette.of(context);
    return _SubmissionGuard(
      busy: _deleting,
      child: Scaffold(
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
                separatorBuilder: (_, _) =>
                    const SizedBox(height: QhSpacing.xs),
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
      ),
    );
  }
}

class _PromptEditorSheet extends StatefulWidget {
  const _PromptEditorSheet({required this.initial, required this.onSave});

  final AgentPromptItem? initial;
  final Future<String?> Function(String label, String content) onSave;

  @override
  State<_PromptEditorSheet> createState() => _PromptEditorSheetState();
}

class _PromptEditorSheetState extends State<_PromptEditorSheet> {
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
    if (_saving) return;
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
    if (ModalRoute.of(context)?.isCurrent == true) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    return _SubmissionGuard(
      busy: _saving,
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(QhSpacing.md),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        widget.initial == null ? '新建提示词' : '编辑提示词',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                    TextButton(
                      onPressed: _saving
                          ? null
                          : () => Navigator.of(context).pop(),
                      child: const Text('取消'),
                    ),
                    TextButton(
                      onPressed: _saving ? null : _save,
                      child: Text(_saving ? '保存中…' : '保存'),
                    ),
                  ],
                ),
                const SizedBox(height: QhSpacing.md),
                TextField(
                  key: const ValueKey('agent-prompt-label'),
                  controller: _label,
                  autofocus: widget.initial == null,
                  maxLength: AgentPromptRules.labelMaxLength,
                  decoration: const InputDecoration(
                    labelText: '名称',
                    hintText: '例如，规划今天',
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
                    hintText: '帮我规划今天最重要的三件事',
                  ),
                  onChanged: (_) => setState(() => _error = ''),
                ),
                if (_error.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: QhSpacing.xs),
                    child: Text(
                      _error,
                      style: Theme.of(
                        context,
                      ).textTheme.bodySmall?.copyWith(color: palette.highRed),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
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
  final _focus = FocusNode();
  bool _details = false;
  bool _reconnect = false;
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
    _focus.dispose();
    _prompt.dispose();
    super.dispose();
  }

  Future<void> _chooseVariable() async {
    final selection = _prompt.selection;
    final name = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      backgroundColor: QhPalette.of(context).surface,
      sheetAnimationStyle: qhSheetMotion(context),
      builder: (_) => const _VariableSheet(),
    );
    if (!mounted) return;
    if (selection.isValid) _prompt.selection = selection;
    if (name == null) return;
    _focus.requestFocus();
    final macro = '{{$name}}';
    final text = _prompt.text;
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
    _edited();
  }

  void _edited() => setState(() {
    _error = '';
    _reconnect = false;
  });

  Future<void> _save() async {
    if (_saving) return;
    final validation = AgentPromptTemplate.validate(_prompt.text);
    if (validation != null) {
      setState(() => _error = validation);
      return;
    }
    setState(() {
      _saving = true;
      _error = '';
    });
    final controller = ref.read(agentHostControllerProvider.notifier);
    try {
      if (_reconnect) {
        await controller.reconnect();
        if (!mounted) return;
        if (!ref.read(agentHostControllerProvider).ready) {
          setState(() => _error = '指令已保存，暂时无法连接，请重试');
          return;
        }
      } else {
        final result = await controller.applyPromptTemplate(_prompt.text);
        if (!mounted) return;
        if (result != AgentPromptSaveResult.saved) {
          setState(() {
            _reconnect = result == AgentPromptSaveResult.needsReconnect;
            _error = _reconnect
                ? '指令已保存，重连后生效'
                : ref.read(agentHostControllerProvider).error;
          });
          return;
        }
      }
      if (mounted && ModalRoute.of(context)?.isCurrent == true) {
        Navigator.of(context).pop();
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final secondary = Theme.of(
      context,
    ).textTheme.bodySmall?.copyWith(color: palette.mutedStrong);
    return _SubmissionGuard(
      busy: _saving,
      child: Scaffold(
        appBar: AppBar(
          leadingWidth: QhControl.minTouch + QhSpacing.xxl,
          leading: TextButton(
            onPressed: _saving ? null : () => Navigator.of(context).pop(),
            child: const Text('取消'),
          ),
          title: const Text(
            '系统提示词',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          actions: [
            TextButton(
              onPressed: _saving ? null : _save,
              child: Text(
                _reconnect
                    ? (_saving ? '重连中…' : '重连')
                    : (_saving ? '保存中…' : '保存'),
              ),
            ),
          ],
        ),
        body: SafeArea(
          top: false,
          child: ListView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.fromLTRB(
              QhSpacing.md,
              QhSpacing.sm,
              QhSpacing.md,
              QhSpacing.xl,
            ),
            children: [
              QhSectionCard(
                margin: EdgeInsets.zero,
                children: [
                  Padding(
                    padding: const EdgeInsets.all(QhSpacing.md),
                    child: Semantics(
                      label: '系统提示词',
                      child: TextField(
                        key: const ValueKey('agent-system-prompt'),
                        controller: _prompt,
                        focusNode: _focus,
                        minLines: 6,
                        maxLines: 14,
                        inputFormatters: [
                          TextInputFormatter.withFunction(_limitTemplate),
                        ],
                        decoration: const InputDecoration.collapsed(
                          hintText: '例如，先给结论，再列出下一步。',
                        ),
                        onChanged: (_) => _edited(),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: QhSpacing.sm,
                      vertical: QhSpacing.xxs,
                    ),
                    child: SizedBox(
                      width: double.infinity,
                      child: Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          TextButton.icon(
                            onPressed: _chooseVariable,
                            icon: const Icon(Symbols.data_object_rounded),
                            label: const Text('插入变量'),
                          ),
                          Text(
                            '${_prompt.text.length} / ${AgentPromptTemplate.maxLength}',
                            style: secondary,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              if (_error.isNotEmpty)
                Semantics(liveRegion: true, child: _ErrorBanner(_error)),
              Semantics(
                button: true,
                expanded: _details,
                child: InkWell(
                  borderRadius: BorderRadius.circular(QhRadii.md),
                  onTap: () => setState(() => _details = !_details),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      minHeight: QhControl.minTouch,
                    ),
                    child: Row(
                      children: [
                        const SizedBox(width: QhSpacing.xxs),
                        Flexible(
                          child: Text('你的指令会追加在系统规则之后。', style: secondary),
                        ),
                        Icon(
                          _details
                              ? Symbols.expand_less_rounded
                              : Symbols.expand_more_rounded,
                          size: QhControl.groupArrowSize,
                          color: palette.mutedStrong,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              QhGroupReveal(
                expanded: _details,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: QhSpacing.xxs,
                  ),
                  child: Text(
                    '你可以让助手先给结论。需要你确认的操作，助手仍会先问你。助手只能使用你已开启的工具。例如，开启「获取当前时间」后，助手才能确认今天是几号。',
                    style: secondary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// The runtime limit counts UTF-16 units. Never cut a grapheme or interfere
// with an IME composition before the user commits it.
TextEditingValue _limitTemplate(
  TextEditingValue oldValue,
  TextEditingValue value,
) {
  const limit = AgentPromptTemplate.maxLength;
  if (!value.composing.isCollapsed || value.text.length <= limit) return value;
  final buffer = StringBuffer();
  for (final c in value.text.characters) {
    if (buffer.length + c.length > limit) break;
    buffer.write(c);
  }
  return TextEditingValue(
    text: buffer.toString(),
    selection: TextSelection.collapsed(offset: buffer.length),
  );
}

class _VariableSheet extends StatelessWidget {
  const _VariableSheet();
  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.all(QhSpacing.md),
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '插入变量',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              IconButton(
                tooltip: '关闭',
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Symbols.close_rounded),
              ),
            ],
          ),
          for (final variable in AgentPromptTemplate.variables)
            ListTile(
              key: ValueKey('agent-system-variable-${variable.$1}'),
              contentPadding: EdgeInsets.zero,
              title: Text(variable.$2),
              subtitle: Text('{{${variable.$1}}}  ·  ${variable.$3}'),
              onTap: () => Navigator.pop(context, variable.$1),
            ),
        ],
      ),
    );
  }
}

// Assistant history and tool selection presentation.
// Shares the parent library so private state and callbacks stay private.
// Existing layout, action order and navigation semantics are preserved.
part of 'assistant_page.dart';

class _AgentHistoryPage extends ConsumerWidget {
  const _AgentHistoryPage();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(agentHostControllerProvider);
    final controller = ref.read(agentHostControllerProvider.notifier);
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: () => Navigator.of(context).pop()),
        title: const Text('历史记录'),
      ),
      body: state.conversations.isEmpty
          ? const Center(child: Text('还没有会话记录'))
          : ListView.separated(
              itemCount: state.conversations.length,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (context, index) {
                final conversation = state.conversations[index];
                final current = conversation.id == state.conversationId;
                return ListTile(
                  title: Text(
                    conversation.title.isEmpty ? '新会话' : conversation.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(_relativeTime(conversation.updatedAt)),
                  leading: Icon(
                    current
                        ? Symbols.radio_button_checked_rounded
                        : Symbols.chat_bubble_outline_rounded,
                  ),
                  trailing: QhMenuButton<String>(
                    tooltip: '会话操作',
                    onSelected: (value) async {
                      if (value == 'rename') {
                        await _rename(context, ref, conversation);
                      } else if (value == 'delete') {
                        await _delete(context, ref, conversation);
                      }
                    },
                    itemBuilder: (context) => const [
                      PopupMenuItem(value: 'rename', child: Text('重命名')),
                      PopupMenuItem(value: 'delete', child: Text('删除会话')),
                    ],
                  ),
                  onTap: () async {
                    await controller.openConversation(conversation.id);
                    if (context.mounted) Navigator.of(context).pop();
                  },
                );
              },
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

String _relativeTime(int epochMs) {
  if (epochMs <= 0) return '未知时间';
  final value = DateTime.fromMillisecondsSinceEpoch(epochMs);
  final diff = DateTime.now().difference(value);
  if (diff.inSeconds < 60) return '刚刚';
  if (diff.inMinutes < 60) return '${diff.inMinutes} 分钟前';
  return '${value.year}年${value.month}月${value.day}日';
}

class _AgentToolsPage extends ConsumerStatefulWidget {
  const _AgentToolsPage();

  @override
  ConsumerState<_AgentToolsPage> createState() => _AgentToolsPageState();
}

class _AgentToolsPageState extends ConsumerState<_AgentToolsPage> {
  late Set<String> _enabled;

  @override
  void initState() {
    super.initState();
    _enabled = {...ref.read(agentHostControllerProvider).settings.enabledTools};
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leadingWidth: 76,
        leading: TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        title: const Text('工具管理'),
        actions: [
          TextButton(
            onPressed: () async {
              await ref
                  .read(agentHostControllerProvider.notifier)
                  .saveEnabledTools(_enabled);
              if (context.mounted) Navigator.of(context).pop();
            },
            child: const Text('保存'),
          ),
        ],
      ),
      body: ListView.separated(
        padding: const EdgeInsets.only(bottom: QhSpacing.xl),
        itemCount: AgentToolCatalog.tools.length,
        separatorBuilder: (_, _) => const Divider(height: 1),
        itemBuilder: (context, index) {
          final tool = AgentToolCatalog.tools[index];
          return SwitchListTile(
            title: Text(tool.label),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(tool.description),
                const SizedBox(height: 2),
                Text(
                  tool.write ? '写操作 · 每次执行前确认' : '只读工具',
                  style: Theme.of(context).textTheme.labelSmall,
                ),
              ],
            ),
            value: _enabled.contains(tool.name),
            onChanged: (value) {
              setState(() {
                if (value) {
                  _enabled.add(tool.name);
                } else {
                  _enabled.remove(tool.name);
                }
              });
            },
          );
        },
      ),
    );
  }
}

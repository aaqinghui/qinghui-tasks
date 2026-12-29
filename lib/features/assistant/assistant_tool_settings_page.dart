// Grouped assistant tool switches with explicit read/write and approval copy.
// Part of assistant_settings_pages.dart so the overview and conversation menu
// open the same public page without moving catalog or approval rules.
part of 'assistant_settings_pages.dart';

class AgentToolsPage extends ConsumerStatefulWidget {
  const AgentToolsPage({super.key});

  @override
  ConsumerState<AgentToolsPage> createState() => _AgentToolsPageState();
}

class _AgentToolsPageState extends ConsumerState<AgentToolsPage> {
  late Set<String> _enabled;

  @override
  void initState() {
    super.initState();
    _enabled = {...ref.read(agentHostControllerProvider).settings.enabledTools};
  }

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final groups = _partitionAgentTools(AgentToolCatalog.tools);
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
      body: ListView(
        padding: const EdgeInsets.only(bottom: QhSpacing.xxl),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              QhSpacing.md,
              QhSpacing.xs,
              QhSpacing.md,
              QhSpacing.sm,
            ),
            child: Container(
              padding: const EdgeInsets.all(QhSpacing.sm),
              decoration: BoxDecoration(
                color: palette.primarySoft,
                borderRadius: BorderRadius.circular(QhRadii.lg),
                border: Border.all(color: palette.line),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Symbols.shield_rounded,
                    size: QhSpacing.lg,
                    color: palette.primary,
                  ),
                  const SizedBox(width: QhSpacing.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '写操作每次执行前都会确认',
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '读取工具可直接调用；修改、删除等操作由你确认后才会执行。',
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: palette.mutedStrong),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          for (final group in groups) ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: QhSpacing.md),
              child: QhSectionCard(
                margin: EdgeInsets.zero,
                children: [
                  _ToolGroupHeader(
                    title: group.name,
                    total: group.tools.length,
                    enabled: group.tools
                        .where((tool) => _enabled.contains(tool.name))
                        .length,
                  ),
                  for (final tool in group.tools)
                    ConstrainedBox(
                      constraints: const BoxConstraints(
                        minHeight: QhControl.minTouch,
                      ),
                      child: QhSwitchTile(
                        key: ValueKey('agent-tool-${tool.name}'),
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
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: QhSpacing.sm,
                        ),
                        dense: true,
                        title: Row(
                          children: [
                            _ToolKindBadge(write: tool.write),
                            const SizedBox(width: QhSpacing.xs),
                            Expanded(
                              child: Text(
                                tool.label,
                                style: Theme.of(context).textTheme.titleSmall,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: QhSpacing.sm),
          ],
        ],
      ),
    );
  }
}

class _ToolGroupHeader extends StatelessWidget {
  const _ToolGroupHeader({
    required this.title,
    required this.total,
    required this.enabled,
  });

  final String title;
  final int total;
  final int enabled;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final count = enabled == total
        ? '$total 项 · 全部开启'
        : '$total 项 · $enabled 项开启';
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        QhSpacing.sm,
        QhSpacing.sm,
        QhSpacing.sm,
        QhSpacing.xxs,
      ),
      child: SizedBox(
        width: double.infinity,
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: QhSpacing.xs,
          runSpacing: QhSpacing.xxs,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleSmall),
            Text(
              count,
              style: Theme.of(
                context,
              ).textTheme.labelSmall?.copyWith(color: palette.muted),
            ),
          ],
        ),
      ),
    );
  }
}

class _ToolKindBadge extends StatelessWidget {
  const _ToolKindBadge({required this.write});

  final bool write;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final label = write ? '写' : '读';
    return Semantics(
      label: write ? '写入工具，执行前确认' : '读取工具',
      child: ExcludeSemantics(
        child: Container(
          constraints: const BoxConstraints(
            minWidth: QhSpacing.xl,
            minHeight: QhSpacing.xl,
          ),
          padding: const EdgeInsets.symmetric(
            horizontal: QhSpacing.xxs,
            vertical: 2,
          ),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: write ? palette.amberSoft : palette.greenSoft,
            borderRadius: BorderRadius.circular(QhRadii.sm),
          ),
          child: Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: write ? palette.amber : palette.green,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}

class _AgentToolGroup {
  const _AgentToolGroup(this.name, this.tools);

  final String name;
  final List<AgentToolDefinition> tools;
}

const _agentToolGroups = <(String, Set<String>)>[
  ('查询与读取', {'current_time', 'metadata_list', 'task_list', 'task_get'}),
  (
    '任务操作',
    {
      'task_create',
      'task_update',
      'task_complete',
      'task_move',
      'task_delete',
      'task_restore',
      'task_purge',
      'task_batch_reschedule',
      'task_batch_move',
    },
  ),
  (
    '清单与分类',
    {
      'project_create',
      'project_update',
      'category_create',
      'category_update',
      'category_delete',
    },
  ),
  (
    '标签与筛选器',
    {
      'tag_create',
      'tag_update',
      'tag_delete',
      'filter_create',
      'filter_update',
      'filter_delete',
    },
  ),
  (
    '矩阵规则',
    {
      'matrix_rules_get',
      'matrix_analyze',
      'matrix_explain',
      'matrix_rules_preview',
      'matrix_rules_update',
      'matrix_rules_restore',
    },
  ),
];

List<_AgentToolGroup> _partitionAgentTools(List<AgentToolDefinition> tools) {
  final buckets = <String, List<AgentToolDefinition>>{
    for (final (name, _) in _agentToolGroups) name: [],
    '其他': [],
  };
  for (final tool in tools) {
    var groupName = '其他';
    for (final (name, names) in _agentToolGroups) {
      if (names.contains(tool.name)) {
        groupName = name;
        break;
      }
    }
    buckets[groupName]!.add(tool);
  }
  return [
    for (final entry in buckets.entries)
      if (entry.value.isNotEmpty) _AgentToolGroup(entry.key, entry.value),
  ];
}

// Assistant settings overview and thinking-strength selector.
// Part of assistant_settings_pages.dart so it shares navigation helpers and
// public settings pages without importing the conversation-page library.
part of 'assistant_settings_pages.dart';

const _agentThinkingOptions = <(String, String)>[
  ('off', '关闭'),
  ('minimal', '最小'),
  ('low', '低'),
  ('medium', '中'),
  ('high', '高'),
  ('xhigh', '极高'),
  ('max', '最大'),
];

String _agentThinkingLabel(String value) {
  for (final option in _agentThinkingOptions) {
    if (option.$1 == value) return option.$2;
  }
  return '中';
}

class AgentSettingsOverviewPage extends ConsumerWidget {
  const AgentSettingsOverviewPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(agentHostControllerProvider);
    final palette = QhPalette.of(context);
    AgentProviderProfileConfig? profile;
    for (final item in state.providerProfiles) {
      if (item.id == state.activeProfileId) {
        profile = item;
        break;
      }
    }
    final modelId = state.settings.model.trim();
    final modelName = modelId.isEmpty
        ? '未选择模型'
        : profile?.model(modelId)?.displayName ?? modelId;
    final providerName = state.settings.providerName.trim().isNotEmpty
        ? state.settings.providerName.trim()
        : profile?.name.trim() ?? '';
    final connection = _overviewConnectionStatus(context, state);
    final thinkingLabel = _agentThinkingLabel(state.settings.thinkingLevel);

    Future<void> open(Widget page) {
      return Navigator.of(
        context,
        rootNavigator: true,
      ).push<void>(MaterialPageRoute(builder: (_) => page));
    }

    Future<void> chooseThinking() async {
      final selected = await showModalBottomSheet<String>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        backgroundColor: palette.surface,
        builder: (_) =>
            _ThinkingStrengthSheet(current: state.settings.thinkingLevel),
      );
      if (selected == null) return;
      await ref
          .read(agentHostControllerProvider.notifier)
          .saveThinking(selected);
    }

    return Scaffold(
      appBar: AppBar(
        leading: BackButton(
          onPressed: () => Navigator.of(context, rootNavigator: true).pop(),
        ),
        title: const Text('助手设置'),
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
            child: Card(
              color: palette.primarySoft,
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      QhSpacing.md,
                      QhSpacing.md,
                      QhSpacing.xs,
                      QhSpacing.sm,
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: QhControl.minTouch,
                          height: QhControl.minTouch,
                          decoration: BoxDecoration(
                            color: palette.primary,
                            borderRadius: BorderRadius.circular(QhRadii.icon),
                          ),
                          child: Icon(
                            Symbols.auto_awesome_rounded,
                            color: Theme.of(context).colorScheme.onPrimary,
                          ),
                        ),
                        const SizedBox(width: QhSpacing.sm),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.only(top: QhSpacing.xxs),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  modelName,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.titleMedium
                                      ?.copyWith(
                                        color: palette.ink,
                                        fontWeight: FontWeight.w700,
                                      ),
                                ),
                                const SizedBox(height: 2),
                                Wrap(
                                  spacing: QhSpacing.xxs,
                                  runSpacing: 2,
                                  children: [
                                    if (providerName.isNotEmpty)
                                      Text(
                                        providerName,
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall
                                            ?.copyWith(
                                              color: palette.mutedStrong,
                                            ),
                                      ),
                                    if (providerName.isNotEmpty)
                                      Text(
                                        '·',
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall
                                            ?.copyWith(
                                              color: palette.mutedStrong,
                                            ),
                                      ),
                                    Text(
                                      '当前模型 ·',
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall
                                          ?.copyWith(
                                            color: palette.mutedStrong,
                                          ),
                                    ),
                                    Text(
                                      connection.label,
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelSmall
                                          ?.copyWith(
                                            color: connection.color,
                                            fontWeight: FontWeight.w700,
                                          ),
                                    ),
                                  ],
                                ),
                                if (state.error.trim().isNotEmpty &&
                                    connection.showError)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 2),
                                    child: Text(
                                      state.error,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall
                                          ?.copyWith(color: palette.highRed),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                        TextButton(
                          style: TextButton.styleFrom(
                            minimumSize: const Size(64, QhControl.minTouch),
                            padding: const EdgeInsets.symmetric(
                              horizontal: QhSpacing.xs,
                            ),
                          ),
                          onPressed: () => open(const AgentSettingsPage()),
                          child: Text(
                            state.settings.hasApiKey && modelId.isNotEmpty
                                ? '更换'
                                : '配置',
                          ),
                        ),
                      ],
                    ),
                  ),
                  Divider(height: 1, color: palette.line),
                  ListTile(
                    key: const ValueKey('agent-settings-thinking'),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: QhSpacing.md,
                    ),
                    minTileHeight: QhControl.minTouch,
                    title: Text(
                      '思考强度',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          thinkingLabel,
                          style: Theme.of(context).textTheme.labelLarge
                              ?.copyWith(color: palette.mutedStrong),
                        ),
                        const SizedBox(width: QhSpacing.xxs),
                        Icon(
                          Symbols.chevron_right_rounded,
                          size: 16,
                          color: palette.muted,
                        ),
                      ],
                    ),
                    onTap: chooseThinking,
                  ),
                ],
              ),
            ),
          ),
          _OverviewSectionTitle('模型与连接'),
          QhSectionCard(
            children: [
              _OverviewActionRow(
                icon: Symbols.tune_rounded,
                title: '模型与连接',
                subtitle: 'API Key、接口地址与可用模型',
                onTap: () => open(const AgentSettingsPage()),
              ),
            ],
          ),
          _OverviewSectionTitle('助手能力'),
          QhSectionCard(
            children: [
              _OverviewActionRow(
                icon: Symbols.build_rounded,
                iconColor: palette.amber,
                iconBackground: palette.amberSoft,
                title: '工具管理',
                subtitle: '${state.settings.enabledTools.length} 项已开启',
                onTap: () => open(const AgentToolsPage()),
              ),
              _OverviewActionRow(
                icon: Symbols.edit_note_rounded,
                iconColor: palette.green,
                iconBackground: palette.greenSoft,
                title: '自定义提示词',
                subtitle: '${state.prompts.length} 条快捷提示',
                onTap: () => open(const AgentPromptManagerPage()),
              ),
              _OverviewActionRow(
                icon: Symbols.tune_rounded,
                title: '系统提示词',
                subtitle: state.settings.promptTemplate.trim().isEmpty
                    ? '未自定义'
                    : '已自定义',
                onTap: () => open(const AgentSystemPromptPage()),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _OverviewSectionTitle extends StatelessWidget {
  const _OverviewSectionTitle(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: QhSpacing.md),
      child: QhSettingsSectionTitle(title),
    );
  }
}

class _OverviewActionRow extends StatelessWidget {
  const _OverviewActionRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.iconColor,
    this.iconBackground,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final Color? iconColor;
  final Color? iconBackground;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    return ListTile(
      onTap: onTap,
      contentPadding: const EdgeInsets.symmetric(horizontal: QhSpacing.md),
      horizontalTitleGap: QhSpacing.sm,
      minLeadingWidth: QhControl.settingsIconTile,
      leading: _OverviewIconTile(
        icon: icon,
        color: iconColor ?? palette.mutedStrong,
        background: iconBackground ?? palette.canvas,
      ),
      title: Text(title, style: Theme.of(context).textTheme.titleSmall),
      subtitle: Text(
        subtitle,
        style: Theme.of(
          context,
        ).textTheme.bodySmall?.copyWith(color: palette.muted),
      ),
      trailing: Icon(
        Symbols.chevron_right_rounded,
        size: 16,
        color: palette.mutedStrong,
      ),
    );
  }
}

class _OverviewIconTile extends StatelessWidget {
  const _OverviewIconTile({
    required this.icon,
    required this.color,
    required this.background,
  });

  final IconData icon;
  final Color color;
  final Color background;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: QhControl.settingsIconTile,
      height: QhControl.settingsIconTile,
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(QhRadii.icon),
      ),
      child: Icon(icon, size: 19, color: color),
    );
  }
}

class _ThinkingStrengthSheet extends StatelessWidget {
  const _ThinkingStrengthSheet({required this.current});

  final String current;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * .78,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                QhSpacing.md,
                QhSpacing.sm,
                QhSpacing.md,
                QhSpacing.xs,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '思考强度',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  IconButton(
                    tooltip: '关闭',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Symbols.close_rounded),
                  ),
                ],
              ),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final option in _agentThinkingOptions)
                    ListTile(
                      minTileHeight: QhControl.minTouch,
                      title: Text(option.$2),
                      trailing: option.$1 == current
                          ? Icon(Symbols.check_rounded, color: palette.primary)
                          : null,
                      onTap: () => Navigator.of(context).pop(option.$1),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

({String label, Color color, bool showError}) _overviewConnectionStatus(
  BuildContext context,
  AgentHostState state,
) {
  final palette = QhPalette.of(context);
  final configured =
      state.settings.hasApiKey && state.settings.model.trim().isNotEmpty;
  if (!configured) {
    return (label: '未配置', color: palette.muted, showError: false);
  }
  if (!state.online) {
    return (label: '离线', color: palette.amber, showError: true);
  }
  if (state.error.trim().isNotEmpty) {
    return (label: '连接异常', color: palette.highRed, showError: true);
  }
  if (state.ready && state.agentReady) {
    return (label: '已连接', color: palette.green, showError: false);
  }
  return (label: '正在连接', color: palette.mutedStrong, showError: false);
}

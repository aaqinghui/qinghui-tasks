import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../application/agent_controller.dart';
import '../../application/task_controller.dart';
import '../../design/generated/qh_tokens.dart';
import '../../design/qh_theme.dart';
import '../../domain/models/agent.dart';
import '../../platform/webview_agent_runtime.dart';
import '../tasks/task_editor_sheet.dart';
import 'assistant_markdown.dart';
import 'assistant_settings_pages.dart';

const _thinkingOptions = <(String, String)>[
  ('off', '关闭'),
  ('minimal', '最小'),
  ('low', '低'),
  ('medium', '中'),
  ('high', '高'),
  ('xhigh', '极高'),
  ('max', '最大'),
];

String _thinkingLabel(String value) {
  for (final option in _thinkingOptions) {
    if (option.$1 == value) return option.$2;
  }
  return '中';
}

bool _isDestructiveTool(String name) {
  return const {
    'task_delete',
    'task_purge',
    'category_delete',
    'tag_delete',
    'filter_delete',
  }.contains(name);
}

class AssistantPage extends ConsumerStatefulWidget {
  const AssistantPage({super.key});

  @override
  ConsumerState<AssistantPage> createState() => _AssistantPageState();
}

class _AssistantPageState extends ConsumerState<AssistantPage> {
  final _composerController = TextEditingController();
  final _composerFocusNode = FocusNode();
  final _scrollController = ScrollController();
  final Map<String, String> _draftsByConversation = {};
  String _draft = '';
  int _lastMessageCount = -1;
  String _lastStreamingSignature = '';
  bool _followLatest = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref.read(agentHostControllerProvider.notifier).ensureStarted();
      }
    });
  }

  @override
  void dispose() {
    _composerController.dispose();
    _composerFocusNode.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _saveCurrentDraft() {
    _draftsByConversation[ref
            .read(agentHostControllerProvider)
            .conversationId] =
        _composerController.text;
  }

  void _loadCurrentDraft() {
    final conversationId = ref.read(agentHostControllerProvider).conversationId;
    final draft = _draftsByConversation[conversationId] ?? '';
    _composerController.text = draft;
    _composerController.selection = TextSelection.collapsed(
      offset: draft.length,
    );
    if (mounted) setState(() => _draft = draft);
  }

  void _scrollToLatest({bool force = false}) {
    if ((!_followLatest && !force) || !_scrollController.hasClients) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
      );
    });
  }

  Future<void> _send() async {
    final submitted = _composerController.text;
    final text = submitted.trim();
    if (text.isEmpty || ref.read(agentHostControllerProvider).awaiting) return;
    final controller = ref.read(agentHostControllerProvider.notifier);
    await controller.send(text);
    if (!mounted || _composerController.text != submitted) return;
    if (ref.read(agentHostControllerProvider).awaiting) {
      _draftsByConversation[ref
              .read(agentHostControllerProvider)
              .conversationId] =
          '';
      _composerController.clear();
      setState(() => _draft = '');
      _followLatest = true;
      _scrollToLatest(force: true);
    }
  }

  void _restoreDraft() {
    final draft = ref.read(agentHostControllerProvider).restorableDraft;
    if (draft.isEmpty) return;
    if (_composerController.text.trim().isNotEmpty) {
      ScaffoldMessenger.maybeOf(
        context,
      )?.showSnackBar(const SnackBar(content: Text('当前已有草稿，未覆盖')));
      return;
    }
    _composerController.text = draft;
    _composerController.selection = TextSelection.collapsed(
      offset: draft.length,
    );
    setState(() => _draft = draft);
    ref.read(agentHostControllerProvider.notifier).clearRestorableDraft();
    _composerFocusNode.requestFocus();
  }

  Future<void> _newConversation() async {
    _saveCurrentDraft();
    _followLatest = true;
    await ref.read(agentHostControllerProvider.notifier).newConversation();
    if (!mounted) return;
    _loadCurrentDraft();
  }

  Future<void> _openSettings() async {
    await Navigator.of(
      context,
      rootNavigator: true,
    ).push<void>(MaterialPageRoute(builder: (_) => const AgentSettingsPage()));
  }

  Future<void> _openPrompts() async {
    await Navigator.of(context, rootNavigator: true).push<void>(
      MaterialPageRoute(builder: (_) => const AgentPromptManagerPage()),
    );
  }

  Future<void> _openSystemPrompt() async {
    await Navigator.of(context, rootNavigator: true).push<void>(
      MaterialPageRoute(builder: (_) => const AgentSystemPromptPage()),
    );
  }

  Future<void> _openTools() async {
    await Navigator.of(
      context,
      rootNavigator: true,
    ).push<void>(MaterialPageRoute(builder: (_) => const _AgentToolsPage()));
  }

  Future<void> _openHistory() async {
    _saveCurrentDraft();
    await ref.read(agentHostControllerProvider.notifier).requestHistory();
    if (!mounted) return;
    await Navigator.of(
      context,
      rootNavigator: true,
    ).push<void>(MaterialPageRoute(builder: (_) => const _AgentHistoryPage()));
    if (!mounted) return;
    _loadCurrentDraft();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(agentHostControllerProvider);
    final palette = QhPalette.of(context);
    final approval = state.approval;
    final configured =
        state.settings.hasApiKey && state.settings.model.trim().isNotEmpty;
    final connecting = configured && !state.ready && state.error.isEmpty;
    final canSend =
        configured && state.online && !connecting && _draft.trim().isNotEmpty;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
    final streamingSignature = [
      state.streamingText,
      state.streamingThinking,
      state.streamingToolCalls.length,
      state.streamingMarkdown?.blocks.length ?? 0,
      state.awaiting,
    ].join('\u0000');
    if (state.messages.length != _lastMessageCount ||
        streamingSignature != _lastStreamingSignature) {
      _lastMessageCount = state.messages.length;
      _lastStreamingSignature = streamingSignature;
      _scrollToLatest();
    }
    final hasStreaming =
        state.awaiting ||
        state.streamingText.trim().isNotEmpty ||
        state.streamingThinking.trim().isNotEmpty ||
        state.streamingToolCalls.isNotEmpty ||
        (state.streamingMarkdown?.blocks.isNotEmpty ?? false);
    final pendingApprovalCallId = approval?.callId ?? '';

    return Stack(
      children: [
        Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                QhSpacing.xs,
                QhSpacing.xs,
                QhSpacing.xs,
                QhSpacing.xs,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _ModelMenuButton(
                      providerName: state.settings.providerName,
                      currentModel: state.settings.model,
                      groups: _modelGroups(state),
                      selectedProfileId: state.activeProfileId,
                      onOpenSettings: _openSettings,
                      onSelect: (profileId, modelId) async {
                        final configured = await ref
                            .read(agentHostControllerProvider.notifier)
                            .selectProfileModel(profileId, modelId);
                        if (!configured && mounted) {
                          await _openSettings();
                        }
                      },
                    ),
                  ),
                  if (state.awaiting)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: QhSpacing.xs,
                      ),
                      child: Text(
                        '正在回复',
                        style: Theme.of(context).textTheme.labelMedium
                            ?.copyWith(color: palette.mutedStrong),
                      ),
                    ),
                  IconButton(
                    tooltip: '新会话',
                    onPressed: _newConversation,
                    icon: const Icon(Symbols.add_comment_rounded),
                  ),
                  PopupMenuButton<String>(
                    tooltip: '助手更多操作',
                    onSelected: (value) async {
                      switch (value) {
                        case 'history':
                          await _openHistory();
                        case 'settings':
                          await _openSettings();
                        case 'prompts':
                          await _openPrompts();
                        case 'systemPrompt':
                          await _openSystemPrompt();
                        case 'tools':
                          await _openTools();
                      }
                    },
                    itemBuilder: (context) => const [
                      PopupMenuItem(value: 'history', child: Text('历史记录')),
                      PopupMenuItem(value: 'settings', child: Text('助手设置')),
                      PopupMenuItem(value: 'prompts', child: Text('自定义提示词管理')),
                      PopupMenuItem(
                        value: 'systemPrompt',
                        child: Text('自定义系统提示词'),
                      ),
                      PopupMenuItem(value: 'tools', child: Text('工具管理')),
                    ],
                    icon: const Icon(Symbols.more_vert_rounded),
                  ),
                ],
              ),
            ),
            if (!configured && state.messages.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  QhSpacing.md,
                  QhSpacing.xs,
                  QhSpacing.md,
                  QhSpacing.xs,
                ),
                child: Material(
                  color: palette.primarySoft,
                  borderRadius: BorderRadius.circular(QhRadii.md),
                  child: ListTile(
                    dense: true,
                    leading: Icon(Symbols.key_rounded, color: palette.primary),
                    title: const Text('先配置模型 API Key'),
                    subtitle: const Text('密钥只保存到系统安全存储，不进入会话或备份。'),
                    trailing: TextButton(
                      onPressed: _openSettings,
                      child: const Text('去设置'),
                    ),
                  ),
                ),
              ),
            if (state.showingArchivedSnapshot)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  QhSpacing.md,
                  0,
                  QhSpacing.md,
                  QhSpacing.xs,
                ),
                child: Material(
                  color: palette.amberSoft,
                  borderRadius: BorderRadius.circular(QhRadii.md),
                  child: ListTile(
                    dense: true,
                    leading: Icon(
                      Symbols.history_rounded,
                      color: palette.amber,
                    ),
                    title: const Text('已显示本机保存的会话记录'),
                    subtitle: const Text(
                      '当前运行时上下文不可用；发送新消息会开启新上下文，原记录仍保留在历史中。',
                    ),
                  ),
                ),
              ),
            if (!state.online)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  QhSpacing.md,
                  0,
                  QhSpacing.md,
                  QhSpacing.xs,
                ),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    '网络不可用，恢复连接后可继续。',
                    style: Theme.of(
                      context,
                    ).textTheme.bodySmall?.copyWith(color: palette.amber),
                  ),
                ),
              ),
            Expanded(
              child: state.messages.isEmpty && !hasStreaming
                  ? _EmptyAssistant(
                      configured: configured,
                      connecting: connecting,
                      hasKey: state.settings.hasApiKey,
                      onConfigure: _openSettings,
                      prompts: state.prompts,
                      onPrompt: _fillPrompt,
                    )
                  : Stack(
                      children: [
                        NotificationListener<UserScrollNotification>(
                          onNotification: (notification) {
                            final metrics = notification.metrics;
                            final atBottom =
                                metrics.pixels >= metrics.maxScrollExtent - 48;
                            if (atBottom != _followLatest) {
                              setState(() => _followLatest = atBottom);
                            }
                            return false;
                          },
                          child: ListView.builder(
                            controller: _scrollController,
                            padding: const EdgeInsets.fromLTRB(
                              QhSpacing.md,
                              QhSpacing.xs,
                              QhSpacing.md,
                              QhSpacing.md,
                            ),
                            itemCount:
                                state.messages.length + (hasStreaming ? 1 : 0),
                            itemBuilder: (context, index) {
                              if (index == state.messages.length) {
                                return _StreamingMessage(
                                  text: state.streamingText,
                                  thinking: state.streamingThinking,
                                  toolCalls: state.streamingToolCalls,
                                  markdown: state.streamingMarkdown,
                                  awaiting: state.awaiting,
                                  pendingApprovalCallId: pendingApprovalCallId,
                                );
                              }
                              final message = state.messages[index];
                              return _MessageRow(
                                message: message,
                                markdown: state.markdown[message.id],
                                pendingApprovalCallId: pendingApprovalCallId,
                              );
                            },
                          ),
                        ),
                        if (!_followLatest &&
                            state.messages.isNotEmpty &&
                            _scrollController.hasClients &&
                            _scrollController.position.maxScrollExtent > 0)
                          Positioned(
                            right: QhSpacing.xs,
                            bottom: QhSpacing.sm,
                            child: FloatingActionButton.small(
                              heroTag: 'agent-back-to-latest',
                              tooltip: '回到最新',
                              onPressed: () {
                                setState(() => _followLatest = true);
                                _scrollToLatest(force: true);
                              },
                              child: const Icon(Symbols.arrow_downward_rounded),
                            ),
                          ),
                      ],
                    ),
            ),
            if (state.error.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  QhSpacing.md,
                  0,
                  QhSpacing.md,
                  QhSpacing.xs,
                ),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(QhSpacing.sm),
                  decoration: BoxDecoration(
                    color: palette.redSoft,
                    borderRadius: BorderRadius.circular(QhRadii.md),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Symbols.error_rounded,
                        color: palette.highRed,
                        size: 20,
                      ),
                      const SizedBox(width: QhSpacing.xs),
                      Expanded(
                        child: Text(
                          state.error,
                          maxLines: 4,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: palette.highRed),
                        ),
                      ),
                      if (state.error == '无法读取安全凭据，请重试')
                        TextButton(
                          onPressed: () => ref
                              .read(agentHostControllerProvider.notifier)
                              .retryCredentialSync(),
                          child: const Text('重试'),
                        ),
                      if (configured &&
                          !state.awaiting &&
                          (!state.ready || !state.agentReady) &&
                          state.error != '无法读取安全凭据，请重试')
                        TextButton(
                          onPressed: () => ref
                              .read(agentHostControllerProvider.notifier)
                              .reconnect(),
                          child: const Text('重连'),
                        ),
                      if (state.restorableDraft.isNotEmpty && _draft.isEmpty)
                        TextButton(
                          onPressed: _restoreDraft,
                          child: const Text('取回输入'),
                        ),
                    ],
                  ),
                ),
              ),
            SafeArea(
              top: false,
              bottom: MediaQuery.paddingOf(context).bottom > 0,
              child: Container(
                margin: const EdgeInsets.symmetric(
                  horizontal: QhSpacing.md,
                  vertical: QhSpacing.xxs,
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: QhSpacing.xs,
                  vertical: QhSpacing.xxs,
                ),
                decoration: BoxDecoration(
                  color: palette.surface,
                  border: Border.all(color: palette.line),
                  borderRadius: BorderRadius.circular(QhRadii.xl),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      key: const ValueKey('agent-composer'),
                      controller: _composerController,
                      focusNode: _composerFocusNode,
                      minLines: 1,
                      maxLines:
                          keyboard &&
                              MediaQuery.sizeOf(context).height <
                                  MediaQuery.viewInsetsOf(context).bottom +
                                      QhControl.topBarHeight * 6
                          ? 2
                          : 5,
                      readOnly: !configured,
                      onTap: configured ? null : _openSettings,
                      textInputAction: TextInputAction.send,
                      decoration: InputDecoration(
                        hintText: configured ? '输入任务或问题' : '配置模型后开始',
                        filled: false,
                        isDense: true,
                        contentPadding: const EdgeInsets.all(QhSpacing.xs),
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                      ),
                      onChanged: (value) => setState(() => _draft = value),
                      onSubmitted: (_) {
                        if (!state.awaiting && canSend) _send();
                      },
                    ),
                    Row(
                      children: [
                        Flexible(
                          child: PopupMenuButton<String>(
                            key: const ValueKey('agent-thinking-chip'),
                            tooltip: '思考程度',
                            onSelected: (value) => ref
                                .read(agentHostControllerProvider.notifier)
                                .saveThinking(value),
                            itemBuilder: (context) => [
                              for (final option in _thinkingOptions)
                                PopupMenuItem(
                                  value: option.$1,
                                  child: Row(
                                    children: [
                                      SizedBox(
                                        width: 24,
                                        child:
                                            option.$1 ==
                                                state.settings.thinkingLevel
                                            ? const Icon(
                                                Symbols.check_rounded,
                                                size: 18,
                                              )
                                            : null,
                                      ),
                                      Text(option.$2),
                                    ],
                                  ),
                                ),
                            ],
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(
                                minHeight: QhControl.minTouch,
                              ),
                              child: Align(
                                alignment: Alignment.centerLeft,
                                widthFactor: 1,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: QhSpacing.sm,
                                    vertical: QhSpacing.xxs,
                                  ),
                                  decoration: BoxDecoration(
                                    color: palette.primarySoft,
                                    borderRadius: BorderRadius.circular(
                                      QhRadii.chip,
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Flexible(
                                        child: Text(
                                          '思考·${_thinkingLabel(state.settings.thinkingLevel)}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: Theme.of(context)
                                              .textTheme
                                              .labelMedium
                                              ?.copyWith(color: palette.ink),
                                        ),
                                      ),
                                      Icon(
                                        Symbols.expand_more_rounded,
                                        color: palette.mutedStrong,
                                        size: QhSpacing.lg,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const Spacer(),
                        IconButton.filled(
                          key: const ValueKey('agent-send-stop'),
                          tooltip: state.awaiting ? '停止生成' : '发送',
                          style: IconButton.styleFrom(
                            shape: const CircleBorder(),
                            foregroundColor: Theme.of(
                              context,
                            ).colorScheme.onPrimary,
                            backgroundColor: palette.primary,
                            disabledBackgroundColor: palette.canvas,
                            disabledForegroundColor: palette.mutedStrong,
                          ),
                          onPressed: state.awaiting
                              ? () => ref
                                    .read(agentHostControllerProvider.notifier)
                                    .stop()
                              : canSend
                              ? _send
                              : null,
                          icon: Icon(
                            state.awaiting
                                ? Symbols.stop_rounded
                                : Symbols.arrow_upward_rounded,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        if (approval != null)
          Positioned.fill(
            child: _ApprovalOverlay(
              approval: approval,
              onDecision: (allow) => ref
                  .read(agentHostControllerProvider.notifier)
                  .approve(approval.operationId, allow),
            ),
          ),
      ],
    );
  }

  void _fillPrompt(String prompt) {
    final existing = _composerController.text.trimRight();
    final next = existing.isEmpty ? prompt : '$existing\n$prompt';
    _composerController.text = next;
    _composerController.selection = TextSelection.collapsed(
      offset: next.length,
    );
    setState(() => _draft = next);
    _followLatest = true;
    _composerFocusNode.requestFocus();
  }
}

class _AgentModelOption {
  const _AgentModelOption({
    required this.id,
    required this.name,
    required this.profileId,
  });

  final String id;
  final String name;
  final String profileId;
}

class _AgentModelGroup {
  const _AgentModelGroup({
    required this.profileId,
    required this.providerName,
    required this.models,
  });

  final String profileId;
  final String providerName;
  final List<_AgentModelOption> models;
}

sealed class _ModelMenuAction {
  const _ModelMenuAction();
}

class _SelectModelAction extends _ModelMenuAction {
  const _SelectModelAction(this.profileId, this.modelId);

  final String profileId;
  final String modelId;
}

class _OpenSettingsAction extends _ModelMenuAction {
  const _OpenSettingsAction();
}

List<_AgentModelGroup> _modelGroups(AgentHostState state) {
  return [
    for (final profile in state.providerProfiles)
      if (profile.enabled && profile.models.isNotEmpty)
        _AgentModelGroup(
          profileId: profile.id,
          providerName: profile.name,
          models: [
            for (final model in profile.models)
              _AgentModelOption(
                id: model.id,
                name: model.displayName,
                profileId: profile.id,
              ),
          ],
        ),
  ];
}

class _ModelMenuButton extends StatelessWidget {
  const _ModelMenuButton({
    required this.providerName,
    required this.currentModel,
    required this.groups,
    required this.selectedProfileId,
    required this.onSelect,
    required this.onOpenSettings,
  });

  final String providerName;
  final String currentModel;
  final List<_AgentModelGroup> groups;
  final String selectedProfileId;
  final void Function(String profileId, String modelId) onSelect;
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    return PopupMenuButton<_ModelMenuAction>(
      tooltip: '切换模型',
      onSelected: (action) {
        switch (action) {
          case _OpenSettingsAction():
            onOpenSettings();
          case _SelectModelAction(:final profileId, :final modelId):
            onSelect(profileId, modelId);
        }
      },
      itemBuilder: (context) => [
        if (groups.isEmpty)
          const PopupMenuItem<_ModelMenuAction>(
            enabled: false,
            child: Text('还没有已添加的模型'),
          ),
        for (final group in groups) ...[
          PopupMenuItem<_ModelMenuAction>(
            enabled: false,
            height: 34,
            child: Text(
              group.providerName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(
                context,
              ).textTheme.labelMedium?.copyWith(color: palette.mutedStrong),
            ),
          ),
          for (final model in group.models)
            PopupMenuItem<_ModelMenuAction>(
              value: _SelectModelAction(group.profileId, model.id),
              child: Row(
                children: [
                  SizedBox(
                    width: 24,
                    child:
                        group.profileId == selectedProfileId &&
                            model.id == currentModel
                        ? Icon(
                            Symbols.check_rounded,
                            size: 18,
                            color: palette.primary,
                          )
                        : null,
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          model.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (model.name != model.id)
                          Text(
                            model.id,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: palette.mutedStrong),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
        const PopupMenuDivider(),
        const PopupMenuItem<_ModelMenuAction>(
          value: _OpenSettingsAction(),
          child: Row(
            children: [
              SizedBox(
                width: 24,
                child: Icon(Symbols.settings_rounded, size: 18),
              ),
              Text('助手设置'),
            ],
          ),
        ),
      ],
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: QhSpacing.xs,
          vertical: QhSpacing.xxs,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              providerName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(
                context,
              ).textTheme.labelSmall?.copyWith(color: palette.mutedStrong),
            ),
            Row(
              children: [
                Flexible(
                  child: Text(
                    currentModel.trim().isEmpty ? '未配置模型' : currentModel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                Icon(
                  Symbols.arrow_drop_down_rounded,
                  color: palette.mutedStrong,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class AgentRuntimeSurface extends ConsumerStatefulWidget {
  const AgentRuntimeSurface({super.key});

  @override
  ConsumerState<AgentRuntimeSurface> createState() =>
      _AgentRuntimeSurfaceState();
}

class _AgentRuntimeSurfaceState extends ConsumerState<AgentRuntimeSurface> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref.read(agentHostControllerProvider.notifier).ensureStarted();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(agentHostControllerProvider);
    final transport = ref.read(agentHostControllerProvider.notifier).transport;
    if (!state.started || transport is! WebViewAgentRuntime) {
      return const SizedBox.shrink();
    }
    return SizedBox(
      width: 1,
      height: 1,
      child: ExcludeSemantics(
        child: IgnorePointer(
          child: WebViewWidget(
            key: ObjectKey(transport),
            controller: transport.controller,
          ),
        ),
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
                FilledButton(onPressed: onConfigure, child: const Text('去设置'))
              else if (prompts.isEmpty)
                Text(
                  '还没有自定义提示词',
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: palette.mutedStrong),
                )
              else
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
        if (!didPop) onDecision(false);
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
                  trailing: PopupMenuButton<String>(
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

// Assistant conversation page: host state, messages, tool cards and approvals.
// Rendering is driven by AgentController snapshots; approval actions are
// one-shot and scoped to the active workspace conversation.
import '../../design/main_drawer.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:qinghui_tasks/design/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../application/agent_controller.dart';
import '../../application/matrix_controller.dart';
import '../../application/desktop_controller.dart';
import '../../application/task_controller.dart';
import '../../application/task_action_scope.dart';
import '../../design/generated/qh_tokens.dart';
import '../../design/qh_components.dart';
import '../../design/qh_theme.dart';
import '../../domain/models/agent.dart';
import '../../domain/models/task.dart';
import '../../domain/services/agent_history_sections.dart';
import '../../domain/services/interaction_rules.dart';
import '../../platform/webview_agent_runtime.dart';
import '../tasks/task_editor_sheet.dart';
import '../matrix/matrix_rules_page.dart';
import 'assistant_markdown.dart';
import 'assistant_settings_pages.dart';

part 'assistant_approval.dart';
part 'assistant_cards.dart';
part 'assistant_history_tools.dart';
part 'assistant_model_menu.dart';
part 'assistant_transcript.dart';
part 'assistant_typing_indicator.dart';
part 'assistant_process.dart';
part 'assistant_viewport.dart';

bool _isDestructiveTool(String name) {
  return const {
    'task_delete',
    'task_purge',
    'category_delete',
    'tag_delete',
    'filter_delete',
  }.contains(name);
}

/// The desktop shortcut can read local history before runtime initialization.
final desktopAssistantBootProvider = Provider<bool>((ref) => false);
final desktopDraftReturnProvider = Provider<ValueNotifier<int>>(_pageSignal);
final desktopComposerFocusProvider = Provider<ValueNotifier<int>>(_pageSignal);
ValueNotifier<int> _pageSignal(Ref ref) {
  final value = ValueNotifier(0);
  ref.onDispose(value.dispose);
  return value;
}

final _composerMemory = Provider<Map<String, TextEditingValue>>((ref) {
  ref.watch(desktopControllerProvider.select((s) => s.scope));
  return {};
});

class AssistantPage extends ConsumerStatefulWidget {
  const AssistantPage({
    super.key,
    this.fromDesktop = false,
    this.foreground = true,
    this.openDrawer,
  });
  final bool foreground;
  final VoidCallback? openDrawer;
  final bool fromDesktop;

  @override
  ConsumerState<AssistantPage> createState() => _AssistantPageState();
}

class _AssistantPageState extends ConsumerState<AssistantPage>
    with WidgetsBindingObserver {
  final _composerController = TextEditingController();
  final _composerFocusNode = FocusNode();
  final _scrollController = ScrollController();
  late Map<String, TextEditingValue> _draftsByConversation;
  late final ValueNotifier<int> _pageRequests;
  void _onPageRequest() {
    if (!mounted) return;
    if (!widget.fromDesktop) {
      _loadCurrentDraft();
    } else if (ModalRoute.of(context)?.isCurrent == true) {
      // Re-enter the existing composer without stealing focus from an editor.
      _composerFocusNode.requestFocus();
    }
  }

  bool _waitingToStart = false;
  bool get _lazy =>
      widget.fromDesktop || ref.read(desktopAssistantBootProvider);
  void _rememberInput() {
    if (_conversation != null) {
      _draftsByConversation[_conversation!] = _composerController.value;
    }
  }

  String _draft = '';
  String? _conversation;
  bool _scrollScheduled = false;
  bool _keyboardWasOpen = false;
  bool _compact = false;
  bool _dragging = false;
  final _messageStorage = PageStorageBucket();
  bool _followLatest = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _draftsByConversation = ref.read(_composerMemory);
    _conversation = ref.read(agentHostControllerProvider).conversationId;
    _composerController.value =
        _draftsByConversation[_conversation] ?? TextEditingValue.empty;
    _draft = _composerController.text;
    _composerController.addListener(_rememberInput);
    _pageRequests = ref.read(
      widget.fromDesktop
          ? desktopComposerFocusProvider
          : desktopDraftReturnProvider,
    );
    _pageRequests.addListener(_onPageRequest);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (!_lazy) {
        ref.read(agentHostControllerProvider.notifier).ensureStarted();
      }
      if (widget.fromDesktop) _composerFocusNode.requestFocus();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pageRequests.removeListener(_onPageRequest);
    _composerController.removeListener(_rememberInput);
    _composerController.dispose();
    _composerFocusNode.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _saveCurrentDraft() {
    _draftsByConversation[ref
            .read(agentHostControllerProvider)
            .conversationId] =
        _composerController.value;
  }

  void _loadCurrentDraft() {
    final conversationId = ref.read(agentHostControllerProvider).conversationId;
    _conversation = conversationId;
    _composerController.value =
        _draftsByConversation[conversationId] ?? TextEditingValue.empty;
    if (mounted) setState(() => _draft = _composerController.text);
  }

  @override
  void didChangeMetrics() {
    if (!mounted) return;
    // Scaffold consumes the inset in its body. Read the FlutterView for the
    // visibility edge only, never add another keyboard-sized padding here.
    final view = View.of(context);
    final bottom = view.viewInsets.bottom;
    final compact =
        bottom > 0 &&
        (view.physicalSize.height - bottom) / view.devicePixelRatio <
            QhControl.topBarHeight * 6;
    if (compact != _compact) setState(() => _compact = compact);
    if (_keyboardWasOpen && bottom == 0 && _composerFocusNode.hasFocus) {
      _composerFocusNode.unfocus();
    }
    _keyboardWasOpen = bottom > 0;
  }

  Future<void> _send() async {
    final submitted = _composerController.text;
    final text = submitted.trim();
    if (text.isEmpty || ref.read(agentHostControllerProvider).awaiting) return;
    final controller = ref.read(agentHostControllerProvider.notifier);
    if (_waitingToStart) return;
    if (_lazy) {
      final owner = _draftsByConversation;
      final selected = ref.read(agentHostControllerProvider).conversationId;
      final scope = ref.read(desktopControllerProvider.notifier).scope;
      _waitingToStart = true;
      try {
        await controller.sendFromDesktop(
          text,
          selected,
          () =>
              mounted &&
              identical(owner, _draftsByConversation) &&
              _composerController.text == submitted &&
              scope == ref.read(desktopControllerProvider.notifier).scope,
        );
      } finally {
        _waitingToStart = false;
      }
    } else {
      await controller.send(text);
    }
    if (!mounted || _composerController.text != submitted) return;
    if (ref.read(agentHostControllerProvider).awaiting) {
      _draftsByConversation[ref
              .read(agentHostControllerProvider)
              .conversationId] =
          TextEditingValue.empty;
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

  Future<void> _openModelSettings() async {
    await Navigator.of(
      context,
      rootNavigator: true,
    ).push<void>(MaterialPageRoute(builder: (_) => const AgentSettingsPage()));
  }

  Future<void> _openAssistantSettings() async {
    await Navigator.of(context, rootNavigator: true).push<void>(
      MaterialPageRoute(builder: (_) => const AgentSettingsOverviewPage()),
    );
  }

  Future<void> _openHistory() async {
    _saveCurrentDraft();
    final controller = ref.read(agentHostControllerProvider.notifier);
    if (_lazy) {
      await controller.browseLocalHistory();
    } else {
      await controller.requestHistory();
    }
    if (!mounted) return;
    await Navigator.of(context, rootNavigator: true).push<void>(
      MaterialPageRoute(builder: (_) => _AgentHistoryPage(local: _lazy)),
    );
    if (!mounted) return;
    _loadCurrentDraft();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(matrixSaveProvider, (_, notice) {
      if (notice == null ||
          !mounted ||
          ModalRoute.of(context)?.isCurrent != true ||
          !TickerMode.valuesOf(context).enabled) {
        return;
      }
      showMatrixFeedback(context, ref, notice);
    });
    final state = ref.watch(agentHostControllerProvider);
    final palette = QhPalette.of(context);
    final approval = state.approval;
    final configured =
        state.settings.hasApiKey && state.settings.model.trim().isNotEmpty;
    final memory = ref.watch(_composerMemory);
    if (!identical(memory, _draftsByConversation)) {
      _draftsByConversation = memory;
      _composerController.clear();
      _draft = '';
    }
    final deferred = _lazy && !state.started;
    final connecting =
        !deferred && configured && !state.ready && state.error.isEmpty;
    final canSend =
        configured &&
        state.online &&
        _draft.trim().isNotEmpty &&
        (_lazy ||
            ref.read(agentHostControllerProvider.notifier).canSubmitMessage);
    if (_conversation != state.conversationId) {
      _conversation = state.conversationId;
      _followLatest = true;
      _dragging = false;
      _scrollToLatest();
    }
    final hasStreaming =
        state.awaiting ||
        state.streamingText.trim().isNotEmpty ||
        state.streamingThinking.trim().isNotEmpty ||
        state.streamingToolCalls.isNotEmpty ||
        (state.streamingMarkdown?.blocks.isNotEmpty ?? false);
    final pendingApprovalCallId = approval?.callId ?? '';
    final displayMessages = <AgentChatMessage>[
      ...state.archivedPrefix,
      ...state.messages,
    ];
    final showContextResetNotice = state.contextResetNotice;
    final hasTranscript = displayMessages.isNotEmpty || showContextResetNotice;
    final transcriptItemCount =
        displayMessages.length +
        (showContextResetNotice ? 1 : 0) +
        (hasStreaming ? 1 : 0);
    final streamingMessage = AgentChatMessage(
      id: 'streaming',
      user: false,
      text: state.streamingText,
      thinking: state.streamingThinking,
      toolCalls: state.streamingToolCalls,
    );
    final turnStart =
        state.archivedPrefix.length +
        state.messages.lastIndexWhere((message) => message.user) +
        1;
    final cardsByRow = _replyCards([
      ...displayMessages,
      if (hasStreaming) streamingMessage,
    ], archiveLength: state.archivedPrefix.length);
    final turnCalls = [
      for (final message in displayMessages.skip(turnStart))
        ...message.toolCalls,
      if (hasStreaming) ...streamingMessage.toolCalls,
    ];

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: _composerFocusNode.unfocus,
      child: Stack(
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
                    _ModelMenuButton(
                      currentModel: state.settings.model,
                      groups: _modelGroups(state),
                      selectedProfileId: state.activeProfileId,
                      onOpenSettings: _openModelSettings,
                      onSelect: (profileId, modelId) async {
                        final configured = await ref
                            .read(agentHostControllerProvider.notifier)
                            .selectProfileModel(profileId, modelId);
                        if (!configured && mounted) {
                          await _openModelSettings();
                        }
                      },
                    ),
                    const Spacer(),
                    IconButton(
                      tooltip: '新会话',
                      onPressed: _newConversation,
                      icon: const Icon(Symbols.add_comment_rounded),
                    ),
                    QhMenuButton<String>(
                      tooltip: '助手更多操作',
                      position: PopupMenuPosition.under,
                      onSelected: (value) async {
                        switch (value) {
                          case 'drawer':
                            _composerFocusNode.unfocus();
                            widget.openDrawer?.call();
                          case 'history':
                            await _openHistory();
                          case 'settings':
                            await _openAssistantSettings();
                        }
                      },
                      itemBuilder: (context) => [
                        if (widget.openDrawer != null)
                          const PopupMenuItem<String>(
                            value: 'drawer',
                            child: Row(
                              children: [
                                Icon(Symbols.menu_rounded, size: QhSpacing.lg),
                                SizedBox(width: QhSpacing.sm),
                                Flexible(child: Text('打开清单导航')),
                              ],
                            ),
                          ),
                        for (final (value, label, icon) in const [
                          ('history', '历史记录', Symbols.history_rounded),
                          ('settings', '助手设置', Symbols.settings_rounded),
                        ])
                          PopupMenuItem<String>(
                            value: value,
                            enabled: value != 'history' || configured,
                            child: Row(
                              children: [
                                Icon(icon, size: QhSpacing.lg),
                                const SizedBox(width: QhSpacing.sm),
                                Flexible(child: Text(label)),
                              ],
                            ),
                          ),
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
                      leading: Icon(
                        Symbols.key_rounded,
                        color: palette.primary,
                      ),
                      title: const Text('先配置模型 API Key'),
                      subtitle: const Text('密钥只保存到系统安全存储，不进入会话或备份。'),
                      trailing: TextButton(
                        onPressed: _openModelSettings,
                        child: const Text('去设置'),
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
                child: !hasTranscript && !hasStreaming
                    ? _EmptyAssistant(
                        configured: configured,
                        connecting: connecting,
                        hasKey: state.settings.hasApiKey,
                        onConfigure: _openModelSettings,
                        prompts: state.prompts,
                        onPrompt: _fillPrompt,
                      )
                    : Stack(
                        children: [
                          PageStorage(
                            bucket: _messageStorage,
                            child: KeyedSubtree(
                              key: PageStorageKey(state.conversationId),
                              child: NotificationListener<UserScrollNotification>(
                                onNotification: (notification) {
                                  if (notification.depth != 0) return false;
                                  _dragging =
                                      notification.direction !=
                                      ScrollDirection.idle;
                                  if (!_dragging) {
                                    final next =
                                        QhInteractionRules.agentFollowLatest(
                                          _followLatest,
                                          true,
                                          notification.metrics.extentAfter,
                                        );
                                    if (next != _followLatest && mounted) {
                                      setState(() => _followLatest = next);
                                    }
                                  }
                                  return false;
                                },
                                child: ListView.builder(
                                  controller: _scrollController,
                                  physics: _AssistantScrollPhysics(
                                    () => _followLatest && !_dragging,
                                  ),
                                  padding: const EdgeInsets.fromLTRB(
                                    QhSpacing.md,
                                    QhSpacing.xs,
                                    QhSpacing.md,
                                    QhSpacing.md,
                                  ),
                                  itemCount: transcriptItemCount,
                                  itemBuilder: (context, index) {
                                    if (showContextResetNotice &&
                                        index == state.archivedPrefix.length) {
                                      return const _ContextResetNotice();
                                    }
                                    final messageIndex =
                                        showContextResetNotice &&
                                            index > state.archivedPrefix.length
                                        ? index - 1
                                        : index;
                                    if (messageIndex >=
                                        displayMessages.length) {
                                      final anchor = displayMessages.isEmpty
                                          ? 'first'
                                          : 'after/${displayMessages.last.id}';
                                      return _AssistantReply(
                                        key: ValueKey(
                                          'streaming-${state.conversationId}',
                                        ),
                                        anchor: anchor,
                                        live: true,
                                        message: streamingMessage,
                                        markdown: state.streamingMarkdown,
                                        awaiting: state.awaiting,
                                        pendingApprovalCallId:
                                            pendingApprovalCallId,
                                        cardLookup: cardsByRow.last,
                                        progressCalls: turnCalls,
                                      );
                                    }
                                    // The preceding committed message survives the live-to-final
                                    // transition even when the runtime caps history at 100.
                                    final anchor = messageIndex == 0
                                        ? 'first'
                                        : 'after/${displayMessages[messageIndex - 1].id}';
                                    final message =
                                        displayMessages[messageIndex];
                                    return _MessageRow(
                                      key: ValueKey('message-${message.id}'),
                                      anchor: anchor,
                                      message: message,
                                      markdown: state.markdown[message.id],
                                      // A stored call can still say "running" after interruption.
                                      // Only the active turn can own progress or approval.
                                      awaiting:
                                          state.awaiting &&
                                          messageIndex >= turnStart,
                                      pendingApprovalCallId:
                                          messageIndex >= turnStart
                                          ? pendingApprovalCallId
                                          : '',
                                      cardLookup: cardsByRow[messageIndex],
                                    );
                                  },
                                ),
                              ),
                            ),
                          ),
                          if (!_followLatest &&
                              displayMessages.isNotEmpty &&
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
                                child: const Icon(
                                  Symbols.arrow_downward_rounded,
                                ),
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
                            !deferred &&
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
              DrawerShield(
                child: SafeArea(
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
                          maxLines: _compact ? 2 : 5,
                          readOnly: !configured,
                          onTap: configured ? null : _openModelSettings,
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
                          onChanged: (value) {
                            // Rebuild the transcript only when command availability changes.
                            final refresh =
                                value.trim().isEmpty != _draft.trim().isEmpty ||
                                value.isEmpty != _draft.isEmpty;
                            _draft = value;
                            if (refresh) setState(() {});
                          },
                          onSubmitted: (_) {
                            if (!state.awaiting && canSend) _send();
                          },
                        ),
                        Align(
                          alignment: Alignment.centerRight,
                          child: _ComposerAction(
                            busy: state.awaiting,
                            onPressed: state.awaiting
                                ? () => ref
                                      .read(
                                        agentHostControllerProvider.notifier,
                                      )
                                      .stop()
                                : canSend
                                ? _send
                                : null,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (approval != null && widget.foreground)
            Positioned.fill(
              child: _ApprovalOverlay(
                approval: approval,
                onDecision: (allow) => ref
                    .read(agentHostControllerProvider.notifier)
                    .approve(approval.operationId, allow),
              ),
            ),
        ],
      ),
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
      if (mounted && !ref.read(desktopAssistantBootProvider)) {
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

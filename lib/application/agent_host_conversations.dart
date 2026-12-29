// Conversation start, send, stop and history commands.
// The host retains workspace ownership, credentials and lifecycle.
// Public commands still dispatch through AgentHostController.
part of 'agent_controller.dart';

extension _AgentHostConversations on AgentHostController {
  Future<void> _implSend(
    String text, {
    String? expectedId,
    bool Function()? stillCurrent,
  }) async {
    final content = text.trim();
    if (content.isEmpty || _hostState.awaiting) return;
    final workspace = _workspaceKey;
    await ensureStarted();
    if (!_hostRef.mounted ||
        workspace != _workspaceKey ||
        _hostState.awaiting) {
      return;
    }
    if (expectedId != null &&
        (stillCurrent?.call() != true ||
            expectedId != _hostState.conversationId ||
            expectedId != _runtimeConversationId ||
            _hostState.showingArchivedSnapshot)) {
      return;
    }
    if (!_hostState.online) {
      _hostState = _hostState.copyWith(error: '网络不可用，恢复连接后可继续。');
      return;
    }
    if (!_hostState.settings.hasApiKey) {
      _hostState = _hostState.copyWith(error: '请先在助手设置中配置 API Key');
      return;
    }
    if (_hostState.settings.model.trim().isEmpty) {
      _hostState = _hostState.copyWith(error: '请先在助手设置中配置模型');
      return;
    }
    if (!_hostState.ready) {
      _hostState = _hostState.copyWith(error: '助手运行时尚未就绪，请重试');
      return;
    }
    if (_openingConversationId != null) {
      _hostState = _hostState.copyWith(error: '正在切换助手会话，请稍候再发送');
      return;
    }
    if (_hostState.showingArchivedSnapshot &&
        (_runtimeConversationId.isEmpty ||
            _runtimeConversationId == _hostState.conversationId)) {
      _hostState = _hostState.copyWith(error: '正在恢复助手会话，请稍候再发送');
      return;
    }
    if (_awaitingFreshConversation) {
      _hostState = _hostState.copyWith(error: '正在准备新会话，请稍候再发送');
      return;
    }
    if (_hostState.conversationId.isNotEmpty && !_hostState.agentReady) {
      _hostState = _hostState.copyWith(error: '助手会话尚未就绪，请稍候再发送');
      return;
    }
    final requestId =
        'req-${DateTime.now().microsecondsSinceEpoch}-${++_requestSequence}';
    _activeRequestId = requestId;
    _lastSentText = content;
    final switchingArchivedContext = _hostState.showingArchivedSnapshot;
    final archivedPrefix = switchingArchivedContext
        ? _hostState.messages
        : const <AgentChatMessage>[];
    final baseMessages = switchingArchivedContext
        ? archivedPrefix
        : _hostState.messages;
    final previousShowingArchived = _hostState.showingArchivedSnapshot;
    final previousConversationId = _hostState.conversationId;
    final previousMessages = _hostState.messages;
    final previousArchivedPrefix = _hostState.archivedPrefix;
    final previousContextResetNotice = _hostState.contextResetNotice;
    _stopRequested = false;
    _forkedFromArchive = false;
    _hostState = _hostState.copyWith(
      awaiting: true,
      error: '',
      messages: [
        ...baseMessages,
        AgentChatMessage(id: 'local-$requestId', user: true, text: content),
      ],
      streamingText: '',
      streamingThinking: '',
      streamingToolCalls: const [],
      streamingMarkdown: null,
      status: 'submitted',
      approval: null,
      restorableDraft: '',
      conversationId: _hostState.showingArchivedSnapshot
          ? _runtimeConversationId
          : _hostState.conversationId,
      showingArchivedSnapshot: false,
      archivedPrefix: const [],
      contextResetNotice: false,
    );
    _readToolCache.clear();
    final generation = _generation;
    final targetConversationId = _hostState.conversationId;
    try {
      final transport = _transport;
      if (transport == null) throw StateError('助手未启动');
      if (expectedId != null && transport is WebViewAgentRuntime) {
        await transport.sendBoundPrompt(content, requestId, expectedId);
      } else {
        await transport.sendPrompt(content, requestId);
      }
    } catch (_) {
      if (!_hostRef.mounted ||
          generation != _generation ||
          _activeRequestId != requestId ||
          !_hostState.awaiting) {
        return;
      }
      _activeRequestId = '';
      _lastSentText = '';
      _hostState = _hostState.copyWith(
        awaiting: false,
        ready: false,
        agentReady: false,
        status: 'failed',
        messages: previousMessages,
        conversationId: previousConversationId,
        showingArchivedSnapshot: previousShowingArchived,
        archivedPrefix: previousArchivedPrefix,
        contextResetNotice: previousContextResetNotice,
        error: '助手连接中断，请重新连接后发送',
        restorableDraft: content,
      );
      return;
    }
    final stillCurrentConversation =
        generation == _generation &&
        _hostState.conversationId == targetConversationId;
    final requestNotReplaced =
        _activeRequestId.isEmpty || _activeRequestId == requestId;
    if (switchingArchivedContext &&
        stillCurrentConversation &&
        requestNotReplaced) {
      final prefixLength = archivedPrefix.length;
      final messages = _hostState.messages;
      final hasPendingTail =
          messages.length == prefixLength + 1 &&
          messages.last.id == 'local-$requestId';
      _hostState = _hostState.copyWith(
        messages: hasPendingTail ? messages.sublist(prefixLength) : messages,
        archivedPrefix: archivedPrefix,
        contextResetNotice: true,
      );
    }
  }

  Future<void> _implStop() async {
    _stopRequested = true;
    _lastSentText = '';
    _hostState = _hostState.copyWith(
      awaiting: false,
      status: 'stopped',
      approval: null,
      restorableDraft: '',
    );
    await _transport?.stop();
  }

  Future<void> _implNewConversation() async {
    await ensureStarted();
    final previousConversationId = _hostState.conversationId.isNotEmpty
        ? _hostState.conversationId
        : _runtimeConversationId;
    _activeRequestId = '';
    _lastSentText = '';
    _stopRequested = false;
    _forkedFromArchive = false;
    _awaitingFreshConversation = true;
    _replacedConversationId = previousConversationId;
    _openingConversationId = null;
    _runtimeConversationId = '';
    _clearAgentCards();
    _hostState = _hostState.copyWith(
      awaiting: false,
      approval: null,
      messages: const [],
      streamingText: '',
      streamingThinking: '',
      streamingToolCalls: const [],
      streamingMarkdown: null,
      markdown: const {},
      status: 'idle',
      conversationId: '',
      showingArchivedSnapshot: false,
      archivedPrefix: const [],
      contextResetNotice: false,
      error: '',
      restorableDraft: '',
    );
    try {
      await _transport?.newConversation();
    } catch (_) {
      if (!_hostRef.mounted) return;
      _awaitingFreshConversation = false;
      _replacedConversationId = '';
      _hostState = _hostState.copyWith(error: '无法创建新会话，请重试');
    }
  }

  Future<void> _implRequestHistory() async {
    await ensureStarted();
    await _transport?.requestHistory();
    if (!_hostRef.mounted) return;
    _hostState = _hostState.copyWith(
      conversations: _repository.listAgentConversations(_workspaceKey),
    );
  }

  Future<void> _implOpenConversation(String id) async {
    if (id.isEmpty) return;
    await ensureStarted();
    if (id == _hostState.conversationId &&
        !_hostState.showingArchivedSnapshot &&
        _hostState.agentReady) {
      return;
    }
    _activeRequestId = '';
    _lastSentText = '';
    _stopRequested = false;
    _forkedFromArchive = false;
    _awaitingFreshConversation = false;
    _replacedConversationId = '';
    _executor.matrix.clear();
    _openingConversationId = id;
    _runtimeConversationId = '';
    final archived = _loadStoredConversation(id);
    _restoreAgentCards(id, archived?.messages ?? const <AgentChatMessage>[]);
    _hostState = _hostState.copyWith(
      awaiting: false,
      agentReady: false,
      approval: null,
      conversationId: id,
      messages: archived?.messages ?? const [],
      streamingText: '',
      streamingThinking: '',
      streamingToolCalls: const [],
      streamingMarkdown: null,
      markdown: const {},
      status: 'idle',
      showingArchivedSnapshot: archived != null,
      archivedPrefix: const [],
      contextResetNotice: false,
      error: '',
      restorableDraft: '',
    );
    await _transport?.openConversation(id);
  }

  Future<void> _implRenameConversation(String id, String title) async {
    await ensureStarted();
    try {
      _repository.renameAgentConversation(
        id: id,
        workspaceKey: _workspaceKey,
        title: title,
      );
    } on TaskValidationException catch (error) {
      if (_hostRef.mounted) {
        _hostState = _hostState.copyWith(error: error.message);
      }
      return;
    }
    await _transport?.renameConversation(id, title);
    if (!_hostRef.mounted) return;
    _hostState = _hostState.copyWith(
      conversations: _repository.listAgentConversations(_workspaceKey),
      error: '',
    );
  }

  Future<void> _implDeleteConversation(String id) async {
    await ensureStarted();
    try {
      _repository.deleteAgentConversation(id: id, workspaceKey: _workspaceKey);
    } on TaskValidationException catch (error) {
      if (_hostRef.mounted) {
        _hostState = _hostState.copyWith(error: error.message);
      }
      return;
    }
    _suppressedConversationIds.add(id);
    final deletingCurrent = id == _hostState.conversationId;
    if (deletingCurrent) {
      _activeRequestId = '';
      _lastSentText = '';
      _stopRequested = false;
      _forkedFromArchive = false;
      _awaitingFreshConversation = true;
      _replacedConversationId = id;
      _openingConversationId = null;
      _runtimeConversationId = '';
      _clearAgentCards();
    }
    _hostState = _hostState.copyWith(
      conversations: _repository.listAgentConversations(_workspaceKey),
      messages: deletingCurrent ? const [] : _hostState.messages,
      conversationId: deletingCurrent ? '' : _hostState.conversationId,
      streamingText: deletingCurrent ? '' : _hostState.streamingText,
      streamingThinking: deletingCurrent ? '' : _hostState.streamingThinking,
      streamingToolCalls: deletingCurrent
          ? const []
          : _hostState.streamingToolCalls,
      streamingMarkdown: deletingCurrent ? null : _hostState.streamingMarkdown,
      markdown: deletingCurrent ? const {} : _hostState.markdown,
      showingArchivedSnapshot: deletingCurrent
          ? false
          : _hostState.showingArchivedSnapshot,
      archivedPrefix: deletingCurrent ? const [] : _hostState.archivedPrefix,
      contextResetNotice: deletingCurrent
          ? false
          : _hostState.contextResetNotice,
      approval: deletingCurrent ? null : _hostState.approval,
      error: '',
    );
    await _transport?.deleteConversation(id);
  }

  Future<void> _implApprove(String operationId, bool allow) async {
    if (_hostState.approval?.operationId != operationId) return;
    if (operationId.startsWith('card:') &&
        _hostState.approval!.name.startsWith('matrix_')) {
      final name = _hostState.approval!.name;
      _hostState = _hostState.copyWith(approval: null);
      try {
        final result = _executor.matrix.confirmCard(operationId, name, allow);
        if (result != null) {
          _hostRef.invalidate(matrixStateProvider);
          _hostState = _hostState.copyWith(status: 'idle');
        }
      } on AgentToolException catch (e) {
        _hostState = _hostState.copyWith(error: e.message);
      } on Exception {
        _hostState = _hostState.copyWith(error: '矩阵方案未能保存，请重新试算');
      }
      return;
    }
    if (!_approvalMatchesCurrentConversation(operationId)) {
      _hostState = _hostState.copyWith(approval: null);
      return;
    }
    _hostState = _hostState.copyWith(approval: null);
    await _transport?.approve(operationId, allow);
  }

  void _implClearRestorableDraft() {
    if (!_hostRef.mounted || _hostState.restorableDraft.isEmpty) return;
    _hostState = _hostState.copyWith(restorableDraft: '');
  }
}

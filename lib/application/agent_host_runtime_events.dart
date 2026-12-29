// Runtime events, snapshots, archived conversations and error handling.
// The host retains workspace ownership, credentials and lifecycle.
// Public commands still dispatch through AgentHostController.
part of 'agent_controller.dart';

extension _AgentHostRuntimeEvents on AgentHostController {
  void _handleEvent(Map<String, dynamic> event) {
    if (!_hostRef.mounted || _desktopIntercept(event)) return;
    final type = event['type'] as String? ?? '';
    switch (type) {
      case 'ready':
        _hostState = _hostState.copyWith(ready: true);
      case 'agentConnectivity':
        _hostState = _hostState.copyWith(online: event['online'] == true);
      case 'agentTaskChanged':
        _hostRef.read(taskControllerProvider.notifier).refresh();
        _hostRef.read(organizerControllerProvider.notifier).refresh();
      case 'agentReady':
        final conversationId = event['conversationId'] as String? ?? '';
        if (conversationId.isNotEmpty) {
          if (_awaitingFreshConversation) {
            _awaitingFreshConversation = false;
            _replacedConversationId = '';
            _openingConversationId = conversationId;
          }
          _runtimeConversationId = conversationId;
        }
        final nextConversationId =
            _hostState.showingArchivedSnapshot || conversationId.isEmpty
            ? _hostState.conversationId
            : conversationId;
        final conversationChanged =
            nextConversationId.isNotEmpty &&
            nextConversationId != _hostState.conversationId;
        _hostState = _hostState.copyWith(
          agentReady: true,
          ready: true,
          awaiting: _hostState.awaiting && _activeRequestId.isNotEmpty,
          conversationId: nextConversationId,
          archivedPrefix: conversationChanged
              ? const []
              : _hostState.archivedPrefix,
          contextResetNotice: conversationChanged
              ? false
              : _hostState.contextResetNotice,
        );
      case 'agentSnapshot':
        _handleSnapshot(event);
      case 'agentRun':
        final requestId = event['requestId'] as String? ?? '';
        final eventConversationId = event['conversationId'] as String? ?? '';
        if (eventConversationId.isNotEmpty &&
            _openingConversationId != null &&
            eventConversationId != _openingConversationId) {
          return;
        }
        if (eventConversationId.isNotEmpty &&
            _hostState.conversationId.isNotEmpty &&
            !_hostState.showingArchivedSnapshot &&
            eventConversationId != _hostState.conversationId) {
          return;
        }
        final phase = event['phase'] as String? ?? '';
        final terminal = const {'settled', 'stopped', 'failed'}.contains(phase);
        if (requestId.isNotEmpty) {
          if (phase == 'submitted') {
            if (_activeRequestId.isEmpty) _activeRequestId = requestId;
            if (requestId != _activeRequestId) return;
          } else if (requestId != _activeRequestId) {
            return;
          }
        }
        if (phase == 'submitted') {
          _stopRequested = false;
        } else if (terminal) {
          if (requestId.isNotEmpty) _activeRequestId = '';
          _stopRequested = false;
        }
        var nextRestorable = _hostState.restorableDraft;
        if (terminal) {
          nextRestorable = phase == 'failed'
              ? (_lastSentText.isNotEmpty
                    ? _lastSentText
                    : _hostState.restorableDraft)
              : '';
          _lastSentText = '';
        }
        _hostState = _hostState.copyWith(
          awaiting: switch (phase) {
            'submitted' => true,
            'settled' || 'stopped' || 'failed' => false,
            _ => _hostState.awaiting,
          },
          status: switch (phase) {
            'submitted' => 'submitted',
            'settled' => 'idle',
            'stopped' => 'stopped',
            'failed' => 'failed',
            _ => _hostState.status,
          },
          approval: terminal ? null : _hostState.approval,
          restorableDraft: nextRestorable,
        );
      case 'agentApproval':
        var approval = AgentApprovalRequest.fromEvent(event);
        if (approval != null && approval.name.startsWith('matrix_')) {
          try {
            if (_hostState.approval != null ||
                !_approvalMatchesCurrentConversation(approval.operationId)) {
              throw const AgentToolException('STALE_PREVIEW', '矩阵试算已过期');
            }
            approval = _executor.matrix.approval(
              approval.operationId,
              approval.name,
              Map<String, dynamic>.from(event['arguments'] as Map),
            );
          } on Object {
            unawaited(
              _transport?.approve(event['operationId'] as String, false),
            );
            return;
          }
        }
        if (approval != null &&
            _approvalMatchesCurrentConversation(approval.operationId)) {
          _hostState = _hostState.copyWith(approval: approval);
        }
      case 'agentApprovalResolved':
        final id = event['operationId'] as String? ?? '';
        _executor.matrix.release(id, event['approved'] == true);
        if (_hostState.approval?.operationId == id) {
          _hostState = _hostState.copyWith(approval: null);
        }
      case 'agentHistory':
        _hostState = _hostState.copyWith(
          conversations: _repository.listAgentConversations(_workspaceKey),
        );
      case 'agentModels':
        _modelsTimeout?.cancel();
        _hostState = _hostState.copyWith(
          models: Map<String, dynamic>.from(event),
          modelsLoading: false,
          modelsError: '',
        );
      case 'agentMarkdown':
        _handleMarkdown(event);
      case 'agentConfigMissing':
        _awaitingFreshConversation = false;
        _replacedConversationId = '';
        _hostState = _hostState.copyWith(
          agentReady: false,
          awaiting: false,
          error: '请先在助手设置中配置模型和 API Key',
        );
      case 'agentError':
        _handleAgentError(event);
      case 'error':
        _awaitingFreshConversation = false;
        _replacedConversationId = '';
        _hostState = _hostState.copyWith(
          ready: false,
          agentReady: false,
          awaiting: false,
          error: event['error'] as String? ?? '助手运行时错误',
        );
    }
  }

  void _handleAgentError(Map<String, dynamic> event) {
    final code = event['code'] as String? ?? '';
    final message = event['message'] as String? ?? '助手暂时不可用';
    if (code == 'MODELS_FAILED') {
      _modelsTimeout?.cancel();
      _hostState = _hostState.copyWith(
        modelsLoading: false,
        modelsError: message,
      );
      return;
    }
    if (const {
      'CONVERSATION_OPEN_FAILED',
      'CONVERSATION_NOT_FOUND',
    }.contains(code)) {
      final opening = _openingConversationId;
      _openingConversationId = null;
      if (opening != null) {
        final archived = _loadStoredConversation(opening);
        if (archived != null) {
          _hostState = _hostState.copyWith(
            awaiting: false,
            approval: null,
            error: '',
            status: 'idle',
          );
          _applyArchived(archived);
          _awaitingFreshConversation = true;
          _replacedConversationId = opening;
          unawaited(_transport?.newConversation());
          return;
        }
      }
    }
    _awaitingFreshConversation = false;
    _replacedConversationId = '';
    _stopRequested = false;
    final failedDraft = _lastSentText;
    _lastSentText = '';
    _hostState = _hostState.copyWith(
      awaiting: false,
      status: 'failed',
      approval: null,
      error: message,
      restorableDraft: failedDraft.isNotEmpty
          ? failedDraft
          : _hostState.restorableDraft,
    );
  }

  void _handleMarkdown(Map<String, dynamic> event) {
    final reset = event['reset'] == true;
    final next = reset
        ? <String, AgentMarkdownDocument>{}
        : Map<String, AgentMarkdownDocument>.from(_hostState.markdown);
    final messages = event['messages'];
    if (messages is List) {
      for (final value in messages.whereType<Map>()) {
        final document = AgentMarkdownDocument.fromJson(value);
        if (document != null && document.id.isNotEmpty) {
          next[document.id] = document;
        }
      }
    }
    final streaming = AgentMarkdownDocument.fromJson(
      event['streaming'],
      fallbackId: 'streaming',
    );
    _hostState = _hostState.copyWith(
      markdown: next,
      streamingMarkdown: streaming,
      agentReady: true,
    );
  }

  void _handleSnapshot(Map<String, dynamic> event) {
    final runtimeConversationId = event['conversationId'] as String? ?? '';
    if (runtimeConversationId.isNotEmpty &&
        _suppressedConversationIds.contains(runtimeConversationId)) {
      _hostState = _hostState.copyWith(ready: true, agentReady: true);
      return;
    }
    if (runtimeConversationId.isNotEmpty) {
      final stored = _repository.findAgentConversation(
        runtimeConversationId,
        workspaceKey: _workspaceKey,
        includeDeleted: true,
      );
      if (stored?.deleted == true) {
        _suppressedConversationIds.add(runtimeConversationId);
        if (_forkedDeletedConversationIds.add(runtimeConversationId)) {
          _awaitingFreshConversation = true;
          _replacedConversationId = runtimeConversationId;
          unawaited(_transport?.newConversation());
          _hostState = _hostState.copyWith(
            ready: true,
            agentReady: true,
            awaiting: false,
            approval: null,
            conversations: _repository.listAgentConversations(_workspaceKey),
          );
        } else {
          _hostState = _hostState.copyWith(
            ready: true,
            agentReady: true,
            conversations: _repository.listAgentConversations(_workspaceKey),
          );
        }
        return;
      }
    }
    if (_awaitingFreshConversation) {
      if (runtimeConversationId.isEmpty ||
          runtimeConversationId == _replacedConversationId) {
        return;
      }
      _awaitingFreshConversation = false;
      _replacedConversationId = '';
      _openingConversationId = null;
    }
    final intendedConversationId =
        _openingConversationId ??
        (_hostState.showingArchivedSnapshot ? '' : _hostState.conversationId);
    if (intendedConversationId.isNotEmpty &&
        runtimeConversationId.isNotEmpty &&
        runtimeConversationId != intendedConversationId) {
      return;
    }
    if (runtimeConversationId.isNotEmpty) {
      _runtimeConversationId = runtimeConversationId;
      if (_openingConversationId == runtimeConversationId) {
        _openingConversationId = null;
      }
    }
    final snapshot = _attachAgentCardsToSnapshot(event);
    final messages = AgentChatMessage.fromSnapshot(snapshot);
    final streaming = AgentChatMessage.streamingFromSnapshot(snapshot);
    final streamingText = snapshot['streamingText'] as String? ?? '';
    final status = snapshot['status'] as String? ?? 'idle';
    if (status == 'idle') {
      _stopRequested = false;
    }
    final awaiting = status != 'idle' && !_stopRequested;

    if (_hostState.showingArchivedSnapshot) {
      if (messages.isEmpty) {
        if (runtimeConversationId.isNotEmpty &&
            runtimeConversationId == _hostState.conversationId &&
            !_forkedFromArchive) {
          _forkedFromArchive = true;
          unawaited(_transport?.newConversation());
        }
        _hostState = _hostState.copyWith(
          ready: true,
          agentReady: true,
          awaiting: awaiting,
        );
        return;
      }
      _forkedFromArchive = false;
    }

    final conversationChanged =
        runtimeConversationId.isNotEmpty &&
        runtimeConversationId != _hostState.conversationId;
    _hostState = _hostState.copyWith(
      conversationId: runtimeConversationId.isEmpty
          ? _hostState.conversationId
          : runtimeConversationId,
      messages: messages,
      streamingText: streamingText,
      streamingThinking:
          streaming?.thinking ?? snapshot['streamingThinking'] as String? ?? '',
      streamingToolCalls: streaming?.toolCalls ?? const [],
      streamingMarkdown: streaming == null || conversationChanged
          ? null
          : _hostState.streamingMarkdown,
      markdown: conversationChanged ? const {} : _hostState.markdown,
      status: status,
      awaiting: awaiting,
      agentReady: true,
      ready: true,
      showingArchivedSnapshot: false,
      archivedPrefix: conversationChanged
          ? const []
          : _hostState.archivedPrefix,
      contextResetNotice: conversationChanged
          ? false
          : _hostState.contextResetNotice,
      approval: conversationChanged ? null : _hostState.approval,
      error: '',
    );
    if (runtimeConversationId.isEmpty || messages.isEmpty) return;
    try {
      _repository.saveAgentConversation(
        id: runtimeConversationId,
        workspaceKey: _workspaceKey,
        title: _conversationTitle(messages),
        snapshotJson: jsonEncode(snapshot),
        updatedAt: DateTime.now().toUtc().millisecondsSinceEpoch,
      );
      if (!_hostRef.mounted) return;
      _hostState = _hostState.copyWith(
        conversations: _repository.listAgentConversations(_workspaceKey),
      );
    } on Exception {
      // A display snapshot is recoverable; persistence failure must not crash chat.
    }
  }

  _ArchivedConversation? _loadLatestArchivedConversation(
    List<AgentConversation> conversations,
  ) {
    for (final conversation in conversations) {
      final archived = _fromStoredConversation(conversation);
      if (archived != null) return archived;
    }
    return null;
  }

  _ArchivedConversation? _loadStoredConversation(String id) {
    final conversation = _repository.findAgentConversation(
      id,
      workspaceKey: _workspaceKey,
    );
    return conversation == null ? null : _fromStoredConversation(conversation);
  }

  _ArchivedConversation? _fromStoredConversation(
    AgentConversation conversation,
  ) {
    if (conversation.snapshotJson.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(conversation.snapshotJson);
      if (decoded is! Map) return null;
      final messages = AgentChatMessage.fromSnapshot(
        Map<String, dynamic>.from(decoded),
      );
      if (messages.isEmpty) return null;
      return _ArchivedConversation(id: conversation.id, messages: messages);
    } on FormatException {
      return null;
    }
  }

  void _applyArchived(_ArchivedConversation archived) {
    _restoreAgentCards(archived.id, archived.messages);
    _hostState = _hostState.copyWith(
      conversationId: archived.id,
      messages: archived.messages,
      status: 'idle',
      awaiting: false,
      approval: null,
      streamingText: '',
      streamingThinking: '',
      streamingToolCalls: const [],
      streamingMarkdown: null,
      markdown: const {},
      showingArchivedSnapshot: true,
      archivedPrefix: const [],
      contextResetNotice: false,
      error: '',
    );
  }

  String _conversationTitle(List<AgentChatMessage> messages) {
    for (final message in messages) {
      if (message.user && message.text.trim().isNotEmpty) {
        final text = message.text.trim().replaceAll(RegExp(r'\s+'), ' ');
        return text.length <= 24 ? text : text.substring(0, 24);
      }
    }
    return '新会话';
  }
}

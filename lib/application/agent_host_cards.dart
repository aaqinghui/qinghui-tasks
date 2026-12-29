// Host-owned assistant card cache and snapshot merge.
// Runtime snapshots only forward compact tool results, so Flutter captures the
// full trusted result at the callback and reattaches allowlisted cards before
// parsing and persistence. Cache ownership is workspace + conversation scoped.
part of 'agent_controller.dart';

const _maxAgentCardCache = 50;
const _agentCardPromptSuffix =
    '工具结果中的 cardRef 是可选引用。仅在需要展示卡片时，在最终回复中单独一行写 [[qh-card:<cardRef>]]。只需文字回答时省略引用。展示卡片时，'
    '不要再用 Markdown 列表、表格或代码块逐项重复卡片内容，也不要输出 HTML 或 JSON 卡片。';

extension _AgentHostCards on AgentHostController {
  void _clearAgentCards() {
    _executor.matrix.clear();
    _agentCards.clear();
    _readToolCache.clear();
    _agentCardWorkspaceKey = '';
    _agentCardConversationId = '';
  }

  String? _rememberAgentToolCard({
    required String name,
    required Map<String, dynamic> arguments,
    required Map<String, Object?> result,
    required String operationId,
  }) {
    if (operationId.startsWith('preview:')) return null;
    final separator = operationId.lastIndexOf(':');
    if (separator <= 0 || separator + 1 >= operationId.length) return null;
    final conversationId = operationId.substring(0, separator);
    final callId = operationId.substring(separator + 1);
    final currentConversation =
        _openingConversationId ??
        (_runtimeConversationId.isNotEmpty
            ? _runtimeConversationId
            : _hostState.conversationId);
    if (!_awaitingFreshConversation &&
        currentConversation.isNotEmpty &&
        conversationId != currentConversation) {
      return null;
    }
    final card = buildAgentCardFromToolResult(
      name: name,
      arguments: arguments,
      result: result,
    );
    if (card == null) return null;
    if (_agentCardWorkspaceKey != _workspaceKey ||
        _agentCardConversationId != conversationId) {
      _agentCards.clear();
      _agentCardWorkspaceKey = _workspaceKey;
      _agentCardConversationId = conversationId;
    }
    final existing = _agentCards[callId];
    if (existing != null && existing.ref.isNotEmpty) return existing.ref;
    final ref = 'qhc-${_hashKey('$conversationId:$callId').substring(0, 12)}';
    _agentCards.remove(callId);
    _agentCards[callId] = card.withRef(ref);
    while (_agentCards.length > _maxAgentCardCache) {
      _agentCards.remove(_agentCards.keys.first);
    }
    return ref;
  }

  void _restoreAgentCards(
    String conversationId,
    Iterable<AgentChatMessage> messages,
  ) {
    _agentCards.clear();
    _agentCardWorkspaceKey = _workspaceKey;
    _agentCardConversationId = conversationId;
    for (final message in messages) {
      for (final call in message.toolCalls) {
        final card = call.card;
        if (card == null) continue;
        _agentCards.remove(call.callId);
        _agentCards[call.callId] = card;
        while (_agentCards.length > _maxAgentCardCache) {
          _agentCards.remove(_agentCards.keys.first);
        }
      }
    }
  }

  void _ensureAgentCards(String conversationId) {
    if (conversationId.isEmpty ||
        (_agentCardWorkspaceKey == _workspaceKey &&
            _agentCardConversationId == conversationId)) {
      return;
    }
    final archived = _loadStoredConversation(conversationId);
    _restoreAgentCards(
      conversationId,
      archived?.messages ?? const <AgentChatMessage>[],
    );
  }

  Map<String, dynamic> _attachAgentCardsToSnapshot(Map<String, dynamic> event) {
    final conversationId = event['conversationId'] as String? ?? '';
    if (conversationId.isEmpty) return event;
    _ensureAgentCards(conversationId);
    if (_agentCards.isEmpty) return event;
    final copy = Map<String, dynamic>.from(event);
    final messages = event['messages'];
    if (messages is List) {
      copy['messages'] = [
        for (final message in messages)
          message is Map ? _attachAgentCardsToMessage(message) : message,
      ];
    }
    final streaming = event['streaming'];
    if (streaming is Map) {
      copy['streaming'] = _attachAgentCardsToMessage(streaming);
    }
    return copy;
  }

  Map<String, dynamic> _attachAgentCardsToMessage(Map message) {
    final result = Map<String, dynamic>.from(message);
    final toolCalls = message['toolCalls'];
    if (toolCalls is! List) return result;
    result['toolCalls'] = [
      for (final raw in toolCalls)
        if (raw is Map) _attachAgentCardToCall(raw) else raw,
    ];
    return result;
  }

  Map<String, dynamic> _attachAgentCardToCall(Map raw) {
    final result = Map<String, dynamic>.from(raw);
    final callId = raw['callId'] as String? ?? '';
    final card = _agentCards[callId];
    if (card != null && result['presentation'] == null) {
      result['presentation'] = card.toJson();
    }
    return result;
  }
}

// Desktop startup displays local history without writing a runtime index.
// An explicit send first attaches to the exact displayed conversation.
// Mismatches and stale workspace callbacks leave the draft untouched.
part of 'agent_controller.dart';

extension _DesktopSession on AgentHostController {
  void _cancelDesktopRestore() {
    final pending = _desktopReady;
    if (pending != null && !pending.isCompleted) pending.complete(null);
    _desktopReady = null;
    _desktopPinned = null;
    _desktopOpening = false;
  }

  void _failRestore() {
    final pending = _desktopReady;
    if (pending != null && !pending.isCompleted) pending.complete(null);
    _hostState = _hostState.copyWith(error: '未能恢复当前会话，草稿已保留，请重新选择会话');
  }

  // A late ready event from a previous conversation cannot replace the one
  // selected from local history. Only the matching snapshot unlocks a send.
  bool _desktopIntercept(Map<String, dynamic> event) {
    final expected = _desktopPinned;
    if (expected == null) return false;
    final type = event['type'];
    final actual = event['conversationId'] as String? ?? '';
    final pending = _desktopReady;
    if (type == 'agentError' && pending != null) {
      _failRestore();
      return true;
    }
    if (type != 'agentReady' && type != 'agentSnapshot') return false;
    if (pending == null) return true;
    if (expected.isNotEmpty && actual != expected) {
      if (type == 'agentReady' && !_desktopOpening) {
        _desktopOpening = true;
        unawaited(
          _transport?.openConversation(expected).catchError((Object _) {
            if (_hostRef.mounted && identical(_desktopReady, pending)) {
              _failRestore();
            }
          }),
        );
      }
      return true;
    }
    if (actual.isEmpty) return true;
    if (type == 'agentSnapshot') {
      final empty = AgentChatMessage.fromSnapshot(event).isEmpty;
      if ((expected.isNotEmpty &&
              _hostState.showingArchivedSnapshot &&
              empty) ||
          (expected.isEmpty && !empty)) {
        _failRestore();
        return true;
      }
      if (!pending.isCompleted) pending.complete(actual);
    }
    return false;
  }

  Future<void> _sendBound(
    String text,
    String id,
    bool Function() stillCurrent,
  ) async {
    final space = _workspaceKey;
    if (_desktopReady != null ||
        _hostState.awaiting ||
        _hostState.conversationId != id) {
      return;
    }
    final pending = Completer<String?>();
    _desktopReady = pending;
    _desktopPinned = id;
    _desktopOpening = false;
    bool active() =>
        _hostRef.mounted &&
        space == _workspaceKey &&
        identical(pending, _desktopReady) &&
        stillCurrent();
    try {
      await _bootstrapFuture;
      if (!active() || _hostState.conversationId != id) return;
      final alreadyStarted = _transport != null && _hostState.ready;
      await ensureStarted();
      if (!active()) return;
      if (!pending.isCompleted && alreadyStarted) {
        if (id.isNotEmpty &&
            _runtimeConversationId == id &&
            !_hostState.showingArchivedSnapshot &&
            canSubmitMessage) {
          pending.complete(id);
        } else if (id.isNotEmpty && !_desktopOpening) {
          _desktopOpening = true;
          await _transport?.openConversation(id);
        }
      }
      final restored = await pending.future.timeout(
        const Duration(seconds: 15),
        onTimeout: () => null,
      );
      if (!active()) return;
      if (restored == null ||
          restored != _runtimeConversationId ||
          restored != _hostState.conversationId ||
          id.isNotEmpty && id != restored ||
          _hostState.showingArchivedSnapshot ||
          !canSubmitMessage) {
        _failRestore();
        return;
      }
      _desktopPinned = null;
      await _implSend(text, expectedId: restored, stillCurrent: active);
    } catch (_) {
      if (active()) _failRestore();
    } finally {
      if (identical(pending, _desktopReady)) {
        _desktopReady = null;
        _desktopOpening = false;
      }
    }
  }
}

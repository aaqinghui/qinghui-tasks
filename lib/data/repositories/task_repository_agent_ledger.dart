// Stores workspace-scoped conversations and executes tool writes with their idempotency ledger.
// Shares the repository connection, clock, and transaction owner.
// Public calls still enter through TaskRepository; do not fork a second write path.
part of 'task_repository.dart';

extension _TaskAgentLedger on TaskRepository {
  List<AgentConversation> _implListAgentConversations(String workspaceKey) {
    final rows = _db.select(
      '''
      SELECT * FROM agent_conversations
      WHERE workspace_key = ? AND deleted = 0
      ORDER BY updated_at DESC, id ASC
      ''',
      [workspaceKey],
    );
    return rows
        .map(
          (row) => AgentConversation(
            id: row['id'] as String,
            title: row['title'] as String,
            updatedAt: row['updated_at'] as int,
            deleted: (row['deleted'] as int? ?? 0) == 1,
            snapshotJson: row['snapshot_json'] as String? ?? '',
          ),
        )
        .toList(growable: false);
  }

  AgentConversation? _implFindAgentConversation(
    String id, {
    required String workspaceKey,
    bool includeDeleted = false,
  }) {
    final rows = _db.select(
      includeDeleted
          ? 'SELECT * FROM agent_conversations WHERE id = ? AND workspace_key = ?'
          : 'SELECT * FROM agent_conversations WHERE id = ? AND workspace_key = ? AND deleted = 0',
      [id, workspaceKey],
    );
    if (rows.isEmpty) return null;
    final row = rows.single;
    return AgentConversation(
      id: row['id'] as String,
      title: row['title'] as String,
      updatedAt: row['updated_at'] as int,
      deleted: (row['deleted'] as int? ?? 0) == 1,
      snapshotJson: row['snapshot_json'] as String? ?? '',
    );
  }

  AgentConversation _implSaveAgentConversation({
    required String id,
    required String workspaceKey,
    required String title,
    required String snapshotJson,
    required int updatedAt,
  }) {
    if (id.trim().isEmpty) {
      throw const TaskValidationException('会话 ID 不能为空');
    }
    if (snapshotJson.length > 4 * 1024 * 1024) {
      throw const TaskValidationException('会话快照超过大小限制');
    }
    final rawTitle = title.trim().isEmpty ? '新会话' : title.trim();
    final normalizedTitle = rawTitle.length <= 80
        ? rawTitle
        : rawTitle.substring(0, 80);
    final existing = findAgentConversation(
      id,
      workspaceKey: workspaceKey,
      includeDeleted: true,
    );
    if (existing?.deleted == true) return existing!;
    _db.execute(
      '''
      INSERT INTO agent_conversations(
        id, workspace_key, title, updated_at, deleted, snapshot_json
      ) VALUES (?, ?, ?, ?, 0, ?)
      ON CONFLICT(workspace_key, id) DO UPDATE SET
        workspace_key = excluded.workspace_key,
        title = CASE
          WHEN agent_conversations.workspace_key = excluded.workspace_key
            AND agent_conversations.title != '新会话'
            AND agent_conversations.title != ''
          THEN agent_conversations.title
          ELSE excluded.title
        END,
        updated_at = excluded.updated_at,
        deleted = 0,
        snapshot_json = excluded.snapshot_json
      WHERE agent_conversations.deleted = 0
      ''',
      [id, workspaceKey, normalizedTitle, updatedAt, snapshotJson],
    );
    return AgentConversation(
      id: id,
      title: normalizedTitle,
      updatedAt: updatedAt,
      snapshotJson: snapshotJson,
    );
  }

  void _implRenameAgentConversation({
    required String id,
    required String workspaceKey,
    required String title,
  }) {
    final normalized = title.trim();
    if (normalized.isEmpty || normalized.runes.length > 80) {
      throw const TaskValidationException('会话名称需为 1 到 80 个字符');
    }
    _db.execute(
      '''
      UPDATE agent_conversations
      SET title = ?, updated_at = ?
      WHERE id = ? AND workspace_key = ? AND deleted = 0
      ''',
      [normalized, _clock().toUtc().millisecondsSinceEpoch, id, workspaceKey],
    );
  }

  void _implDeleteAgentConversation({
    required String id,
    required String workspaceKey,
  }) {
    _db.execute(
      '''
      UPDATE agent_conversations
      SET deleted = 1, snapshot_json = '', updated_at = ?
      WHERE id = ? AND workspace_key = ?
      ''',
      [_clock().toUtc().millisecondsSinceEpoch, id, workspaceKey],
    );
  }

  Map<String, dynamic> _implExecuteAgentOperation({
    required String operationId,
    required String toolName,
    required Map<String, dynamic> arguments,
    required Map<String, dynamic> Function() action,
  }) {
    final normalizedId = operationId.trim();
    if (normalizedId.isEmpty || normalizedId.length > 256) {
      throw const AgentToolException('INVALID_OPERATION', 'operationId 无效');
    }
    final payloadHash = _canonicalJson({
      'tool': toolName,
      'arguments': arguments,
    });
    return _database.transaction(() {
      final existing = _db.select(
        'SELECT payload_hash, result_json FROM agent_operations WHERE operation_id = ?',
        [normalizedId],
      );
      if (existing.isNotEmpty) {
        final row = existing.single;
        if (row['payload_hash'] != payloadHash) {
          throw const AgentToolException(
            'OPERATION_REUSED',
            '该 operationId 已用于不同的工具操作',
          );
        }
        final decoded = jsonDecode(row['result_json'] as String);
        if (decoded is Map) return Map<String, dynamic>.from(decoded);
      }
      final result = withHistoryContext(action, source: 'assistant');
      _db.execute(
        '''
        INSERT INTO agent_operations(
          operation_id, payload_hash, result_json, created_at
        ) VALUES (?, ?, ?, ?)
        ON CONFLICT(operation_id) DO UPDATE SET
          payload_hash = excluded.payload_hash,
          result_json = excluded.result_json,
          created_at = excluded.created_at
        ''',
        [
          normalizedId,
          payloadHash,
          jsonEncode(result),
          _clock().toUtc().millisecondsSinceEpoch,
        ],
      );
      return result;
    });
  }

  String _canonicalJson(Object? value) {
    if (value == null || value is num || value is bool || value is String) {
      return jsonEncode(value);
    }
    if (value is List) {
      return '[${value.map(_canonicalJson).join(',')}]';
    }
    if (value is Map) {
      final keys = value.keys.map((key) => key.toString()).toList()..sort();
      return '{${keys.map((key) => '${jsonEncode(key)}:${_canonicalJson(value[key])}').join(',')}}';
    }
    return jsonEncode(value.toString());
  }
}

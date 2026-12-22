// Stores local organizer documents and synchronizes their versioned envelopes.
// Shares the repository connection, clock, and transaction owner.
// Public calls still enter through TaskRepository; do not fork a second write path.
part of 'task_repository.dart';

extension _TaskOrganizerDocuments on TaskRepository {
  List<OrganizerDocument> _implListOrganizerDocuments(
    String kind, {
    bool includeDeleted = false,
  }) {
    _requireOrganizerKind(kind);
    final rows = _db.select(
      includeDeleted
          ? 'SELECT * FROM organizer_documents WHERE kind = ? ORDER BY id ASC'
          : 'SELECT * FROM organizer_documents WHERE kind = ? AND deleted = 0 ORDER BY id ASC',
      [kind],
    );
    final result = <OrganizerDocument>[];
    for (final row in rows) {
      try {
        final decoded = jsonDecode(row['data_json'] as String);
        if (decoded is! Map) continue;
        result.add(
          OrganizerDocument.fromRow(
            Map<String, Object?>.from(row),
            Map<String, dynamic>.from(decoded),
          ),
        );
      } on FormatException {
        continue;
      }
    }
    return result;
  }

  OrganizerDocument? _implFindOrganizerDocument(
    String kind,
    String id, {
    bool includeDeleted = false,
  }) {
    _requireOrganizerKind(kind);
    final rows = _db.select(
      includeDeleted
          ? 'SELECT * FROM organizer_documents WHERE kind = ? AND id = ?'
          : 'SELECT * FROM organizer_documents WHERE kind = ? AND id = ? AND deleted = 0',
      [kind, id],
    );
    if (rows.isEmpty) return null;
    try {
      final decoded = jsonDecode(rows.single['data_json'] as String);
      if (decoded is! Map) return null;
      return OrganizerDocument.fromRow(
        Map<String, Object?>.from(rows.single),
        Map<String, dynamic>.from(decoded),
      );
    } on FormatException {
      return null;
    }
  }

  OrganizerDocument _implSaveOrganizerDocument({
    required String kind,
    required String id,
    required Map<String, dynamic> data,
    bool deleted = false,
  }) {
    _requireOrganizerKind(kind);
    if (id.trim().isEmpty) {
      throw const TaskValidationException('组织文档 ID 不能为空');
    }
    final existing = findOrganizerDocument(kind, id, includeDeleted: true);
    final version = (existing?.version ?? 0) + 1;
    final now = _clock().toUtc();
    final mutationId = _uuid.v4();
    _database.transaction(() {
      _db.execute(
        '''
        INSERT INTO organizer_documents(
          kind, id, data_json, version, updated_at, dirty, deleted
        ) VALUES (?, ?, ?, ?, ?, 1, ?)
        ON CONFLICT(kind, id) DO UPDATE SET
          data_json = excluded.data_json,
          version = excluded.version,
          updated_at = excluded.updated_at,
          dirty = 1,
          deleted = excluded.deleted
        ''',
        [
          kind,
          id,
          jsonEncode(data),
          version,
          now.millisecondsSinceEpoch,
          deleted ? 1 : 0,
        ],
      );
      _db.execute(
        '''
        INSERT INTO organizer_outbox(
          mutation_id, kind, document_id, base_version, payload,
          created_at, state
        ) VALUES (?, ?, ?, ?, ?, ?, 'pending')
        ''',
        [
          mutationId,
          kind,
          id,
          existing?.version ?? 0,
          jsonEncode(data),
          now.millisecondsSinceEpoch,
        ],
      );
    });
    return OrganizerDocument(
      kind: kind,
      id: id,
      data: data,
      version: version,
      updatedAt: now,
      dirty: true,
      deleted: deleted,
    );
  }

  bool _implImportOrganizerDocument({
    required String kind,
    required String id,
    required Map<String, dynamic> data,
    required int updatedAtMs,
  }) {
    _requireOrganizerKind(kind);
    if (id.trim().isEmpty) return false;
    if (findOrganizerDocument(kind, id, includeDeleted: true) != null) {
      return false;
    }
    final now = _clock().toUtc().millisecondsSinceEpoch;
    final updatedAt = updatedAtMs > 0 ? updatedAtMs : now;
    final mutationId = _uuid.v4();
    _database.transaction(() {
      _db.execute(
        '''
        INSERT INTO organizer_documents(
          kind, id, data_json, version, updated_at, dirty, deleted
        ) VALUES (?, ?, ?, 1, ?, 1, 0)
        ''',
        [kind, id, jsonEncode(data), updatedAt],
      );
      _db.execute(
        '''
        INSERT INTO organizer_outbox(
          mutation_id, kind, document_id, base_version, payload,
          created_at, state
        ) VALUES (?, ?, ?, 0, ?, ?, 'pending')
        ''',
        [mutationId, kind, id, jsonEncode(data), now],
      );
    });
    return true;
  }
}

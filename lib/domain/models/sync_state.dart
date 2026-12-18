class SyncState {
  const SyncState({
    required this.serverUrl,
    required this.workspaceId,
    required this.lastRevision,
    this.organizerCursor = 0,
    this.lastSyncAt,
    this.lastError = '',
  });

  final String serverUrl;
  final String workspaceId;
  final int lastRevision;
  final int organizerCursor;
  final DateTime? lastSyncAt;
  final String lastError;

  SyncState copyWith({
    String? serverUrl,
    String? workspaceId,
    int? lastRevision,
    int? organizerCursor,
    DateTime? lastSyncAt,
    String? lastError,
  }) {
    return SyncState(
      serverUrl: serverUrl ?? this.serverUrl,
      workspaceId: workspaceId ?? this.workspaceId,
      lastRevision: lastRevision ?? this.lastRevision,
      organizerCursor: organizerCursor ?? this.organizerCursor,
      lastSyncAt: lastSyncAt ?? this.lastSyncAt,
      lastError: lastError ?? this.lastError,
    );
  }
}

class SyncConflictRecord {
  const SyncConflictRecord({
    required this.id,
    required this.entityType,
    required this.entityId,
    required this.mutationId,
    required this.serverJson,
    required this.createdAt,
  });

  final int id;
  final String entityType;
  final String entityId;
  final String mutationId;
  final String serverJson;
  final DateTime createdAt;
}

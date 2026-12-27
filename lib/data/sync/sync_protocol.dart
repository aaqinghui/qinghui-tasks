// Shared value types and exceptions for the Qinghui sync protocol.
// They remain transport-neutral so repositories and controllers can reason
// about conflicts and receipts without depending on HTTP client details.

/// Authenticated workspace session returned by the server login endpoint.
class SyncAuthSession {
  const SyncAuthSession({
    required this.token,
    required this.workspaceId,
    required this.revision,
    required this.email,
    this.instanceId,
    this.userId,
  });

  final String token;
  final String workspaceId;
  final int revision;
  final String email;
  final String? instanceId, userId;
}

/// Bound to the current authenticated principal, not the display address.
typedef HttpIdentity = ({
  String instance,
  String user,
  String workspace,
  int revision,
  bool legacySession,
});

/// One validated, monotonically ordered pull page.
class SyncPullPage {
  const SyncPullPage({
    required this.changes,
    required this.revision,
    required this.hasMore,
  });

  final List<Map<String, dynamic>> changes;
  final int revision;
  final bool hasMore;
}

/// Ordered receipt for one task push batch.
class SyncPushResult {
  const SyncPushResult({
    required this.revision,
    required this.accepted,
    required this.duplicates,
    this.entity,
    this.entities = const [],
  });

  final int revision;
  final List<String> accepted;
  final List<String> duplicates;
  final Map<String, dynamic>? entity;
  final List<Map<String, dynamic>> entities;
}

/// Metadata snapshot fetched before merging projects, tags and filters.
class SyncMetadataSnapshot {
  const SyncMetadataSnapshot({
    required this.revision,
    required this.categoryWrites,
    required this.raw,
  });

  final int revision;
  final bool categoryWrites;

  /// Features explicitly enabled by this server for the current round.
  Set<String> get capabilities => raw['capabilities'] is List
      ? (raw['capabilities'] as List).whereType<String>().toSet()
      : const {};
  bool get supportsFolders => capabilities.contains('project-folder-sync');
  final Map<String, dynamic> raw;
}

/// Raised when one or more mutations need an explicit user conflict choice.
class SyncConflictException implements Exception {
  const SyncConflictException({
    required this.revision,
    required this.conflicts,
  });

  final int revision;
  final List<Map<String, dynamic>> conflicts;

  @override
  String toString() => '有 ${conflicts.length} 个同步冲突等待处理';
}

/// Typed HTTP or protocol failure surfaced in user-facing Chinese text.
class SyncApiException implements Exception {
  const SyncApiException(this.message, {this.statusCode, this.code});

  final String message;
  final int? statusCode;
  final String? code;

  @override
  String toString() => message;
}

/// Wire-level version conventions shared by the client and contract tests.
abstract final class SyncProtocol {
  /// Sent for create-only mutations. The Go server accepts it only when the
  /// task is absent and treats an existing row as a version conflict.
  static const createOnlyBaseVersion = 0x7fffffffffffffff;

  static int wireBaseVersion(Map<String, Object?> row) {
    final baseVersion = row['base_version'] as int? ?? 0;
    final operation = row['operation'] as String? ?? 'upsert';
    if (baseVersion != 0 || operation == 'delete') return baseVersion;
    return createOnlyBaseVersion;
  }
}

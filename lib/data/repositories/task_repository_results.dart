// Validation errors and command results exposed by the task repository.
// Result serialization is shared by native command replay and receipt storage.
// Keep wire field names unchanged so previously recorded receipts can replay.
part of 'task_repository.dart';

class TaskValidationException implements Exception {
  const TaskValidationException(this.message);

  final String message;

  @override
  String toString() => message;
}

class AgentToolException implements Exception {
  const AgentToolException(this.code, this.message);

  final String code;
  final String message;

  @override
  String toString() => '$code: $message';
}

class NativeCommandConflictException implements Exception {
  const NativeCommandConflictException(this.message);

  final String message;

  @override
  String toString() => message;
}

class NativeCommandResult {
  const NativeCommandResult({
    required this.status,
    this.taskId,
    this.version,
    this.reason,
  });

  factory NativeCommandResult.fromJson(Map<String, dynamic> json) {
    return NativeCommandResult(
      status: json['status'] as String? ?? 'rejected',
      taskId: json['taskId'] as String?,
      version: json['version'] as int?,
      reason: json['reason'] as String?,
    );
  }

  final String status;
  final String? taskId;
  final int? version;
  final String? reason;

  Map<String, Object?> toJson() => {
    'status': status,
    if (taskId != null) 'taskId': taskId,
    if (version != null) 'version': version,
    if (reason != null) 'reason': reason,
  };
}

class BackupImportResult {
  const BackupImportResult({
    required this.imported,
    required this.skipped,
    this.matrixChanged = false,
    this.matrixAdded = 0,
    this.matrixSkipped = 0,
    this.importedCalendars = 0,
    this.importedHabits = 0,
    this.skippedHabits = 0,
    this.habitSettings = 0,
    this.navigationChanged = false,
  });

  /// Includes selection-only restores even when no new profile was added.
  final bool matrixChanged;
  final int matrixAdded, matrixSkipped;
  final int importedCalendars;
  final int importedHabits, skippedHabits, habitSettings;
  final bool navigationChanged;

  final int imported;
  final int skipped;
}

class SyncDataSpaceMismatchException implements Exception {
  const SyncDataSpaceMismatchException(this.message);

  final String message;

  @override
  String toString() => message;
}

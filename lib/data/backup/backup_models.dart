// Decoded backup data and organizer metadata preserved across import and export.
// Shares the parent library so private state and callbacks stay private.
// Existing layout, action order and navigation semantics are preserved.
part of 'backup_service.dart';

class BackupDecodeResult {
  const BackupDecodeResult({
    this.matrix,
    this.history,
    this.nickname,
    this.navigation,
    required this.tasks,
    required this.metadata,
    required this.organizer,
    this.calendars = const [],
    required this.extras,
    this.habits = const HabitBackup([], 0),
  });

  final String? nickname;
  final NavigationLayout? navigation;
  final MatrixRules? matrix;
  final HabitBackup habits;
  final List<Task> tasks;
  final HistoryBundle? history;
  final List<Map<String, dynamic>> calendars;
  final BackupMetadata metadata;
  final List<BackupOrganizerEntry> organizer;
  final Map<String, Object?> extras;
}

class BackupOrganizerEntry {
  const BackupOrganizerEntry({
    required this.kind,
    required this.id,
    required this.data,
    required this.updatedAt,
  });

  final String kind;
  final String id;
  final Map<String, dynamic> data;
  final int updatedAt;
}

class BackupMetadata {
  const BackupMetadata({
    required this.categories,
    required this.projects,
    required this.folders,
    required this.filters,
    required this.tags,
  });

  final List<TaskCategory> categories;
  final List<TaskProject> projects;
  final List<ProjectFolder> folders;
  final List<SavedTaskFilter> filters;
  final List<TaskTag> tags;
}

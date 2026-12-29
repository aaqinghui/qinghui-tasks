// SQLite source of truth for tasks, metadata, backups, outbox and agent ledger.
// Writes use one transaction for the business row, relations and sync mutations;
// conflict quarantine keeps unresolved entities out of later pushes. Echo
// acknowledgement protects newer local edits and replays restore content safely.
// Keep protocol fields aligned with the shared sync contract and Go server DTOs.
import 'dart:convert';
import 'package:crypto/crypto.dart';

import 'package:sqlite3/sqlite3.dart';
import 'package:uuid/uuid.dart';

import '../../domain/models/task.dart';
import '../../domain/models/task_draft.dart';
import '../../domain/models/sync_state.dart';
import '../../domain/models/organizer.dart';
import '../../domain/models/agent.dart';
import '../../domain/services/local_date.dart';
import '../../domain/services/generated/qh_control_policy.dart';
import '../../domain/services/manual_sort.dart';
import '../../domain/services/recurrence.dart';
import '../../domain/services/system_timezone.dart';
import '../../domain/services/task_definition.dart';
import '../../domain/services/tag_references.dart';
import '../../domain/services/task_editor_merge.dart';
import '../database/qh_database.dart';
import 'habit_repository.dart';
import 'matrix_rule_repository.dart';
import '../database/sync_ledger.dart';
import '../sync/sync_protocol.dart';
import '../sync/task_sync_payload.dart';
import '../sync/s3_codec.dart';
import '../sync/s3_wire.dart';
import '../sync/history_bundle.dart';

part 'task_repository_agent_ledger.dart';
part 'task_repository_tag_links.dart';
part 'task_repository_backup_import.dart';
part 'task_repository_review.dart';
part 'task_repository_backup_metadata.dart';
part 'task_repository_catalog_commands.dart';
part 'task_repository_folder_sync.dart';
part 'task_repository_catalog_reads.dart';
part 'task_repository_native_commands.dart';
part 'task_repository_organizer_documents.dart';
part 'task_repository_project_commands.dart';
part 'task_repository_remote_metadata.dart';
part 'task_repository_sync_conflicts.dart';
part 'task_repository_sync_entity_rows.dart';
part 'task_repository_sync_exchange.dart';
part 'task_repository_sync_outbox.dart';
part 'task_repository_task_commands.dart';
part 'task_repository_task_organization.dart';
part 'task_repository_task_rows.dart';
part 'task_repository_trash.dart';
part 'task_repository_validation.dart';
part 'task_repository_results.dart';
part 'task_repository_scheduling.dart';
part 'task_repository_s3.dart';
part 'task_repository_http_target.dart';
part 'task_repository_history.dart';
part 'task_repository_history_capture.dart';
part 'task_repository_history_restore.dart';
part 'task_repository_history_identity.dart';
part 'task_repository_history_baseline.dart';
part 'task_repository_history_transfer.dart';

typedef TaskTarget = ({String id, String? occurrenceDate});
typedef TaskRescheduleTarget = ({String id, String? occurrenceDate});

/// Single SQLite data boundary for tasks, metadata, backups and sync queues.
class TaskRepository {
  TaskRepository(
    this._database, {
    Uuid uuid = const Uuid(),
    DateTime Function()? clock,
  }) : _uuid = uuid,
       _clock = clock ?? DateTime.now {
    _preserveLegacySeries();
  }

  final QhDatabase _database;
  final Uuid _uuid;
  final DateTime Function() _clock;
  final _history = _HistoryContext();

  Database get _db => _database.raw;

  MatrixRuleRepository get matrix => MatrixRuleRepository(_database);
  SyncLedger get ledger => SyncLedger(_db);
  HabitRepository get habits => HabitRepository(_database, clock: _clock);

  T runInTransaction<T>(T Function() action) => _database.transaction(action);

  static const organizerKinds = {'dayPlan', 'listTemplate', 'boardColumns'};
  static const organizerSyncKinds = {
    'dayPlan',
    'listTemplate',
    'boardColumns',
    'projectFolder',
    'tag',
  };
  static const organizerStoredKinds = {...organizerKinds, 'tag'};

  List<Task> listActive() {
    final rows = _db.select('''
      SELECT * FROM tasks
      WHERE deleted_at IS NULL AND purged_at IS NULL
      ORDER BY pinned DESC, sort_order ASC, created_at DESC, id ASC
    ''');
    return _withRelations(rows);
  }

  List<Task> listTrash() {
    final rows = _db.select('''
      SELECT * FROM tasks
      WHERE deleted_at IS NOT NULL AND purged_at IS NULL
      ORDER BY deleted_at DESC, id ASC
    ''');
    return _withRelations(rows);
  }

  List<Task> listAllForBackup() {
    return _withRelations(
      _db.select('SELECT * FROM tasks ORDER BY created_at ASC, id ASC'),
    );
  }

  Task? findById(String id, {bool includeDeleted = true}) {
    final rows = _db.select(
      includeDeleted
          ? 'SELECT * FROM tasks WHERE id = ?'
          : 'SELECT * FROM tasks WHERE id = ? AND deleted_at IS NULL AND purged_at IS NULL',
      [id],
    );
    if (rows.isEmpty) return null;
    return _withRelations(rows).single;
  }

  List<TaskProject> listProjects({bool includeArchived = false}) =>
      _implListProjects(includeArchived: includeArchived);

  List<TaskCategory> listCategories({bool includeDeleted = false}) =>
      _implListCategories(includeDeleted: includeDeleted);

  List<ProjectFolder> listProjectFolders({bool includeDeleted = false}) =>
      _implListProjectFolders(includeDeleted: includeDeleted);

  List<TaskTag> listTags({String? projectId, bool includeDeleted = false}) =>
      _implListTags(projectId: projectId, includeDeleted: includeDeleted);

  List<SavedTaskFilter> listSavedFilters({bool includeDeleted = false}) =>
      _implListSavedFilters(includeDeleted: includeDeleted);

  ProjectFolder? findProjectFolder(String id, {bool includeDeleted = false}) =>
      _implFindProjectFolder(id, includeDeleted: includeDeleted);

  ProjectFolder saveProjectFolder({
    String? id,
    required String name,
    String parentId = '',
    String icon = '📂',
    int? sortOrder,
    bool? collapsed,
  }) => _database.transaction(
    () => _implSaveProjectFolder(
      id: id,
      name: name,
      parentId: parentId,
      icon: icon,
      sortOrder: sortOrder,
      collapsed: collapsed,
    ),
  );

  void deleteProjectFolder(String id) => _implDeleteProjectFolder(id);

  ProjectFolder toggleProjectFolderCollapsed(String id, bool collapsed) =>
      _database.transaction(
        () => _implToggleProjectFolderCollapsed(id, collapsed),
      );

  TaskCategory createCategory({
    required String name,
    String color = '#4D6EF5',
    String icon = '📌',
  }) => _implCreateCategory(name: name, color: color, icon: icon);

  TaskCategory updateCategory(
    String id, {
    String? name,
    String? color,
    String? icon,
  }) => _implUpdateCategory(id, name: name, color: color, icon: icon);

  TaskCategory deleteCategory(String id) => _implDeleteCategory(id);

  SavedTaskFilter saveSavedFilter({
    String? id,
    required String name,
    required TaskFilterCriteria criteria,
  }) => _implSaveSavedFilter(id: id, name: name, criteria: criteria);

  SavedTaskFilter deleteSavedFilter(String id) => _implDeleteSavedFilter(id);

  TaskTag saveTag({
    String? id,
    required String projectId,
    required String name,
    String color = '#4D6EF5',
  }) => _implSaveTag(id: id, projectId: projectId, name: name, color: color);

  TaskTag deleteTag(String id) => _implDeleteTag(id);

  TaskProject createProject({
    required String name,
    String color = '#4D6EF5',
    String icon = '',
    String folderId = '',
  }) => _implCreateProject(
    name: name,
    color: color,
    icon: icon,
    folderId: folderId,
  );

  TaskProject updateProject({
    required String id,
    String? name,
    String? color,
    bool? archived,
    String? folderId,
  }) => _implUpdateProject(
    id: id,
    name: name,
    color: color,
    archived: archived,
    folderId: folderId,
  );

  bool ensureProjectMetadata({
    required String id,
    required String name,
    String color = '#4772FA',
    int sortOrder = 0,
    bool archived = false,
    String folderId = '',
  }) => _implEnsureProjectMetadata(
    id: id,
    name: name,
    color: color,
    sortOrder: sortOrder,
    archived: archived,
    folderId: folderId,
  );

  void enqueueImportedProject(TaskProject project) =>
      _implEnqueueImportedProject(project);

  void ensureCategoryMetadata({
    required String id,
    required String name,
    required String color,
    required String icon,
  }) =>
      _implEnsureCategoryMetadata(id: id, name: name, color: color, icon: icon);

  void importProjectFolder(ProjectFolder folder) =>
      _implImportProjectFolder(folder);

  void importCategory(TaskCategory category) => _implImportCategory(category);

  void importSavedFilter(SavedTaskFilter filter) =>
      _implImportSavedFilter(filter);

  void importTagMetadata(TaskTag tag) => _implImportTagMetadata(tag);

  void applyRemoteMetadata(Map<String, dynamic> metadata) =>
      _implApplyRemoteMetadata(metadata);

  void applyRemoteCategory(
    Map<String, dynamic> entity, {
    required bool deleted,
  }) => _implApplyRemoteCategory(entity, deleted: deleted);

  void applyRemoteFilters(Iterable<Map<String, dynamic>> filters) =>
      _implApplyRemoteFilters(filters);

  Map<String, Object?> readBackupExtras() => _implReadBackupExtras();

  void saveBackupExtras(Map<String, Object?> extras) =>
      _implSaveBackupExtras(extras);

  List<OrganizerDocument> listOrganizerDocuments(
    String kind, {
    bool includeDeleted = false,
  }) => _implListOrganizerDocuments(kind, includeDeleted: includeDeleted);

  OrganizerDocument? findOrganizerDocument(
    String kind,
    String id, {
    bool includeDeleted = false,
  }) => _implFindOrganizerDocument(kind, id, includeDeleted: includeDeleted);

  OrganizerDocument saveOrganizerDocument({
    required String kind,
    required String id,
    required Map<String, dynamic> data,
    bool deleted = false,
  }) => _implSaveOrganizerDocument(
    kind: kind,
    id: id,
    data: data,
    deleted: deleted,
  );

  bool importOrganizerDocument({
    required String kind,
    required String id,
    required Map<String, dynamic> data,
    required int updatedAtMs,
  }) => _implImportOrganizerDocument(
    kind: kind,
    id: id,
    data: data,
    updatedAtMs: updatedAtMs,
  );

  BackupImportResult importTasks(List<Task> tasks) => _implImportTasks(tasks);

  Task createTask(TaskDraft draft, {String? id}) =>
      _implCreateTask(draft, id: id);

  Task saveTask(Task task) => _implSaveTask(task);

  List<Task> createTasksWithIds(List<(String, TaskDraft)> items) =>
      _implCreateTasksWithIds(items);

  /// Compare a delayed action with SQLite, including changes already pulled
  /// but not yet published to the view. A sibling occurrence may change
  /// the series version without changing the addressed instance.
  bool taskStillMatches(Task expected, {String? occurrenceDate}) =>
      _sameTaskRevision(findById(expected.id), expected, occurrenceDate);

  bool _sameTaskRevision(Task? row, Task expected, String? occurrenceDate) {
    if (row == null ||
        row.deleted ||
        row.purged ||
        row.createdAt != expected.createdAt) {
      return false;
    }
    if (occurrenceDate != null && expected.repeats) {
      return row.repeats &&
          row.completedOccurrences.contains(occurrenceDate) ==
              expected.completedOccurrences.contains(occurrenceDate) &&
          taskOccurrenceKeyFor(row, occurrenceDate) ==
              taskOccurrenceKeyFor(expected, occurrenceDate);
    }
    return row.version == expected.version &&
        row.updatedAt == expected.updatedAt &&
        row.status == expected.status &&
        row.kanbanColumnId == expected.kanbanColumnId;
  }

  /// Keep the identity comparison, mutation and outbox write in the same
  /// immediate transaction. No UI refresh may run inside the transaction.
  Task checkedTaskWrite(
    Task expected,
    Task Function() write, {
    String? occurrenceDate,
    String? boardProject,
  }) {
    return _database.transaction(() {
      final latest = findById(expected.id);
      if (latest == null || latest.deleted || latest.purged) {
        throw const TaskValidationException('任务已不可用');
      }
      if (boardProject != null) {
        final date = parseIsoDate(occurrenceDate);
        if (occurrenceDate != null && date == null) {
          throw const TaskValidationException('重复实例参数无效');
        }
        final effective = date == null
            ? latest
            : RecurrenceProjector.occurrenceAt(latest, date);
        if (effective == null) throw const TaskValidationException('任务已不可用');
        if (effective.projectId != boardProject) {
          throw const TaskValidationException('任务已移出清单');
        }
      }
      if (!_sameTaskRevision(latest, expected, occurrenceDate)) {
        throw TaskValidationException(
          boardProject != null ? '卡片已再次移动，无法撤销' : '任务已更新，无法撤销',
        );
      }
      return write();
    });
  }

  Task setCompleted(String id, bool completed) =>
      _implSetCompleted(id, completed);

  Task setOccurrenceCompleted(
    String taskId,
    String occurrenceDate,
    bool completed,
  ) => _implSetOccurrenceCompleted(taskId, occurrenceDate, completed);

  Task moveOccurrenceToColumn(
    String taskId,
    String occurrenceDate,
    String columnId,
  ) => _implMoveOccurrenceToColumn(taskId, occurrenceDate, columnId);

  /// Moves one root task or repeating series between board columns atomically.
  Task moveTaskToColumn(
    String taskId,
    String columnId, {
    required String projectId,
  }) => _implMoveTaskToColumn(taskId, columnId, projectId: projectId);

  /// Restores root task board fields when the latest row still matches.
  Task restoreTaskBoardMove(
    String taskId, {
    required String projectId,
    required TaskStatus expectedStatus,
    required String expectedKanbanColumnId,
    required TaskStatus status,
    required String kanbanColumnId,
    required DateTime? completedAt,
  }) => asHistoryUndo(
    () => _implRestoreTaskBoardMove(
      taskId,
      projectId: projectId,
      expectedStatus: expectedStatus,
      expectedKanbanColumnId: expectedKanbanColumnId,
      status: status,
      kanbanColumnId: kanbanColumnId,
      completedAt: completedAt,
    ),
  );

  /// Restores the exact occurrence board fields captured before a move.
  Task restoreOccurrenceBoardMove(
    String taskId,
    String occurrenceDate, {
    required Map<String, Object?> overrideFields,
    required bool inCompletionTable,
  }) => asHistoryUndo(
    () => _implRestoreOccurrenceBoardMove(
      taskId,
      occurrenceDate,
      overrideFields: overrideFields,
      inCompletionTable: inCompletionTable,
    ),
  );

  Task setOccurrenceOverride(
    String taskId,
    String occurrenceDate,
    Map<String, Object?> patch,
  ) => _implSetOccurrenceOverride(taskId, occurrenceDate, patch);

  Task setPinned(String id, bool pinned) => _implSetPinned(id, pinned);

  int moveTasksToProject(Iterable<TaskTarget> targets, String projectId) =>
      _implMoveTasksToProject(targets, projectId);

  ({int changed, List<TaskOrganizationUndo> undo}) moveTasksToProjectWithUndo(
    Iterable<TaskTarget> targets,
    String projectId,
  ) => _implMoveTasksToProjectWithUndo(targets, projectId);

  int undoTaskOrganization(List<TaskOrganizationUndo> undo) =>
      asHistoryUndo(() => _implUndoTaskOrganization(undo));

  int rescheduleTasks(Iterable<TaskRescheduleTarget> targets, DateTime date) =>
      _implRescheduleTasks(targets, date);

  ({int changed, List<TaskOrganizationUndo> undo}) rescheduleTasksWithUndo(
    Iterable<TaskRescheduleTarget> targets,
    DateTime date,
  ) => _implRescheduleTasksWithUndo(targets, date);

  int undoTaskSchedule(List<TaskScheduleUndo> undo) =>
      asHistoryUndo(() => _implUndoTaskSchedule(undo));

  void reorderTasks(Iterable<String> orderedIds) =>
      _implReorderTasks(orderedIds);

  Task moveTaskRelative(
    String taskId,
    String targetId, {
    required bool before,
  }) => _implMoveTaskRelative(taskId, targetId, before: before);

  ({Task task, List<TaskOrganizationUndo> undo}) moveTaskRelativeWithUndo(
    String taskId,
    String targetId, {
    required bool before,
  }) => _implMoveTaskRelativeWithUndo(taskId, targetId, before: before);

  void reorderTaskGroup(Iterable<String> orderedIds) =>
      _implReorderTaskGroup(orderedIds);

  Task moveToTrash(String id) => _implMoveToTrash(id);

  Task restoreFromTrash(String id, {String? projectId}) =>
      _implRestoreFromTrash(id, projectId: projectId);

  Task purgeFromTrash(String id) => _implPurgeFromTrash(id);

  List<Task> purgeTasksFromTrash(Iterable<String> ids) =>
      _implPurgeTasksFromTrash(ids);

  void restorePurgedTasks(List<Task> rows) => _implRestorePurgedTasks(rows);

  int purgeExpiredTrash(int retentionDays, {DateTime? now}) =>
      _implPurgeExpiredTrash(retentionDays, now: now);

  NativeCommandResult applyNativeCommand({
    required String commandId,
    required String type,
    required String taskId,
    required int? expectedVersion,
    required int issuedAt,
    String? occurrenceDate,
    String definitionKey = '',
  }) => _implApplyNativeCommand(
    commandId: commandId,
    type: type,
    taskId: taskId,
    expectedVersion: expectedVersion,
    issuedAt: issuedAt,
    occurrenceDate: occurrenceDate,
    definitionKey: definitionKey,
  );

  List<AgentConversation> listAgentConversations(String workspaceKey) =>
      _implListAgentConversations(workspaceKey);

  AgentConversation? findAgentConversation(
    String id, {
    required String workspaceKey,
    bool includeDeleted = false,
  }) => _implFindAgentConversation(
    id,
    workspaceKey: workspaceKey,
    includeDeleted: includeDeleted,
  );

  AgentConversation saveAgentConversation({
    required String id,
    required String workspaceKey,
    required String title,
    required String snapshotJson,
    required int updatedAt,
  }) => _implSaveAgentConversation(
    id: id,
    workspaceKey: workspaceKey,
    title: title,
    snapshotJson: snapshotJson,
    updatedAt: updatedAt,
  );

  void renameAgentConversation({
    required String id,
    required String workspaceKey,
    required String title,
  }) => _implRenameAgentConversation(
    id: id,
    workspaceKey: workspaceKey,
    title: title,
  );

  void deleteAgentConversation({
    required String id,
    required String workspaceKey,
  }) => _implDeleteAgentConversation(id: id, workspaceKey: workspaceKey);

  Map<String, dynamic> executeAgentOperation({
    required String operationId,
    required String toolName,
    required Map<String, dynamic> arguments,
    required Map<String, dynamic> Function() action,
  }) => _implExecuteAgentOperation(
    operationId: operationId,
    toolName: toolName,
    arguments: arguments,
    action: action,
  );

  List<Map<String, Object?>> pendingMutations() => _implPendingMutations();

  /// The server checks every ancestor while applying a child upsert.
  /// Keep links for trashed rows until their queued deletes are confirmed.
  Map<String, String> taskParentLinks() => {
    for (final row in _db.select(
      'SELECT id,parent_id FROM tasks WHERE parent_id IS NOT NULL',
    ))
      row['id'] as String: row['parent_id'] as String,
  };

  List<Map<String, Object?>> pendingProjectMutations() =>
      _implPendingProjectMutations();

  List<Map<String, Object?>> pendingOrganizerMutations() =>
      _implPendingOrganizerMutations();

  /// Reports pending or conflicted board-column metadata for one project.
  ({bool pending, int? conflictId, String serverJson}) boardColumnsSyncStatus(
    String projectId,
  ) => _implBoardColumnsSyncStatus(projectId);

  List<MetadataOutboxRow> pendingMetadataMutations({String? entityType}) =>
      _implPendingMetadataMutations(entityType: entityType);

  void markMetadataMutationsDone(Iterable<String> mutationIds) =>
      _implMarkMetadataMutationsDone(mutationIds);

  void markMetadataConflict(String mutationId, Object? serverEntity) =>
      _implMarkMetadataConflict(mutationId, serverEntity);

  void markOrganizerMutationsDone(Iterable<String> mutationIds) =>
      _implMarkOrganizerMutationsDone(mutationIds);

  void markOrganizerConflict(String mutationId, Object? serverEntity) =>
      _implMarkOrganizerConflict(mutationId, serverEntity);

  void applyRemoteOrganizerPage(
    List<Map<String, dynamic>> changes,
    int cursor,
  ) => _implApplyRemoteOrganizerPage(changes, cursor);

  void applyRemoteOrganizerEntity(Map<String, dynamic> entity) =>
      _implApplyRemoteOrganizerEntity(entity);

  void markProjectMutationsDone(Iterable<String> mutationIds) =>
      _implMarkProjectMutationsDone(mutationIds);

  void markProjectMutationConflict(String mutationId, Object? serverEntity) =>
      _implMarkProjectMutationConflict(mutationId, serverEntity);

  SyncState readSyncState() => _implReadSyncState();

  void configureSync({
    required String serverUrl,
    required String workspaceId,
  }) => _implConfigureSync(serverUrl: serverUrl, workspaceId: workspaceId);

  void recordSyncSuccess(int revision) => _implRecordSyncSuccess(revision);

  void recordSyncError(String message) => _implRecordSyncError(message);

  void markMutationsDone(Iterable<String> mutationIds) =>
      _implMarkMutationsDone(mutationIds);

  void markMutationConflict(String mutationId, Object? serverEntity) =>
      _implMarkMutationConflict(mutationId, serverEntity);

  List<SyncConflictRecord> listConflicts() => _implListConflicts();

  void resolveConflictWithServer(
    int conflictId, {
    bool folderSyncEnabled = true,
  }) => _implResolveConflictWithServer(conflictId, folderSyncEnabled);

  void resolveConflictKeepingLocal(
    int conflictId, {
    bool folderSyncEnabled = true,
  }) => _implResolveConflictKeepingLocal(conflictId, folderSyncEnabled);

  void applyRemotePage(
    List<Map<String, dynamic>> changes,
    int revision, {
    String deviceId = '',
    bool folderSyncEnabled = false,
  }) => _implApplyRemotePage(
    changes,
    revision,
    deviceId: deviceId,
    folderSyncEnabled: folderSyncEnabled,
  );

  void applyPushEchoes(List<Map<String, dynamic>> entities) =>
      _implApplyPushEchoes(entities);

  /// Commits one accepted push batch while preserving newer local edits.
  ///
  /// The server acknowledges mutations positionally. A restore response carries the
  /// old tombstone body, so when local content differs it is replayed as a follow-up
  /// upsert instead of overwriting the user's edits.
  void acknowledgeTaskPush({
    required List<Map<String, Object?>> sent,
    required List<Map<String, dynamic>> entities,
  }) => _implAcknowledgeTaskPush(sent: sent, entities: entities);

  /// Drops one permanently rejected mutation without blocking later items.
  ///
  /// Purged-task restore rejections collapse the local row to a tombstone
  /// instead of leaving a retry loop that can never succeed.
  void rejectTaskMutation(String mutationId, {bool purged = false}) =>
      _implRejectTaskMutation(mutationId, purged: purged);

  String _enqueue(
    Task task, {
    required String operation,
    required int baseVersion,
    List<TaskTag>? knownTags,
  }) {
    final createdAt = _clock().toUtc().millisecondsSinceEpoch;
    final payload = switch (operation) {
      'delete' =>
        task.purgedAt == null
            ? {'deletedAt': task.deletedAt?.toUtc().toIso8601String()}
            : {
                'purgedAt': task.purgedAt!.toUtc().toIso8601String(),
                'purgeFinal': true,
              },
      'restore' => {'projectId': task.projectId},
      _ => taskSyncPayload(
        task,
        tags:
            knownTags ??
            listTags(projectId: task.projectId, includeDeleted: true),
      ),
    };
    final mutationId = _uuid.v4();
    _db.execute(
      '''
      INSERT INTO sync_outbox(
        mutation_id, entity_type, entity_id, operation, base_version,
        workspace_id, payload, created_at, state
      ) VALUES (?, 'task', ?, ?, ?, 'local', ?, ?, 'pending')
      ''',
      [
        mutationId,
        task.id,
        operation,
        baseVersion,
        jsonEncode(payload),
        createdAt,
      ],
    );
    return mutationId;
  }
}

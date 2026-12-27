// Pushes a workspace's project hierarchy before its tasks.
// The caller owns the session generation. Check it after every network await,
// including failures, before touching the local database or retrying a write.
import 'dart:convert';

import '../repositories/task_repository.dart';
import 'qinghui_sync_client.dart';

/// Sends queued folders, followed by projects. Permanent errors are isolated
/// by document. Transport failures leave the original mutation IDs retryable.
Future<({int accepted, int deferred})> pushProjectHierarchy({
  required TaskRepository repository,
  required QinghuiSyncClient client,
  required String serverUrl,
  required String token,
  required String deviceId,
  required bool enabled,
  required void Function() checkSession,
}) async {
  var accepted = 0;
  var deferred = 0;
  checkSession();
  if (enabled) {
    repository.prepareFolderSync();
    final queue = repository.pendingFolderMutations();
    final blocked = <String>{};
    // Restored backups can list children before parents. A dependency cycle
    // must not stall unrelated projects or cause an endless local loop.
    while (queue.isNotEmpty) {
      final before = queue.length;
      final waiting = queue.map((r) => r['document_id']).toSet();
      final seen = <String>{};
      for (final item in [...queue]) {
        final id = item['document_id'] as String;
        if (!seen.add(id)) continue;
        final data = jsonDecode(item['payload'] as String) as Map;
        if (data['deleted'] != true &&
            waiting.contains(data['parentId']) &&
            item['attempt_count'] == 0) {
          continue;
        }
        queue.remove(item);
        if (blocked.contains(id)) continue;
        checkSession();
        final key = item['mutation_id'] as String;
        if (repository.ledger.lease.channel == 'http') {
          repository.ledger.beforeHttp('organizer_outbox', [key]);
        }
        final row = repository.beginFolderPush(key);
        if (row == null) continue;
        try {
          final result = await client.upsertOrganizer(
            serverUrl: serverUrl,
            token: token,
            deviceId: deviceId,
            kind: 'projectFolder',
            documentId: id,
            baseVersion: row['base_version'] as int,
            mutationId: key,
            data: jsonDecode(row['payload'] as String) as Map<String, dynamic>,
          );
          checkSession();
          if (result.entity == null) {
            throw const SyncApiException('文件夹同步缺少服务端回执');
          }
          repository.acceptFolderPush(key, result.entity!);
          accepted++;
        } on SyncConflictException catch (e) {
          checkSession();
          repository.markOrganizerConflict(
            key,
            e.conflicts.firstOrNull?['serverEntity'],
          );
          blocked.add(id);
        } on SyncApiException catch (e) {
          checkSession();
          if (e.statusCode != 400 && e.statusCode != 422) rethrow;
          repository.rejectFolderPush(key);
          blocked.add(id);
          deferred++;
        }
      }
      if (queue.length == before) {
        deferred += before;
        break;
      }
    }
    repository.prepareProjectPlacements();
  }
  final failed = <String>{};
  for (final row in repository.pendingProjectMutations()) {
    checkSession();
    final id = row['project_id'] as String;
    if (failed.contains(id)) continue;
    final key = row['mutation_id'] as String;
    final sent = jsonDecode(row['payload'] as String) as Map<String, dynamic>;
    final placementOnly = sent.remove('placementOnly') == true;
    sent['updatedBy'] = deviceId;
    final target = sent['folderId'] as String? ?? '';
    var placement =
        enabled &&
        sent.containsKey('folderId') &&
        // Placement-only rows were queued with a confirmed target. Replay
        // that same intent even after a tombstone: it may already have a
        // receipt. A definitive 400 permits the content-only fallback below.
        (placementOnly || repository.folderReady(target));
    if (!placement) {
      if (placementOnly) {
        failed.add(id);
        continue;
      }
      sent.remove('folderId');
      sent.remove('sort');
      // An update with an unconfirmed target must preserve the server's
      // existing placement. A new project may start at the root.
      if (enabled && row['operation'] == 'create' && target.isNotEmpty) {
        sent['folderId'] = null;
      }
    }
    if (repository.ledger.lease.channel == 'http') {
      repository.ledger.beforeHttp('project_outbox', [key]);
    }
    final write = row['operation'] == 'update'
        ? client.updateProject
        : client.createProject;
    Future<SyncPushResult> send() => write(
      serverUrl: serverUrl,
      token: token,
      deviceId: deviceId,
      baseRevision: repository.readSyncState().lastRevision,
      mutation: sent,
    );
    try {
      SyncPushResult result;
      try {
        result = await send();
      } on SyncApiException catch (e) {
        checkSession();
        // A previously accepted content-only write may have lost its reply
        // before the server upgraded. The original ID and all non-placement
        // fields still have to match the stored receipt. Never retry a 409
        // version conflict here or substitute a fresh mutation ID.
        final legacyReplay = e.statusCode == 409 && e.code == 'MUTATION_REUSED';
        if ((e.statusCode != 400 && !legacyReplay) ||
            !sent.containsKey('folderId')) {
          rethrow;
        }
        sent.remove('folderId');
        sent.remove('sort');
        placement = false;
        result = await send();
      }
      checkSession();
      repository.acceptProjectPush(
        sent,
        result.entity,
        placementSent: placement,
      );
      accepted++;
    } on SyncConflictException catch (e) {
      checkSession();
      repository.markProjectMutationConflict(
        key,
        e.conflicts.firstOrNull?['serverEntity'],
      );
      failed.add(id);
    } on SyncApiException catch (e) {
      checkSession();
      if (e.statusCode != 400 && e.statusCode != 422 && e.statusCode != 404) {
        rethrow;
      }
      failed.add(id);
      deferred++;
    }
  }
  return (accepted: accepted, deferred: deferred);
}

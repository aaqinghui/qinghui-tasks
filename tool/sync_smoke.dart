// End-to-end HTTP sync checks for two independent local SQLite replicas.
// The optional CLI is built by the isolated Go integration fixture.
// Never point the registration and mutation flow at a production account.
import 'dart:convert';
import 'dart:io';
import 'habit_smoke.dart';
import 'statistics_roundtrip.dart';

import 'desktop_roundtrip.dart';

import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/data/sync/qinghui_sync_client.dart';
import 'package:qinghui_tasks/data/sync/project_sync.dart';
import 'package:qinghui_tasks/domain/models/task.dart';
import 'task_interaction_roundtrip.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';

Future<void> main(List<String> args) async {
  if (args.length != 1) {
    stderr.writeln(
      'Usage: dart run tool/sync_smoke.dart <http://127.0.0.1:8080>',
    );
    exitCode = 64;
    return;
  }
  final serverUrl = args.single;
  final client = QinghuiSyncClient();
  final email =
      'flutter-smoke-${DateTime.now().microsecondsSinceEpoch}@example.com';
  const password = 'password-12345';
  final databaseA = QhDatabase.inMemory();
  final databaseB = QhDatabase.inMemory();
  try {
    final deviceA = TaskRepository(databaseA);
    final deviceB = TaskRepository(databaseB);
    final session = await client.login(
      serverUrl: serverUrl,
      email: email,
      password: password,
      deviceId: 'flutter-smoke-a',
      register: true,
    );
    deviceA.configureSync(
      serverUrl: serverUrl,
      workspaceId: session.workspaceId,
    );
    final project = deviceA.createProject(name: 'Flutter 冒烟清单');
    final created = deviceA.createTask(
      TaskDraft(
        title: 'Flutter 同步冒烟任务',
        projectId: project.id,
        dueDate: DateTime(2026, 12, 20),
        repeatKind: TaskRepeatKind.daily,
        labels: ['同步'],
        checklistItems: [
          TaskChecklistItem(
            id: 'smoke-check-${DateTime.now().microsecondsSinceEpoch}',
            title: '确认往返',
          ),
        ],
      ),
    );
    await _sync(client, deviceA, serverUrl, session, 'flutter-smoke-a');
    final cli = Platform.environment['QH_SMOKE_CLI'];
    if (cli != null) {
      if (Uri.parse(serverUrl).host != '127.0.0.1') {
        throw StateError('CLI smoke requires the isolated loopback fixture');
      }
      Future<String> runCli(List<String> arguments) async {
        final result = await Process.run(
          cli,
          [...arguments, '--json'],
          includeParentEnvironment: false,
          environment: {
            'QINGHUI_API_URL': serverUrl,
            'QINGHUI_SESSION_TOKEN': session.token,
            'QINGHUI_DEVICE_ID': 'flutter-smoke-a',
            'QINGHUI_CONFIG': Platform.environment['QINGHUI_CONFIG']!,
          },
        );
        if (result.exitCode != 0) {
          throw StateError('CLI ${arguments.take(2)} failed: ${result.stderr}');
        }
        return result.stdout as String;
      }

      final task = await runCli(['task', 'show', created.id]);
      if (!task.contains(created.id) || !task.contains('Flutter 同步冒烟任务')) {
        throw StateError('CLI failed to read the Flutter task');
      }
      await runCli(['task', 'add', '--title', 'CLI 双向校验']);
      await _sync(client, deviceA, serverUrl, session, 'flutter-smoke-a');
      if (databaseA.raw
              .select("SELECT id FROM tasks WHERE title = 'CLI 双向校验'")
              .length !=
          1) {
        throw StateError('Flutter did not receive exactly one CLI task');
      }
    }
    final echoed = deviceA.findById(created.id)!;
    if (echoed.dirty || echoed.title != 'Flutter 同步冒烟任务') {
      throw StateError('Device A did not apply its server echo');
    }

    final sessionB = await client.login(
      serverUrl: serverUrl,
      email: email,
      password: password,
      deviceId: 'flutter-smoke-b',
    );
    deviceB.configureSync(
      serverUrl: serverUrl,
      workspaceId: sessionB.workspaceId,
    );
    await _sync(client, deviceB, serverUrl, sessionB, 'flutter-smoke-b');
    final fromA = deviceB.findById(created.id);
    if (fromA == null || fromA.title != 'Flutter 同步冒烟任务') {
      throw StateError('Device B did not see Device A task');
    }
    if (deviceB.listProjects().every((item) => item.id != project.id)) {
      throw StateError('Device B did not see Device A project');
    }
    if (fromA.repeatKind != TaskRepeatKind.daily ||
        fromA.dueDate != DateTime(2026, 12, 20)) {
      throw StateError('Device B did not preserve the recurring rule');
    }

    deviceA.saveOrganizerDocument(
      kind: 'dayPlan',
      id: '2026-12-20',
      data: {
        'items': [
          {'taskId': created.id},
        ],
      },
    );
    deviceA.saveOrganizerDocument(
      kind: 'listTemplate',
      id: 'smoke-template',
      data: {
        'name': 'Flutter 冒烟模板',
        'items': [
          {'key': 'item-1', 'title': '模板任务'},
        ],
      },
    );
    deviceA.saveOrganizerDocument(
      kind: 'boardColumns',
      id: project.id,
      data: {
        'columns': [
          {
            'id': 'doing',
            'name': '进行中',
            'color': '#4D6EF5',
            'icon': '',
            'sort': 10,
            'isFixed': true,
          },
          {
            'id': 'completed',
            'name': '已完成',
            'color': '#4D6EF5',
            'icon': '',
            'sort': 100,
            'isFixed': true,
          },
        ],
      },
    );
    await _sync(client, deviceA, serverUrl, session, 'flutter-smoke-a');
    await _sync(client, deviceB, serverUrl, sessionB, 'flutter-smoke-b');
    final planOnB = deviceB.findOrganizerDocument('dayPlan', '2026-12-20');
    if (planOnB == null ||
        (planOnB.data['items'] as List).single['taskId'] != created.id) {
      throw StateError('Device B did not see Device A day plan');
    }
    final templateOnB = deviceB.findOrganizerDocument(
      'listTemplate',
      'smoke-template',
    );
    if (templateOnB == null || templateOnB.data['name'] != 'Flutter 冒烟模板') {
      throw StateError('Device B did not see Device A list template');
    }
    final boardOnB = deviceB.findOrganizerDocument('boardColumns', project.id);
    if (boardOnB == null || (boardOnB.data['columns'] as List).length != 2) {
      throw StateError('Device B did not see Device A board columns');
    }

    deviceB.saveOrganizerDocument(
      kind: 'dayPlan',
      id: '2026-12-20',
      data: const {'items': []},
    );
    await _sync(client, deviceB, serverUrl, sessionB, 'flutter-smoke-b');
    await _sync(client, deviceA, serverUrl, session, 'flutter-smoke-a');
    final clearedPlanOnA = deviceA.findOrganizerDocument(
      'dayPlan',
      '2026-12-20',
    );
    if (clearedPlanOnA == null ||
        (clearedPlanOnA.data['items'] as List).isNotEmpty) {
      throw StateError('Device A did not receive the updated day plan');
    }

    final fromB = deviceB.createTask(const TaskDraft(title: '第二台设备创建的任务'));
    await _sync(client, deviceB, serverUrl, sessionB, 'flutter-smoke-b');
    await _sync(client, deviceA, serverUrl, session, 'flutter-smoke-a');
    final backOnA = deviceA.findById(fromB.id);
    if (backOnA == null || backOnA.title != '第二台设备创建的任务') {
      throw StateError('Device A did not see Device B task');
    }

    // Create-only mutations must conflict instead of overwriting a newer server task.
    final protected = deviceA.createTask(
      const TaskDraft(title: 'server current'),
    );
    await _sync(client, deviceA, serverUrl, session, 'flutter-smoke-a');
    deviceA.saveTask(
      deviceA
          .findById(protected.id)!
          .copyWith(title: 'new on server', updatedAt: DateTime.now()),
    );
    await _sync(client, deviceA, serverUrl, session, 'flutter-smoke-a');
    final oldDatabase = QhDatabase.inMemory();
    final oldRepository = TaskRepository(oldDatabase);
    oldRepository.createTask(
      const TaskDraft(title: 'backup old'),
      id: protected.id,
    );
    final staleRow = oldRepository.pendingMutations().single;
    var conflicted = false;
    try {
      await client.push(
        serverUrl: serverUrl,
        token: session.token,
        deviceId: 'flutter-smoke-stale',
        baseRevision: deviceA.readSyncState().lastRevision,
        mutations: [staleRow],
      );
    } on SyncConflictException {
      conflicted = true;
    } finally {
      oldDatabase.close();
    }
    if (!conflicted) {
      throw StateError('Create-only backup write did not conflict');
    }
    final verifierDatabase = QhDatabase.inMemory();
    final verifier = TaskRepository(verifierDatabase);
    verifier.configureSync(
      serverUrl: serverUrl,
      workspaceId: session.workspaceId,
    );
    await _sync(client, verifier, serverUrl, session, 'flutter-smoke-verify');
    final protectedOnServer = verifier.findById(protected.id);
    verifierDatabase.close();
    if (protectedOnServer?.title != 'new on server') {
      throw StateError('Create-only stale write overwrote the server task');
    }

    // Keeping local edits after a delete conflict must preserve content on both devices.
    final kept = deviceA.createTask(
      const TaskDraft(title: 'keep initial', note: 'old note'),
    );
    await _sync(client, deviceA, serverUrl, session, 'flutter-smoke-a');
    await _sync(client, deviceB, serverUrl, sessionB, 'flutter-smoke-b');
    deviceB.moveToTrash(kept.id);
    await _sync(client, deviceB, serverUrl, sessionB, 'flutter-smoke-b');
    deviceA.saveTask(
      deviceA
          .findById(kept.id)!
          .copyWith(
            title: 'newer local title',
            note: 'important local note',
            updatedAt: DateTime.now(),
          ),
    );
    await _pullOnly(client, deviceA, serverUrl, session, 'flutter-smoke-a');
    final keepConflict = deviceA.listConflicts().where(
      (conflict) => conflict.entityId == kept.id,
    );
    if (keepConflict.isEmpty) {
      throw StateError('Device A did not report the delete conflict');
    }
    deviceA.resolveConflictKeepingLocal(keepConflict.single.id);
    await _sync(client, deviceA, serverUrl, session, 'flutter-smoke-a');
    await _sync(client, deviceB, serverUrl, sessionB, 'flutter-smoke-b');
    final keptOnA = deviceA.findById(kept.id);
    final keptOnB = deviceB.findById(kept.id);
    if (keptOnA?.title != 'newer local title' ||
        keptOnA?.note != 'important local note' ||
        keptOnB?.title != 'newer local title' ||
        keptOnB?.note != 'important local note' ||
        keptOnB?.deleted != false) {
      throw StateError('Keeping local edits lost content after restore echo');
    }

    // Tags created locally and attached to a task must not duplicate on the server.
    final localTag = deviceA.saveTag(projectId: 'inbox', name: '本周');
    final tagged = deviceA.createTask(
      const TaskDraft(title: '标签同步任务', labels: ['本周']),
    );
    await _sync(client, deviceA, serverUrl, session, 'flutter-smoke-a');
    final metadata = await client.fetchMetadata(
      serverUrl: serverUrl,
      token: session.token,
      deviceId: 'flutter-smoke-meta',
    );
    final inbox = (metadata.raw['projects'] as List)
        .whereType<Map>()
        .firstWhere((project) => project['id'] == 'inbox');
    final serverTags = (inbox['tags'] as List? ?? const [])
        .whereType<Map>()
        .where((tag) => tag['name'] == '本周')
        .toList(growable: false);
    if (serverTags.length != 1 || serverTags.single['id'] != localTag.id) {
      throw StateError(
        'Expected one server tag ${localTag.id}, found '
        '${serverTags.map((tag) => '${tag['id']}:${tag['name']}').join(',')}',
      );
    }
    await _sync(client, deviceB, serverUrl, sessionB, 'flutter-smoke-b');
    final localTagsOnB = deviceB
        .listTags(projectId: 'inbox')
        .where((tag) => tag.name == '本周')
        .toList(growable: false);
    if (localTagsOnB.length != 1 ||
        !deviceB.findById(tagged.id)!.labels.contains(localTag.id)) {
      throw StateError('Device B duplicated or lost the synchronized tag');
    }
    final folder = deviceA.saveProjectFolder(name: '跨端文件夹');
    final child = deviceA.saveProjectFolder(name: '子目录', parentId: folder.id);
    deviceA.updateProject(id: project.id, folderId: folder.id);
    Future<void> syncA() =>
        _sync(client, deviceA, serverUrl, session, 'flutter-smoke-a');
    Future<void> syncB() =>
        _sync(client, deviceB, serverUrl, sessionB, 'flutter-smoke-b');
    await syncA();
    await syncB();
    if (deviceB.findProjectFolder(child.id)?.parentId != folder.id ||
        deviceB
                .listProjects()
                .singleWhere((p) => p.id == project.id)
                .folderId !=
            folder.id) {
      throw StateError('Device B did not receive folder placement');
    }
    deviceB.saveProjectFolder(
      id: folder.id,
      name: '跨端改名',
      icon: '📌',
      collapsed: true,
    );
    await syncB();
    await syncA();
    final renamed = deviceA.findProjectFolder(folder.id)!;
    if (!renamed.collapsed || renamed.name != '跨端改名' || renamed.icon != '📌') {
      throw StateError('Device A did not receive folder edits');
    }
    // Both replicas edit offline. A stale rename must survive until an
    // explicit choice and replay against the version returned by the server.
    deviceA.saveProjectFolder(id: folder.id, name: '设备 A 修改');
    deviceB.saveProjectFolder(id: folder.id, name: '设备 B 修改');
    await syncA();
    await syncB();
    final conflict = deviceB.listConflicts().singleWhere(
      (c) => c.entityType == 'projectFolder' && c.entityId == folder.id,
    );
    if (deviceB.findProjectFolder(folder.id)?.name != '设备 B 修改') {
      throw StateError('Conflicting local name was overwritten');
    }
    deviceB.resolveConflictKeepingLocal(conflict.id);
    await syncB();
    await syncA();
    if (deviceA.findProjectFolder(folder.id)?.name != '设备 B 修改') {
      throw StateError('Folder conflict rebase was not visible on device A');
    }
    deviceB.deleteProjectFolder(folder.id);
    await syncB();
    await syncA();
    await syncB();
    for (final repo in [deviceA, deviceB]) {
      final list = repo.listProjects().singleWhere((p) => p.id == project.id);
      if (repo.findProjectFolder(folder.id) != null ||
          repo.findProjectFolder(child.id)?.parentId != '' ||
          list.folderId.isNotEmpty ||
          list.folderDirty ||
          repo.pendingFolderMutations().isNotEmpty ||
          repo.pendingProjectMutations().isNotEmpty ||
          repo.listConflicts().any(
            (c) => c.entityType == 'projectFolder' || c.entityType == 'project',
          )) {
        throw StateError('Folder cascade did not converge');
      }
    }
    deviceA.updateProject(id: project.id, folderId: child.id);
    deviceB.updateProject(id: project.id, name: '另一台设备改名');
    await syncB();
    await syncA();
    final placementConflict = deviceA.listConflicts().singleWhere(
      (c) => c.entityType == 'project' && c.entityId == project.id,
    );
    deviceA.resolveConflictKeepingLocal(placementConflict.id);
    await syncA();
    await syncB();
    final merged = deviceB.listProjects().singleWhere(
      (p) => p.id == project.id,
    );
    if (merged.folderId != child.id || merged.name != '另一台设备改名') {
      throw StateError('Placement rebase lost a concurrent rename');
    }
    await checkInteractionRoundTrip(deviceA, deviceB, syncA, syncB);
    await _checkLegacyTagReplay(deviceA, deviceB, syncA, syncB);
    stdout.writeln('Legacy tag rename, deletion and later completion passed');
    stdout.writeln('Inbox board, tag and saved filter round-trip passed');
    await habitSmoke(client, serverUrl, session.token, sessionB.token);

    await desktopRoundTrip(deviceA, deviceB, syncA, syncB);
    stdout.writeln(
      'Desktop quick add, repeat completion, undo and backup passed',
    );
    stdout.writeln('Two-device project folder sync passed');
    if (Uri.parse(serverUrl).host == '127.0.0.1') {
      final email =
          'stats-${DateTime.now().microsecondsSinceEpoch}@example.com';
      final left = await client.login(
        serverUrl: serverUrl,
        email: email,
        password: password,
        deviceId: 'stats-a',
        register: true,
      );
      final right = await client.login(
        serverUrl: serverUrl,
        email: email,
        password: password,
        deviceId: 'stats-b',
      );
      await verifyStatisticsRoundTrip((repo, i) async {
        final who = i == 0 ? left : right;
        repo.configureSync(serverUrl: serverUrl, workspaceId: who.workspaceId);
        await _sync(
          client,
          repo,
          serverUrl,
          who,
          i == 0 ? 'stats-a' : 'stats-b',
        );
      });
      stdout.writeln(
        'A08 + F01/F03/F04/F09 HTTP statistics and backup round-trip passed',
      );
    }
    stdout.writeln('HTTP sync round-trip passed: ${created.id}, ${fromB.id}');
  } finally {
    databaseA.close();
    databaseB.close();
  }
}

// One replica has old name-only task rows and does not re-upload them.
Future<void> _checkLegacyTagReplay(
  TaskRepository a,
  TaskRepository b,
  Future<void> Function() syncA,
  Future<void> Function() syncB,
) async {
  final tag = a.saveTag(projectId: 'inbox', name: '旧端关联');
  final item = a.createTask(TaskDraft(title: '升级前的名称任务', labels: [tag.name]));
  final byId = a.createTask(TaskDraft(title: '新的 ID 任务', labels: [tag.id]));
  await syncA();
  await syncB();
  final v = a.findById(item.id)!.version;
  a.applyRemotePage([
    {
      'entityType': 'task',
      'entityId': item.id,
      'entity': {
        'id': item.id,
        'version': v,
        'title': item.title,
        'tagNames': [tag.name],
      },
    },
  ], a.readSyncState().lastRevision);
  if (a.findById(item.id)!.labels.single != tag.name ||
      b.findById(item.id)!.labels.single != tag.id ||
      a.pendingMutations().isNotEmpty) {
    throw StateError('Expected one name-only replica before rename');
  }
  b.saveTag(id: tag.id, projectId: 'inbox', name: '新端改名');
  await syncB();
  await syncA();
  if (a.findById(item.id)!.labels.single != tag.id ||
      a.pendingMutations().isNotEmpty ||
      !a.listTags().any((t) => t.id == tag.id && t.name == '新端改名')) {
    throw StateError(
      'Remote rename detached historical tasks or echoed a write',
    );
  }
  b.deleteTag(tag.id);
  await syncB();
  await syncA();
  b.setCompleted(byId.id, true);
  final payload = jsonDecode(b.pendingMutations().last['payload'] as String);
  if ((payload['tagNames'] as List).contains(tag.id)) {
    throw StateError('Retired ID was serialized as a tag name');
  }
  await syncB();
  await syncA();
  for (final repo in [a, b]) {
    if (repo.listTags().any((t) => t.name == tag.id || t.id == tag.id) ||
        repo.findById(byId.id)!.labels.isNotEmpty ||
        repo.findById(item.id)!.labels.isNotEmpty ||
        !repo.findById(byId.id)!.completed) {
      throw StateError('Completion resurrected a deleted label');
    }
  }
}

Future<void> _pullOnly(
  QinghuiSyncClient client,
  TaskRepository repository,
  String serverUrl,
  SyncAuthSession session,
  String deviceId,
) async {
  final metadata = await client.fetchMetadata(
    serverUrl: serverUrl,
    token: session.token,
    deviceId: deviceId,
  );
  repository.applyRemoteMetadata(metadata.raw);
  for (var pageIndex = 0; pageIndex < 50; pageIndex++) {
    final state = repository.readSyncState();
    final page = await client.pull(
      serverUrl: serverUrl,
      token: session.token,
      deviceId: deviceId,
      sinceRevision: state.lastRevision,
    );
    repository.applyRemotePage(
      page.changes,
      page.revision,
      folderSyncEnabled: metadata.supportsFolders,
    );
    if (!page.hasMore) break;
  }
  for (var pageIndex = 0; pageIndex < 50; pageIndex++) {
    final state = repository.readSyncState();
    final page = await client.pullOrganizer(
      serverUrl: serverUrl,
      token: session.token,
      deviceId: deviceId,
      sinceCursor: state.organizerCursor,
    );
    repository.applyRemoteOrganizerPage(page.changes, page.revision);
    if (!page.hasMore) break;
  }
}

Future<void> _sync(
  QinghuiSyncClient client,
  TaskRepository repository,
  String serverUrl,
  SyncAuthSession session,
  String deviceId,
) async {
  final metadata = await client.fetchMetadata(
    serverUrl: serverUrl,
    token: session.token,
    deviceId: deviceId,
  );
  repository.applyRemoteMetadata(metadata.raw);
  for (var pageIndex = 0; pageIndex < 50; pageIndex++) {
    final state = repository.readSyncState();
    final page = await client.pull(
      serverUrl: serverUrl,
      token: session.token,
      deviceId: deviceId,
      sinceRevision: state.lastRevision,
    );
    repository.applyRemotePage(
      page.changes,
      page.revision,
      folderSyncEnabled: metadata.supportsFolders,
    );
    if (!page.hasMore) break;
  }
  for (var pageIndex = 0; pageIndex < 50; pageIndex++) {
    final state = repository.readSyncState();
    final page = await client.pullOrganizer(
      serverUrl: serverUrl,
      token: session.token,
      deviceId: deviceId,
      sinceCursor: state.organizerCursor,
    );
    repository.applyRemoteOrganizerPage(page.changes, page.revision);
    if (!page.hasMore) break;
  }
  // Saved filters travel with metadata, separately from organizer documents.
  final filters = repository.pendingMetadataMutations(entityType: 'filter');
  if (filters.isNotEmpty) {
    final response = await client.syncFilters(
      serverUrl: serverUrl,
      token: session.token,
      deviceId: deviceId,
      filters: [
        for (final row in filters)
          {...row.payload, 'mutationId': row.mutationId},
      ],
    );
    repository.markMetadataMutationsDone(filters.map((row) => row.mutationId));
    final raw = response['filters'];
    if (raw is List) {
      repository.applyRemoteFilters(
        raw.whereType<Map>().map((entry) => Map<String, dynamic>.from(entry)),
      );
    }
  }
  await pushProjectHierarchy(
    repository: repository,
    client: client,
    serverUrl: serverUrl,
    token: session.token,
    deviceId: deviceId,
    enabled: metadata.supportsFolders,
    checkSession: () {},
  );
  for (var batch = 0; batch < 10; batch++) {
    final pending = repository.pendingMutations();
    if (pending.isEmpty) break;
    final sent = pending.take(200).toList(growable: false);
    final result = await client.push(
      serverUrl: serverUrl,
      token: session.token,
      deviceId: deviceId,
      baseRevision: repository.readSyncState().lastRevision,
      mutations: sent,
    );
    repository.acknowledgeTaskPush(sent: sent, entities: result.entities);
  }
  for (var pageIndex = 0; pageIndex < 50; pageIndex++) {
    final state = repository.readSyncState();
    final page = await client.pull(
      serverUrl: serverUrl,
      token: session.token,
      deviceId: deviceId,
      sinceRevision: state.lastRevision,
    );
    repository.applyRemotePage(
      page.changes,
      page.revision,
      folderSyncEnabled: metadata.supportsFolders,
    );
    if (!page.hasMore) break;
  }
  for (final row in repository.pendingOrganizerMutations()) {
    final mutationId = row['mutation_id'] as String;
    final kind = row['kind'] as String;
    final payload =
        jsonDecode(row['payload'] as String) as Map<String, dynamic>;
    try {
      await client.upsertOrganizer(
        serverUrl: serverUrl,
        token: session.token,
        deviceId: deviceId,
        kind: kind,
        documentId: row['document_id'] as String,
        baseVersion: row['base_version'] as int,
        mutationId: mutationId,
        data: payload,
      );
    } on SyncConflictException catch (conflict) {
      final serverEntity = conflict.conflicts.firstOrNull?['serverEntity'];
      final remoteData = serverEntity is Map ? serverEntity['data'] : null;
      final sameTag =
          kind == 'tag' &&
          remoteData is Map &&
          remoteData['projectId'] == payload['projectId'] &&
          remoteData['name'] == payload['name'] &&
          (remoteData['deleted'] == true) == (payload['deleted'] == true);
      if (!sameTag) rethrow;
      repository.markOrganizerMutationsDone([mutationId]);
      repository.applyRemoteOrganizerEntity(
        Map<String, dynamic>.from(serverEntity as Map),
      );
      continue;
    }
    repository.markOrganizerMutationsDone([mutationId]);
  }
  for (var pageIndex = 0; pageIndex < 50; pageIndex++) {
    final state = repository.readSyncState();
    final page = await client.pullOrganizer(
      serverUrl: serverUrl,
      token: session.token,
      deviceId: deviceId,
      sinceCursor: state.organizerCursor,
    );
    repository.applyRemoteOrganizerPage(page.changes, page.revision);
    if (!page.hasMore) break;
  }
}

// Foreground sync lifecycle, queue isolation and conflict-dialog coverage.
// Each provider container has an isolated database and a synthetic session.
// The real HTTP path runs separately in tool/sync_smoke.dart.
import 'dart:async';
import 'dart:convert';

import 'package:qinghui_tasks/design/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qinghui_tasks/design/qh_theme.dart';
import 'package:qinghui_tasks/features/settings/sync_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/app/app_preferences.dart';
import 'package:qinghui_tasks/application/agent_controller.dart';
import 'package:qinghui_tasks/application/sync_controller.dart';
import 'package:qinghui_tasks/application/task_controller.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/data/sync/qinghui_sync_client.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';
import 'package:qinghui_tasks/platform/agent_credentials.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeSyncClient extends QinghuiSyncClient {
  _FakeSyncClient({this.rejectTitle = ''});

  @override
  Future<HttpIdentity> identify({
    required String serverUrl,
    required String token,
    required String deviceId,
  }) async => (
    instance: 'test-instance',
    user: 'test-user',
    workspace: 'workspace-1',
    revision: 0,
    legacySession: false,
  );
  final String rejectTitle;
  void Function()? onPull;
  Completer<void>? loginGate;
  Completer<void>? loginStarted;
  Completer<void>? pullGate;
  int? pullErrorStatus;
  final List<String> pushedTitles = [];
  int pullCalls = 0;

  @override
  Future<SyncAuthSession> login({
    required String serverUrl,
    required String email,
    required String password,
    required String deviceId,
    bool register = false,
  }) async {
    loginStarted?.complete();
    final gate = loginGate;
    if (gate != null) await gate.future;
    return SyncAuthSession(
      token: 'token-1',
      instanceId: 'test-instance',
      userId: 'test-user',
      workspaceId: 'workspace-1',
      revision: 0,
      email: email,
    );
  }

  Future<SyncPullPage> _emptyPull() async {
    pullCalls++;
    final gate = pullGate;
    if (gate != null) await gate.future;
    final errorStatus = pullErrorStatus;
    if (errorStatus != null) {
      throw SyncApiException('登录已过期，请重新登录', statusCode: errorStatus);
    }
    final hook = onPull;
    if (hook != null) {
      onPull = null;
      hook();
    }
    return const SyncPullPage(changes: [], revision: 0, hasMore: false);
  }

  @override
  Future<SyncPullPage> pull({
    required String serverUrl,
    required String token,
    required String deviceId,
    required int sinceRevision,
  }) {
    return _emptyPull();
  }

  @override
  Future<SyncPullPage> pullOrganizer({
    required String serverUrl,
    required String token,
    required String deviceId,
    required int sinceCursor,
  }) {
    return _emptyPull();
  }

  @override
  Future<SyncMetadataSnapshot> fetchMetadata({
    required String serverUrl,
    required String token,
    required String deviceId,
  }) async {
    return const SyncMetadataSnapshot(
      revision: 0,
      categoryWrites: false,
      raw: {},
    );
  }

  @override
  Future<SyncPushResult> push({
    required String serverUrl,
    required String token,
    required String deviceId,
    required int baseRevision,
    required List<Map<String, Object?>> mutations,
  }) async {
    final entities = <Map<String, dynamic>>[];
    final accepted = <String>[];
    for (final mutation in mutations) {
      final entity =
          jsonDecode(mutation['payload'] as String) as Map<String, dynamic>;
      final title = entity['title'] as String? ?? '';
      pushedTitles.add(title);
      if (rejectTitle.isNotEmpty && title == rejectTitle) {
        throw const SyncApiException('服务器拒绝了这条修改', statusCode: 422);
      }
      final base = mutation['base_version'] as int? ?? 0;
      accepted.add(mutation['mutation_id'] as String);
      entities.add({
        'id': mutation['entity_id'],
        'title': title,
        'note': entity['note'] ?? '',
        'projectId': entity['projectId'] ?? 'inbox',
        'categoryId': entity['categoryId'] ?? 'life',
        'status': entity['status'] ?? 'open',
        'priority': entity['priority'] ?? 'none',
        'timezone': entity['timezone'] ?? 'UTC',
        'version': base + 1,
        'updatedAt': '2026-12-19T00:00:00Z',
        'createdAt': entity['createdAt'] ?? '2026-12-19T00:00:00Z',
        'deletedAt': null,
        'purgedAt': null,
        'checklistItems': const <Object?>[],
        'reminderTimes': const <Object?>[],
        'tagIds': const <Object?>[],
        'tagNames': const <Object?>[],
      });
    }
    return SyncPushResult(
      revision: baseRevision + 1,
      accepted: accepted,
      duplicates: const [],
      entities: entities,
    );
  }
}

class _FolderClient extends _FakeSyncClient {
  bool enabled = false;
  bool unavailable = false;
  int? failFolder;
  int? failProject;
  bool replayLegacyReceipt = false;
  final calls = <String>[];
  final folderKeys = <String>[];
  final folderBodies = <Map<String, dynamic>>[];
  final writes = <Map<String, Object?>>[];
  @override
  Future<SyncMetadataSnapshot> fetchMetadata({
    required String serverUrl,
    required String token,
    required String deviceId,
  }) async {
    if (unavailable) throw const SyncApiException('not found', statusCode: 404);
    return SyncMetadataSnapshot(
      revision: 0,
      categoryWrites: false,
      raw: {
        if (enabled) 'capabilities': ['project-folder-sync'],
      },
    );
  }

  @override
  Future<SyncPushResult> upsertOrganizer({
    required String serverUrl,
    required String token,
    required String deviceId,
    required String kind,
    required String documentId,
    required int baseVersion,
    required String mutationId,
    required Map<String, dynamic> data,
  }) async {
    calls.add(kind);
    folderKeys.add(mutationId);
    folderBodies.add(data);
    final entity = {
      'kind': kind,
      'id': documentId,
      'version': baseVersion + 1,
      'data': data,
    };
    if (failFolder == 409) {
      throw SyncConflictException(
        revision: 1,
        conflicts: [
          {
            'serverEntity': {
              ...entity,
              'data': {'name': '远端版本'},
            },
          },
        ],
      );
    }
    if (failFolder != null) {
      throw SyncApiException('文件夹写入失败', statusCode: failFolder);
    }
    return SyncPushResult(
      revision: 1,
      accepted: [mutationId],
      duplicates: const [],
      entity: entity,
    );
  }

  SyncPushResult _write(Map<String, Object?> mutation) {
    calls.add('project');
    writes.add({...mutation});
    final entity = {
      ...mutation,
      'version': (mutation['baseVersion'] as int) + 1,
    };
    if (failProject == 503) {
      throw const SyncApiException('响应丢失', statusCode: 503);
    }
    if (replayLegacyReceipt && mutation.containsKey('folderId')) {
      throw const SyncApiException(
        '旧回执未包含归属',
        statusCode: 409,
        code: 'MUTATION_REUSED',
      );
    }
    if (failProject == 409) {
      throw SyncConflictException(
        revision: 1,
        conflicts: [
          {'serverEntity': entity},
        ],
      );
    }
    if (failProject == 400 && mutation.containsKey('folderId')) {
      throw const SyncApiException('无效归属', statusCode: 400);
    }
    return SyncPushResult(
      revision: 1,
      accepted: [mutation['mutationId'] as String],
      duplicates: const [],
      entity: entity,
    );
  }

  @override
  Future<SyncPushResult> createProject({
    required String serverUrl,
    required String token,
    required String deviceId,
    required int baseRevision,
    required Map<String, Object?> mutation,
  }) async => _write(mutation);
  @override
  Future<SyncPushResult> updateProject({
    required String serverUrl,
    required String token,
    required String deviceId,
    required int baseRevision,
    required Map<String, Object?> mutation,
  }) async => _write(mutation);
}

Future<ProviderContainer> _container(
  _FakeSyncClient client,
  QhDatabase database,
  SharedPreferences preferences,
) async {
  final container = ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(preferences),
      qhDatabaseProvider.overrideWithValue(database),
      syncClientProvider.overrideWithValue(client),
    ],
  );
  addTearDown(container.dispose);
  await container
      .read(syncControllerProvider.notifier)
      .authenticate(
        serverUrl: 'https://tasks.example.com',
        email: 'me@example.com',
        password: 'password-123',
      );
  return container;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<(TaskRepository, _FolderClient, ProviderContainer)>
  setupFolders() async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final db = QhDatabase.inMemory();
    addTearDown(db.close);
    final client = _FolderClient();
    final container = await _container(client, db, preferences);
    return (TaskRepository(db), client, container);
  }

  test(
    'lost legacy create receipt replays after a server upgrade without losing the move',
    () async {
      final (repo, client, container) = await setupFolders();
      final sync = container.read(syncControllerProvider.notifier);
      final f = repo.saveProjectFolder(name: '离线文件夹');
      final p = repo.createProject(name: '已提交', folderId: f.id);
      client.failProject = 503;
      await sync.syncNow();
      expect(repo.pendingProjectMutations(), hasLength(1));
      final original = client.writes.single;
      client.failProject = null;
      client.enabled = true;
      client.replayLegacyReceipt = true;
      await sync.syncNow();
      expect(client.writes.last, original);
      expect(repo.pendingProjectMutations(), isEmpty);
      expect(
        repo.listProjects().singleWhere((e) => e.id == p.id).folderDirty,
        isTrue,
      );
      client.replayLegacyReceipt = false;
      await sync.syncNow();
      expect(client.writes.last['baseVersion'], 1);
      expect(client.writes.last['folderId'], f.id);
      expect(
        repo.listProjects().singleWhere((e) => e.id == p.id).folderDirty,
        isFalse,
      );
    },
  );
  test(
    'a placement queued before its target was deleted cannot strand later changes',
    () async {
      final (repo, client, container) = await setupFolders();
      client.enabled = true;
      final sync = container.read(syncControllerProvider.notifier);
      final f = repo.saveProjectFolder(name: '移动目标');
      final p = repo.createProject(name: '列表');
      await sync.syncNow();
      repo.updateProject(id: p.id, folderId: f.id);
      repo.prepareProjectPlacements();
      repo.applyRemoteOrganizerEntity({
        'id': f.id,
        'kind': 'projectFolder',
        'version': 2,
        'data': {'name': '移动目标', 'deleted': true},
      });
      client.failProject = 400;
      await sync.syncNow();
      expect(repo.pendingProjectMutations(), isEmpty);
      expect(
        repo.listProjects().singleWhere((e) => e.id == p.id).folderDirty,
        isFalse,
      );
      expect(client.writes.last.containsKey('folderId'), isFalse);
    },
  );
  testWidgets(
    'folder conflict shows both names and cancel preserves the pending choice',
    (tester) async {
      final (repo, client, container) = await setupFolders();
      client.enabled = true;
      client.failFolder = 409;
      final f = repo.saveProjectFolder(name: '本机版本');
      await container.read(syncControllerProvider.notifier).syncNow();
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(theme: QhTheme.light(), home: const SyncPage()),
        ),
      );
      await tester.pumpAndSettle();
      final tile = find.text('文件夹：本机版本');
      await tester.scrollUntilVisible(tile, 150);
      await tester.tap(tile);
      await tester.pumpAndSettle();
      expect(find.text('服务端：远端版本'), findsOneWidget);
      expect(find.text('本地：文件夹 · 本机版本'), findsOneWidget);
      expect(find.text('保留本地'), findsOneWidget);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(repo.listConflicts(), hasLength(1));
      await tester.tap(tile);
      await tester.pumpAndSettle();
      await tester.tap(find.text('采用服务端'));
      await tester.pumpAndSettle();
      expect(repo.findProjectFolder(f.id)!.name, '远端版本');
      expect(repo.listConflicts(), isEmpty);
    },
  );
  test(
    'legacy server strips placement then upgrades once, metadata 404 resets capability',
    () async {
      final (repo, client, container) = await setupFolders();
      final sync = container.read(syncControllerProvider.notifier);
      final f = repo.saveProjectFolder(name: 'A');
      final p = repo.createProject(name: 'P', folderId: f.id);
      repo.createTask(const TaskDraft(title: '其他任务'));
      await sync.syncNow();
      expect(client.calls, ['project']);
      expect(client.writes.single.containsKey('folderId'), isFalse);
      expect(client.writes.single.containsKey('sort'), isFalse);
      expect(client.pushedTitles, contains('其他任务'));
      expect(
        container.read(syncControllerProvider).message,
        contains('仅保存在本机'),
      );
      expect(
        repo.listProjects().singleWhere((e) => e.id == p.id).folderDirty,
        isTrue,
      );
      client.enabled = true;
      await sync.syncNow();
      await sync.syncNow();
      expect(client.calls, ['project', 'projectFolder', 'project']);
      expect(client.writes.last['folderId'], f.id);
      expect(client.writes.last['baseVersion'], 1);
      expect(
        repo.listProjects().singleWhere((e) => e.id == p.id).folderDirty,
        isFalse,
      );
      client.unavailable = true;
      repo.saveProjectFolder(id: f.id, name: '暂存');
      await sync.syncNow();
      expect(client.folderKeys, hasLength(1));
      expect(repo.pendingFolderMutations(), hasLength(1));
    },
  );

  test(
    'timeout freezes first write and a later edit gets its own ID',
    () async {
      final (repo, client, container) = await setupFolders();
      final sync = container.read(syncControllerProvider.notifier);
      client.enabled = true;
      client.failFolder = 503;
      final f = repo.saveProjectFolder(name: '初始');
      await sync.syncNow();
      expect(client.folderKeys, hasLength(1));
      repo.saveProjectFolder(id: f.id, name: '后续');
      client.failFolder = null;
      await sync.syncNow();
      expect(client.folderKeys, hasLength(3));
      expect(client.folderKeys[0], client.folderKeys[1]);
      expect(client.folderBodies[0], client.folderBodies[1]);
      expect(client.folderKeys[2], isNot(client.folderKeys[0]));
      expect(repo.findProjectFolder(f.id)!.name, '后续');
      expect(repo.pendingFolderMutations(), isEmpty);
    },
  );
  test(
    'folder validation, project fallback and conflicts do not block tasks',
    () async {
      final (repo, client, container) = await setupFolders();
      final sync = container.read(syncControllerProvider.notifier);
      client.enabled = true;
      client.failFolder = 400;
      final f = repo.saveProjectFolder(name: 'A');
      final p = repo.createProject(name: 'P', folderId: f.id);
      repo.createTask(const TaskDraft(title: '正常任务'));
      await sync.syncNow();
      expect(client.calls, ['projectFolder', 'project']);
      expect(client.writes.first['folderId'], isNull);
      expect(client.pushedTitles, contains('正常任务'));
      expect(
        repo.listProjects().singleWhere((e) => e.id == p.id).folderDirty,
        isTrue,
      );
      client.failFolder = null;
      await sync.syncNow();
      expect(client.writes.last['folderId'], f.id);
      client.failProject = 400;
      repo.updateProject(id: p.id, name: '改名', folderId: '');
      await sync.syncNow();
      expect(client.writes.last.containsKey('folderId'), isFalse);
      expect(
        repo.listProjects().singleWhere((e) => e.id == p.id).folderDirty,
        isTrue,
      );
      client.failFolder = 409;
      client.failProject = 409;
      repo.saveProjectFolder(id: f.id, name: '冲突');
      repo.createTask(const TaskDraft(title: '另一个任务'));
      await sync.syncNow();
      expect(client.pushedTitles, contains('另一个任务'));
      expect(
        repo.listConflicts().map((c) => c.entityType),
        unorderedEquals(['projectFolder', 'project']),
      );
      expect(container.read(syncControllerProvider).error, isEmpty);
      await sync.resolveConflictWithServer(
        repo
            .listConflicts()
            .firstWhere((c) => c.entityType == 'projectFolder')
            .id,
      );
      expect(repo.findProjectFolder(f.id)!.name, '远端版本');
    },
  );

  test(
    'one rejected task is isolated without blocking later mutations',
    () async {
      SharedPreferences.setMockInitialValues({});
      final preferences = await SharedPreferences.getInstance();
      final database = QhDatabase.inMemory();
      addTearDown(database.close);
      final repository = TaskRepository(database);
      final client = _FakeSyncClient(rejectTitle: '坏任务');
      final container = await _container(client, database, preferences);
      final sync = container.read(syncControllerProvider.notifier);
      final bad = repository.createTask(const TaskDraft(title: '坏任务'));
      final good = repository.createTask(const TaskDraft(title: '好任务'));

      await sync.syncNow();
      final state = container.read(syncControllerProvider);
      expect(client.pushedTitles, contains('好任务'));
      expect(client.pushedTitles, contains('坏任务'));
      expect(state.error, contains('服务器拒绝了这条修改'));
      expect(repository.pendingMutations(), isEmpty);
      expect(repository.findById(good.id)!.dirty, isFalse);
      expect(repository.findById(bad.id)!.dirty, isFalse);
    },
  );

  test('signing out cancels an in-flight sync before it can push', () async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final client = _FakeSyncClient();
    final container = await _container(client, database, preferences);
    final sync = container.read(syncControllerProvider.notifier);
    final task = repository.createTask(const TaskDraft(title: '退出后仅本地'));
    client.pushedTitles.clear();
    client.onPull = sync.signOut;

    await sync.syncNow();
    final state = container.read(syncControllerProvider);
    expect(state.authenticated, isFalse);
    expect(client.pushedTitles, isEmpty);
    expect(
      repository.pendingMutations().map((row) => row['entity_id']),
      contains(task.id),
    );
    expect(state.syncing, isFalse);
  });

  test(
    'pending login never pairs existing credentials with a different server',
    () async {
      SharedPreferences.setMockInitialValues({});
      final preferences = await SharedPreferences.getInstance();
      final database = QhDatabase.inMemory();
      addTearDown(database.close);
      final client = _FakeSyncClient();
      final container = await _container(client, database, preferences);
      client.loginStarted = Completer<void>();
      client.loginGate = Completer<void>();
      final sync = container.read(syncControllerProvider.notifier);
      final login = sync.authenticate(
        serverUrl: 'https://other.example.com',
        email: 'next@example.com',
        password: 'pass',
      );
      await client.loginStarted!.future;
      final pending = container.read(syncControllerProvider);
      expect(pending.serverUrl, 'https://tasks.example.com');
      expect(pending.email, 'me@example.com');
      sync.signOut();
      client.loginGate!.complete();
      await login;
      expect(container.read(syncControllerProvider).authenticated, isFalse);
    },
  );

  test('signing out during login ignores the late login result', () async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final client = _FakeSyncClient()
      ..loginStarted = Completer<void>()
      ..loginGate = Completer<void>();
    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(preferences),
        qhDatabaseProvider.overrideWithValue(database),
        syncClientProvider.overrideWithValue(client),
      ],
    );
    addTearDown(container.dispose);
    final sync = container.read(syncControllerProvider.notifier);
    final login = sync.authenticate(
      serverUrl: 'https://tasks.example.com',
      email: 'me@example.com',
      password: 'password-123',
    );
    await client.loginStarted!.future;
    sync.signOut();
    client.loginGate!.complete();
    await login;

    final state = container.read(syncControllerProvider);
    expect(state.authenticated, isFalse);
    expect(state.syncing, isFalse);
    expect(repository.readSyncState().workspaceId, isEmpty);
    expect(client.pullCalls, 0);
    expect(client.pushedTitles, isEmpty);
  });

  test('pull to refresh reports when no account is available', () async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final client = _FakeSyncClient();
    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(preferences),
        qhDatabaseProvider.overrideWithValue(database),
        syncClientProvider.overrideWithValue(client),
      ],
    );
    addTearDown(container.dispose);

    final outcome = await container
        .read(syncControllerProvider.notifier)
        .pullToRefresh();

    expect(outcome, SyncPullOutcome.needsAccount);
    expect(client.pullCalls, 0);
  });

  test(
    'pull to refresh waits for an active sync and runs another round',
    () async {
      SharedPreferences.setMockInitialValues({});
      final preferences = await SharedPreferences.getInstance();
      final database = QhDatabase.inMemory();
      addTearDown(database.close);
      final client = _FakeSyncClient();
      final container = await _container(client, database, preferences);
      final sync = container.read(syncControllerProvider.notifier);
      final before = client.pullCalls;
      final gate = Completer<void>();
      client.pullGate = gate;

      final active = sync.syncNow();
      await Future<void>.delayed(Duration.zero);
      final pulled = sync.pullToRefresh();
      gate.complete();
      await active;
      final outcome = await pulled;

      expect(outcome, SyncPullOutcome.completed);
      expect(client.pullCalls, greaterThanOrEqualTo(before + 8));
      expect(container.read(syncControllerProvider).syncing, isFalse);
    },
  );

  test('pull to refresh surfaces a failed sync result', () async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final client = _FakeSyncClient(rejectTitle: '坏任务');
    final container = await _container(client, database, preferences);
    repository.createTask(const TaskDraft(title: '坏任务'));

    final outcome = await container
        .read(syncControllerProvider.notifier)
        .pullToRefresh();

    expect(outcome, SyncPullOutcome.failed);
    expect(
      container.read(syncControllerProvider).error,
      contains('服务器拒绝了这条修改'),
    );
  });

  test(
    'restores the authenticated sync session after process restart',
    () async {
      SharedPreferences.setMockInitialValues({});
      final preferences = await SharedPreferences.getInstance();
      final database = QhDatabase.inMemory();
      addTearDown(database.close);
      final credentials = MemoryAgentCredentialStore();
      final client = _FakeSyncClient();

      ProviderContainer build() => ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(preferences),
          qhDatabaseProvider.overrideWithValue(database),
          syncClientProvider.overrideWithValue(client),
          agentCredentialStoreProvider.overrideWithValue(credentials),
        ],
      );

      final first = build();
      final firstSync = first.read(syncControllerProvider.notifier);
      await firstSync.authenticate(
        serverUrl: 'https://tasks.example.com',
        email: 'me@example.com',
        password: 'password-123',
      );
      expect(first.read(syncControllerProvider).authenticated, isTrue);
      first.dispose();

      final restarted = build();
      addTearDown(restarted.dispose);
      final outcome = await restarted
          .read(syncControllerProvider.notifier)
          .pullToRefresh();
      final state = restarted.read(syncControllerProvider);

      expect(outcome, SyncPullOutcome.completed);
      expect(state.authenticated, isTrue);
      expect(state.workspaceId, 'workspace-1');
      expect(state.serverUrl, 'https://tasks.example.com');
      expect(state.email, 'me@example.com');
    },
  );

  test('signing out clears the persisted sync session', () async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final credentials = MemoryAgentCredentialStore();
    final client = _FakeSyncClient();

    ProviderContainer build() => ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(preferences),
        qhDatabaseProvider.overrideWithValue(database),
        syncClientProvider.overrideWithValue(client),
        agentCredentialStoreProvider.overrideWithValue(credentials),
      ],
    );

    final first = build();
    final firstSync = first.read(syncControllerProvider.notifier);
    await firstSync.authenticate(
      serverUrl: 'https://tasks.example.com',
      email: 'me@example.com',
      password: 'password-123',
    );
    firstSync.signOut();
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);
    first.dispose();

    final restarted = build();
    addTearDown(restarted.dispose);
    final outcome = await restarted
        .read(syncControllerProvider.notifier)
        .pullToRefresh();

    expect(outcome, SyncPullOutcome.needsAccount);
    expect(restarted.read(syncControllerProvider).authenticated, isFalse);
  });

  test('a 401 sync failure clears the persisted sync session', () async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final credentials = MemoryAgentCredentialStore();
    final client = _FakeSyncClient();

    ProviderContainer build() => ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(preferences),
        qhDatabaseProvider.overrideWithValue(database),
        syncClientProvider.overrideWithValue(client),
        agentCredentialStoreProvider.overrideWithValue(credentials),
      ],
    );

    final first = build();
    final firstSync = first.read(syncControllerProvider.notifier);
    await firstSync.authenticate(
      serverUrl: 'https://tasks.example.com',
      email: 'me@example.com',
      password: 'password-123',
    );
    client.pullErrorStatus = 401;
    await firstSync.syncNow();
    expect(first.read(syncControllerProvider).authenticated, isFalse);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    first.dispose();

    final restarted = build();
    addTearDown(restarted.dispose);
    final outcome = await restarted
        .read(syncControllerProvider.notifier)
        .pullToRefresh();

    expect(outcome, SyncPullOutcome.needsAccount);
    expect(restarted.read(syncControllerProvider).authenticated, isFalse);
  });
}

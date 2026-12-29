// Foreground sync lifecycle, queue isolation and conflict-dialog coverage.
// Each provider container has an isolated database and a synthetic session.
// The real HTTP path runs separately in tool/sync_smoke.dart.
import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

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
  _FakeSyncClient({this.rejectTitle = '', super.client});
  bool history = false;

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
  bool timeSupport = false;
  Future<void> Function(List<Map<String, Object?>>)? pushHook;
  final sentIds = <String>[];
  Future<SyncPullPage> Function(int)? nextPage;
  int rejectionStatus = 422;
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
    return nextPage?.call(sinceRevision) ?? _emptyPull();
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
    return SyncMetadataSnapshot(
      revision: 0,
      categoryWrites: false,
      raw: {
        'capabilities': [
          if (timeSupport) 'task-time-unknown-v1',
          if (history) 'task-history-v1',
        ],
      },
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
    await pushHook?.call(mutations);
    sentIds.addAll(mutations.map((r) => r['mutation_id'] as String));
    final entities = <Map<String, dynamic>>[];
    final accepted = <String>[];
    for (final mutation in mutations) {
      final entity =
          jsonDecode(mutation['payload'] as String) as Map<String, dynamic>;
      final title = entity['title'] as String? ?? '';
      pushedTitles.add(title);
      if (rejectTitle.isNotEmpty && title == rejectTitle) {
        throw SyncApiException('服务器拒绝了这条修改', statusCode: rejectionStatus);
      }
      final base = mutation['base_version'] as int? ?? 0;
      accepted.add(mutation['mutation_id'] as String);
      entities.add({
        'id': mutation['entity_id'],
        'title': title,
        'note': entity['note'] ?? '',
        'parentId': entity['parentId'],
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
  for (final code in [400, 413]) {
    test(
      '06 isolate an invalid entity $code without losing pending work or blocking cleanup',
      () async {
        SharedPreferences.setMockInitialValues({});
        final db = QhDatabase.inMemory();
        addTearDown(db.close);
        var cleared = false;
        final client = _FakeSyncClient(
          rejectTitle: '超限',
          client: MockClient((req) async {
            final data = jsonDecode(req.body) as Map;
            if (req.url.path.endsWith('pull')) {
              return http.Response(
                '{"events":[],"texts":[],"redactions":[],"cursor":0,"hasMore":false,"version":1}',
                200,
              );
            }
            if (data.containsKey('redactions')) cleared = true;
            return http.Response(
              jsonEncode({'accepted': (data.values.first as List).length}),
              200,
            );
          }),
        )..rejectionStatus = code;
        final c = await _container(
          client,
          db,
          await SharedPreferences.getInstance(),
        );
        client.history = true;
        final r = c.read(taskRepositoryProvider);
        final bad = r.createTask(const TaskDraft(title: '超限'));
        r.saveTask(bad.copyWith(title: '同一任务后续修改'));
        final good = r.createTask(const TaskDraft(title: '正常'));
        r.cleanHistory(clearText: true);
        await c.read(syncControllerProvider.notifier).syncNow();
        expect(r.pendingMutations().map((e) => e['entity_id']).toList(), [
          bad.id,
          bad.id,
        ]);
        expect(r.findById(good.id)!.dirty, isFalse);
        expect(r.findById(bad.id)!.dirty, isTrue);
        expect(cleared, isTrue);
        expect(c.read(syncControllerProvider).error, isNotEmpty);
        await c.read(syncControllerProvider.notifier).syncNow();
        expect(r.pendingMutations(), hasLength(2));
      },
    );
  }
  test(
    '01 real SyncController refreshes committed pages when history returns HTTP 500',
    () async {
      SharedPreferences.setMockInitialValues({});
      final db = QhDatabase.inMemory();
      addTearDown(db.close);
      var calls = 0;
      final client = _FakeSyncClient(
        client: MockClient((r) async {
          expect(r.url.path, '/v1/history/pull');
          calls++;
          return http.Response('{"error":{"message":"offline"}}', 500);
        }),
      );
      final container = await _container(
        client,
        db,
        await SharedPreferences.getInstance(),
      );
      final store = container.read(taskControllerProvider.notifier);
      final t = store.createTask(const TaskDraft(title: '甲', note: '原稿'));
      await container.read(syncControllerProvider.notifier).syncNow();
      client.history = true;
      client.onPull = () => db.raw.execute(
        'UPDATE tasks SET note=?, version=version+1 WHERE id=?',
        ['另一端的新稿', t.id],
      );
      await container.read(syncControllerProvider.notifier).syncNow();
      expect(calls, 1);
      expect(
        container.read(taskControllerProvider).tasks.single.note,
        '另一端的新稿',
      );
    },
  );

  test(
    'held creates keep child and grandchild intent through upgrade and replay',
    () async {
      SharedPreferences.setMockInitialValues({});
      final db = QhDatabase.inMemory();
      addTearDown(db.close);
      final client = _FakeSyncClient();
      final c = await _container(
        client,
        db,
        await SharedPreferences.getInstance(),
      );
      final r = TaskRepository(db);
      final parent = r.createTask(const TaskDraft(title: '旧档父任务'));
      final child = r.createTask(TaskDraft(title: '子任务', parentId: parent.id));
      final grand = r.createTask(TaskDraft(title: '下级', parentId: child.id));
      final source = r.pendingMutations().first;
      final old = jsonDecode(source['payload'] as String)
        ..['completed'] = true
        ..['status'] = 'completed'
        ..['completedAt'] = null;
      db.raw.execute('UPDATE sync_outbox SET payload=? WHERE entity_id=?', [
        jsonEncode(old),
        parent.id,
      ]);
      final ids = r.pendingMutations().map((v) => v['mutation_id']).toList();
      r.createTask(const TaskDraft(title: '正常任务'));
      final sync = c.read(syncControllerProvider.notifier);
      await sync.syncNow();
      expect(client.pushedTitles, ['正常任务']);
      expect(r.pendingMutations().map((row) => row['mutation_id']), ids);
      client.timeSupport = true;
      await sync.syncNow();
      expect(client.sentIds.sublist(1), ids);
      expect(r.pendingMutations(), isEmpty);
      expect(r.findById(grand.id)!.parentId, child.id);
      expect(r.findById(child.id)!.parentId, parent.id);
    },
  );
  for (final conflict in [true, false]) {
    test(
      'late push error after logout cannot mutate the queue conflict=$conflict',
      () async {
        SharedPreferences.setMockInitialValues({});
        final db = QhDatabase.inMemory();
        addTearDown(db.close);
        final client = _FakeSyncClient();
        final c = await _container(
          client,
          db,
          await SharedPreferences.getInstance(),
        );
        final r = TaskRepository(db);
        final row = r.createTask(const TaskDraft(title: '未发记录'));
        final id = r.pendingMutations().single['mutation_id'];
        final sync = c.read(syncControllerProvider.notifier);
        client.pushHook = (rows) async {
          sync.signOut();
          if (conflict) {
            throw SyncConflictException(
              revision: 2,
              conflicts: [
                {
                  'mutationId': id,
                  'serverEntity': {'id': row.id, 'title': '另一版', 'version': 2},
                },
              ],
            );
          }
          throw const SyncApiException(
            'purged',
            code: 'TASK_PURGED',
            statusCode: 409,
          );
        };
        await sync.syncNow();
        expect(r.listConflicts(), isEmpty);
        expect(r.pendingMutations().single['mutation_id'], id);
        expect(r.findById(row.id)!.purged, isFalse);
      },
    );
  }
  test(
    'push purge removes a stale title even when a later pull fails',
    () async {
      SharedPreferences.setMockInitialValues({});
      final db = QhDatabase.inMemory();
      addTearDown(db.close);
      final client = _FakeSyncClient();
      final c = await _container(
        client,
        db,
        await SharedPreferences.getInstance(),
      );
      c
          .read(taskControllerProvider.notifier)
          .createTask(const TaskDraft(title: '清除后不可见'));
      client.pushHook = (rows) async {
        client.nextPage = (since) async => throw const SyncApiException('网络中断');
        throw const SyncApiException(
          'purged',
          code: 'TASK_PURGED',
          statusCode: 409,
        );
      };
      await c.read(syncControllerProvider.notifier).syncNow();
      expect(TaskRepository(db).listActive(), isEmpty);
      expect(c.read(taskControllerProvider).tasks, isEmpty);
    },
  );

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

  testWidgets('历史记录与存储会在清理前确认，取消后旧文仍可用', (tester) async {
    final (repo, _, container) = await setupFolders();
    final task = repo.createTask(const TaskDraft(title: '布展', note: '原稿'));
    repo.saveTask(task.copyWith(note: '改稿'));
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(theme: QhTheme.light(), home: const SyncPage()),
      ),
    );
    await tester.pumpAndSettle();
    final entry = find.text('历史记录与存储');
    await tester.scrollUntilVisible(entry, 150);
    // The matrix section can put this row below the first viewport. Wait
    // for the scroll offset to be laid out before testing the tap target.
    await tester.pumpAndSettle();
    expect(entry.hitTestable(), findsOneWidget);
    await tester.tap(entry);
    await tester.pumpAndSettle();
    expect(find.text('30 天'), findsOneWidget);
    await tester.tap(find.text('清理历史文字'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(
      repo.activities(taskId: task.id, includeText: true).first.before,
      '原稿',
    );
    await tester.tap(find.text('清理历史文字'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('确认清理'));
    await tester.pumpAndSettle();
    expect(repo.activities(taskId: task.id).first.expired, isTrue);
    expect(repo.findById(task.id)!.note, '改稿');
  });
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
    'legacy server defers unknown completions while unrelated tasks progress',
    () async {
      SharedPreferences.setMockInitialValues({});
      final db = QhDatabase.inMemory();
      addTearDown(db.close);
      final client = _FakeSyncClient();
      final c = await _container(
        client,
        db,
        await SharedPreferences.getInstance(),
      );
      final repo = TaskRepository(db);
      final old = repo.createTask(const TaskDraft(title: '未记录时刻'));
      final raw = repo.pendingMutations().single['payload'] as String;
      final payload = jsonDecode(raw)
        ..['status'] = 'completed'
        ..['completed'] = true
        ..['completedAt'] = null;
      db.raw.execute('UPDATE sync_outbox SET payload=? WHERE entity_id=?', [
        jsonEncode(payload),
        old.id,
      ]);
      repo.createTask(const TaskDraft(title: '可推送'));
      await c.read(syncControllerProvider.notifier).syncNow();
      expect(client.pushedTitles, contains('可推送'));
      expect(client.pushedTitles, isNot(contains('未记录时刻')));
      expect(repo.pendingMutations().single['entity_id'], old.id);
      expect(c.read(syncControllerProvider).error, contains('升级'));
    },
  );
  test(
    'a staged removal resumes on retry and a committed removal survives a later error',
    () async {
      SharedPreferences.setMockInitialValues({});
      final db = QhDatabase.inMemory();
      addTearDown(db.close);
      final client = _FakeSyncClient();
      final c = await _container(
        client,
        db,
        await SharedPreferences.getInstance(),
      );
      final repo = TaskRepository(db);
      Map<String, dynamic> change(int version) => {
        'entityType': 'task',
        'entityId': 'gone',
        'operation': version == 1 ? 'upsert' : 'delete',
        'entity': {
          'id': 'gone',
          'projectId': 'inbox',
          'title': '需消失',
          'version': version,
          if (version == 2) 'deletedAt': '2026-12-24T00:00:00Z',
        },
      };
      repo.applyRemotePage([change(1)], 1);
      c.read(taskControllerProvider.notifier).refresh();
      expect(c.read(taskControllerProvider).tasks.single.id, 'gone');
      client.nextPage = (since) async {
        if (since == 1) {
          return SyncPullPage(changes: [change(2)], revision: 2, hasMore: true);
        }
        throw const SyncApiException('第二页失败');
      };
      final sync = c.read(syncControllerProvider.notifier);
      await sync.syncNow();
      // The new target protocol cannot expose an incomplete purge history.
      expect(c.read(syncControllerProvider).error, contains('第二页失败'));
      expect(repo.readSyncState().lastRevision, 1);
      expect(repo.listActive().single.id, 'gone');
      expect(c.read(taskControllerProvider).tasks.single.id, 'gone');
      var resumed = false;
      client.nextPage = (since) async {
        expect(since, 2);
        if (!resumed) {
          resumed = true;
          return const SyncPullPage(changes: [], revision: 2, hasMore: false);
        }
        expect(c.read(taskControllerProvider).tasks, isEmpty);
        throw const SyncApiException('提交后再次拉取失败');
      };
      await sync.syncNow();
      expect(resumed, isTrue);
      expect(c.read(syncControllerProvider).error, contains('提交后再次拉取失败'));
      expect(repo.readSyncState().lastRevision, 2);
      expect(repo.listActive(), isEmpty);
      expect(c.read(taskControllerProvider).tasks, isEmpty);
    },
  );

  test(
    'archived and rejected edits remain pending until the project is restored',
    () async {
      SharedPreferences.setMockInitialValues({});
      final db = QhDatabase.inMemory();
      addTearDown(db.close);
      final client = _FakeSyncClient();
      final c = await _container(
        client,
        db,
        await SharedPreferences.getInstance(),
      );
      final repo = TaskRepository(db);
      repo.ensureProjectMetadata(id: 'shelved', name: '已归档');
      final old = repo.createTask(
        const TaskDraft(title: '离线先建', projectId: 'shelved'),
      );
      db.raw.execute("UPDATE projects SET archived=1 WHERE id='shelved'");
      repo.createTask(const TaskDraft(title: '无关变更'));
      final ctl = c.read(syncControllerProvider.notifier);
      await ctl.syncNow();
      expect(client.pushedTitles, contains('无关变更'));
      expect(client.pushedTitles, isNot(contains('离线先建')));
      expect(repo.pendingMutations().single['entity_id'], old.id);
      db.raw.execute("UPDATE projects SET archived=0 WHERE id='shelved'");
      await ctl.syncNow();
      expect(client.pushedTitles.where((v) => v == '离线先建'), hasLength(1));
      expect(repo.pendingMutations(), isEmpty);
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

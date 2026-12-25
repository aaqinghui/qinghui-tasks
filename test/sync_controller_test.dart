import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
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

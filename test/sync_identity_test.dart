// The same public address and ws_default can belong to a replacement server.
// Exercise the production auth and request headers using a mock HTTP boundary.
// A stale login must not make data requests after the server identity changes.
import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:qinghui_tasks/app/app_preferences.dart';
import 'package:qinghui_tasks/application/agent_controller.dart';
import 'package:qinghui_tasks/application/sync_controller.dart';
import 'package:qinghui_tasks/application/task_controller.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/data/sync/qinghui_sync_client.dart';
import 'package:qinghui_tasks/platform/agent_credentials.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'server identity must be verified before using an old cursor or queue',
    () async {
      final db = QhDatabase.inMemory();
      addTearDown(db.close);
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final data = <http.Request>[];
      var instance = 'serverA';
      final api = QinghuiSyncClient(
        client: MockClient((r) async {
          http.Response reply(Map<String, Object> j) => http.Response(
            jsonEncode(j),
            200,
            headers: {'content-type': 'application/json'},
          );
          if (r.url.path.endsWith('/login')) {
            return reply({
              'instanceId': instance,
              'token': 'synthetic',
              'user': {'id': 'u'},
              'workspace': {'id': 'ws_default', 'revision': 0},
            });
          }
          if (r.url.path.endsWith('/me')) {
            return reply({
              'instanceId': instance,
              'workspaceId': 'ws_default',
              'userId': 'u',
              'capabilities': ['sync-target-v1', 'final-purge-v1'],
              'revision': 0,
            });
          }
          data.add(r);
          if (r.url.path.endsWith('/metadata')) {
            return reply({
              'revision': 0,
              'categories': [],
              'projects': [],
              'folders': [],
              'filters': [],
            });
          }
          return reply({
            'changes': [],
            'revision': 0,
            'hasMore': false,
            'cursor': 0,
            'nextCursor': 0,
          });
        }),
      );
      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          qhDatabaseProvider.overrideWithValue(db),
          agentCredentialStoreProvider.overrideWithValue(
            MemoryAgentCredentialStore(),
          ),
          syncClientProvider.overrideWithValue(api),
        ],
      );
      addTearDown(container.dispose);
      final controller = container.read(syncControllerProvider.notifier);
      await controller.authenticate(
        serverUrl: 'https://qh.example.org',
        email: 'a@example.org',
        password: 'fixture',
      );
      expect(data, isNotEmpty);
      for (final r in data) {
        expect(r.headers['X-Qinghui-Instance'], 'serverA');
        expect(r.headers['X-Qinghui-User'], 'u');
        expect(r.headers['X-Qinghui-Workspace'], 'ws_default');
      }
      data.clear();
      instance = 'serverB';
      final before = TaskRepository(db).readSyncState().lastRevision;
      await controller.syncNow();
      expect(data, isEmpty);
      expect(TaskRepository(db).readSyncState().lastRevision, before);
      expect(TaskRepository(db).ledger.phase, 'paused');
    },
  );
}

// Started by TestUnifiedRepository against the test server's loopback port.
// Strip only the optional capability on the first run to exercise the actual
// Flutter controller, then restart from disk and replay on the upgraded server.
import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';
import 'package:qinghui_tasks/app/app_preferences.dart';
import 'package:qinghui_tasks/application/agent_controller.dart';
import 'package:qinghui_tasks/application/sync_controller.dart';
import 'package:qinghui_tasks/application/task_controller.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/data/sync/qinghui_sync_client.dart';
import 'package:qinghui_tasks/domain/models/task.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';
import 'package:qinghui_tasks/domain/services/task_statistics.dart';
import 'package:qinghui_tasks/platform/agent_credentials.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Transport extends http.BaseClient {
  _Transport(this.client, this.base, this.legacy);
  final http.Client client;
  final Uri base;
  final bool legacy;
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    if (request.url.origin != base.origin) throw StateError('loopback only');
    request.followRedirects = false;
    if (legacy) {
      request.headers['X-Qinghui-Capabilities'] = 'project-folder-sync';
    }
    return client.send(request);
  }
}

void main() {
  final url = Platform.environment['QH_TEST_SERVER'] ?? '';
  final base = Uri.parse(url);
  if (base.host != '127.0.0.1' || base.scheme != 'http' || !base.hasPort) {
    throw StateError('Run through the isolated Go integration fixture.');
  }
  final network = IOClient(HttpClient());
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'held parent and descendants replay after upgrade and restart',
    () async {
      final dir = Directory.systemTemp.createTempSync('qh-queue-');
      addTearDown(() {
        network.close();
        dir.deleteSync(recursive: true);
      });
      final email =
          'queue-${DateTime.now().microsecondsSinceEpoch}@example.com';
      final date = DateTime.utc(2026, 12, 21, 10);
      Task item(String id, {String? parent}) => Task(
        id: id,
        title: id,
        parentId: parent,
        status: id == 'root-clock' || id == 'deferred-leaf'
            ? TaskStatus.completed
            : TaskStatus.open,
        createdAt: date,
        updatedAt: date,
      );
      final keys = <String>{};
      Future<void> run(int step) async {
        final db = QhDatabase.open(
          '${dir.path}/${step < 2 ? 'a' : 'b'}.sqlite',
        );
        SharedPreferences.setMockInitialValues({});
        final c = ProviderContainer(
          overrides: [
            qhDatabaseProvider.overrideWithValue(db),
            sharedPreferencesProvider.overrideWithValue(
              await SharedPreferences.getInstance(),
            ),
            agentCredentialStoreProvider.overrideWithValue(
              MemoryAgentCredentialStore(),
            ),
            syncClientProvider.overrideWithValue(
              QinghuiSyncClient(client: _Transport(network, base, step == 0)),
            ),
          ],
        );
        try {
          final repo = TaskRepository(db);
          if (step == 0) {
            repo.importTasks([
              item('grand-clock', parent: 'child-clock'),
              item('child-clock', parent: 'root-clock'),
              item('root-clock'),
            ]);
            keys.addAll(
              repo.pendingMutations().map((e) => e['mutation_id'] as String),
            );
            repo.createTask(const TaskDraft(title: '独立任务'));
            repo.importTasks([
              item('parent-to-remove'),
              item('surviving-child', parent: 'parent-to-remove'),
            ]);
            repo.moveToTrash('parent-to-remove');
            // Here only the grandchild needs the newer time capability.
            repo.importTasks([
              item('deferred-root'),
              item('deferred-middle', parent: 'deferred-root'),
              item('deferred-leaf', parent: 'deferred-middle'),
            ]);
            repo.moveToTrash('deferred-root');
            for (final r in repo.pendingMutations()) {
              if (r['entity_id'] == 'deferred-leaf' ||
                  (r['entity_id'] == 'deferred-root' &&
                      r['operation'] == 'delete')) {
                keys.add(r['mutation_id'] as String);
              }
            }
          }
          if (step == 1) {
            expect(
              repo.pendingMutations().map((e) => e['mutation_id']).toSet(),
              keys,
            );
            // This second chain has no legacy hold. Only acknowledgement
            // order delays the fourth level, which must precede root deletion.
            repo.importTasks([
              item('fresh-root'),
              item('fresh-child', parent: 'fresh-root'),
              item('fresh-grand', parent: 'fresh-child'),
              item('fresh-last', parent: 'fresh-grand'),
            ]);
            repo.moveToTrash('fresh-root');
          }
          await c
              .read(syncControllerProvider.notifier)
              .authenticate(
                serverUrl: url,
                email: email,
                password: 'fixture-password',
                register: step == 0,
              );
          final result = c.read(syncControllerProvider);
          expect(repo.findById('parent-to-remove')!.deleted, isTrue);
          final survivor = repo.findById('surviving-child');
          expect(survivor?.isOpen, isTrue);
          expect(survivor?.parentId, 'parent-to-remove');
          final stats = TaskStatistics.build(
            repo.listActive().where(
              (t) => t.id == 'parent-to-remove' || t.id == 'surviving-child',
            ),
            period: StatisticsPeriod.at(date.toLocal()),
            now: date.add(const Duration(days: 1)),
          );
          expect(stats[StatMetric.created].single.id, 'surviving-child');
          expect(result.authenticated, isTrue, reason: result.error);
          if (step == 0) {
            expect(result.error, contains('升级'));
            expect(
              repo.pendingMutations().map((e) => e['mutation_id']).toSet(),
              keys,
            );
          } else {
            expect(result.error, isEmpty);
            expect(repo.pendingMutations(), isEmpty);
            expect(repo.findById('root-clock')!.completedAt, isNull);
            for (final root in ['deferred-root', 'fresh-root']) {
              expect(repo.findById(root)!.deleted, isTrue);
            }
            for (final (id, parent) in [
              ('deferred-leaf', 'deferred-middle'),
              ('deferred-middle', 'deferred-root'),
              ('fresh-child', 'fresh-root'),
              ('fresh-grand', 'fresh-child'),
              ('fresh-last', 'fresh-grand'),
            ]) {
              final row = repo.findById(id, includeDeleted: false)!;
              expect(row.parentId, parent);
              expect(row.completed, id == 'deferred-leaf');
              expect(row.completedAt, isNull);
            }
            final subtree = TaskStatistics.build(
              repo.listActive().where(
                (t) =>
                    t.id.startsWith('deferred-') || t.id.startsWith('fresh-'),
              ),
              period: StatisticsPeriod.at(date.toLocal()),
              now: date.add(const Duration(days: 1)),
            );
            expect(subtree[StatMetric.created], hasLength(5));
            expect(
              subtree[StatMetric.unknownFinished].single.id,
              'deferred-leaf',
            );
            expect(repo.findById('child-clock')!.parentId, 'root-clock');
            expect(repo.findById('grand-clock')!.parentId, 'child-clock');
            expect(
              repo.listActive().where((t) => t.title == '独立任务'),
              hasLength(1),
            );
          }
        } finally {
          c.dispose();
          db.close();
        }
      }

      await run(0);
      await run(1);
      await run(2);
    },
  );
}

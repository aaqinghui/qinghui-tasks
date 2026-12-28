// Run only via the isolated Go fixture in scripts/check-all.sh integration.
// The two independent Flutter containers exercise the production sync order,
// metadata readback, public organizer actions, and retry of legacy payloads.
import 'dart:convert';
import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/app/app_preferences.dart';
import 'package:qinghui_tasks/application/agent_controller.dart';
import 'package:qinghui_tasks/application/organizer_controller.dart';
import 'package:qinghui_tasks/application/sync_controller.dart';
import 'package:qinghui_tasks/application/task_controller.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';
import 'package:qinghui_tasks/platform/agent_credentials.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const server = String.fromEnvironment('QH_TEST_SERVER');
  final uri = Uri.parse(server);
  if (uri.scheme != 'http' ||
      uri.host != '127.0.0.1' ||
      !uri.hasPort ||
      uri.userInfo.isNotEmpty) {
    throw StateError('An isolated loopback fixture is required');
  }
  for (final mode in [
    'direct',
    'renamed',
    'reuse',
    'legacy',
    'offline',
    'offlineReuse',
  ]) {
    test('SyncController tag lifecycle $mode', () async {
      final previous = HttpOverrides.current;
      HttpOverrides.global = null;
      addTearDown(() {
        HttpOverrides.global = previous;
      });
      final email =
          'local-$mode-${DateTime.now().microsecondsSinceEpoch}@example.com';
      Future<ProviderContainer> device(bool register) async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final db = QhDatabase.inMemory();
        addTearDown(db.close);
        final c = ProviderContainer(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            qhDatabaseProvider.overrideWithValue(db),
            agentCredentialStoreProvider.overrideWithValue(
              MemoryAgentCredentialStore(),
            ),
          ],
        );
        addTearDown(c.dispose);
        await c
            .read(syncControllerProvider.notifier)
            .authenticate(
              serverUrl: server,
              email: email,
              password: 'test-only-$mode-2026',
              register: register,
            );
        expect(c.read(syncControllerProvider).error, isEmpty);
        return c;
      }

      final a = await device(true), b = await device(false);
      final ar = a.read(taskRepositoryProvider),
          br = b.read(taskRepositoryProvider);
      final sa = a.read(syncControllerProvider.notifier),
          sb = b.read(syncControllerProvider.notifier);
      final organizer = b.read(organizerControllerProvider.notifier);
      final old = ar.saveTag(name: '校对', projectId: 'inbox');
      final task = ar.createTask(TaskDraft(title: '初稿', labels: [old.id]));
      await sa.syncNow();
      await sb.syncNow();
      expect(a.read(syncControllerProvider).error, isEmpty);
      expect(b.read(syncControllerProvider).error, isEmpty);
      expect(br.findById(task.id)!.labels, [old.id]);
      if (mode == 'renamed') {
        final version = ar.findById(task.id)!.version;
        ar.applyRemotePage([
          {
            'entityType': 'task',
            'entityId': task.id,
            'entity': {
              'id': task.id,
              'version': version,
              'title': task.title,
              'tagNames': [old.name],
            },
          },
        ], ar.readSyncState().lastRevision);
        expect(ar.findById(task.id)!.labels, [old.name]);
        organizer.saveTag(id: old.id, projectId: 'inbox', name: '校验');
        await sb.syncNow();
        await sa.syncNow();
        expect(ar.findById(task.id)!.labels, [old.id]);
        expect(ar.pendingMutations(), isEmpty);
      }
      if (mode.startsWith('offline')) {
        br.saveTask(br.findById(task.id)!.copyWith(note: '离线修改'));
      }
      final reuse = mode == 'reuse' || mode == 'offlineReuse';
      organizer.deleteTag(old.id);
      if (mode == 'legacy') {
        final out = br.pendingOrganizerMutations().single;
        final data =
            jsonDecode(out['payload'] as String) as Map<String, dynamic>;
        data['id'] = old.id;
        b.read(qhDatabaseProvider).raw.execute(
          'UPDATE organizer_outbox SET payload=? WHERE mutation_id=?',
          [jsonEncode(data), out['mutation_id']],
        );
      }
      if (!reuse) {
        await sb.syncNow();
        await sa.syncNow();
        expect(b.read(syncControllerProvider).error, isEmpty);
        expect(ar.listTags(), isEmpty);
        expect(br.pendingOrganizerMutations(), isEmpty);
      }
      br.saveTask(br.findById(task.id)!.copyWith(title: '标题已修改'));
      br.setCompleted(task.id, true);
      final fresh = reuse
          ? organizer.saveTag(projectId: 'inbox', name: old.name)
          : null;
      final added = fresh == null
          ? null
          : br.createTask(TaskDraft(title: '新标签', labels: [fresh.id]));
      for (var round = 0; round < 2; round++) {
        await sb.syncNow();
        await sa.syncNow();
        for (final device in [a, b]) {
          final repo = device.read(taskRepositoryProvider);
          expect(device.read(syncControllerProvider).error, isEmpty);
          expect(repo.pendingMutations(), isEmpty);
          expect(repo.pendingOrganizerMutations(), isEmpty);
          final saved = repo.findById(task.id)!;
          expect(saved.labels, isEmpty);
          expect(saved.completed, isTrue);
          if (mode.startsWith('offline')) expect(saved.note, '离线修改');
          expect(saved.title, '标题已修改');
          expect(
            repo.listTags().where((t) => t.id == old.id || t.name == old.id),
            isEmpty,
          );
          if (added != null) {
            expect(repo.listTags().single.id, fresh!.id);
            expect(repo.findById(added.id)!.labels, [fresh.id]);
          } else {
            expect(repo.listTags(), isEmpty);
          }
        }
      }
    });
  }
}

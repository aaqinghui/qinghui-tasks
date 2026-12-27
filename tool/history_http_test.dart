// Run with Go TestHistoryFlutterRoundTrip. The Go fixture owns the temporary
// workspace, loopback URL and server lifetime. Only test accounts are used.
// Assertions exercise two independent local databases and real HTTP receipts.
import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:qinghui_tasks/data/backup/backup_service.dart';
import 'package:qinghui_tasks/domain/models/task.dart';
import 'package:qinghui_tasks/domain/services/recurrence.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/data/sync/qinghui_sync_client.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';

void main() {
  test(
    'two local databases exchange a history and restore without an echo',
    () async {
      const base = String.fromEnvironment('QH_HISTORY_TEST_SERVER');
      expect(Uri.parse(base).host, '127.0.0.1');
      final client = QinghuiSyncClient();
      final login = await client.login(
        serverUrl: base,
        email: 'test@example.com',
        password: 'secret123',
        deviceId: 'device-history',
      );
      final meta = await client.fetchMetadata(
        serverUrl: base,
        token: login.token,
        deviceId: 'device-history',
      );
      expect(meta.capabilities, contains('task-history-v1'));
      final dbA = QhDatabase.inMemory(), dbB = QhDatabase.inMemory();
      addTearDown(dbA.close);
      addTearDown(dbB.close);
      var a = TaskRepository(dbA);
      final b = TaskRepository(dbB);
      final target = historyHttpTarget(base, login.workspaceId);
      for (final repo in [a, b]) {
        repo.configureSync(serverUrl: base, workspaceId: login.workspaceId);
        repo.applyRemoteMetadata(meta.raw);
      }
      Future<void> round(TaskRepository repo) async {
        final device = repo == a ? 'history-a' : 'history-b';
        final pending = repo.pendingMutations();
        if (pending.isNotEmpty) {
          final result = await client.push(
            serverUrl: base,
            token: login.token,
            deviceId: device,
            baseRevision: repo.readSyncState().lastRevision,
            mutations: repo.attachHistory(pending),
          );
          repo.acknowledgeTaskPush(sent: pending, entities: result.entities);
        }
        final page = await client.pull(
          serverUrl: base,
          token: login.token,
          deviceId: device,
          sinceRevision: repo.readSyncState().lastRevision,
        );
        repo.applyRemotePage(
          page.changes,
          page.revision,
          folderSyncEnabled: true,
          deviceId: device,
        );
        await client.exchangeHistory(
          repo,
          serverUrl: base,
          token: login.token,
          deviceId: device,
          target: target,
          allowText: true,
          checkSession: () {},
        );
      }

      final task = a.withHistoryContext(
        () => a.createTask(const TaskDraft(title: '出行', note: '旧文')),
        source: 'assistant',
      );
      await round(a);
      a.saveTask(a.findById(task.id)!.copyWith(note: '新文'));
      await round(a);
      await round(b);
      expect(b.findById(task.id)!.note, '新文');
      expect(b.activities(taskId: task.id).last.source, 'assistant');
      expect(
        b.activities(taskId: task.id, includeText: true).first.before,
        isNull,
      );
      a.allowHistoryText(target, true);
      b.allowHistoryText(target, true);
      await round(a);
      await round(b);
      final log = b.activities(taskId: task.id, includeText: true);
      expect(log, hasLength(2));
      expect(log.first.before, '旧文');
      b.restoreHistory(b.previewHistory(log.first.id));
      await round(b);
      await round(a);
      await round(b);
      expect(a.findById(task.id)!.note, '旧文');
      expect(a.activities(taskId: task.id), hasLength(3));
      a.cleanHistory(clearText: true);
      await round(a);
      await round(b);
      expect(
        b.activities(taskId: task.id, includeText: true).first.expired,
        isTrue,
      );
      // Legacy data has no create event. The identity must survive a server
      // that returns RFC3339 seconds and fills implicit recurrence defaults.
      final old = QhDatabase.inMemory();
      addTearDown(old.close);
      final legacy = TaskRepository(
        old,
        clock: () => DateTime.fromMillisecondsSinceEpoch(
          (DateTime.now().millisecondsSinceEpoch ~/ 1000) * 1000 + 752,
          isUtc: true,
        ),
      );
      final t = legacy.createTask(
        TaskDraft(
          title: '旧版日程',
          note: '系列内容',
          dueDate: DateTime(2026, 1, 5),
          repeatKind: TaskRepeatKind.daily,
        ),
      );
      final file = jsonDecode(
        BackupService(legacy).exportJson(includeHistory: false),
      );
      file['tasks'][0]['repeatJson'] = '{"type":"daily"}';
      BackupService(a).importJson(jsonEncode(file));
      expect(a.activities(taskId: t.id), isEmpty);
      a.setOccurrenceOverride(t.id, '2026-01-06', {'note': '修改的当日内容'});
      await round(a);
      await round(b);
      final event = b
          .activities(taskId: t.id, kinds: {'note'}, includeText: true)
          .single;
      expect(event.originalDate, '2026-01-06');
      final preview = b.previewHistory(event.id);
      expect(preview.target, '系列内容');
      expect(preview.current, '修改的当日内容');
      b.restoreHistory(preview);
      await round(b);
      await round(a);
      for (final r in [a, b]) {
        final task = r.findById(t.id)!;
        expect(task.note, '系列内容');
        expect(
          RecurrenceProjector.occurrenceAt(task, DateTime(2026, 1, 6))!.note,
          '系列内容',
        );
        expect(
          RecurrenceProjector.occurrenceAt(task, DateTime(2026, 1, 7))!.note,
          '系列内容',
        );
        expect(r.activities(taskId: t.id, kinds: {'create'}), isEmpty);
      }
      final v18 = legacy.createTask(
        TaskDraft(
          title: 'v18 实例',
          note: 'v18 旧稿',
          dueDate: DateTime(2026, 1, 5),
          repeatKind: TaskRepeatKind.daily,
        ),
      );
      final oldFile = jsonDecode(
        BackupService(legacy).exportJson(includeHistory: false),
      );
      oldFile['tasks'].removeWhere((v) => v['id'] != v18.id);
      oldFile['tasks'][0]['repeatJson'] = '{"type":"daily"}';
      BackupService(a).importJson(jsonEncode(oldFile));
      a.setOccurrenceOverride(v18.id, '2026-01-12', {'note': 'v18 新稿'});
      final oldEvent = a.activities(taskId: v18.id, kinds: {'note'}).single.id;
      final oldRule = jsonEncode([
        v18.id,
        v18.createdAt.millisecondsSinceEpoch,
        'daily',
        1,
        '2026-01-05',
        '{"type":"daily"}',
      ]);
      dbA.raw.execute(
        "UPDATE task_history_events SET body=json_set(body,'\$.seriesGeneration',?) WHERE id=?",
        ['baseline-${sha256.convert(utf8.encode(oldRule))}', oldEvent],
      );
      a = TaskRepository(dbA);
      await round(a);
      await round(b);
      expect(a.findById(v18.id)!.repeatConfig['enabled'], true);
      expect(b.findById(v18.id)!.createdAt.millisecond, 0);
      for (final r in [a, b]) {
        expect(r.activities(taskId: v18.id).map((e) => e.kind), ['note']);
        expect(r.previewHistory(oldEvent).target, 'v18 旧稿');
      }
      b.restoreHistory(b.previewHistory(oldEvent));
      await round(b);
      await round(a);
      expect(
        RecurrenceProjector.occurrenceAt(
          a.findById(v18.id)!,
          DateTime(2026, 1, 12),
        )!.note,
        'v18 旧稿',
      );
    },
  );
}

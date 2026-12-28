// Focused regressions for the seven scenarios in the final activity review.
// Exercise cross-page policy, cross-channel conflicts and legacy data with
// distinct SQLite datasets and the real history transfer service.
import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/data/backup/backup_service.dart';
import 'package:qinghui_tasks/data/sync/qinghui_sync_client.dart';
import 'package:qinghui_tasks/data/sync/s3_service.dart';
import 'package:qinghui_tasks/platform/agent_credentials.dart';
import 's3_sync_test.dart' show Bucket, config;
import 'package:qinghui_tasks/domain/models/task.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';
import 'package:qinghui_tasks/domain/services/recurrence.dart';

void main() {
  late QhDatabase x, y;
  late TaskRepository a, b;
  late DateTime now;
  const base = 'https://fixture.invalid', workspace = 'personal';
  final target = historyHttpTarget(base, workspace);
  setUp(() {
    now = DateTime.utc(2026, 1, 1);
    x = QhDatabase.inMemory();
    y = QhDatabase.inMemory();
    a = TaskRepository(x, clock: () => now);
    b = TaskRepository(y, clock: () => now);
  });
  tearDown(() {
    x.close();
    y.close();
  });
  test(
    '03 first page carries obsolete 7 day policy, last page confirms 90 days',
    () async {
      a.allowHistoryPolicy(target, true);
      b.allowHistoryPolicy(target, true);
      b.allowHistoryText(target, true);
      final t = a.createTask(const TaskDraft(title: '行程', note: '有效旧稿'));
      a.saveTask(t.copyWith(note: '新稿'));
      BackupService(b).importJson(BackupService(a).exportJson());
      now = now.add(const Duration(days: 1));
      a.setHistoryRetention(7);
      final old = a.historyBundle(target: target);
      now = now.add(const Duration(days: 1));
      a.setHistoryRetention(90);
      final current = a.historyBundle(target: target, includeText: true);
      now = now.add(const Duration(days: 6));
      var calls = 0;
      final client = QinghuiSyncClient(
        client: MockClient((r) async {
          final req = jsonDecode(r.body);
          if (r.url.path.endsWith('push')) {
            return http.Response(
              jsonEncode({'accepted': (req.values.first as List).length}),
              200,
            );
          }
          final first = req['since'] == 0;
          calls++;
          return http.Response.bytes(
            utf8.encode(
              jsonEncode({
                'version': 1,
                'events': first ? old.events : [current.events.first],
                'texts': first ? current.texts : [],
                'redactions': [],
                'cursor': first ? 64 : 65,
                'hasMore': first,
                'effectiveRetention': current.events.first,
              }),
            ),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }),
      );
      await client.exchangeHistory(
        b,
        serverUrl: base,
        token: 'token',
        deviceId: 'B',
        target: target,
        allowText: true,
        checkSession: () {},
      );
      expect(calls, greaterThanOrEqualTo(2));
      expect(b.historyRetentionDays, 90);
      expect(
        b
            .activities(taskId: t.id, kinds: {'note'}, includeText: true)
            .single
            .before,
        '有效旧稿',
      );
      expect(
        y.raw.select(
          "SELECT 1 FROM task_history_redactions WHERE kind='expired'",
        ),
        isEmpty,
      );
    },
  );
  test(
    '04 minimal legacy daily definition survives re-encoding in a v2 file',
    () {
      final t = a.createTask(
        TaskDraft(
          title: '旧日程',
          dueDate: DateTime(2026, 1, 5),
          repeatKind: TaskRepeatKind.daily,
          note: '原稿',
        ),
      );
      final file = jsonDecode(BackupService(a).exportJson());
      file['tasks'][0]['repeatJson'] = jsonEncode({'type': 'daily'});
      BackupService(b).importJson(jsonEncode(file));
      b.setOccurrenceOverride(t.id, '2026-01-06', {'note': '新稿'});
      final fresh = QhDatabase.inMemory();
      addTearDown(fresh.close);
      final c = TaskRepository(fresh, clock: () => now);
      BackupService(c).importJson(
        BackupService(
          b,
        ).exportJson(includeHistory: true, includeHistoryText: true),
      );
      final e = c.activities(taskId: t.id, kinds: {'note'}).single;
      c.restoreHistory(c.previewHistory(e.id));
      expect(
        RecurrenceProjector.occurrenceAt(
          c.findById(t.id)!,
          DateTime(2026, 1, 6),
        )!.note,
        '原稿',
      );
      expect(c.activities(kinds: {'create'}), isEmpty);
    },
  );
  test(
    '04 persisted v18 legacy daily edit survives upgrade but not a new series',
    () {
      final dir = Directory.systemTemp.createTempSync('qh-v18-edit-');
      addTearDown(() => dir.deleteSync(recursive: true));
      final path = '${dir.path}/old.sqlite';
      final t = a.createTask(
        TaskDraft(
          title: '旧日程',
          note: '旧实例',
          dueDate: DateTime(2026, 1, 5),
          repeatKind: TaskRepeatKind.daily,
        ),
      );
      final file = jsonDecode(BackupService(a).exportJson());
      file['tasks'][0]['repeatJson'] = jsonEncode({'type': 'daily'});
      final db = QhDatabase.open(path);
      late String event;
      try {
        final old = TaskRepository(db, clock: () => now);
        BackupService(old).importJson(jsonEncode(file));
        old.setOccurrenceOverride(t.id, '2026-01-12', {'note': '改后'});
        event = old.activities(kinds: {'note'}).single.id;
        // v18 hashed the stored rule verbatim, before default fields were added.
        final legacy = jsonEncode([
          t.id,
          old.findById(t.id)!.createdAt.millisecondsSinceEpoch,
          'daily',
          1,
          '2026-01-05',
          '{"type":"daily"}',
        ]);
        db.raw.execute(
          "UPDATE task_history_events SET body=json_set(body,'\$.seriesGeneration',?) WHERE id=?",
          ['baseline-${sha256.convert(utf8.encode(legacy))}', event],
        );
        db.raw.execute('PRAGMA user_version=18');
      } finally {
        db.close();
      }
      final fresh = QhDatabase.open(path);
      addTearDown(fresh.close);
      final r = TaskRepository(fresh, clock: () => now);
      expect(fresh.userVersion, QhDatabase.schemaVersion);
      r.restoreHistory(r.previewHistory(event));
      expect(
        RecurrenceProjector.occurrenceAt(
          r.findById(t.id)!,
          DateTime(2026, 1, 12),
        )!.note,
        '旧实例',
      );
      r.saveTask(r.findById(t.id)!.copyWith(repeatKind: TaskRepeatKind.weekly));
      expect(
        () => r.previewHistory(event),
        throwsA(isA<TaskValidationException>()),
      );
    },
  );
  test('05 HTTP conflict range cannot suppress an unrelated S3 version 2', () {
    a.configureSync(serverUrl: base, workspaceId: workspace);
    final t = a.createTask(const TaskDraft(title: '跨通道', note: '初稿'));
    x.raw.execute("UPDATE sync_outbox SET state='done'");
    a.saveTask(t.copyWith(note: 'A'));
    a.markMutationConflict(
      a.pendingMutations().single['mutation_id'] as String,
      {
        'id': t.id,
        'title': t.title,
        'note': '远端',
        'projectId': 'inbox',
        'categoryId': 'life',
        'version': 2,
      },
    );
    a.resolveConflictKeepingLocal(a.listConflicts().single.id);
    BackupService(b).importJson(
      BackupService(
        a,
      ).exportJson(includeHistory: true, includeHistoryText: true),
    );
    final row = b.findById(t.id)!;
    b.saveTask(row.copyWith(note: 'B 的合法新稿'));
    final bundle = b.historyBundle(includeText: true);
    final edit = bundle.events.firstWhere(
      (e) =>
          e['kind'] == 'note' &&
          !a.activities(taskId: t.id).any((v) => v.id == e['eventId']),
    );
    edit['resultVersion'] = 2;
    a.mergeHistory(bundle, target: 'example-s3-source');
    expect(
      a.activities(eventId: edit['eventId']).single.data['superseded'],
      isNull,
    );
    expect(
      a.historyBundle().events.any((e) => e['eventId'] == edit['eventId']),
      isTrue,
    );
  });
  test(
    '14 an observed local addition does not invalidate a completed milestone',
    () {
      final t = a.createTask(const TaskDraft(title: '第一项'));
      a.setCompleted(t.id, true);
      final e = a.activities(kinds: {'projectComplete'}).single;
      now = now.add(const Duration(days: 1));
      a.createTask(const TaskDraft(title: '完成之后才新建'));
      expect(a.activities(eventId: e.id).single.data['disputed'], isNot(true));
      expect(a.activities(kinds: {'projectReopen'}).single.data['cause'], e.id);
      BackupService(
        b,
      ).importJson(BackupService(a).exportJson(includeHistory: true));
      expect(b.activities(eventId: e.id).single.data['disputed'], isNot(true));
    },
  );

  test(
    '14 later additions across several clear cycles preserve their causal milestones',
    () {
      final t = a.createTask(const TaskDraft(title: 'X'));
      a.setCompleted(t.id, true);
      final first = a.activities(kinds: {'projectComplete'}).single;
      final y = a.createTask(const TaskDraft(title: 'Y'));
      a.setCompleted(y.id, true);
      a.createTask(const TaskDraft(title: 'Z'));
      expect(
        a.activities(eventId: first.id).single.data['disputed'],
        isNot(true),
      );
    },
  );

  for (final trash in [true, false]) {
    test(
      '14 a previous membership that ended before completion can return, trash=$trash',
      () {
        final first = a.createTask(const TaskDraft(title: 'X'));
        final other = a.createTask(const TaskDraft(title: 'Y'));
        if (trash) {
          a.moveToTrash(other.id);
        } else {
          final p = a.createProject(name: '暂存');
          a.saveTask(other.copyWith(projectId: p.id));
        }
        a.setCompleted(first.id, true);
        final e = a.activities(kinds: {'projectComplete'}).single;
        if (trash) {
          a.restoreFromTrash(other.id);
        } else {
          a.saveTask(a.findById(other.id)!.copyWith(projectId: 'inbox'));
        }
        expect(
          a.activities(eventId: e.id).single.data['disputed'],
          isNot(true),
        );
        BackupService(
          b,
        ).importJson(BackupService(a).exportJson(includeHistory: true));
        expect(
          b.activities(eventId: e.id).single.data['disputed'],
          isNot(true),
        );
      },
    );
    test('14 later return cannot hide a concurrent member, trash=$trash', () {
      final t = a.createTask(const TaskDraft(title: '共享的 X'));
      BackupService(
        b,
      ).importJson(BackupService(a).exportJson(includeHistory: true));
      final extra = b.createTask(const TaskDraft(title: '并发的 Y'));
      a.setCompleted(t.id, true);
      b.mergeHistory(a.historyBundle());
      final milestone = b.activities(kinds: {'projectComplete'}).single;
      expect(milestone.data['disputed'], isTrue);
      if (trash) {
        b.moveToTrash(extra.id);
        b.restoreFromTrash(extra.id);
      } else {
        final project = b.createProject(name: '暂存');
        b.saveTask(extra.copyWith(projectId: project.id));
        b.saveTask(b.findById(extra.id)!.copyWith(projectId: 'inbox'));
      }
      expect(
        b.activities(eventId: milestone.id).single.data['disputed'],
        isTrue,
      );
      expect(
        b.activities(kinds: {'projectReopen'}).single.data['cause'],
        milestone.id,
      );
    });
  }
  test('05 an unconfirmed backfill is not the losing server branch', () {
    a.configureSync(serverUrl: base, workspaceId: workspace);
    final t = a.createTask(const TaskDraft(title: '共同任务', note: '原稿'));
    BackupService(
      b,
    ).importJson(BackupService(a).exportJson(includeHistory: true));
    x.raw.execute("UPDATE sync_outbox SET state='done'");
    a.saveTask(t.copyWith(note: '本地冲突'));
    b.saveTask(b.findById(t.id)!.copyWith(note: '另一端合法操作'));
    final edit = b.activities(kinds: {'note'}).single;
    a.markMutationConflict(
      a.pendingMutations().single['mutation_id'] as String,
      {
        'id': t.id,
        'title': t.title,
        'note': '其他未关联的服务端版本',
        'projectId': 'inbox',
        'categoryId': 'life',
        'version': 2,
      },
    );
    a.commitHistoryPage(
      target,
      true,
      3,
      b.historyBundle(includeText: true),
      [],
    );
    a.resolveConflictKeepingLocal(a.listConflicts().single.id);
    expect(a.activities(eventId: edit.id).single.data['superseded'], isNull);
  });

  for (final trashY in [false, true]) {
    for (final trashX in [false, true]) {
      test(
        '14 reconstruct each member interval separately X trash=$trashX Y trash=$trashY',
        () {
          final first = a.createTask(const TaskDraft(title: 'X'));
          final other = a.createTask(const TaskDraft(title: 'Y'));
          final p = a.createProject(name: '临时清单');
          void leave(String id, bool trash) {
            if (trash) {
              a.moveToTrash(id);
            } else {
              a.saveTask(a.findById(id)!.copyWith(projectId: p.id));
            }
          }

          void enter(String id, bool trash) {
            if (trash) {
              a.restoreFromTrash(id);
            } else {
              a.saveTask(a.findById(id)!.copyWith(projectId: 'inbox'));
            }
          }

          leave(other.id, trashY);
          a.setCompleted(first.id, true);
          final e = a.activities(kinds: {'projectComplete'}).single;
          enter(other.id, trashY);
          leave(first.id, trashX);
          enter(first.id, trashX);
          expect(
            a.activities(eventId: e.id).single.data['disputed'],
            isNot(true),
          );
          BackupService(
            b,
          ).importJson(BackupService(a).exportJson(includeHistory: true));
          expect(
            b.activities(eventId: e.id).single.data['disputed'],
            isNot(true),
          );
          expect(b.findById(first.id)!.completed, isTrue);
          expect(b.findById(other.id)!.isOpen, isTrue);
        },
      );
    }
  }
  test(
    '04 v18 edit, normalized HTTP echo, reopen and backup keep a provable old baseline',
    () async {
      now = now.add(const Duration(milliseconds: 752));
      final dir = Directory.systemTemp.createTempSync('qh-v18-edit-');
      addTearDown(() => dir.deleteSync(recursive: true));
      final path = '${dir.path}/old.sqlite';
      final t = a.createTask(
        TaskDraft(
          title: '旧日程',
          note: '旧实例',
          dueDate: DateTime(2026, 1, 5),
          repeatKind: TaskRepeatKind.daily,
        ),
      );
      final file = jsonDecode(BackupService(a).exportJson());
      file['tasks'][0]['repeatJson'] = jsonEncode({'type': 'daily'});
      final db = QhDatabase.open(path);
      late String event;
      try {
        final old = TaskRepository(db, clock: () => now);
        BackupService(old).importJson(jsonEncode(file));
        old.setOccurrenceOverride(t.id, '2026-01-12', {'note': '改后'});
        event = old.activities(kinds: {'note'}).single.id;
        // v18 hashed the stored rule verbatim, before default fields were added.
        final legacy = jsonEncode([
          t.id,
          old.findById(t.id)!.createdAt.millisecondsSinceEpoch,
          'daily',
          1,
          '2026-01-05',
          '{"type":"daily"}',
        ]);
        db.raw.execute(
          "UPDATE task_history_events SET body=json_set(body,'\$.seriesGeneration',?) WHERE id=?",
          ['baseline-${sha256.convert(utf8.encode(legacy))}', event],
        );
        db.raw.execute('PRAGMA user_version=18');
      } finally {
        db.close();
      }
      final fresh = QhDatabase.open(path);
      final upgraded = TaskRepository(fresh, clock: () => now);
      try {
        final task = upgraded.findById(t.id)!;
        expect(task.createdAt.millisecond, 752);
        fresh.raw.execute("UPDATE sync_outbox SET state='done'");
        upgraded.applyRemotePage([
          {
            'entityType': 'task',
            'entityId': t.id,
            'entity': {
              'id': t.id,
              'version': task.version + 1,
              'title': task.title,
              'note': task.note,
              'projectId': 'inbox',
              'categoryId': 'life',
              'dueDate': '2026-01-05',
              'createdAt': '2026-01-01T00:00:00Z',
              'repeat': {
                ...task.repeatConfig,
                'enabled': true,
                'interval': 1,
                'until': null,
              },
            },
          },
        ], 24);
        expect(upgraded.findById(t.id)!.repeatConfig['enabled'], true);
      } finally {
        fresh.close();
      }
      final reopened = QhDatabase.open(path);
      addTearDown(reopened.close);
      final r = TaskRepository(reopened, clock: () => now);
      expect(r.previewHistory(event).target, '旧实例');
      expect(r.activities().map((event) => event.kind), ['note']);
      BackupService(b).importJson(
        BackupService(
          r,
        ).exportJson(includeHistory: true, includeHistoryText: true),
      );
      expect(b.previewHistory(event).target, '旧实例');
      expect(b.activities().map((event) => event.kind), ['note']);
      final cloud = Bucket();
      final peerDb = QhDatabase.inMemory();
      addTearDown(peerDb.close);
      final peer = TaskRepository(peerDb, clock: () => now);
      for (final repo in [b, peer]) {
        final s = S3Service(
          repo,
          MemoryAgentCredentialStore(),
          factory: (_, _, _) => cloud,
        );
        await s.save(config, 'test', 'test');
        repo.allowHistoryText(config.source, true);
        await s.sync();
      }
      expect(peer.activities().single.id, event);
      expect(peer.previewHistory(event).target, '旧实例');
      // An old server can still receive the actual edit. Preserve the proof
      // until an upgraded server advertises support for this metadata.
      final sentKinds = <String>[];
      final client = QinghuiSyncClient(
        client: MockClient((req) async {
          if (req.url.path.endsWith('/pull')) {
            return http.Response(
              jsonEncode({
                'version': 1,
                'cursor': 0,
                'hasMore': false,
                'events': [],
                'texts': [],
                'redactions': [],
              }),
              200,
            );
          }
          final values = jsonDecode(req.body).values.first as List;
          sentKinds.addAll(values.map((e) => e['kind'] as String));
          return http.Response(jsonEncode({'accepted': values.length}), 200);
        }),
      );
      await client.exchangeHistory(
        r,
        serverUrl: base,
        token: 'demo',
        deviceId: 'demo',
        target: target,
        allowText: false,
        checkSession: () {},
      );
      expect(sentKinds, ['note']);
      expect(
        r.pendingHistory(target, 'events').single['kind'],
        'seriesBaseline',
      );
      r.restoreHistory(r.previewHistory(event));
      expect(
        RecurrenceProjector.occurrenceAt(
          r.findById(t.id)!,
          DateTime(2026, 1, 12),
        )!.note,
        '旧实例',
      );
      r.saveTask(r.findById(t.id)!.copyWith(repeatKind: TaskRepeatKind.weekly));
      expect(
        () => r.previewHistory(event),
        throwsA(isA<TaskValidationException>()),
      );
    },
  );
}

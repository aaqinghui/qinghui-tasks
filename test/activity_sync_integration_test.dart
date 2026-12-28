// Integration checks for the two former version-16 database shapes and the
// common HTTP / WebDAV / S3 activity transport. A recovered text field must
// not affect the weekly review's task identity or completion counters.
import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/data/sync/webdav_service.dart';
import 'package:qinghui_tasks/platform/agent_credentials.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';
import 'package:qinghui_tasks/domain/services/task_statistics.dart';
import 'webdav_roundtrip_test.dart' show DavCloud, DavDevice;
import 'webdav_transport_test.dart' as dav;

void main() {
  for (final version in [16, 17, 18, 19]) {
    test(
      'activity v$version upgrades with original history plus an isolated ledger',
      () {
        final dir = Directory.systemTemp.createTempSync('qh-prior-history-');
        addTearDown(() => dir.deleteSync(recursive: true));
        final path = '${dir.path}/data.sqlite';
        final old = QhDatabase.open(path);
        final r = TaskRepository(old);
        final t = r.createTask(const TaskDraft(title: '旧日程', note: '原始记录'));
        r.saveTask(t.copyWith(note: '今天的版本'));
        final event = r.activities(kinds: {'note'}).single.id;
        for (final table in [
          'sync_authority',
          'sync_attempt',
          'sync_local_state',
        ]) {
          old.raw.execute('DROP TABLE IF EXISTS $table');
        }
        old.raw.execute('PRAGMA user_version=$version');
        old.close();
        final now = QhDatabase.open(path);
        addTearDown(now.close);
        final current = TaskRepository(now);
        expect(now.userVersion, QhDatabase.schemaVersion);
        expect(current.ledger.phase, 'unconfirmed');
        expect(current.previewHistory(event).target, '原始记录');
        expect(current.findById(t.id)!.note, '今天的版本');
        expect(now.raw.select('PRAGMA foreign_key_check'), isEmpty);
      },
    );
  }
  test(
    'main v16 keeps WebDAV target, revision and pending upload without backfilling activity',
    () {
      final dir = Directory.systemTemp.createTempSync('qh-prior-ledger-');
      addTearDown(() => dir.deleteSync(recursive: true));
      final path = '${dir.path}/data.sqlite';
      final old = QhDatabase.open(path);
      final r = TaskRepository(old);
      final t = r.createTask(const TaskDraft(title: '保留目标'));
      final ledger = r.ledger;
      final ticket = ledger.begin(
        'webdav',
        'existing',
        previous: ledger.lease,
        revision: ledger.revision,
      );
      ledger.complete(ticket);
      ledger.put('existing', 'upload', 'retained');
      final revision = ledger.revision;
      old.raw.execute('PRAGMA foreign_keys=OFF');
      for (final row in old.raw.select(
        "SELECT name FROM sqlite_master WHERE type='table' AND (name LIKE 'history_%' OR name LIKE 'task_history_%')",
      )) {
        old.raw.execute('DROP TABLE "${row['name']}"');
      }
      old.raw.execute('PRAGMA user_version=16');
      old.close();
      final db = QhDatabase.open(path);
      addTearDown(db.close);
      final updated = TaskRepository(db);
      expect(updated.ledger.lease, ticket);
      expect(updated.ledger.revision, revision);
      expect(updated.ledger.get('existing', 'upload'), 'retained');
      expect(updated.ledger.active, isTrue);
      expect(updated.activities(), isEmpty);
      updated.saveTask(updated.findById(t.id)!.copyWith(title: '更新'));
      expect(updated.activities().single.kind, 'title');
      expect(updated.ledger.revision, greaterThan(revision));
    },
  );

  test(
    'WebDAV preserves provenance, authorized text and statistics after restore and restart',
    () async {
      final dir = Directory.systemTemp.createTempSync('qh-dav-history-');
      addTearDown(() => dir.deleteSync(recursive: true));
      final cloud = DavCloud(), c = dav.config();
      final a = DavDevice('${dir.path}/a', cloud),
          b = DavDevice('${dir.path}/b', cloud);
      await a.open();
      await b.open();
      addTearDown(() {
        a.db.close();
        b.db.close();
      });
      final now = DateTime.now();
      final t = a.repo.withHistoryContext(
        () => a.repo.createTask(
          TaskDraft(title: '统计和历史共存', note: '旧稿不可默认发送', dueDate: now),
        ),
        source: 'assistant',
      );
      a.repo.saveTask(t.copyWith(note: '新稿'));
      a.repo.setCompleted(t.id, true);
      final finished = a.repo.findById(t.id)!.completedAt;
      await a.confirm(c);
      await b.confirm(c);
      expect(b.repo.activities(kinds: {'create'}).single.source, 'assistant');
      expect(
        b.repo.activities(kinds: {'note'}, includeText: true).single.before,
        isNull,
      );
      expect(cloud.files.values.any((s) => s.contains('旧稿不可默认发送')), isFalse);
      a.repo.allowHistoryText(c.source, true);
      b.repo.allowHistoryText(c.source, true);
      a.repo.allowHistoryPolicy(c.source, true);
      b.repo.allowHistoryPolicy(c.source, true);
      a.repo.setHistoryRetention(90);
      await a.service.sync();
      await b.service.sync();
      await b.restart();
      expect(b.repo.historyRetentionDays, 90);
      final event = b.repo
          .activities(kinds: {'note'}, includeText: true)
          .single;
      expect(event.before, '旧稿不可默认发送');
      b.repo.restoreHistory(b.repo.previewHistory(event.id));
      await b.service.sync();
      await a.service.sync();
      await a.restart();
      for (final d in [a, b]) {
        final live = d.repo.findById(t.id)!;
        expect(live.note, '旧稿不可默认发送');
        expect(live.completedAt!.isAtSameMomentAs(finished!), isTrue);
        final stats = TaskStatistics.build(
          d.repo.listActive(),
          period: StatisticsPeriod.at(now),
          now: DateTime.now(),
        );
        for (final metric in [
          StatMetric.created,
          StatMetric.done,
          StatMetric.finished,
        ]) {
          expect(stats[metric].map((v) => v.id), [t.id]);
        }
        expect(d.repo.activities(kinds: {'note'}), hasLength(2));
      }
      await b.service.sync();
      final count = cloud.uploads;
      await a.service.sync();
      await b.service.sync();
      expect(cloud.uploads, count);
      b.repo.cleanHistory(clearText: true);
      await b.service.sync();
      await a.service.sync();
      expect(a.repo.historyStorage.count, 0);
      expect(a.repo.findById(t.id)!.note, '旧稿不可默认发送');
      expect(
        jsonEncode(cloud.files.keys.toList()),
        isNot(contains('fake password')),
      );
    },
  );
  for (final local in [true, false]) {
    test(
      'WebDAV confirmed conflict keeps only the chosen edit in active history: local=$local',
      () async {
        final dir = Directory.systemTemp.createTempSync('qh-dav-choice-');
        addTearDown(() => dir.deleteSync(recursive: true));
        final cloud = DavCloud(), c = dav.config();
        final a = DavDevice('${dir.path}/a', cloud),
            b = DavDevice('${dir.path}/b', cloud);
        await a.open();
        await b.open();
        addTearDown(() {
          a.db.close();
          b.db.close();
        });
        for (final d in [a, b]) {
          d.repo.allowHistoryText(c.source, true);
        }
        final row = a.repo.createTask(
          const TaskDraft(title: '核对', note: '共同起点'),
        );
        await a.confirm(c);
        await b.confirm(c);
        a.repo.saveTask(a.repo.findById(row.id)!.copyWith(note: 'A 的修改'));
        b.repo.saveTask(b.repo.findById(row.id)!.copyWith(note: 'B 的修改'));
        final idA = a.repo.activities(kinds: {'note'}).single.id;
        final idB = b.repo.activities(kinds: {'note'}).single.id;
        await a.service.sync();
        await b.service.saveAndSync(
          c,
          c.username,
          'fake password',
          confirm: (preview) async {
            final change = preview.conflicts.entries.single;
            preview.choices[change.key] =
                (local ? change.value.local! : change.value.others.single)
                    .digest;
            return true;
          },
        );
        await b.restart();
        await a.service.sync();
        for (final d in [b, a]) {
          expect(d.service.conflicts, isEmpty);
          expect(d.repo.findById(row.id)!.note, local ? 'B 的修改' : 'A 的修改');
          expect(
            d.repo
                .historyBundle()
                .events
                .where((e) => e['kind'] == 'note')
                .map((e) => e['eventId']),
            [local ? idB : idA],
          );
          expect(d.repo.previewHistory(local ? idB : idA).target, '共同起点');
          final rejected = d.repo.activities(eventId: local ? idA : idB);
          if (!local && d == a) {
            // A never downloaded B's discarded, offline-only draft.
            expect(rejected, isEmpty);
          } else {
            expect(rejected.single.data['superseded'], true);
          }
        }
      },
    );
  }

  for (final confirm in [false, true]) {
    test(
      'WebDAV protects a legacy slot when adding history, confirm=$confirm',
      () async {
        final dir = Directory.systemTemp.createTempSync('qh-dav-legacy-');
        addTearDown(() => dir.deleteSync(recursive: true));
        final cloud = DavCloud(), c = dav.config();
        final a = DavDevice('${dir.path}/a', cloud),
            b = DavDevice('${dir.path}/b', cloud);
        await a.open();
        await b.open();
        addTearDown(() {
          a.db.close();
          b.db.close();
        });
        final task = a.repo.createTask(const TaskDraft(title: '升级前'));
        await a.confirm(c);
        final path = cloud.files.keys.single;
        final raw = jsonDecode(cloud.files[path]!);
        raw.remove('history');
        raw['version'] = 1;
        final legacy = cloud.files[path] = jsonEncode(raw);
        await a.restart();
        a.repo.saveTask(a.repo.findById(task.id)!.copyWith(title: '升级后'));
        if (confirm) {
          await a.confirm(c);
        } else {
          await a.service.sync();
        }
        expect(cloud.files[path], legacy);
        expect(await a.service.devices(), hasLength(2));
        await a.restart();
        await a.service.sync();
        expect(await a.service.devices(), hasLength(2));
        await b.confirm(c);
        expect(b.repo.findById(task.id)!.title, '升级后');
        expect(
          b.repo.activities(taskId: task.id, kinds: {'title'}),
          hasLength(1),
        );
      },
    );
  }
  test(
    'WebDAV resumes immediately after the same purge deadline as history',
    () async {
      final db = QhDatabase.inMemory();
      addTearDown(db.close);
      final cloud = DavCloud(), c = dav.config();
      var now = DateTime.now().toUtc().subtract(const Duration(seconds: 6));
      final repo = TaskRepository(db, clock: () => now);
      final service = WebDavService(
        repo,
        MemoryAgentCredentialStore(),
        connect: cloud.connect,
      );
      final t = repo.createTask(const TaskDraft(title: '同一清除窗口'));
      await service.saveAndSync(
        c,
        c.username,
        'fixture',
        confirm: (_) async => true,
      );
      repo.moveToTrash(t.id);
      final undo = repo.purgeTasksFromTrash([t.id]);
      final deadline =
          jsonDecode(repo.ledger.get('undo', t.id)!)['until'] as int;
      now = DateTime.fromMillisecondsSinceEpoch(deadline - 1, isUtc: true);
      expect(repo.heldPurges, contains(t.id));
      now = DateTime.fromMillisecondsSinceEpoch(deadline, isUtc: true);
      expect(repo.ledger.undoWait, 0);
      await service.sync();
      expect(repo.heldPurges, isEmpty);
      expect(repo.historyStorage.count, 0);
      repo.restorePurgedTasks(undo);
      expect(repo.findById(t.id)!.purged, isTrue);
      final data = jsonDecode(cloud.files.values.single);
      final task = (data['entities'] as List).singleWhere(
        (v) => v['id'] == t.id,
      );
      expect(task['payload']['purgedAt'], isNotNull);
    },
  );
}

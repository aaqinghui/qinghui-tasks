// Check protocol markers independently from the new decoder. Legacy readers
// must reject a slot containing an alarm policy they cannot enforce.
// Both transports must retain that policy after the receiver edits a title.
import 'dart:convert';
import 'dart:io';
import 'package:qinghui_tasks/data/transfer/transfer_store.dart';
import 'package:qinghui_tasks/domain/transfer/task_csv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/data/sync/s3_service.dart';
import 'package:qinghui_tasks/data/sync/webdav_service.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';
import 'package:qinghui_tasks/platform/agent_credentials.dart';
import 's3_sync_test.dart' as s3;
import 'webdav_roundtrip_test.dart' as dav;
import 'webdav_transport_test.dart' as wire;

void main() {
  for (final mode in ['local', 's3', 'webdav']) {
    test(
      'acknowledged $mode undo stops blocking expiry without waiting for HTTP',
      () async {
        final db = QhDatabase.inMemory();
        addTearDown(db.close);
        final store = TransferStore(db);
        final cloud = s3.Bucket();
        final web = dav.DavCloud();
        final a = S3Service(
          store.tasks,
          MemoryAgentCredentialStore(),
          factory: (_, _, _) => cloud,
        );
        final b = WebDavService(
          store.tasks,
          MemoryAgentCredentialStore(),
          connect: web.connect,
        );
        if (mode == 's3') await a.save(s3.config, 'fixture', 'fixture');
        if (mode == 'webdav') {
          await b.saveAndSync(
            wire.config(),
            'account',
            'fixture',
            confirm: (_) async => true,
          );
        }
        Future<void> sync() async {
          if (mode == 's3') await a.sync();
          if (mode == 'webdav') await b.sync();
        }

        const csv = 'title\n临时导入';
        final batch = store.commit(store.preview(TaskCsv.parse(csv), csv));
        await sync();
        store.undo(batch.id);
        if (mode != 'local') expect(store.undoSummary(batch.id).pending, 1);
        await sync();
        expect(store.undoSummary(batch.id).pending, 0);
        expect(
          store.tasks.purgeExpiredTrash(
            1,
            now: DateTime.now().add(const Duration(days: 35)),
          ),
          1,
        );
      },
    );
  }

  test('S3 protects the alarm flag in a versioned task slot', () async {
    final cloud = s3.Bucket();
    Future<S3Service> make() async {
      final db = QhDatabase.inMemory();
      addTearDown(db.close);
      final s = S3Service(
        TaskRepository(db),
        MemoryAgentCredentialStore(),
        factory: (_, _, _) => cloud,
      );
      await s.save(s3.config, 'fixture', 'fixture');
      return s;
    }

    final a = await make(), b = await make();
    final t = a.repo.createTask(
      TaskDraft(
        title: '静音',
        dueDate: DateTime(2027, 1, 1),
        dueTimeMinutes: 540,
        scheduleReminderEnabled: false,
      ),
    );
    await a.sync();
    final slot = jsonDecode(cloud.objects.values.single);
    expect(slot['version'], 4);
    expect(slot['history'], isA<Map>());
    expect(
      slot['entities'].singleWhere(
        (e) => e['kind'] == 'task',
      )['payload']['scheduleReminderEnabled'],
      false,
    );
    // A v3 slot from the transfer-only release has no history envelope.
    // A new reader still accepts that layout and keeps its alarm policy.
    final legacy = await make();
    final key = cloud.objects.keys.single;
    final current = cloud.objects[key]!;
    cloud.objects[key] = jsonEncode(
      {...slot as Map, 'version': 3}..remove('history'),
    );
    await legacy.sync();
    expect(legacy.repo.findById(t.id)!.scheduleReminderEnabled, isFalse);
    cloud.objects[key] = current;
    await b.sync();
    final received = b.repo.findById(t.id)!;
    expect(received.scheduleReminderEnabled, isFalse);
    b.repo.saveTask(received.copyWith(title: '回传'));
    await b.sync();
    await a.sync();
    expect(a.repo.findById(t.id)!.title, '回传');
    expect(a.repo.findById(t.id)!.scheduleReminderEnabled, false);
  });
  test('WebDAV protects the policy after a cold restart', () async {
    final dir = Directory.systemTemp.createTempSync('transfer-version-');
    final cloud = dav.DavCloud();
    final a = dav.DavDevice('${dir.path}/a', cloud),
        b = dav.DavDevice('${dir.path}/b', cloud);
    await a.open();
    await b.open();
    addTearDown(() {
      a.db.close();
      b.db.close();
      dir.deleteSync(recursive: true);
    });
    final t = a.repo.createTask(
      TaskDraft(
        title: '静音',
        dueDate: DateTime(2027, 1, 1),
        dueTimeMinutes: 540,
        scheduleReminderEnabled: false,
      ),
    );
    await a.confirm(wire.config());
    final slot = jsonDecode(cloud.files.values.single);
    expect(slot['version'], 4);
    expect(slot['history'], isA<Map>());
    expect(
      slot['entities'].singleWhere(
        (e) => e['kind'] == 'task',
      )['payload']['scheduleReminderEnabled'],
      false,
    );
    await b.confirm(wire.config());
    await b.restart();
    final received = b.repo.findById(t.id)!;
    expect(received.scheduleReminderEnabled, isFalse);
    b.repo.saveTask(received.copyWith(title: '回传'));
    await b.service.sync();
    await a.service.sync();
    expect(a.repo.findById(t.id)!.title, '回传');
    expect(a.repo.findById(t.id)!.scheduleReminderEnabled, false);
  });
}

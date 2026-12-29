// A read grant is not proof that a replacement credential can publish.
// No live accounts. The same store and SQLite ledger survive a service restart.
// Replaying old credentials is an explicit, same-origin action only.
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/data/sync/webdav_service.dart';
import 'package:qinghui_tasks/data/sync/webdav_config.dart';
import 'package:qinghui_tasks/data/sync/s3_wire.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';
import 'package:qinghui_tasks/platform/agent_credentials.dart';
import 'webdav_roundtrip_test.dart' show DavCloud;

void main() {
  for (final delta in [false, true]) {
    test(
      'DAV failed replacement pauses after install and old login requires explicit review delta=$delta',
      () async {
        final db = QhDatabase.inMemory();
        addTearDown(db.close);
        final repo = TaskRepository(db),
            store = MemoryAgentCredentialStore(),
            cloud = DavCloud();
        final cfg = WebDavConfig(
          address: 'https://dav.example.org/proxy/data/',
          username: 'a',
        );
        var denied = false;
        WebDavService open() => WebDavService(
          repo,
          store,
          connect: () => MockClient((r) async {
            if (r.method == 'PUT' &&
                r.headers['authorization'] ==
                    'Basic ${base64Encode(utf8.encode("a:bad"))}') {
              denied = true;
              return http.Response('', 401);
            }
            return http.Response.fromStream(
              await cloud.connect().send(
                http.Request(r.method, r.url)
                  ..headers.addAll(r.headers)
                  ..bodyBytes = r.bodyBytes,
              ),
            );
          }),
        );
        final dav = open();
        await dav.saveAndSync(
          cfg,
          'a',
          'first',
          incremental: delta,
          confirm: (_) async => true,
        );
        final n = cloud.requests.length;
        await expectLater(
          dav.test(cfg, 'a', '', reuseSaved: false),
          throwsA(isA<S3Error>()),
        );
        await expectLater(
          dav.test(
            WebDavConfig(
              address: cfg.base.toString(),
              username: 'a',
              provider: WebDavProvider.nextcloud,
            ),
            'a',
            '',
          ),
          throwsA(isA<S3Error>()),
        );
        expect(cloud.requests.length, n);
        final edited = repo.createTask(const TaskDraft(title: 'edited'));
        await expectLater(
          dav.saveAndSync(
            cfg,
            'a',
            'bad',
            incremental: delta,
            confirm: (_) async => true,
          ),
          throwsA(isA<S3Error>()),
        );
        expect(denied, true);
        expect(repo.ledger.phase, 'paused');
        final restored = open();
        await restored.load();
        expect(restored.canReviewPrior, true);
        expect(restored.enabled, false);
        await restored.saveAndSync(
          cfg,
          'a',
          '',
          reviewPrior: true,
          incremental: delta,
          confirm: (_) async => true,
        );
        expect(restored.enabled, true);
        expect(restored.canReviewPrior, false);
        if (delta) {
          final peer = QhDatabase.inMemory();
          addTearDown(peer.close);
          final other = WebDavService(
            TaskRepository(peer),
            MemoryAgentCredentialStore(),
            connect: cloud.connect,
          );
          await other.saveAndSync(
            cfg,
            'a',
            'first',
            incremental: true,
            confirm: (_) async => true,
          );
          expect(other.repo.findById(edited.id)!.title, 'edited');
        } else {
          expect(cloud.files.values.join(), contains('edited'));
        }
      },
    );
  }
}

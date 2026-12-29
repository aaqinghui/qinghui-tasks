// Exercise the production request builders against isolated HTTP fixtures.
// Device data lives in different SQLite files. A second open must resolve
// the same task membership without writing changes into the task slots.
import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/data/sync/matrix_exchange.dart';
import 'package:qinghui_tasks/data/sync/matrix_transport.dart';
import 'package:qinghui_tasks/data/sync/file_store.dart';
import 'package:qinghui_tasks/data/sync/s3_wire.dart';
import 'package:qinghui_tasks/data/sync/webdav_wire.dart';
import 'package:qinghui_tasks/domain/services/matrix.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';
import 'webdav_roundtrip_test.dart' show DavCloud;
import 'webdav_transport_test.dart' show config;

void main() {
  for (final dav in [false, true]) {
    test('${dav ? 'WebDAV' : 'S3'} 真实传输适配器跨两份 SQLite 重开核对矩阵', () async {
      final dir = Directory.systemTemp.createTempSync('qh_matrix_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final dc = DavCloud()..dirs.add('/proxy/data/private/');
      final remote = <String, String>{};
      final sc = S3Config(
        endpoint: 's3.example.org',
        region: 'us-east-1',
        bucket: 'fixture',
        key: 'data',
      );
      final wc = config(dir: 'private');
      final FileLocation c = dav ? wc : sc;
      final day = DateTime(2026, 12, 29);
      http.Client s3() => MockClient((req) async {
        if (req.url.queryParameters['list-type'] == '2') {
          final prefix = req.url.queryParameters['prefix']!;
          expect(prefix, 'data.sync/matrix-rules/v1/devices/');
          return http.Response(
            '<ListBucketResult><IsTruncated>false</IsTruncated>${remote.keys.where((k) => k.startsWith(prefix)).map((k) => '<Contents><Key>$k</Key></Contents>').join()}</ListBucketResult>',
            200,
          );
        }
        final k = req.url.pathSegments
            .skipWhile((v) => v != 'data.sync')
            .join('/');
        expect(k, startsWith('data.sync/matrix-rules/v1/devices/'));
        if (req.method == 'PUT') {
          if (remote.containsKey(k)) {
            expect(req.headers['if-match'], '"${s3Hash(remote[k]!)}"');
          } else {
            expect(req.headers['if-none-match'], '*');
          }
          remote[k] = utf8.decode(req.bodyBytes);
          return http.Response('', 200);
        }
        return http.Response.bytes(
          utf8.encode(remote[k] ?? ''),
          remote.containsKey(k) ? 200 : 404,
          headers: {
            if (remote.containsKey(k)) 'etag': '"${s3Hash(remote[k]!)}"',
          },
        );
      });
      Future<void> round(String id, int zone, [String? select]) async {
        final db = QhDatabase.open('${dir.path}/$id.db');
        final r = TaskRepository(db), ledger = r.ledger;
        final FileStore transport = dav
            ? WebDavWire(wc, 'fixture', ledger: ledger, client: dc.connect())
            : S3Wire(sc, 'fixture', 'fixture', client: s3());
        try {
          if (!ledger.active) {
            ledger.complete(
              ledger.begin(
                c.channel,
                c.source,
                previous: ledger.lease,
                revision: ledger.revision,
              ),
            );
            r.createTask(TaskDraft(title: '合同', deadlineDate: day));
          }
          if (select != null) {
            r.matrix.save(
              MatrixRules.empty.activate(select),
              expected: r.matrix.read().revision,
            );
          }
          final x = MatrixExchange(r.matrix, ledger.lease);
          final result = await x.files(
            MatrixTransport(c, transport, x.verify),
            choose: x.enabled ? null : (v) async => v.local ?? v.remote.first,
          );
          expect(result.conflicts, 0);
          final actual = MatrixEvaluator(
            r.matrix.read().rules.active,
            MatrixCatalog(),
            day,
          ).decide(r.listActive().single);
          expect(actual.quadrant.index, zone);
        } finally {
          transport.close();
          db.close();
        }
      }

      await round('a', 2, MatrixRules.deadlineId);
      await round('b', 2);
      await round('b', 3, MatrixRules.classicId);
      await round('a', 3);
      await round('a', 2, MatrixRules.deadlineId);
      await round('b', 2);
      expect(dav ? dc.files : remote, hasLength(2));
    });
  }
}

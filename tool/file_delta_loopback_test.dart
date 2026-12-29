// Loopback storage smoke test with private temporary data and generated secrets.
// QH_DAV_TEST_SERVER builds from tools/webdav-test-server. QH_MINIO_BINARY
// points at a local MinIO server executable; never reuse a configured bucket.
import 'dart:convert';
import 'dart:io';
import 'package:qinghui_tasks/domain/services/matrix.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/io_client.dart';
import 'package:uuid/uuid.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/data/repositories/nickname_repository.dart';
import 'package:qinghui_tasks/data/sync/file_store.dart';
import 'package:qinghui_tasks/data/sync/s3_service.dart';
import 'package:qinghui_tasks/data/sync/s3_wire.dart';
import 'package:qinghui_tasks/data/sync/webdav_config.dart';
import 'package:qinghui_tasks/data/sync/webdav_service.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';
import 'package:qinghui_tasks/platform/agent_credentials.dart';

Future<void> exchange<C extends FileLocation>(
  Directory tmp,
  FileSyncService<C> Function(TaskRepository, MemoryAgentCredentialStore)
  builder,
  C config,
  String access,
  String secret,
) async {
  final db = <int, QhDatabase>{};
  final secrets = [MemoryAgentCredentialStore(), MemoryAgentCredentialStore()];
  addTearDown(() {
    for (final item in db.values) {
      item.close();
    }
  });
  Future<FileSyncService<C>> open(int index) async {
    db[index]?.close();
    final conn = db[index] = QhDatabase.open('${tmp.path}/$index.sqlite');
    final service = builder(TaskRepository(conn), secrets[index]);
    await service.load();
    return service;
  }

  var a = await open(0), b = await open(1);
  final id = a.repo.createTask(const TaskDraft(title: '合成任务')).id;
  for (final service in [a, b]) {
    await service.saveAndSync(
      config,
      access,
      secret,
      incremental: true,
      confirm: (_) async => true,
      progress: (s) => stdout.writeln(s),
    );
    expect(service.incremental, isTrue);
  }
  expect(a.config!.source, isNot(b.config!.source));
  final names = NicknameRepository(a.repo);
  names.edit('合成昵称甲');
  names.grant(a.config!.source, true);
  await a.sync();
  b = await open(1);
  final peer = NicknameRepository(b.repo);
  expect(peer.enabled(b.config!.source), isFalse);
  peer.grant(b.config!.source, true);
  await b.syncNickname(b.ledger.lease);
  expect(peer.value, '合成昵称甲');
  a.repo.matrix.save(
    MatrixRules.empty.activate(MatrixRules.deadlineId),
    expected: 0,
  );
  await a.compareMatrix(a.ledger.lease, (review) async => review.local!);
  await b.sync();
  expect(b.repo.matrix.read().exists, isFalse);
  await b.compareMatrix(b.ledger.lease, (review) async => review.remote.single);
  expect(b.repo.matrix.read().rules.activeId, MatrixRules.deadlineId);
  b.repo.matrix.save(
    MatrixRules.empty.activate(MatrixRules.priorityId),
    expected: b.repo.matrix.read().revision,
  );
  peer.edit('合成昵称乙');
  b.repo.saveTask(b.repo.findById(id)!.copyWith(title: '反向修改'));
  b = await open(1);
  expect(b.queued, isTrue);
  await b.sync();
  await a.sync();
  a = await open(0);
  expect(a.repo.findById(id)!.title, '反向修改');
  expect(NicknameRepository(a.repo).value, '合成昵称乙');
  expect(a.repo.matrix.read().rules.activeId, MatrixRules.priorityId);
  a.repo.moveToTrash(id);
  await a.sync();
  await b.sync();
  expect(b.repo.listTrash().single.id, id);
  b.repo.restoreFromTrash(id);
  await b.sync();
  await a.sync();
  expect(a.repo.listActive().single.id, id);
  expect((await a.sync()).pushed, 0);
}

void main() {
  test('two SQLite clients on real HTTPS WebDAV', () async {
    final tmp = await Directory.systemTemp.createTemp('delta-https-');
    addTearDown(() => tmp.delete(recursive: true));
    final server = await Process.start(
      Platform.environment['QH_DAV_TEST_SERVER']!,
      [],
    );
    addTearDown(() async {
      await server.stdin.close();
      await server.exitCode;
    });
    final init = jsonDecode(
      await utf8.decoder
          .bind(server.stdout)
          .transform(const LineSplitter())
          .first,
    );
    final trust = SecurityContext(withTrustedRoots: false)
      ..setTrustedCertificatesBytes(utf8.encode(init['certificate']));
    final c = WebDavConfig(
      address: init['url'],
      username: 'fixture',
      directory: '合成 测试/增量',
    );
    expect(c.base.host, '127.0.0.1');
    await exchange(
      tmp,
      (repo, store) => WebDavService(
        repo,
        store,
        connect: () => IOClient(HttpClient(context: trust)),
      ),
      c,
      'fixture',
      'test only',
    );
  }, timeout: const Timeout(Duration(minutes: 4)));
  test('two SQLite clients on temporary MinIO', () async {
    final tmp = await Directory.systemTemp.createTemp('delta-minio-');
    addTearDown(() => tmp.delete(recursive: true));
    final socket = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final address = '127.0.0.1:${socket.port}';
    await socket.close();
    final secret = const Uuid().v4();
    await Directory('${tmp.path}/data/qh-fixture').create(recursive: true);
    final server = await Process.start(
      Platform.environment['QH_MINIO_BINARY']!,
      [
        'server',
        '--address',
        address,
        '--console-address',
        '127.0.0.1:0',
        '${tmp.path}/data',
      ],
      environment: {
        'HOME': tmp.path,
        'PATH': '/bin:/usr/bin',
        'MINIO_ROOT_USER': 'fixture',
        'MINIO_ROOT_PASSWORD': secret,
        'MINIO_BROWSER': 'off',
        'MINIO_UPDATE': 'off',
      },
      includeParentEnvironment: false,
    );
    server.stdout.drain<void>();
    server.stderr.drain<void>();
    addTearDown(() async {
      server.kill();
      await server.exitCode;
    });
    final client = HttpClient();
    var ready = false;
    try {
      for (var i = 0; i < 100; i++) {
        try {
          final req = await client.getUrl(
            Uri.parse('http://$address/minio/health/ready'),
          );
          final response = await req.close();
          await response.drain<void>();
          if (response.statusCode == 200) {
            ready = true;
            break;
          }
        } on SocketException {
          /* Wait for the new loopback listener. */
        }
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
    } finally {
      client.close(force: true);
    }
    expect(ready, isTrue, reason: 'Temporary MinIO failed its readiness check');
    final c = S3Config(
      endpoint: 'http://$address',
      region: 'us-east-1',
      key: 'delta-test.json',
      bucket: 'qh-fixture',
      allowInsecure: true,
    );
    await exchange(
      tmp,
      (repo, store) => S3Service(repo, store),
      c,
      'fixture',
      secret,
    );
  }, timeout: const Timeout(Duration(minutes: 4)));
}

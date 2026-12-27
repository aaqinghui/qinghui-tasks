// Exercise the signed transport with synthetic per-provider requests and two
// separate SQLite files. The HTTP fixture models the object API only, never
// any vendor's availability, permissions or real bucket acceptance.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:qinghui_tasks/data/backup/backup_service.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/data/sync/s3_service.dart';
import 'package:qinghui_tasks/data/sync/s3_wire.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';
import 'package:qinghui_tasks/platform/agent_credentials.dart';

const _targets = [
  (
    S3Provider.aws,
    'cn-north-1',
    's3.cn-north-1.amazonaws.com.cn',
    'tasks',
    false,
  ),
  (
    S3Provider.cos,
    'ap-shanghai',
    'cos.ap-shanghai.myqcloud.com',
    'tasks-123456',
    false,
  ),
  (
    S3Provider.oss,
    'cn-hangzhou',
    's3.oss-cn-hangzhou.aliyuncs.com',
    'tasks',
    false,
  ),
  (S3Provider.kodo, 'cn-east-1', 's3.cn-east-1.qiniucs.com', 's3-space', false),
  (S3Provider.minio, 'local', 'storage.example.org:9000', 'storage', true),
  (S3Provider.custom, 'lab', 'custom.example.org:8443', 'tasks', false),
];

class _Storage {
  _Storage(this.pathStyle);
  final bool pathStyle;
  final objects = <String, String>{};
  final requests = <http.Request>[];
  bool loseResponse = false;
  bool denyWrites = false;
  bool denyReads = false;
  bool omitNextList = false;
  int get writes => requests.where((r) => r.method == 'PUT').length;

  S3Objects connect(S3Config c, String a, String s) => S3Wire(
    c,
    a,
    s,
    client: MockClient((request) async {
      requests.add(request);
      final query = request.url.queryParameters;
      if (query['list-type'] == '2') {
        final keys =
            objects.keys.where((k) => k.startsWith(query['prefix']!)).toList()
              ..sort();
        if (omitNextList) {
          keys.clear();
          omitNextList = false;
        }
        final offset = query['continuation-token'] == null ? 0 : 1;
        final more = offset == 0 && keys.length > 1;
        return http.Response.bytes(
          utf8.encode(
            [
              '<ListBucketResult><IsTruncated>$more</IsTruncated>',
              if (more)
                '<NextContinuationToken>token+/=</NextContinuationToken>',
              if (offset < keys.length)
                '<Contents><Key>${keys[offset]}</Key></Contents>',
              '</ListBucketResult>',
            ].join(),
          ),
          200,
        );
      }
      final segments = request.url.pathSegments;
      if (pathStyle && segments.first != c.bucket) {
        return http.Response('<Error><Code>NoSuchBucket</Code></Error>', 404);
      }
      final key = segments.sublist(pathStyle ? 1 : 0).join('/');
      if (request.method == 'PUT') {
        if (denyWrites) return http.Response('', 403);
        objects[key] = utf8.decode(request.bodyBytes);
        if (loseResponse) throw const SocketException('after acceptance');
        return http.Response('', 200);
      }
      if (request.method != 'GET' || denyReads) return http.Response('', 403);
      final body = objects[key];
      return body == null
          ? http.Response('<Error><Code>NoSuchKey</Code></Error>', 404)
          : http.Response.bytes(utf8.encode(body), 200);
    }),
  );
}

class _Device {
  _Device(this.path, this.cloud);
  final String path;
  final _Storage cloud;
  final store = MemoryAgentCredentialStore();
  late QhDatabase db;
  late S3Service service;
  TaskRepository get repo => service.repo;
  Future<void> open(S3Config config) async {
    db = QhDatabase.open(path);
    service = S3Service(TaskRepository(db), store, factory: cloud.connect);
    if (await service.load() == null) {
      await service.save(config, 'fixture-id', 'fixture-secret');
    }
  }
}

void main() {
  test(
    'legacy OSS settings remain editable without sending invalid path requests',
    () async {
      final original = {
        'endpoint': 'https://s3.oss-cn-hangzhou.aliyuncs.com',
        'bucket': 'tasks',
        'region': 'cn-hangzhou',
        'key': 'sync',
        'style': 'path',
      };
      final c = S3Config.fromJson(original);
      expect(c.style, S3Style.path);
      expect(c.origin.host, 's3.oss-cn-hangzhou.aliyuncs.com');
      final cloud = _Storage(true);
      final client = cloud.connect(c, 'fixture', 'fixture');
      addTearDown(client.close);
      await expectLater(client.list(), throwsA(isA<S3Error>()));
      expect(cloud.requests, isEmpty);
    },
  );
  test(
    'truncated listing never falls back to a marker or repeats tokens',
    () async {
      for (final tag in ['NextMarker', 'NextContinuationToken']) {
        final c = S3Config(
          endpoint: 'example.org',
          region: 'lab',
          bucket: 'tasks',
          key: 'sync',
        );
        final requests = <http.Request>[];
        final wire = S3Wire(
          c,
          'fixture',
          'fixture',
          client: MockClient((req) async {
            requests.add(req);
            return http.Response(
              '<ListBucketResult><IsTruncated>true</IsTruncated><$tag>same</$tag></ListBucketResult>',
              200,
            );
          }),
        );
        addTearDown(wire.close);
        await expectLater(wire.list(), throwsA(isA<S3Error>()));
        expect(requests.length, tag == 'NextMarker' ? 1 : 2);
        expect(
          requests.every((req) => req.url.queryParameters['list-type'] == '2'),
          isTrue,
        );
      }
    },
  );
  for (final (provider, region, host, name, path) in _targets) {
    test(
      '${provider.label} reads and leaves the old backup untouched',
      () async {
        final source = QhDatabase.inMemory(), target = QhDatabase.inMemory();
        addTearDown(source.close);
        addTearDown(target.close);
        final input = TaskRepository(source)
          ..createTask(const TaskDraft(title: '迁移前'));
        final raw = BackupService(input).exportJson();
        final c = S3Config(
          provider: provider,
          endpoint: host,
          region: region,
          bucket: name,
          key: '清辉/旧版.json',
        );
        final cloud = _Storage(path)..objects[c.key] = raw;
        final service = S3Service(
          TaskRepository(target),
          MemoryAgentCredentialStore(),
          factory: cloud.connect,
        );
        await service.save(c, 'fixture', 'fixture');
        await service.sync();
        await service.sync();
        expect(service.repo.listActive().single.title, '迁移前');
        expect(cloud.objects[c.key], raw);
        expect(cloud.writes, 1);
      },
    );
    test(
      '${provider.label} signed exchange, paged reads, restart, deletes, conflicts and retry',
      () async {
        final dir = await Directory.systemTemp.createTemp('qh-providers-');
        addTearDown(() => dir.delete(recursive: true));
        final cloud = _Storage(path);
        final c = S3Config(
          provider: provider,
          endpoint: host,
          region: region,
          bucket: name,
          key: '清辉/计划+1.json',
        );
        if (provider.regions.isNotEmpty) {
          expect(provider.endpointFor(region), host);
        }
        final a = _Device('${dir.path}/a.db', cloud);
        final b = _Device('${dir.path}/b.db', cloud);
        for (final d in [a, b]) {
          await d.open(c);
          addTearDown(() => d.db.close());
        }
        await a.service.test(c, '', '');
        expect(cloud.requests.single.url.queryParameters['prefix'], c.prefix);
        expect(cloud.writes, 0);
        final f = a.repo.saveProjectFolder(name: '出行');
        final p = a.repo.createProject(name: '行程', folderId: f.id);
        final t = a.repo.createTask(TaskDraft(title: '订票', projectId: p.id));
        await a.service.sync();
        expect(cloud.requests.last.method, 'GET');
        expect(
          cloud.requests.last.url,
          cloud.requests[cloud.requests.length - 2].url,
        );
        await b.service.sync();
        b.db.close();
        await b.open(c);
        expect(b.service.config!.provider, provider);
        expect(b.repo.findById(t.id)!.projectId, p.id);
        expect(
          b.repo.listProjects().singleWhere((item) => item.id == p.id).folderId,
          f.id,
        );
        b.repo.saveTask(b.repo.findById(t.id)!.copyWith(title: '改签'));
        await b.service.sync();
        a.db.close();
        await a.open(c);
        await a.service.sync();
        expect(a.repo.findById(t.id)!.title, '改签');
        expect(
          cloud.requests.any(
            (r) => r.url.queryParameters['continuation-token'] == 'token+/=',
          ),
          isTrue,
        );
        a.repo.moveToTrash(t.id);
        await a.service.sync();
        await b.service.sync();
        expect(b.repo.listTrash().single.id, t.id);
        b.repo.restoreFromTrash(t.id);
        await b.service.sync();
        await a.service.sync();
        expect(a.repo.listActive().single.id, t.id);
        a.repo.saveTask(a.repo.findById(t.id)!.copyWith(title: '早班'));
        b.repo.saveTask(b.repo.findById(t.id)!.copyWith(title: '晚班'));
        await a.service.sync();
        await b.service.sync();
        final conflict = b.service.conflicts.single;
        expect(conflict.local!.title, '晚班');
        expect(conflict.others.single.title, '早班');
        await b.service.resolve(conflict, conflict.others.single);
        await b.service.sync();
        await a.service.sync();
        expect(a.service.conflicts, isEmpty);
        expect(b.repo.findById(t.id)!.title, '早班');
        a.repo.setCompleted(t.id, true);
        cloud.loseResponse = true;
        await expectLater(a.service.sync(), throwsA(isA<S3Error>()));
        cloud.loseResponse = false;
        final accepted = cloud.writes;
        await a.service.sync();
        expect(cloud.writes, accepted);
        await b.service.sync();
        expect(b.repo.findById(t.id)!.completedAt, isNotNull);
        final settled = cloud.writes;
        await a.service.sync();
        await b.service.sync();
        expect(cloud.writes, settled);
        for (final r in cloud.requests) {
          expect(r.url.authority, path ? host : '$name.$host');
          expect(r.url.path, startsWith(path ? '/$name/' : '/'));
          expect(
            r.headers['authorization'],
            contains('/$region/s3/aws4_request'),
          );
          expect(r.followRedirects, isFalse);
        }
        for (final raw in [
          ...cloud.objects.values,
          BackupService(a.repo).exportJson(),
        ]) {
          expect(raw, isNot(contains(host)));
          expect(raw, isNot(contains('fixture-secret')));
          expect(raw, isNot(contains('"provider":')));
        }
      },
    );
  }

  test(
    'confirmed final purge uses isolated objects and detects a changed legacy device',
    () async {
      final cloud = _Storage(true);
      final c = S3Config(
        endpoint: 'custom.example.org',
        style: S3Style.path,
        region: 'lab',
        bucket: 'tasks',
        key: 'sync',
      );
      final db = QhDatabase.inMemory(), other = QhDatabase.inMemory();
      addTearDown(db.close);
      addTearDown(other.close);
      final a = S3Service(
        TaskRepository(db),
        MemoryAgentCredentialStore(),
        factory: cloud.connect,
      );
      final b = S3Service(
        TaskRepository(other),
        MemoryAgentCredentialStore(),
        factory: cloud.connect,
      );
      await a.save(c, 'fixture', 'fixture');
      await b.save(c, 'fixture', 'fixture');
      final task = a.repo.createTask(const TaskDraft(title: '即将清除'));
      await a.sync();
      final old = cloud.objects.entries.single;
      a.repo.moveToTrash(task.id);
      a.repo.purgeFromTrash(task.id);
      await expectLater(a.sync(), throwsA(isA<S3Error>()));
      expect(cloud.objects[old.key], old.value);
      await a.saveAndSync(c, '', '', confirm: (_) async => true);
      expect(cloud.objects[old.key], old.value);
      expect(
        cloud.objects.keys.any((key) => key.contains('.sync/v2/migrations/')),
        isTrue,
      );
      await b.sync();
      expect(b.repo.findById(task.id)!.purged, isTrue);
      final before = cloud.writes;
      cloud.objects[old.key] = '${old.value} ';
      await expectLater(b.sync(), throwsA(isA<S3Error>()));
      expect(cloud.writes, before);
    },
  );
  test(
    'denied reads or writes never claim success, missing listing cannot repeat accepted PUT',
    () async {
      final cloud = _Storage(false);
      final db = QhDatabase.inMemory();
      addTearDown(db.close);
      final c = S3Config(
        endpoint: 'custom.example.org',
        region: 'lab',
        bucket: 'tasks',
        key: 'sync',
      );
      final s = S3Service(
        TaskRepository(db),
        MemoryAgentCredentialStore(),
        factory: cloud.connect,
      );
      await s.save(c, 'fixture', 'fixture');
      s.repo.createTask(const TaskDraft(title: '本地'));
      cloud.denyReads = true;
      await s.test(c, '', '');
      await expectLater(
        s.sync(),
        throwsA(
          isA<S3Error>().having((e) => e.message, 'denied', contains('读取权限')),
        ),
      );
      expect(cloud.writes, 0);
      cloud.denyReads = false;
      cloud.denyWrites = true;
      await expectLater(
        s.sync(),
        throwsA(
          isA<S3Error>().having((e) => e.message, 'denied', contains('写入权限')),
        ),
      );
      expect(s.last, isNull);
      cloud.denyWrites = false;
      cloud.loseResponse = true;
      await expectLater(s.sync(), throwsA(isA<S3Error>()));
      expect(s.last, isNull);
      final accepted = cloud.writes;
      cloud.loseResponse = false;
      cloud.omitNextList = true;
      await s.sync();
      expect(cloud.writes, accepted);
      expect(s.repo.listActive().single.title, '本地');
      expect(s.last, isNotNull);
    },
  );

  test(
    'preset and custom aliases share a source, old custom profiles keep path addressing',
    () {
      final aws = S3Config(
        provider: S3Provider.aws,
        endpoint: 's3.us-east-1.amazonaws.com',
        region: 'us-east-1',
        bucket: 'tasks',
        key: 'sync',
      );
      final legacy = aws.toJson()
        ..remove('provider')
        ..['endpoint'] = 'https://tasks.s3.us-east-1.amazonaws.com:443/';
      expect(S3Config.fromJson(legacy).source, aws.source);
      final old = S3Config.fromJson(
        legacy
          ..['endpoint'] = 'https://cos.ap-shanghai.myqcloud.com'
          ..['region'] = 'ap-shanghai'
          ..['style'] = 'path',
      );
      expect(old.style, S3Style.path);
      expect(old.provider, S3Provider.custom);
      expect(old.uri('data').path, '/tasks/data');
      final dotted = S3Config.fromJson(aws.toJson()..['bucket'] = 'my.tasks');
      expect(dotted.uri('data').path, '/my.tasks/data');
      final key = '${List.filled(292, '中').join()}ab';
      S3Config.fromJson(
        aws.toJson()..['key'] = key,
      ).checkKeyLength(migration: true);
      expect(
        () => S3Config.fromJson(
          aws.toJson()..['key'] = '${key}x',
        ).checkKeyLength(migration: true),
        throwsA(
          isA<S3Error>().having((e) => e.message, 'migration', contains('878')),
        ),
      );
    },
  );
}

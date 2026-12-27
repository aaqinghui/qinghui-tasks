// A loopback-only S3 fixture checks the actual HTTP bytes and independent
// SigV4 verification for a custom port, Unicode key and path-style bucket.
// No external service, system certificate or production credential is used.
import 'dart:convert';
import '../tool/calendar_exchange_smoke.dart';
import 'package:qinghui_tasks/data/transfer/calendar_ports.dart';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/data/sync/s3_service.dart';
import 'package:qinghui_tasks/data/sync/s3_wire.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';
import 'package:qinghui_tasks/platform/agent_credentials.dart';

String _digest(List<int> bytes) => sha256.convert(bytes).toString();
String _encode(String part) => Uri.encodeComponent(part).replaceAllMapped(
  RegExp("[!'()*]"),
  (m) => '%${m[0]!.codeUnitAt(0).toRadixString(16).toUpperCase()}',
);
bool _valid(HttpRequest request, List<int> body) {
  final auth = request.headers.value('authorization')!;
  final names = RegExp(r'SignedHeaders=([^,]+)').firstMatch(auth)!.group(1)!;
  final scope = RegExp(
    r'Credential=fixture/([^,]+)',
  ).firstMatch(auth)!.group(1)!;
  final date = request.headers.value('x-amz-date')!;
  final hash = _digest(body);
  if (request.headers.value('x-amz-content-sha256') != hash ||
      scope != '${date.substring(0, 8)}/us-east-1/s3/aws4_request') {
    return false;
  }
  final query =
      request.uri.queryParameters.entries
          .map((e) => '${_encode(e.key)}=${_encode(e.value)}')
          .toList()
        ..sort();
  final headers = names
      .split(';')
      .map((name) => '$name:${request.headers.value(name)!.trim()}\n')
      .join();
  final canonical = [
    request.method,
    request.uri.path,
    query.join('&'),
    headers,
    names,
    hash,
  ].join('\n');
  final sign = [
    'AWS4-HMAC-SHA256',
    date,
    scope,
    _digest(utf8.encode(canonical)),
  ].join('\n');
  List<int> key = utf8.encode('AWS4fixture-value');
  for (final part in scope.split('/')) {
    key = Hmac(sha256, key).convert(utf8.encode(part)).bytes;
  }
  return auth.endsWith(
    'Signature=${Hmac(sha256, key).convert(utf8.encode(sign))}',
  );
}

void main() {
  test(
    'OSS V4, signature and permission errors remain distinct and redacted',
    () async {
      final c = S3Config(
        endpoint: 's3.oss-cn-hangzhou.aliyuncs.com',
        region: 'cn-hangzhou',
        bucket: 'tasks',
        key: 'data',
      );
      var code = 'AccessDenied', detail = '<EC>0002-00000033</EC>';
      final wire = S3Wire(
        c,
        'fixture',
        'fixture',
        client: MockClient(
          (req) async => http.Response(
            '<Error><Code>$code</Code><Message>private</Message>$detail</Error>',
            403,
          ),
        ),
      );
      addTearDown(wire.close);
      Matcher safe(String expected) => throwsA(
        isA<S3Error>().having(
          (e) => e.message,
          'redacted',
          allOf(contains(expected), isNot(contains('private'))),
        ),
      );
      await expectLater(wire.list(), safe('S3 V4'));
      detail = '';
      await expectLater(wire.put('key', 'body'), safe('写入权限'));
      await expectLater(wire.read('key'), safe('读取权限'));
      code = 'SignatureDoesNotMatch';
      await expectLater(wire.list(), safe('签名不匹配'));
      code = 'KeyTooLongError';
      await expectLater(wire.list(), safe('路径'));
    },
  );
  test(
    'failed second page aborts before merge or PUT without a silent fallback',
    () async {
      final db = QhDatabase.inMemory();
      addTearDown(db.close);
      final c = S3Config(
        endpoint: 'storage.example.org',
        region: 'local',
        bucket: 'tasks',
        key: 'data',
      );
      final requests = <http.Request>[];
      final service = S3Service(
        TaskRepository(db),
        MemoryAgentCredentialStore(),
        factory: (cfg, a, s) => S3Wire(
          cfg,
          a,
          s,
          client: MockClient((req) async {
            requests.add(req);
            if (requests.length == 1) {
              return http.Response(
                '<ListBucketResult><IsTruncated>true</IsTruncated><NextContinuationToken>+/=</NextContinuationToken></ListBucketResult>',
                200,
              );
            }
            return http.Response('', 403);
          }),
        ),
      );
      await service.save(c, 'fixture', 'fixture');
      await expectLater(
        service.sync(),
        throwsA(
          isA<S3Error>().having((e) => e.message, 'page', contains('分页')),
        ),
      );
      expect(requests, hasLength(2));
      expect(requests.last.url.queryParameters['continuation-token'], '+/=');
      expect(requests.every((req) => req.method == 'GET'), isTrue);
      expect(service.repo.hasS3State(c.source), isFalse);
      expect(service.last, isNull);
    },
  );
  test('only an explicitly accepted private IP may use HTTP', () {
    for (final endpoint in [
      'http://example.org',
      'http://192.168.0.1.evil.example',
      'http://8.8.8.8',
    ]) {
      expect(
        () => S3Config(
          endpoint: endpoint,
          region: 'local',
          bucket: 'tasks',
          key: 'data',
          allowInsecure: true,
        ),
        throwsA(isA<S3Error>()),
      );
    }
    expect(
      () => S3Config(
        endpoint: 'http://127.0.0.1',
        region: 'local',
        bucket: 'tasks',
        key: 'data',
      ),
      throwsA(isA<S3Error>()),
    );
  });
  test('two independent clients exchange signed objects over real HTTP', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    final objects = <String, List<int>>{};
    var verified = 0;
    server.listen((request) async {
      final response = request.response;
      try {
        final body = await request.fold<List<int>>([], (b, c) => b..addAll(c));
        if (!_valid(request, body)) {
          response.statusCode = 403;
          return;
        }
        verified++;
        final key = request.uri.pathSegments.sublist(1).join('/');
        if (request.uri.pathSegments.first != 'tasks') {
          response.statusCode = 404;
          return;
        }
        if (request.uri.queryParameters['list-type'] == '2') {
          if (request.uri.queryParameters['delimiter'] == '/') {
            final prefix = request.uri.queryParameters['prefix']!;
            final rows = <String>{};
            for (final item in objects.keys.where(
              (k) => k.startsWith(prefix),
            )) {
              final rest = item.substring(prefix.length);
              if (rest.contains('/')) {
                rows.add(
                  '<CommonPrefixes><Prefix>$prefix${rest.split('/').first}/</Prefix></CommonPrefixes>',
                );
              } else {
                rows.add('<Contents><Key>$item</Key></Contents>');
              }
            }
            response.add(
              utf8.encode(
                '<ListBucketResult><IsTruncated>false</IsTruncated>${rows.join()}</ListBucketResult>',
              ),
            );
            return;
          }
          response.add(
            utf8.encode(
              '<ListBucketResult><IsTruncated>false</IsTruncated>${objects.keys.map((k) => '<Contents><Key>$k</Key></Contents>').join()}</ListBucketResult>',
            ),
          );
        } else if (request.method == 'PUT') {
          objects[key] = body;
        } else if (request.method == 'DELETE') {
          objects.remove(key);
          response.statusCode = 204;
        } else if (objects.containsKey(key)) {
          response.add(objects[key]!);
        } else {
          response.statusCode = 404;
          response.write('<Error><Code>NoSuchKey</Code></Error>');
        }
      } finally {
        await response.close();
      }
    });
    final c = S3Config(
      endpoint: 'http://127.0.0.1:${server.port}',
      bucket: 'tasks',
      region: 'us-east-1',
      key: '清辉/计划+1.json',
      allowInsecure: true,
    );
    final databases = <QhDatabase>[];
    final devices = <S3Service>[];
    for (var i = 0; i < 2; i++) {
      final db = QhDatabase.inMemory();
      databases.add(db);
      addTearDown(db.close);
      final service = S3Service(
        TaskRepository(db),
        MemoryAgentCredentialStore(),
      );
      await service.save(c, 'fixture', 'fixture-value');
      devices.add(service);
    }
    final a = devices.first, b = devices.last;
    await a.test(c, '', '');
    expect(objects, isEmpty);
    final t = a.repo.createTask(const TaskDraft(title: '同步正文'));
    await a.sync();
    await b.sync();
    expect(b.repo.findById(t.id)!.title, '同步正文');
    b.repo.setCompleted(t.id, true);
    await b.sync();
    await a.sync();
    expect(a.repo.findById(t.id)!.completedAt, isNotNull);
    expect(objects, hasLength(2));
    await a.remove((await a.devices()).singleWhere((d) => !d.mine));
    expect(objects, hasLength(1));
    expect(verified, greaterThan(10));
    await a.withCalendarWire(
      (left) => b.withCalendarWire(
        (right) => checkCalendarExchange(
          databases.first,
          databases.last,
          FileCalendarPort(left, (_) {}),
          FileCalendarPort(right, (_) {}),
        ),
      ),
    );
  });
}

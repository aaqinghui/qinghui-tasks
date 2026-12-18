import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:qinghui_tasks/data/sync/qinghui_sync_client.dart';

void main() {
  test('requires HTTPS except for loopback development servers', () {
    expect(
      QinghuiSyncClient.normalizeServerUrl('https://tasks.example.com///'),
      'https://tasks.example.com',
    );
    expect(
      QinghuiSyncClient.normalizeServerUrl('http://127.0.0.1:8080'),
      'http://127.0.0.1:8080',
    );
    expect(
      () => QinghuiSyncClient.normalizeServerUrl('http://tasks.example.com'),
      throwsA(isA<SyncApiException>()),
    );
  });

  test('login sends device identity and parses workspace session', () async {
    late http.Request captured;
    final client = QinghuiSyncClient(
      client: MockClient((request) async {
        captured = request;
        return http.Response(
          jsonEncode({
            'token': 'secret-token',
            'expiresAt': '2027-01-01T00:00:00Z',
            'user': {'id': 'user_1', 'email': 'me@example.com'},
            'workspace': {'id': 'ws_default', 'name': '我的清辉清单', 'revision': 0},
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );

    final session = await client.login(
      serverUrl: 'https://tasks.example.com',
      email: 'me@example.com',
      password: 'password-123',
      deviceId: 'device-flutter-1',
    );

    expect(captured.url.path, '/v1/auth/login');
    expect(captured.headers['X-Device-Id'], 'device-flutter-1');
    expect(session.token, 'secret-token');
    expect(session.workspaceId, 'ws_default');
  });

  test('push turns HTTP 409 into a typed conflict response', () async {
    final client = QinghuiSyncClient(
      client: MockClient((request) async {
        return http.Response.bytes(
          utf8.encode(
            jsonEncode({
              'error': {'code': 'CONFLICT', 'message': '部分实体存在更新'},
              'revision': 7,
              'conflicts': [
                {
                  'mutationId': 'mutation-0001',
                  'entityType': 'task',
                  'entityId': 'task-1',
                  'serverEntity': {'id': 'task-1', 'version': 3},
                },
              ],
            }),
          ),
          409,
        );
      }),
    );

    expect(
      () => client.push(
        serverUrl: 'https://tasks.example.com',
        token: 'secret',
        deviceId: 'device-flutter-1',
        baseRevision: 6,
        mutations: [
          {
            'mutation_id': 'mutation-0001',
            'entity_type': 'task',
            'entity_id': 'task-1',
            'operation': 'upsert',
            'base_version': 1,
            'payload': jsonEncode({'id': 'task-1', 'title': '本地'}),
          },
        ],
      ),
      throwsA(
        isA<SyncConflictException>().having(
          (error) => error.conflicts.single['entityId'],
          'entityId',
          'task-1',
        ),
      ),
    );
  });
}

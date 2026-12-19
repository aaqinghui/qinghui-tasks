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

  test('reads expanded read-only external events', () async {
    late Uri captured;
    final client = QinghuiSyncClient(
      client: MockClient((request) async {
        captured = request.url;
        return http.Response.bytes(
          utf8.encode(
            jsonEncode({
              'events': [
                {
                  'id': 'event-1',
                  'subscriptionId': 'sub-1',
                  'calendarName': '项目日历',
                  'title': '评审',
                  'startDate': '2026-12-20',
                  'endDate': '2026-12-20',
                  'startTime': '09:00',
                  'endTime': '10:00',
                  'allDay': false,
                  'calendarColor': '#5479D4',
                  'location': '会议室 A',
                },
              ],
              'from': '2026-12-01',
              'to': '2026-12-31',
            }),
          ),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    );

    final events = await client.fetchExternalEvents(
      serverUrl: 'https://tasks.example.com',
      token: 'secret',
      deviceId: 'device-1',
      from: DateTime(2026, 12, 1),
      to: DateTime(2026, 12, 31),
    );

    expect(captured.path, '/v1/external-events');
    expect(captured.queryParameters, {
      'from': '2026-12-01',
      'to': '2026-12-31',
    });
    expect(events.single.title, '评审');
    expect(events.single.covers(DateTime(2026, 12, 20)), isTrue);
    expect(events.single.covers(DateTime(2026, 12, 21)), isFalse);
    expect(events.single.startTimeMinutes, 9 * 60);
  });

  test('lists, toggles and deletes external calendar subscriptions', () async {
    final requests = <String>[];
    final client = QinghuiSyncClient(
      client: MockClient((request) async {
        requests.add('${request.method} ${request.url.path}');
        if (request.method == 'GET') {
          return http.Response(
            jsonEncode({
              'subscriptions': [
                {
                  'id': 'sub-1',
                  'kind': 'caldav',
                  'name': '账户日历',
                  'color': '#5479D4',
                  'enabled': true,
                },
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('{}', 200);
      }),
    );

    final subscriptions = await client.listExternalCalendars(
      serverUrl: 'https://tasks.example.com',
      token: 'secret',
      deviceId: 'device-1',
    );
    await client.setExternalCalendarEnabled(
      serverUrl: 'https://tasks.example.com',
      token: 'secret',
      deviceId: 'device-1',
      id: subscriptions.single.id,
      enabled: false,
    );
    await client.deleteExternalCalendar(
      serverUrl: 'https://tasks.example.com',
      token: 'secret',
      deviceId: 'device-1',
      id: subscriptions.single.id,
    );

    expect(subscriptions.single.name, '账户日历');
    expect(subscriptions.single.kind, 'caldav');
    expect(requests, [
      'GET /v1/external-calendars',
      'PATCH /v1/external-calendars/sub-1',
      'DELETE /v1/external-calendars/sub-1',
    ]);
  });

  test('updates project metadata with PATCH and maps conflicts', () async {
    var calls = 0;
    late http.Request captured;
    final client = QinghuiSyncClient(
      client: MockClient((request) async {
        captured = request;
        calls += 1;
        if (calls == 1) {
          return http.Response(
            jsonEncode({
              'revision': 8,
              'project': {
                'id': 'list-1',
                'name': '新清单',
                'color': '#E67E22',
                'archived': true,
                'version': 2,
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response(
          jsonEncode({
            'error': {
              'code': 'CONFLICT',
              'message': 'Project version is stale',
            },
            'revision': 9,
            'project': {
              'id': 'list-1',
              'name': '服务端清单',
              'color': '#27AE60',
              'archived': false,
              'version': 3,
            },
          }),
          409,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    final mutation = {
      'id': 'list-1',
      'name': '新清单',
      'color': '#E67E22',
      'archived': true,
      'mutationId': 'project-update-001',
      'baseVersion': 1,
      'updatedAt': 1790000000000,
    };

    final result = await client.updateProject(
      serverUrl: 'https://tasks.example.com',
      token: 'secret',
      deviceId: 'device-1',
      baseRevision: 7,
      mutation: mutation,
    );
    expect(result.accepted, ['project-update-001']);
    expect(captured.method, 'PATCH');
    expect(captured.url.path, '/v1/projects/list-1');
    expect(
      () => client.updateProject(
        serverUrl: 'https://tasks.example.com',
        token: 'secret',
        deviceId: 'device-1',
        baseRevision: 8,
        mutation: {...mutation, 'mutationId': 'project-update-002'},
      ),
      throwsA(
        isA<SyncConflictException>().having(
          (error) => error.conflicts.single['serverEntity'],
          'serverEntity',
          isA<Map>().having((entity) => entity['version'], 'version', 3),
        ),
      ),
    );
  });

  test('reads metadata and synchronizes saved filters with receipts', () async {
    final requests = <http.Request>[];
    final client = QinghuiSyncClient(
      client: MockClient((request) async {
        requests.add(request);
        if (request.url.path == '/v1/metadata') {
          return http.Response(
            jsonEncode({
              'revision': 12,
              'categoryWrites': true,
              'categories': [
                {'id': 'work', 'name': '工作', 'color': '#E74C3C'},
              ],
              'folders': [
                {'id': 'folder-1', 'name': '年度', 'version': 2},
              ],
              'filters': [
                {
                  'id': 'filter-1',
                  'name': '高优先级',
                  'criteria': {'priority': 'high'},
                  'updatedAt': 100,
                  'version': 1,
                },
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response(
          jsonEncode({
            'revision': 13,
            'filters': [
              {
                'id': 'filter-1',
                'name': '高优先级',
                'criteria': {'priority': 'high'},
                'updatedAt': 101,
                'version': 2,
              },
            ],
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );

    final snapshot = await client.fetchMetadata(
      serverUrl: 'https://tasks.example.com',
      token: 'secret',
      deviceId: 'device-1',
    );
    expect(snapshot.revision, 12);
    expect(snapshot.categoryWrites, isTrue);
    expect((snapshot.raw['folders'] as List).single['name'], '年度');

    final result = await client.syncFilters(
      serverUrl: 'https://tasks.example.com',
      token: 'secret',
      deviceId: 'device-1',
      filters: [
        {'id': 'filter-1', 'name': '高优先级', 'mutationId': 'filter-edit-1'},
      ],
    );
    expect(result['revision'], 13);
    expect(requests.last.method, 'POST');
    expect(requests.last.url.path, '/v1/filters/sync');
    expect(
      (jsonDecode(requests.last.body) as Map)['filters'][0]['mutationId'],
      'filter-edit-1',
    );
  });

  test(
    'category write keeps server entity and code-specific conflict',
    () async {
      var call = 0;
      final client = QinghuiSyncClient(
        client: MockClient((request) async {
          call += 1;
          if (call == 1) {
            return http.Response(
              jsonEncode({
                'revision': 5,
                'entity': {
                  'kind': 'category',
                  'id': 'category-1',
                  'version': 1,
                  'data': {'name': '阅读', 'deleted': false},
                },
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response(
            jsonEncode({
              'error': {
                'code': 'CATEGORY_IN_USE',
                'message': 'Category has tasks',
              },
            }),
            409,
            headers: {'content-type': 'application/json'},
          );
        }),
      );
      final saved = await client.upsertOrganizer(
        serverUrl: 'https://tasks.example.com',
        token: 'secret',
        deviceId: 'device-1',
        kind: 'category',
        documentId: 'category-1',
        baseVersion: 0,
        mutationId: 'category-create-1',
        data: const {
          'name': '阅读',
          'color': '#4D6EF5',
          'icon': '📚',
          'deleted': false,
        },
      );
      expect(saved.entity?['version'], 1);
      expect(
        () => client.upsertOrganizer(
          serverUrl: 'https://tasks.example.com',
          token: 'secret',
          deviceId: 'device-1',
          kind: 'category',
          documentId: 'category-1',
          baseVersion: 1,
          mutationId: 'category-delete-1',
          data: const {
            'name': '阅读',
            'color': '#4D6EF5',
            'icon': '📚',
            'deleted': true,
          },
        ),
        throwsA(
          isA<SyncApiException>().having(
            (error) => error.statusCode,
            'statusCode',
            409,
          ),
        ),
      );
    },
  );

  test(
    'pull rejects incomplete or unordered pages before applying them',
    () async {
      final unordered = QinghuiSyncClient(
        client: MockClient((request) async {
          return http.Response(
            jsonEncode({
              'revision': 44,
              'hasMore': false,
              'changes': [
                {
                  'revision': 43,
                  'entityType': 'task',
                  'entityId': 'a',
                  'operation': 'upsert',
                  'entity': {'id': 'a', 'title': 'A', 'version': 1},
                },
                {
                  'revision': 42,
                  'entityType': 'task',
                  'entityId': 'a',
                  'operation': 'upsert',
                  'entity': {'id': 'a', 'title': 'A', 'version': 1},
                },
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }),
      );
      expect(
        () => unordered.pull(
          serverUrl: 'https://tasks.example.com',
          token: 'secret',
          deviceId: 'device-1',
          sinceRevision: 41,
        ),
        throwsA(isA<SyncApiException>()),
      );

      final missing = QinghuiSyncClient(
        client: MockClient((request) async {
          return http.Response(
            jsonEncode({'revision': 44, 'hasMore': false}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }),
      );
      expect(
        () => missing.pull(
          serverUrl: 'https://tasks.example.com',
          token: 'secret',
          deviceId: 'device-1',
          sinceRevision: 41,
        ),
        throwsA(isA<SyncApiException>()),
      );
    },
  );

  test(
    'push validates receipts and returns positional server entities',
    () async {
      final mutations = [
        {
          'mutation_id': 'mutation-0001',
          'entity_type': 'task',
          'entity_id': 'task-1',
          'operation': 'upsert',
          'base_version': 1,
          'payload': jsonEncode({'id': 'task-1', 'title': '本地'}),
        },
      ];
      final client = QinghuiSyncClient(
        client: MockClient((request) async {
          return http.Response(
            jsonEncode({
              'revision': 8,
              'accepted': ['mutation-0001'],
              'duplicates': [],
              'entities': [
                {'id': 'task-1', 'title': '服务器', 'version': 2},
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }),
      );
      final result = await client.push(
        serverUrl: 'https://tasks.example.com',
        token: 'secret',
        deviceId: 'device-1',
        baseRevision: 7,
        mutations: mutations,
      );
      expect(result.revision, 8);
      expect(result.entities.single['title'], '服务器');

      final broken = QinghuiSyncClient(
        client: MockClient((request) async {
          return http.Response(
            jsonEncode({
              'revision': 8,
              'accepted': ['mutation-0001'],
              'duplicates': [],
              'entities': [
                {'id': 'other-task', 'version': 2},
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }),
      );
      expect(
        () => broken.push(
          serverUrl: 'https://tasks.example.com',
          token: 'secret',
          deviceId: 'device-1',
          baseRevision: 7,
          mutations: mutations,
        ),
        throwsA(isA<SyncApiException>()),
      );
    },
  );
}

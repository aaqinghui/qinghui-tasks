import 'dart:convert';
import 'package:qinghui_tasks/domain/services/system_timezone.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:qinghui_tasks/data/sync/qinghui_sync_client.dart';
import 'package:qinghui_tasks/domain/models/external_event.dart';

void main() {
  test(
    'bound targets negotiate time and repeat support without losing identity or final purge',
    () async {
      final client = QinghuiSyncClient(
        client: MockClient((request) async {
          final pull = request.url.path.endsWith('/pull');
          expect(request.headers['X-Qinghui-Instance'], 'instance');
          expect(request.headers['X-Qinghui-User'], 'user');
          expect(request.headers['X-Qinghui-Workspace'], 'space');
          expect(
            request.headers['X-Qinghui-Capabilities']!
                .split(',')
                .map((s) => s.trim()),
            containsAll([
              'project-folder-sync',
              'task-schedule-reminder-v1',
              'sync-target-v1',
              'final-purge-v1',
              pull ? 'task-repeat-quarantine-v1' : 'task-time-unknown-v1',
            ]),
          );
          return http.Response(
            jsonEncode({
              'revision': 0,
              'changes': [],
              'hasMore': false,
              'accepted': [],
              'duplicates': [],
              'entities': [],
            }),
            200,
          );
        }),
      );
      client.bindIdentity('session', (
        instance: 'instance',
        user: 'user',
        workspace: 'space',
        revision: 0,
        legacySession: false,
      ));
      const url = 'https://tasks.example.com';
      await client.fetchMetadata(
        serverUrl: url,
        token: 'session',
        deviceId: 'device',
      );
      await client.pull(
        serverUrl: url,
        token: 'session',
        deviceId: 'device',
        sinceRevision: 0,
      );
      await client.push(
        serverUrl: url,
        token: 'session',
        deviceId: 'device',
        baseRevision: 0,
        mutations: const [],
      );
    },
  );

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

  test(
    'push rejects conflict receipts that do not match the sent batch',
    () async {
      final client = QinghuiSyncClient(
        client: MockClient((request) async {
          return http.Response.bytes(
            utf8.encode(
              jsonEncode({
                'error': {'code': 'CONFLICT', 'message': '冲突'},
                'revision': 7,
                'conflicts': [
                  {
                    'mutationId': 'unknown-mutation',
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
      await expectLater(
        client.push(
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
        throwsA(isA<SyncApiException>()),
      );
    },
  );

  test('reads expanded read-only external events', () async {
    // The fixture is 09:00 in Shanghai. Pin the viewer independently of
    // the machine running the tests, then check the same instant in UTC.
    addTearDown(resetSystemTimezoneForTesting);
    configureSystemTimezone('Asia/Shanghai');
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
                  'calendarId': 'calendar-1',
                  'calendarName': '项目日历',
                  'uid': 'uid-1',
                  'recurrenceId': '20261220T090000Z',
                  'title': '评审',
                  'startDate': '2026-12-20',
                  'endDate': '2026-12-20',
                  'startTime': '09:00',
                  'endTime': '10:00',
                  'allDay': false,
                  'calendarColor': '#5479D4',
                  'location': '会议室 A',
                  'timezone': 'Asia/Shanghai',
                  'status': 'confirmed',
                  'url': 'https://calendar.example.com/event-1',
                  'sourceName': '项目团队',
                  'recurring': true,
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
      'from': '2026-11-29',
      'to': '2027-01-02',
      'startUtc': DateTime(2026, 12, 1).toUtc().toIso8601String(),
      'endUtc': DateTime(2027, 1, 1).toUtc().toIso8601String(),
      'viewerZone': 'Asia/Shanghai',
    });
    expect(events.single.title, '评审');
    expect(events.single.covers(DateTime(2026, 12, 20)), isTrue);
    expect(events.single.covers(DateTime(2026, 12, 21)), isFalse);
    expect(events.single.startTimeMinutes, 9 * 60);
    expect(events.single.calendarId, 'calendar-1');
    expect(events.single.uid, 'uid-1');
    expect(events.single.recurrenceId, '20261220T090000Z');
    expect(events.single.timezone, 'Asia/Shanghai');
    expect(events.single.status, 'confirmed');
    expect(events.single.url, 'https://calendar.example.com/event-1');
    expect(events.single.sourceName, '项目团队');
    expect(events.single.recurring, isTrue);
    expect(events.single.endTimeMinutes, 10 * 60);
    expect(events.single.startUtc, DateTime.utc(2026, 12, 20, 1));
    expect(events.single.endUtc, DateTime.utc(2026, 12, 20, 2));

    configureSystemTimezone('Etc/UTC');
    final utc = await client.fetchExternalEvents(
      serverUrl: 'https://tasks.example.com',
      token: 'secret',
      deviceId: 'device-1',
      from: DateTime(2026, 12, 1),
      to: DateTime(2026, 12, 31),
    );
    expect(captured.queryParameters['viewerZone'], 'Etc/UTC');
    expect(utc.single.startUtc, events.single.startUtc);
    expect(utc.single.endUtc, events.single.endUtc);
    expect(utc.single.startTimeMinutes, 60);
    expect(utc.single.endTimeMinutes, 2 * 60);
    expect(utc.single.timezone, 'Asia/Shanghai');
  });

  test(
    'invalid subscription responses never become an empty snapshot',
    () async {
      for (final value in [
        null,
        {},
        [
          {'name': 'missing-id'},
        ],
        [
          {
            'id': '1',
            'calendars': [{}],
          },
        ],
      ]) {
        final client = QinghuiSyncClient(
          client: MockClient(
            (_) async =>
                http.Response(jsonEncode({'subscriptions': value}), 200),
          ),
        );
        await expectLater(
          client.listExternalCalendars(
            serverUrl: 'https://tasks.example.com',
            token: 'test',
            deviceId: 'test',
          ),
          throwsA(isA<SyncApiException>()),
        );
      }
    },
  );

  test(
    'skips event entries without ids and rejects malformed event fields',
    () async {
      QinghuiSyncClient clientFor(Object? events) => QinghuiSyncClient(
        client: MockClient(
          (_) async => http.Response(jsonEncode({'events': events}), 200),
        ),
      );
      Future<List<ExternalEvent>> fetch(QinghuiSyncClient client) =>
          client.fetchExternalEvents(
            serverUrl: 'https://tasks.example.com',
            token: 'test',
            deviceId: 'test',
            from: DateTime(2026, 12, 1),
            to: DateTime(2026, 12, 31),
          );

      final events = await fetch(
        clientFor([
          {'id': '', 'startDate': '2026-12-20'},
          {'id': 'missing-start'},
          {'id': 'event-1', 'startDate': '2026-12-20'},
        ]),
      );
      expect(events.single.id, 'event-1');

      for (final malformed in [
        null,
        [42],
        [
          {'id': 'e', 'startDate': 42},
        ],
        [
          {'id': 'e', 'startDate': '2026-12-20', 'allDay': 'no'},
        ],
      ]) {
        await expectLater(
          fetch(clientFor(malformed)),
          throwsA(isA<SyncApiException>()),
        );
      }
    },
  );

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
                  'calendars': [
                    {'id': 'child-1', 'name': '工作', 'enabled': true},
                    {'id': 'child-2', 'name': '家庭', 'enabled': false},
                  ],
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
    expect(subscriptions.single.calendars.map((c) => c.name), ['工作', '家庭']);
    expect(subscriptions.single.calendars.last.enabled, isFalse);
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
    expect(captured.headers['X-Qinghui-Capabilities'], 'project-folder-sync');
    expect(result.entity?['version'], 2);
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

  test('base version zero writes are sent as create-only preconditions', () {
    final create = {
      'mutation_id': 'm-create',
      'entity_id': 'task-1',
      'operation': 'upsert',
      'base_version': 0,
      'payload': jsonEncode({'id': 'task-1', 'title': '导入任务'}),
    };
    final delete = {
      'mutation_id': 'm-delete',
      'entity_id': 'task-2',
      'operation': 'delete',
      'base_version': 0,
      'payload': jsonEncode({'deletedAt': null}),
    };
    expect(
      SyncProtocol.wireBaseVersion(create),
      SyncProtocol.createOnlyBaseVersion,
    );
    expect(SyncProtocol.wireBaseVersion(delete), 0);
    expect(SyncProtocol.wireBaseVersion({...create, 'base_version': 4}), 4);
  });

  test(
    '409 TASK_PURGED is a permanent rejection rather than a conflict',
    () async {
      final client = QinghuiSyncClient(
        client: MockClient((request) async {
          return http.Response(
            jsonEncode({
              'error': {
                'code': 'TASK_PURGED',
                'message':
                    'Task was permanently deleted and cannot be restored',
              },
            }),
            409,
            headers: {'content-type': 'application/json'},
          );
        }),
      );
      await expectLater(
        client.push(
          serverUrl: 'https://tasks.example.com',
          token: 'secret',
          deviceId: 'device-1',
          baseRevision: 7,
          mutations: [
            {
              'mutation_id': 'mutation-0001',
              'entity_id': 'task-1',
              'operation': 'restore',
              'base_version': 5,
              'payload': jsonEncode({'projectId': 'inbox'}),
            },
          ],
        ),
        throwsA(
          isA<SyncApiException>()
              .having((error) => error.statusCode, 'statusCode', 409)
              .having((error) => error.code, 'code', 'TASK_PURGED'),
        ),
      );
    },
  );
}

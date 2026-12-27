import 'dart:convert';
import 'package:qinghui_tasks/data/repositories/external_calendar_repository.dart';
import 'package:qinghui_tasks/data/sync/external_subscriptions.dart';
import 'package:qinghui_tasks/domain/services/system_timezone.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:qinghui_tasks/app/app_preferences.dart';
import 'package:qinghui_tasks/application/calendar_gateway.dart';
import 'package:qinghui_tasks/application/sync_controller.dart';
import 'package:qinghui_tasks/application/task_controller.dart';
import 'package:qinghui_tasks/application/agent_controller.dart';
import 'package:qinghui_tasks/application/sync_session_store.dart';
import 'package:qinghui_tasks/platform/agent_credentials.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/sync/qinghui_sync_client.dart';
import 'package:qinghui_tasks/data/sync/s3_wire.dart';
import 'package:qinghui_tasks/data/transfer/calendar_exchange.dart';
import 'package:qinghui_tasks/data/transfer/transfer_store.dart';
import 'package:qinghui_tasks/domain/transfer/ics_codec.dart';

const one = '00000000-0000-4000-8000-000000000001',
    two = '00000000-0000-4000-8000-000000000002';
final file = IcsCodec.parse(
  'BEGIN:VCALENDAR\nVERSION:2.0\nBEGIN:VEVENT\nUID:x\nSUMMARY:开会\nDTSTART:20270101T010000Z\nEND:VEVENT\nEND:VCALENDAR',
);

class Branches implements CalendarPort {
  bool fail = false;
  int writes = 0;
  final data = <String, List<Map<String, dynamic>>>{};
  @override
  Future<List<String>> list() async => data.keys.toList();
  @override
  Future<List<Map<String, dynamic>>> heads(String id) async {
    if (fail && id == one) throw const FormatException('模拟断网');
    return data[id] ?? [];
  }

  @override
  Future<String> body(String id, Map<String, dynamic> head) async =>
      file.content;
  @override
  Future<void> write(
    String id,
    Map<String, dynamic> head,
    String content,
  ) async {
    writes++;
    data[id] = [head];
  }
}

Map<String, dynamic> head(String id, String writer, {bool deleted = false}) => {
  'id': id,
  'writer': writer,
  'clock': {writer: 1},
  'digest': deleted ? '' : s3Hash(file.content),
  'deleted': deleted,
  'name': deleted ? '' : '远端$writer',
  'visibility': 'calendar',
  'color': '#123456',
};
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late QhDatabase db;
  late CalendarExchange x;
  late TransferStore store;
  setUp(() {
    db = QhDatabase.inMemory();
    db.raw.execute(
      "UPDATE sync_authority SET source='test',channel='webdav',phase='active'",
    );
    x = CalendarExchange(db);
    store = TransferStore(db);
  });
  tearDown(() => db.close());
  for (final failure in ['identity', 'index', 'download', 'upload']) {
    test(
      'R17 expired $failure calendar authority pauses the original destination',
      () async {
        const origin = 'https://calendar.example.org';
        final source = s3Hash(
          jsonEncode(['http', origin, 'instance', 'u', 'ws']),
        );
        store.tasks.configureSync(serverUrl: origin, workspaceId: 'ws');
        db.raw.execute(
          "UPDATE sync_authority SET channel='http',source=?,http_source=?,phase='active'",
          [source, source],
        );
        final secure = MemoryAgentCredentialStore();
        await SyncSessionStore(secure).write(
          token: 'fixture',
          workspaceId: 'ws',
          serverUrl: origin,
          email: 'test@example.org',
          source: source,
        );
        final calls = <String>[];
        final client = QinghuiSyncClient(
          client: MockClient((req) async {
            calls.add(req.url.path);
            final me = req.url.path == '/v1/me';
            if (me) {
              return http.Response(
                jsonEncode({
                  'instanceId': failure == 'identity' ? 'other' : 'instance',
                  'userId': 'u',
                  'workspaceId': 'ws',
                  'revision': 1,
                  'capabilities': ['sync-target-v1', 'final-purge-v1'],
                }),
                200,
              );
            }
            if (failure == 'upload' && req.method == 'GET') {
              return http.Response('{"version":0}', 200);
            }
            return http.Response('{"error":{"message":"expired"}}', 401);
          }),
        );
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final container = ProviderContainer(
          overrides: [
            qhDatabaseProvider.overrideWithValue(db),
            sharedPreferencesProvider.overrideWithValue(prefs),
            agentCredentialStoreProvider.overrideWithValue(secure),
            syncClientProvider.overrideWithValue(client),
          ],
        );
        addTearDown(container.dispose);
        container.read(syncControllerProvider);
        await Future<void>.delayed(Duration.zero);
        final gate = container.read(calendarGatewayProvider);
        if (failure == 'download' || failure == 'upload') {
          if (failure == 'upload') store.addFile(file, '本机', one);
          gate.data.allow(one);
          await expectLater(gate.sync(), throwsA(isA<Exception>()));
        } else {
          await expectLater(gate.discover(), throwsA(isA<Exception>()));
        }
        expect(calls.first, '/v1/me');
        if (failure == 'identity') expect(calls, hasLength(1));
        expect(store.tasks.ledger.phase, 'paused');
        expect(container.read(syncControllerProvider).authenticated, isFalse);
      },
    );
  }
  test(
    'R03 cached UTC times reproject on viewer-zone changes without re-fetch',
    () {
      addTearDown(resetSystemTimezoneForTesting);
      configureSystemTimezone('Asia/Shanghai');
      final items = parseExternalEvents([
        {
          'id': 'legacy',
          'startDate': '2027-01-12',
          'endDate': '2027-01-12',
          'startTime': '23:30',
          'endTime': '00:00',
          'timezone': 'America/New_York',
          'allDay': false,
        },
      ]);
      final cache = ExternalCalendarRepository(db);
      cache.replaceCache(subscriptions: const [], events: items);
      expect(cache.events().single.startDate, DateTime(2027, 1, 13));
      configureSystemTimezone('America/New_York');
      expect(cache.events().single.startDate, DateTime(2027, 1, 12));
      expect(cache.events().single.endDate, DateTime(2027, 1, 12));
      expect(cache.events().single.endTimeMinutes, 0);
      expect(
        legacyEventBounds(
          DateTime(2027, 11, 7),
          DateTime(2027, 11, 7),
          90,
          150,
          'America/New_York',
        ),
        isNull,
      );
    },
  );
  test(
    'R13 selecting the live side after a local delete creates an unrelated unshared copy',
    () async {
      final c = Branches()..data[one] = [head(one, one)];
      x.allow(one);
      await x.sync(c);
      store.changeFile(store.files.single, remove: true);
      c.data[one] = [
        head(one, one)..['clock'] = {one: 2},
      ];
      await expectLater(x.sync(c), throwsFormatException);
      await x.sync(c, only: one, resolve: 'remote');
      expect(store.files.single.id, isNot(one));
      expect(x.grants.containsKey(store.files.single.id), isFalse);
      expect(c.data[one]!.single['deleted'], true);
    },
  );
  test('R13 ambiguous remote can never fall back to a local write', () async {
    store.addFile(file, '本机', one);
    x.allow(one);
    final c = Branches()
      ..data[one] = [head(one, one), head(one, two, deleted: true)];
    await expectLater(x.sync(c), throwsFormatException);
    await expectLater(
      x.sync(c, only: one, resolve: 'remote'),
      throwsFormatException,
    );
    expect(c.writes, 0);
    expect(store.files.single.name, '本机');
  });
  test(
    'R13 selecting a specific remote candidate publishes that selection, not the local content',
    () async {
      store.addFile(file, '本机', one);
      x.allow(one);
      final c = Branches()..data[one] = [head(one, one), head(one, two)];
      await expectLater(x.sync(c), throwsFormatException);
      final selected = x.candidateKey(c.data[one]!.last);
      await x.sync(c, only: one, resolve: 'candidate:$selected');
      expect(store.files.single.name, '远端$two');
      expect(c.data[one]!.single['name'], '远端$two');
      expect(c.data[one]!.single['clock'], containsPair(one, 1));
      expect(c.data[one]!.single['clock'], containsPair(two, 1));
    },
  );
  test(
    'R14 committed delete invalidates projection even if next collection fails',
    () async {
      final c = Branches()
        ..data[one] = [head(one, one)]
        ..data[two] = [head(two, two)];
      x.allow(two);
      x.allow(one);
      await x.sync(c);
      c
        ..fail = true
        ..data[two] = [
          head(two, two, deleted: true)..['clock'] = {two: 2},
        ];
      var refreshed = 0;
      await expectLater(
        x.sync(c, committed: () => refreshed++),
        throwsFormatException,
      );
      expect(refreshed, 1);
      expect(store.files.single.id, one);
    },
  );
  test(
    'R14 the second calendar still receives a tombstone after first failed',
    () async {
      final c = Branches()
        ..data[one] = [head(one, one)]
        ..data[two] = [head(two, two)];
      x.allow(one);
      x.allow(two);
      await x.sync(c);
      final tomb = head(two, two, deleted: true)..['clock'] = {two: 2};
      c
        ..fail = true
        ..data[two] = [tomb];
      await expectLater(x.sync(c), throwsFormatException);
      expect(store.files.map((e) => e.id), [one]);
    },
  );
  test(
    'R04 split and combine clipped remote windows without duplicates',
    () async {
      var n = 0;
      final client = QinghuiSyncClient(
        client: MockClient((r) async {
          n++;
          return http.Response(
            jsonEncode({
              'truncated': n == 1,
              'instants': true,
              'events': [
                {
                  'id': 'common',
                  'startDate': '2027-01-01',
                  'endDate': '2027-01-05',
                  'allDay': true,
                },
                if (n == 3)
                  {'id': 'late', 'startDate': '2027-01-05', 'allDay': true},
              ],
            }),
            200,
          );
        }),
      );
      final rows = await client.fetchExternalEvents(
        serverUrl: 'https://example.org',
        token: 'example',
        deviceId: 'dev',
        from: DateTime(2027, 1, 1),
        to: DateTime(2027, 1, 5),
      );
      expect(rows.map((e) => e.id), ['common', 'late']);
      expect(n, 3);
    },
  );
  test(
    'R03 legacy server widens time windows and recovers a midnight end',
    () async {
      final requests = <Uri>[];
      final client = QinghuiSyncClient(
        client: MockClient((r) async {
          requests.add(r.url);
          return http.Response(
            jsonEncode({
              'events': [
                {
                  'id': 'midnight',
                  'startDate': '2027-01-12',
                  'endDate': '2027-01-12',
                  'startTime': '23:30',
                  'endTime': '00:00',
                  'timezone': 'America/New_York',
                  'allDay': false,
                },
              ],
            }),
            200,
          );
        }),
      );
      final rows = await client.fetchExternalEvents(
        serverUrl: 'https://example.org',
        token: 'example',
        deviceId: 'dev',
        from: DateTime(2027, 1, 12),
        to: DateTime(2027, 1, 13),
      );
      expect(requests.last.queryParameters['from'], '2027-01-10');
      expect(rows.single.startUtc, DateTime.utc(2027, 1, 13, 4, 30));
      expect(rows.single.endUtc, DateTime.utc(2027, 1, 13, 5));
    },
  );
}

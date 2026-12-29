import 'dart:async';
import 'package:qinghui_tasks/application/subscription_session.dart';
import 'package:qinghui_tasks/application/agent_controller.dart';
import 'package:qinghui_tasks/platform/agent_credentials.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/app/app_preferences.dart';
import 'package:qinghui_tasks/application/external_calendar_controller.dart';
import 'package:qinghui_tasks/application/sync_controller.dart';
import 'package:qinghui_tasks/application/task_controller.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/external_calendar_repository.dart';
import 'package:qinghui_tasks/data/sync/qinghui_sync_client.dart';
import 'package:qinghui_tasks/domain/models/external_event.dart';
import 'package:qinghui_tasks/domain/models/sync_state.dart';
import 'package:qinghui_tasks/domain/services/local_date.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _TestSyncController extends SyncController {
  int expireCount = 0;
  String? expiredMessage;
  String? _token = 'token-1';
  String _workspaceId = 'workspace-1';

  @override
  SyncViewState build() => _viewState();

  SyncViewState _viewState() {
    return SyncViewState(
      serverUrl: 'https://tasks.example.com',
      email: 'me@example.com',
      deviceId: 'device-1',
      token: _token,
      workspaceId: _workspaceId,
      syncing: false,
      message: '',
      error: '',
      syncState: SyncState(
        serverUrl: 'https://tasks.example.com',
        workspaceId: _workspaceId,
        lastRevision: 0,
      ),
      conflicts: const [],
    );
  }

  void setSession({String? token, String workspaceId = 'workspace-1'}) {
    _token = token;
    _workspaceId = workspaceId;
    state = _viewState();
  }

  @override
  Future<void> expireSession(String message) async {
    expireCount++;
    expiredMessage = message;
    setSession(token: null, workspaceId: '');
  }
}

class _ControlledExternalClient extends QinghuiSyncClient {
  final List<({DateTime from, DateTime to, String token})> calls = [];
  final Map<int, Completer<void>> started = {};
  final Map<int, Completer<void>> gates = {};
  final String? failToken;
  bool failEvents = false;
  List<ExternalCalendarSubscription> subscriptions = const [];

  _ControlledExternalClient({this.failToken});

  @override
  Future<void> deleteExternalCalendar({
    required String serverUrl,
    required String token,
    required String deviceId,
    required String id,
  }) async {
    throw const SyncApiException('登录失效', statusCode: 401);
  }

  @override
  Future<List<ExternalCalendarSubscription>> listExternalCalendars({
    required String serverUrl,
    required String token,
    required String deviceId,
  }) async => subscriptions;

  @override
  Future<List<ExternalEvent>> fetchExternalEvents({
    required String serverUrl,
    required String token,
    required String deviceId,
    required DateTime from,
    required DateTime to,
  }) async {
    final callNumber = calls.length + 1;
    calls.add((from: from, to: to, token: token));
    final startedCompleter = started[callNumber];
    if (startedCompleter != null && !startedCompleter.isCompleted) {
      startedCompleter.complete();
    }
    final gate = gates[callNumber];
    if (gate != null) await gate.future;
    if (failEvents) throw const SyncApiException('日程请求失败');
    if (token == failToken) {
      throw SyncApiException('登录已失效，请重新登录', statusCode: 401);
    }
    return [
      ExternalEvent(
        id: 'external-$token-$callNumber',
        subscriptionId: 'sub-1',
        calendarName: '项目日历',
        title: '外部事件-$token-$callNumber',
        startDate: dateOnly(from),
        endDate: dateOnly(from),
        startTimeMinutes: 9 * 60,
        endTimeMinutes: 10 * 60,
        allDay: false,
      ),
    ];
  }
}

Future<void> _waitFor(bool Function() condition) async {
  for (var attempt = 0; attempt < 200; attempt++) {
    if (condition()) return;
    await Future<void>.delayed(Duration.zero);
  }
  fail('condition was not reached');
}

Future<({ProviderContainer container, _TestSyncController sync})> _setup({
  required QhDatabase database,
  required _ControlledExternalClient client,
}) async {
  SharedPreferences.setMockInitialValues({});
  final preferences = await SharedPreferences.getInstance();
  final sync = _TestSyncController();
  final container = ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(preferences),
      qhDatabaseProvider.overrideWithValue(database),
      syncControllerProvider.overrideWith(() => sync),
      syncClientProvider.overrideWithValue(client),
    ],
  );
  return (container: container, sync: sync);
}

class _CalendarOnlyClient extends _ControlledExternalClient {
  bool offline = false;
  _CalendarOnlyClient() : super(failToken: 'first');
  @override
  Future<SyncAuthSession> login({
    required String serverUrl,
    required String email,
    required String password,
    required String deviceId,
    bool register = false,
  }) async => SyncAuthSession(
    token: email,
    workspaceId: 'calendar',
    revision: 0,
    email: email,
    instanceId: 'site',
    userId: email,
  );
  @override
  Future<HttpIdentity> identify({
    required String serverUrl,
    required String token,
    required String deviceId,
  }) async {
    if (offline) throw const SyncApiException('offline');
    return (
      instance: 'site',
      user: token,
      workspace: 'calendar',
      revision: 0,
      legacySession: false,
    );
  }
}

void main() {
  for (final offline in [false, true]) {
    test(
      'R3 calendar root mounts before independent restoration offline=$offline',
      () async {
        final db = QhDatabase.inMemory(),
            store = MemoryAgentCredentialStore(),
            client = _CalendarOnlyClient();
        addTearDown(db.close);
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        ProviderContainer open() => ProviderContainer(
          overrides: [
            qhDatabaseProvider.overrideWithValue(db),
            sharedPreferencesProvider.overrideWithValue(prefs),
            agentCredentialStoreProvider.overrideWithValue(store),
            syncClientProvider.overrideWithValue(client),
          ],
        );
        final first = open();
        await first
            .read(subscriptionLoginProvider.notifier)
            .login(
              address: 'https://example.org',
              email: 'same',
              password: 'fixture',
              current: () => true,
            );
        final day = DateTime(2026, 12, 29);
        ExternalCalendarRepository(db).replaceCache(
          subscriptions: const [],
          events: [
            ExternalEvent(
              id: 'keep',
              subscriptionId: 'feed',
              calendarName: '出行',
              title: '返程',
              startDate: day,
              endDate: day,
            ),
          ],
          coverageFrom: day,
          coverageTo: day,
        );
        first.dispose();
        client.offline = offline;
        client.failEvents = true;
        final next = open();
        addTearDown(next.dispose);
        next.read(externalEventsProvider);
        await next.read(subscriptionLoginProvider.notifier).ready;
        await Future<void>.delayed(Duration.zero);
        expect(next.read(externalEventsProvider).events.map((e) => e.id), [
          'keep',
        ]);
        expect(ExternalCalendarRepository(db).coverage(), isNotNull);
        expect(next.read(subscriptionAccessProvider).authenticated, !offline);
        await next.read(subscriptionLoginProvider.notifier).disconnect();
        expect(next.read(externalEventsProvider).events, isEmpty);
        expect(ExternalCalendarRepository(db).coverage(), isNull);
      },
    );
  }
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'calendar login restores without a task lease, rejects a late 401 and clears stale cache',
    () async {
      final db = QhDatabase.inMemory(), store = MemoryAgentCredentialStore();
      addTearDown(db.close);
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final client = _CalendarOnlyClient();
      ProviderContainer open() => ProviderContainer(
        overrides: [
          qhDatabaseProvider.overrideWithValue(db),
          sharedPreferencesProvider.overrideWithValue(prefs),
          agentCredentialStoreProvider.overrideWithValue(store),
          syncClientProvider.overrideWithValue(client),
        ],
      );
      var scope = open();
      final ledger = scope.read(taskRepositoryProvider).ledger;
      final initial = ledger.lease, pending = ledger.pending;
      Future<void> login(String id) => scope
          .read(subscriptionLoginProvider.notifier)
          .login(
            address: 'https://example.org',
            email: id,
            password: 'fixture',
            current: () => true,
          );
      await login('first');
      expect(scope.read(syncControllerProvider).authenticated, false);
      scope.dispose();
      scope = open();
      addTearDown(scope.dispose);
      await scope.read(subscriptionLoginProvider.notifier).ready;
      expect(scope.read(subscriptionAccessProvider).email, 'first');
      client.gates[1] = Completer<void>();
      client.started[1] = Completer<void>();
      scope.read(externalEventsProvider);
      await client.started[1]!.future;
      await login('second');
      expect(scope.read(externalEventsProvider).events, isEmpty);
      client.gates[1]!.complete();
      await _waitFor(() => client.calls.length >= 2);
      expect(scope.read(subscriptionAccessProvider).email, 'second');
      expect(ledger.lease, initial);
      expect(ledger.pending, pending);
      expect(ledger.httpSource, isEmpty);
      await scope.read(subscriptionLoginProvider.notifier).disconnect();
      expect(scope.read(externalEventsProvider).events, isEmpty);
      expect(scope.read(subscriptionAccessProvider).authenticated, false);
    },
  );

  test(
    'in-flight fetch queues and drains the latest uncached visible range',
    () async {
      final database = QhDatabase.inMemory();
      addTearDown(database.close);
      final client = _ControlledExternalClient();
      client.gates[1] = Completer<void>();
      client.started[1] = Completer<void>();
      final setup = await _setup(database: database, client: client);
      addTearDown(setup.container.dispose);
      final notifier = setup.container.read(externalEventsProvider.notifier);
      await client.started[1]!.future;

      final firstVisible = DateTime(2030, 3, 1);
      final secondVisible = DateTime(2031, 4, 10);
      final firstRequest = notifier.ensureRange(
        firstVisible,
        addCalendarDays(firstVisible, 6),
      );
      final secondRequest = notifier.ensureRange(
        secondVisible,
        addCalendarDays(secondVisible, 6),
      );
      client.gates[1]!.complete();
      await Future.wait([firstRequest, secondRequest]);

      final year = DateTime.now().year;
      final firstWindow = externalCalendarFetchWindow(
        requestedFrom: DateTime(year - 1, 1, 1),
        requestedTo: DateTime(year + 1, 12, 31),
      );
      final expected = externalCalendarFetchWindow(
        requestedFrom: secondVisible,
        requestedTo: addCalendarDays(secondVisible, 6),
        coveredFrom: firstWindow.from,
        coveredTo: firstWindow.to,
      );
      expect(client.calls, hasLength(2));
      expect(isoDate(client.calls[1].from), isoDate(expected.from));
      expect(isoDate(client.calls[1].to), isoDate(expected.to));
      final state = setup.container.read(externalEventsProvider);
      expect(state.events.single.id, 'external-token-1-2');
      expect(state.error, isEmpty);
      final coverage = ExternalCalendarRepository(database).coverage()!;
      expect(
        coverage.covers(secondVisible, addCalendarDays(secondVisible, 6)),
        isTrue,
      );
    },
  );

  test(
    'returning to a covered range still refetches after a far response',
    () async {
      final database = QhDatabase.inMemory();
      addTearDown(database.close);
      final client = _ControlledExternalClient();
      client.gates[2] = Completer<void>();
      client.started[2] = Completer<void>();
      final setup = await _setup(database: database, client: client);
      addTearDown(setup.container.dispose);
      final notifier = setup.container.read(externalEventsProvider.notifier);
      final repository = ExternalCalendarRepository(database);
      await _waitFor(() => repository.coverage() != null);

      final year = DateTime.now().year;
      final covered = DateTime(year, 6, 1);
      final farRange = DateTime(2040, 1, 1);
      final farRequest = notifier.ensureRange(
        farRange,
        addCalendarDays(farRange, 6),
      );
      await client.started[2]!.future;
      final coveredRequest = notifier.ensureRange(
        covered,
        addCalendarDays(covered, 6),
      );
      client.gates[2]!.complete();
      await Future.wait([farRequest, coveredRequest]);

      expect(client.calls, hasLength(3));
      final expectedCovered = externalCalendarFetchWindow(
        requestedFrom: covered,
        requestedTo: addCalendarDays(covered, 6),
      );
      expect(isoDate(client.calls[2].from), isoDate(expectedCovered.from));
      expect(isoDate(client.calls[2].to), isoDate(expectedCovered.to));
      final state = setup.container.read(externalEventsProvider);
      expect(state.events.single.id, 'external-token-1-3');
      expect(
        repository.coverage()!.covers(covered, addCalendarDays(covered, 6)),
        isTrue,
      );
    },
  );

  test('pending forced refresh is preserved beside a visible range', () async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final client = _ControlledExternalClient();
    client.gates[2] = Completer<void>();
    client.started[2] = Completer<void>();
    final setup = await _setup(database: database, client: client);
    addTearDown(setup.container.dispose);
    final notifier = setup.container.read(externalEventsProvider.notifier);
    final repository = ExternalCalendarRepository(database);
    await _waitFor(() => repository.coverage() != null);

    final year = DateTime.now().year;
    final farRange = DateTime(2040, 1, 1);
    final visibleRequest = notifier.ensureRange(
      farRange,
      addCalendarDays(farRange, 6),
    );
    await client.started[2]!.future;
    final refreshRequest = notifier.refresh();
    final smallRequest = notifier.ensureRange(
      DateTime(year, 6, 1),
      DateTime(year, 6, 7),
    );
    client.gates[2]!.complete();
    await Future.wait([visibleRequest, refreshRequest, smallRequest]);

    expect(client.calls, hasLength(3));
    final call2 = client.calls[1];
    final expectedRefresh = externalCalendarFetchWindow(
      requestedFrom: DateTime(year - 1, 1, 1),
      requestedTo: DateTime(year + 1, 12, 31),
      coveredFrom: call2.from,
      coveredTo: call2.to,
    );
    expect(isoDate(client.calls[2].from), isoDate(expectedRefresh.from));
    expect(isoDate(client.calls[2].to), isoDate(expectedRefresh.to));
    expect(
      repository.coverage()!.covers(DateTime(year, 6, 1), DateTime(year, 6, 7)),
      isTrue,
    );
  });

  test(
    'subscription list is cached even when the following event request fails',
    () async {
      final database = QhDatabase.inMemory();
      addTearDown(database.close);
      final client = _ControlledExternalClient()
        ..failEvents = true
        ..subscriptions = const [
          ExternalCalendarSubscription(
            id: 'sub-1',
            kind: 'ics',
            name: '工作',
            color: '#5479D4',
            enabled: true,
          ),
        ];
      final setup = await _setup(database: database, client: client);
      addTearDown(setup.container.dispose);
      setup.container.read(externalEventsProvider);
      await _waitFor(
        () => setup.container.read(externalEventsProvider).error.isNotEmpty,
      );
      expect(
        setup.container.read(externalEventsProvider).subscriptions.single.name,
        '工作',
      );
      final cache = ExternalCalendarRepository(database);
      expect(cache.subscriptions().single.id, 'sub-1');
      expect(cache.coverage(), isNull);
    },
  );

  test('workspace change discards late fetch and isolates the cache', () async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final client = _ControlledExternalClient();
    client.gates[1] = Completer<void>();
    client.started[1] = Completer<void>();
    final setup = await _setup(database: database, client: client);
    addTearDown(setup.container.dispose);
    setup.container.read(externalEventsProvider.notifier);
    await client.started[1]!.future;

    setup.sync.setSession(token: 'token-2', workspaceId: 'workspace-2');
    await _waitFor(
      () => setup.container
          .read(externalEventsProvider)
          .events
          .any((event) => event.id.startsWith('external-token-2-')),
    );
    client.gates[1]!.complete();
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);

    final state = setup.container.read(externalEventsProvider);
    expect(
      state.events.any((event) => event.id.startsWith('external-token-1-')),
      isFalse,
    );
    expect(
      state.events.every((event) => event.id.startsWith('external-token-2-')),
      isTrue,
    );
    final events = ExternalCalendarRepository(database).events();
    expect(
      events.every((event) => event.id.startsWith('external-token-2-')),
      isTrue,
    );
  });

  test('sign out clears the cache and ignores in-flight results', () async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final client = _ControlledExternalClient();
    client.gates[1] = Completer<void>();
    client.started[1] = Completer<void>();
    final setup = await _setup(database: database, client: client);
    addTearDown(setup.container.dispose);
    setup.container.read(externalEventsProvider.notifier);
    await client.started[1]!.future;

    setup.sync.setSession(token: null, workspaceId: '');
    await _waitFor(() => !setup.sync.state.authenticated);
    client.gates[1]!.complete();
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);

    final state = setup.container.read(externalEventsProvider);
    expect(state.events, isEmpty);
    expect(ExternalCalendarRepository(database).events(), isEmpty);
    expect(ExternalCalendarRepository(database).coverage(), isNull);
  });

  test(
    'same owner keeps offline events while credentials are restored',
    () async {
      final database = QhDatabase.inMemory();
      addTearDown(database.close);
      final client = _ControlledExternalClient();
      final setup = await _setup(database: database, client: client);
      addTearDown(setup.container.dispose);
      setup.container.read(syncControllerProvider);
      setup.sync.setSession(token: null);
      final day = DateTime(2026, 12, 23);
      ExternalCalendarRepository(database).replaceCache(
        subscriptions: const [],
        events: [
          ExternalEvent(
            id: 'cached',
            subscriptionId: 's',
            calendarName: '工作',
            title: '离线日程',
            startDate: day,
            endDate: day,
          ),
        ],
      );
      expect(
        setup.container.read(externalEventsProvider).events.single.id,
        'cached',
      );
      client.failEvents = true;
      setup.sync.setSession(token: 'fresh');
      await _waitFor(
        () => setup.container
            .read(externalEventsProvider)
            .error
            .contains('日程请求失败'),
      );
      expect(
        setup.container.read(externalEventsProvider).events.single.id,
        'cached',
      );
    },
  );

  test('a subscription write 401 expires only its own session', () async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final setup = await _setup(
      database: database,
      client: _ControlledExternalClient(),
    );
    addTearDown(setup.container.dispose);
    final notifier = setup.container.read(externalEventsProvider.notifier);
    await _waitFor(
      () => setup.container.read(externalEventsProvider).events.isNotEmpty,
    );
    await expectLater(
      notifier.deleteSubscription('sub-1'),
      throwsA(isA<SyncApiException>()),
    );
    expect(setup.sync.expireCount, 1);
    expect(setup.container.read(externalEventsProvider).events, isEmpty);
  });

  test('unbound workspace hides cached external calendar data', () async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final setup = await _setup(
      database: database,
      client: _ControlledExternalClient(),
    );
    addTearDown(setup.container.dispose);
    setup.container.read(syncControllerProvider);
    setup.sync.setSession(token: null, workspaceId: '');
    final day = DateTime(2026, 12, 23);
    ExternalCalendarRepository(database).replaceCache(
      subscriptions: const [
        ExternalCalendarSubscription(
          id: 's',
          kind: 'ics',
          name: '旧订阅',
          color: '#5479D4',
          enabled: true,
        ),
      ],
      events: [
        ExternalEvent(
          id: 'cached',
          subscriptionId: 's',
          calendarName: '工作',
          title: '离线日程',
          startDate: day,
          endDate: day,
        ),
      ],
    );
    final state = setup.container.read(externalEventsProvider);
    expect(state.cacheReadable, isFalse);
    expect(state.events, isEmpty);
    expect(state.subscriptions, isEmpty);
  });

  test('external fetch 401 expires the sync session', () async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final client = _ControlledExternalClient(failToken: 'token-1');
    final setup = await _setup(database: database, client: client);
    addTearDown(setup.container.dispose);
    setup.container.read(externalEventsProvider.notifier);
    await _waitFor(() => setup.sync.expireCount > 0);

    expect(setup.sync.expireCount, 1);
    expect(setup.sync.expiredMessage, '登录已失效，请重新登录');
    expect(setup.sync.state.authenticated, isFalse);
    expect(ExternalCalendarRepository(database).events(), isEmpty);
    expect(ExternalCalendarRepository(database).coverage(), isNull);
  });
}

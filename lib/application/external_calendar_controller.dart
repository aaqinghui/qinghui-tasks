import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/repositories/external_calendar_repository.dart';
import '../domain/models/external_event.dart';
import 'task_controller.dart';
import 'sync_controller.dart';

class ExternalEventsState {
  const ExternalEventsState({
    this.events = const [],
    this.subscriptions = const [],
    this.loading = false,
    this.error = '',
    this.loadedAt,
  });

  final List<ExternalEvent> events;
  final List<ExternalCalendarSubscription> subscriptions;
  final bool loading;
  final String error;
  final DateTime? loadedAt;

  ExternalEventsState copyWith({
    List<ExternalEvent>? events,
    List<ExternalCalendarSubscription>? subscriptions,
    bool? loading,
    String? error,
    DateTime? loadedAt,
  }) {
    return ExternalEventsState(
      events: events ?? this.events,
      subscriptions: subscriptions ?? this.subscriptions,
      loading: loading ?? this.loading,
      error: error ?? this.error,
      loadedAt: loadedAt ?? this.loadedAt,
    );
  }
}

class ExternalEventsController extends Notifier<ExternalEventsState> {
  bool _requestInFlight = false;
  bool _scheduled = false;

  @override
  ExternalEventsState build() {
    final cache = ref.watch(externalCalendarRepositoryProvider);
    final active = ref.watch(
      syncControllerProvider.select((sync) => sync.authenticated),
    );
    final cachedEvents = cache.events();
    final cachedSubscriptions = cache.subscriptions();
    final cachedAt = cache.cachedAt();
    if (active && !_scheduled) {
      _scheduled = true;
      Future<void>.microtask(() async {
        _scheduled = false;
        await refresh();
      });
    }
    return ExternalEventsState(
      events: cachedEvents,
      subscriptions: cachedSubscriptions,
      loadedAt: cachedAt,
      error: active || cachedEvents.isNotEmpty ? '' : '登录同步账号后可读取外部日历',
    );
  }

  Future<void> refresh() async {
    if (_requestInFlight) return;
    final sync = ref.read(syncControllerProvider);
    final token = sync.token;
    if (token == null || sync.workspaceId.isEmpty) {
      state = state.copyWith(error: '登录同步账号后可读取外部日历');
      return;
    }
    _requestInFlight = true;
    final cacheRepository = ref.read(externalCalendarRepositoryProvider);
    cacheRepository.setSyncing(true);
    state = state.copyWith(loading: true, error: '');
    try {
      final year = DateTime.now().year;
      final from = DateTime(year - 1, 1, 1);
      final to = DateTime(year + 1, 12, 31);
      final client = ref.read(syncClientProvider);
      final subscriptions = await client.listExternalCalendars(
        serverUrl: sync.serverUrl,
        token: token,
        deviceId: sync.deviceId,
      );
      final events = await client.fetchExternalEvents(
        serverUrl: sync.serverUrl,
        token: token,
        deviceId: sync.deviceId,
        from: from,
        to: to,
      );
      cacheRepository.replaceCache(
        subscriptions: subscriptions,
        events: events,
        coverageFrom: from,
        coverageTo: to,
      );
      state = ExternalEventsState(
        events: events,
        subscriptions: subscriptions,
        loadedAt: DateTime.now(),
      );
    } on Exception catch (error) {
      state = ExternalEventsState(
        events: state.events,
        subscriptions: state.subscriptions,
        loadedAt: state.loadedAt,
        error: error.toString(),
      );
    } finally {
      cacheRepository.setSyncing(false);
      _requestInFlight = false;
    }
  }

  Future<void> addSubscription({
    required String kind,
    required String name,
    required String url,
    String username = '',
    String password = '',
  }) async {
    final sync = ref.read(syncControllerProvider);
    final token = sync.token;
    if (token == null) throw StateError('请先登录同步账号');
    await ref
        .read(syncClientProvider)
        .createExternalCalendar(
          serverUrl: sync.serverUrl,
          token: token,
          deviceId: sync.deviceId,
          kind: kind,
          name: name,
          url: url,
          username: username,
          password: password,
        );
    await refresh();
  }

  Future<void> setEnabled(String id, bool enabled) async {
    final sync = ref.read(syncControllerProvider);
    final token = sync.token;
    if (token == null) throw StateError('请先登录同步账号');
    await ref
        .read(syncClientProvider)
        .setExternalCalendarEnabled(
          serverUrl: sync.serverUrl,
          token: token,
          deviceId: sync.deviceId,
          id: id,
          enabled: enabled,
        );
    await refresh();
  }

  Future<void> deleteSubscription(String id) async {
    final sync = ref.read(syncControllerProvider);
    final token = sync.token;
    if (token == null) throw StateError('请先登录同步账号');
    await ref
        .read(syncClientProvider)
        .deleteExternalCalendar(
          serverUrl: sync.serverUrl,
          token: token,
          deviceId: sync.deviceId,
          id: id,
        );
    await refresh();
  }
}

final externalCalendarRepositoryProvider = Provider<ExternalCalendarRepository>(
  (ref) => ExternalCalendarRepository(ref.watch(qhDatabaseProvider)),
);

final externalEventsProvider =
    NotifierProvider<ExternalEventsController, ExternalEventsState>(
      ExternalEventsController.new,
    );

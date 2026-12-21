import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/repositories/external_calendar_repository.dart';
import '../data/sync/qinghui_sync_client.dart';
import '../domain/models/external_event.dart';
import '../domain/services/generated/qh_control_policy.dart';
import '../domain/services/local_date.dart';
import 'task_controller.dart';
import 'sync_controller.dart';

const _externalRangePaddingDays = 31;

/// Chooses a padded fetch window, preserving an existing contiguous cache
/// window when the union stays within the shared external-calendar limit.
({DateTime from, DateTime to}) externalCalendarFetchWindow({
  required DateTime requestedFrom,
  required DateTime requestedTo,
  DateTime? coveredFrom,
  DateTime? coveredTo,
}) {
  final start = addCalendarDays(
    dateOnly(requestedFrom),
    -_externalRangePaddingDays,
  );
  final end = addCalendarDays(dateOnly(requestedTo), _externalRangePaddingDays);
  if (coveredFrom != null && coveredTo != null) {
    final unionFrom = dateOnly(coveredFrom).isBefore(start)
        ? dateOnly(coveredFrom)
        : start;
    final unionTo = dateOnly(coveredTo).isAfter(end)
        ? dateOnly(coveredTo)
        : end;
    if (calendarDayDifference(unionFrom, unionTo) <=
        QhControlPolicy.externalCalendarMaxWindowDays) {
      return (from: unionFrom, to: unionTo);
    }
  }
  return (from: start, to: end);
}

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
  Future<void>? _activeFetch;
  bool _pendingRefresh = false;
  ({DateTime from, DateTime to})? _pendingVisible;
  bool _scheduled = false;
  bool _sessionInitialized = false;
  ({String serverUrl, String workspaceId, String token})? _sessionKey;
  int _generation = 0;

  @override
  ExternalEventsState build() {
    final cache = ref.watch(externalCalendarRepositoryProvider);
    final sync = ref.watch(
      syncControllerProvider.select(
        (sync) => (
          authenticated: sync.authenticated,
          serverUrl: sync.serverUrl,
          workspaceId: sync.workspaceId,
          token: sync.token,
        ),
      ),
    );
    final sessionKey = sync.authenticated
        ? (
            serverUrl: sync.serverUrl,
            workspaceId: sync.workspaceId,
            token: sync.token!,
          )
        : null;
    if (!_sessionInitialized) {
      _sessionInitialized = true;
      _sessionKey = sessionKey;
    } else if (_sessionKey != sessionKey) {
      _sessionKey = sessionKey;
      _generation++;
      _pendingRefresh = false;
      _pendingVisible = null;
      _activeFetch = null;
      cache.clear();
      cache.setSyncing(false);
    }
    final active = sync.authenticated;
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
    final sync = ref.read(syncControllerProvider);
    final token = sync.token;
    if (token == null || sync.workspaceId.isEmpty) {
      state = state.copyWith(error: '登录同步账号后可读取外部日历');
      return;
    }
    await _requestFetch(forceRefresh: true);
  }

  /// Fetches only the visible range when the cached coverage is incomplete.
  Future<void> ensureRange(DateTime from, DateTime to) async {
    final sync = ref.read(syncControllerProvider);
    final token = sync.token;
    if (token == null || sync.workspaceId.isEmpty) return;
    final cacheRepository = ref.read(externalCalendarRepositoryProvider);
    final coverage = cacheRepository.coverage();
    final covered = coverage != null && coverage.covers(from, to);
    final busy =
        _activeFetch != null || _pendingRefresh || _pendingVisible != null;
    if (covered && !busy) return;
    await _requestFetch(from: from, to: to, forceRefresh: false);
  }

  Future<void> _requestFetch({
    DateTime? from,
    DateTime? to,
    bool forceRefresh = false,
  }) {
    if (forceRefresh) _pendingRefresh = true;
    if (from != null && to != null) {
      _pendingVisible = (from: dateOnly(from), to: dateOnly(to));
    }
    final active = _activeFetch;
    if (active != null) return active;
    final generation = _generation;
    late final Future<void> future;
    future = _drainFetchRequests(generation).whenComplete(() {
      if (identical(_activeFetch, future)) _activeFetch = null;
    });
    _activeFetch = future;
    return future;
  }

  Future<void> _drainFetchRequests(int generation) async {
    while (generation == _generation) {
      DateTime requestedFrom;
      DateTime requestedTo;
      var force = false;
      if (_pendingRefresh) {
        _pendingRefresh = false;
        final year = DateTime.now().year;
        requestedFrom = DateTime(year - 1, 1, 1);
        requestedTo = DateTime(year + 1, 12, 31);
        force = true;
      } else {
        final visible = _pendingVisible;
        if (visible == null) break;
        _pendingVisible = null;
        requestedFrom = visible.from;
        requestedTo = visible.to;
      }
      final sync = ref.read(syncControllerProvider);
      if (sync.token == null || sync.workspaceId.isEmpty) break;
      final cacheRepository = ref.read(externalCalendarRepositoryProvider);
      final coverage = cacheRepository.coverage();
      if (!force &&
          coverage != null &&
          coverage.covers(requestedFrom, requestedTo)) {
        continue;
      }
      final window = externalCalendarFetchWindow(
        requestedFrom: requestedFrom,
        requestedTo: requestedTo,
        coveredFrom: coverage?.from,
        coveredTo: coverage?.to,
      );
      await _fetchWindow(window.from, window.to, generation);
    }
  }

  Future<void> _fetchWindow(DateTime from, DateTime to, int generation) async {
    if (generation != _generation) return;
    final sync = ref.read(syncControllerProvider);
    final token = sync.token;
    if (token == null || sync.workspaceId.isEmpty) return;
    final cacheRepository = ref.read(externalCalendarRepositoryProvider);
    cacheRepository.setSyncing(true);
    state = state.copyWith(loading: true, error: '');
    try {
      final client = ref.read(syncClientProvider);
      final subscriptions = await client.listExternalCalendars(
        serverUrl: sync.serverUrl,
        token: token,
        deviceId: sync.deviceId,
      );
      if (generation != _generation) return;
      final events = await client.fetchExternalEvents(
        serverUrl: sync.serverUrl,
        token: token,
        deviceId: sync.deviceId,
        from: from,
        to: to,
      );
      if (generation != _generation) return;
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
    } on SyncApiException catch (error) {
      if (generation != _generation) return;
      if (error.statusCode == 401) {
        state = ExternalEventsState(
          events: state.events,
          subscriptions: state.subscriptions,
          loadedAt: state.loadedAt,
          error: error.message,
        );
        ref.read(syncControllerProvider.notifier).expireSession(error.message);
        return;
      }
      state = ExternalEventsState(
        events: state.events,
        subscriptions: state.subscriptions,
        loadedAt: state.loadedAt,
        error: error.toString(),
      );
    } on Exception catch (error) {
      if (generation != _generation) return;
      state = ExternalEventsState(
        events: state.events,
        subscriptions: state.subscriptions,
        loadedAt: state.loadedAt,
        error: error.toString(),
      );
    } finally {
      if (generation == _generation) cacheRepository.setSyncing(false);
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

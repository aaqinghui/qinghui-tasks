// Owns independent subscription and event refreshes for the active workspace.
// Dedicated calendar credentials are isolated from task account selection.
// Generation checks must cover all awaits across logout and account changes.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/repositories/external_calendar_repository.dart';
import '../data/sync/qinghui_sync_client.dart';
import '../domain/models/external_event.dart';
import '../domain/services/generated/qh_control_policy.dart';
import '../domain/services/local_date.dart';
import 'task_controller.dart';
import 'sync_controller.dart';
import 'subscription_session.dart';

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
    this.subscriptionsLoaded = false,
    this.cacheReadable = false,
    this.error = '',
    this.loadedAt,
  });

  final List<ExternalEvent> events;
  final List<ExternalCalendarSubscription> subscriptions;
  final bool loading;
  final bool subscriptionsLoaded;

  /// True when the live session or the persisted workspace binding proves
  /// this database belongs to the signed-in or previously bound account.
  final bool cacheReadable;
  final String error;
  final DateTime? loadedAt;

  ExternalEventsState copyWith({
    List<ExternalEvent>? events,
    List<ExternalCalendarSubscription>? subscriptions,
    bool? loading,
    bool? subscriptionsLoaded,
    bool? cacheReadable,
    String? error,
    DateTime? loadedAt,
  }) {
    return ExternalEventsState(
      events: events ?? this.events,
      subscriptions: subscriptions ?? this.subscriptions,
      loading: loading ?? this.loading,
      subscriptionsLoaded: subscriptionsLoaded ?? this.subscriptionsLoaded,
      cacheReadable: cacheReadable ?? this.cacheReadable,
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
  ({String serverUrl, String workspaceId, String? token, String email})?
  _sessionKey;
  bool _mutating = false;
  int _generation = 0;

  @override
  ExternalEventsState build() {
    final cache = ref.watch(externalCalendarRepositoryProvider);
    final dedicated = ref.watch(subscriptionLoginProvider);
    final ownCache =
        dedicated?.source != null &&
        dedicated!.source ==
            ref
                .read(taskRepositoryProvider)
                .ledger
                .get('subscriptions', 'owner');
    final sync = ref.watch(
      subscriptionAccessProvider.select(
        (sync) => (
          authenticated: sync.authenticated,
          email: sync.email,
          serverUrl: sync.serverUrl,
          workspaceId: sync.authenticated || ownCache
              ? sync.workspaceId
              : sync.syncState.workspaceId,
          boundServerUrl: sync.syncState.serverUrl,
          boundWorkspaceId: sync.syncState.workspaceId,
          token: sync.token,
        ),
      ),
    );
    final sessionKey = (
      serverUrl: sync.serverUrl,
      workspaceId: sync.workspaceId,
      token: sync.token,
      email: sync.email,
    );
    final previous = _sessionKey;
    _sessionKey = sessionKey;
    if (previous != null && previous != sessionKey) {
      _generation++;
      _pendingRefresh = false;
      _pendingVisible = null;
      _activeFetch = null;
      _mutating = false;
      // Refreshing credentials for the same disk-bound account invalidates
      // in-flight work, but must not erase its offline data before a fetch.
      // Dedicated identity transitions already clear the old cache atomically
      // at login/logout. A placeholder becoming a verified session is not logout.
      if (!ownCache &&
          (!sync.authenticated ||
              previous.email != sync.email ||
              previous.serverUrl != sync.serverUrl ||
              previous.workspaceId != sync.workspaceId)) {
        cache.clear();
      }
      cache.setSyncing(false);
    }
    final active = sync.authenticated;
    // Until the dedicated session is restored, do not expose a task account cache.
    // Read the disk cache only when the saved identity still matches the
    // database binding; otherwise stale data could belong to another workspace.
    final bound =
        sync.boundWorkspaceId.isNotEmpty &&
        sync.boundServerUrl.isNotEmpty &&
        sync.serverUrl == sync.boundServerUrl &&
        sync.email.isNotEmpty;
    final cacheReadable = active || ownCache || bound;
    final cachedEvents = cache.events();
    final cachedSubscriptions = cache.subscriptions();
    final cachedAt = cache.cachedAt();
    if (active && !_scheduled) {
      _scheduled = true;
      Future<void>.microtask(() async {
        _scheduled = false;
        if (ref.mounted && _sessionKey?.token != null) await refresh();
      });
    }
    return ExternalEventsState(
      events: cacheReadable ? cachedEvents : const [],
      subscriptions: cacheReadable ? cachedSubscriptions : const [],
      loadedAt: cacheReadable ? cachedAt : null,
      subscriptionsLoaded:
          cacheReadable &&
          (cachedSubscriptions.isNotEmpty || cache.coverage() != null),
      cacheReadable: cacheReadable,
      loading: active,
      error: active || (cacheReadable && cachedEvents.isNotEmpty)
          ? ''
          : '登录后可读取外部日历',
    );
  }

  Future<void> _expire(String token, String message) async {
    if (ref.read(subscriptionAccessProvider).token != token) return;
    if (ref.read(subscriptionLoginProvider)?.token == token) {
      await ref.read(subscriptionLoginProvider.notifier).disconnect();
    } else {
      await ref.read(syncControllerProvider.notifier).expireSession(message);
    }
  }

  Future<void> refresh() async {
    final sync = ref.read(subscriptionAccessProvider);
    final token = sync.token;
    if (token == null || sync.workspaceId.isEmpty) {
      state = state.copyWith(error: '登录后可读取外部日历');
      return;
    }
    await _requestFetch(forceRefresh: true);
  }

  /// Fetches only the visible range when the cached coverage is incomplete.
  Future<void> ensureRange(DateTime from, DateTime to) async {
    final sync = ref.read(subscriptionAccessProvider);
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
      final sync = ref.read(subscriptionAccessProvider);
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
    if (!ref.mounted || generation != _generation) return;
    final sync = ref.read(subscriptionAccessProvider);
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
      if (!ref.mounted || generation != _generation) return;
      // Do not hide a successful lookup behind a slow or failed event request.
      // Skip identical snapshots to retain coverage and avoid rewriting the
      // cache on every viewport change.
      if (!_sameSubscriptions(state.subscriptions, subscriptions)) {
        cacheRepository.replaceSubscriptions(subscriptions);
        state = state.copyWith(
          subscriptions: subscriptions,
          events: cacheRepository.events(),
          subscriptionsLoaded: true,
        );
      } else {
        state = state.copyWith(subscriptionsLoaded: true);
      }
      final events = await client.fetchExternalEvents(
        serverUrl: sync.serverUrl,
        token: token,
        deviceId: sync.deviceId,
        from: from,
        to: to,
      );
      if (!ref.mounted || generation != _generation) return;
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
        subscriptionsLoaded: true,
        cacheReadable: true,
      );
    } on SyncApiException catch (error) {
      if (!ref.mounted || generation != _generation) return;
      if (error.statusCode == 401) {
        await _expire(token, error.message);
        return;
      }
      state = state.copyWith(loading: false, error: error.message);
    } on Exception {
      if (!ref.mounted || generation != _generation) return;
      state = state.copyWith(loading: false, error: '刷新外部日历失败，请稍后重试');
    } finally {
      if (generation == _generation) cacheRepository.setSyncing(false);
    }
  }

  Future<void> refreshSource(String id) => _mutate(
    (client, sync, token) =>
        client.refreshSource(sync.serverUrl, token, sync.deviceId, id),
  );
  Future<void> setCalendarVisible(String id, String child, bool enabled) =>
      _mutate(
        (client, sync, token) => client.setCalendarVisible(
          sync.serverUrl,
          token,
          sync.deviceId,
          id,
          child,
          enabled,
        ),
      );

  /// Creates a remote subscription and refreshes the read-only lists.
  /// A refresh error is exposed in state separately from creation failure.
  Future<void> addSubscription({
    required String kind,
    required String name,
    required String url,
    String username = '',
    String password = '',
  }) => _mutate(
    (client, sync, token) => client.createExternalCalendar(
      serverUrl: sync.serverUrl,
      token: token,
      deviceId: sync.deviceId,
      kind: kind,
      name: name,
      url: url,
      username: username,
      password: password,
    ),
  );

  /// Updates one remote feed. Throws on a failed write or expired session.
  Future<void> setEnabled(String id, bool enabled) => _mutate(
    (client, sync, token) => client.setExternalCalendarEnabled(
      serverUrl: sync.serverUrl,
      token: token,
      deviceId: sync.deviceId,
      id: id,
      enabled: enabled,
    ),
  );

  /// Removes a confirmed subscription and refreshes the current account only.
  Future<void> deleteSubscription(String id) => _mutate(
    (client, sync, token) => client.deleteExternalCalendar(
      serverUrl: sync.serverUrl,
      token: token,
      deviceId: sync.deviceId,
      id: id,
    ),
  );

  Future<void> _mutate(
    Future<void> Function(QinghuiSyncClient, SyncViewState, String) write,
  ) async {
    final sync = ref.read(subscriptionAccessProvider);
    final token = sync.token;
    if (!sync.authenticated || token == null) {
      throw const SyncApiException('请先登录同步账号');
    }
    // A create may still be running after the sheet has been dismissed.
    if (_mutating) throw const SyncApiException('正在更新订阅，请稍候');
    _mutating = true;
    final generation = _generation;
    try {
      await write(ref.read(syncClientProvider), sync, token);
      if (ref.mounted && generation == _generation) await refresh();
    } on SyncApiException catch (error) {
      if (error.statusCode == 401 && ref.mounted && generation == _generation) {
        await _expire(token, error.message);
      }
      rethrow;
    } finally {
      if (generation == _generation) _mutating = false;
    }
  }
}

final externalCalendarRepositoryProvider = Provider<ExternalCalendarRepository>(
  (ref) => ExternalCalendarRepository(ref.watch(qhDatabaseProvider)),
);

final externalEventsProvider =
    NotifierProvider<ExternalEventsController, ExternalEventsState>(
      ExternalEventsController.new,
    );

bool _sameSubscriptions(
  List<ExternalCalendarSubscription> before,
  List<ExternalCalendarSubscription> after,
) {
  if (before.length != after.length) return false;
  for (var i = 0; i < before.length; i++) {
    final a = before[i], b = after[i];
    if (a.id != b.id ||
        a.enabled != b.enabled ||
        a.syncFailed != b.syncFailed ||
        a.lastSyncedAt != b.lastSyncedAt ||
        a.color != b.color ||
        a.name != b.name ||
        a.kind != b.kind ||
        a.calendars.length != b.calendars.length) {
      return false;
    }
    for (var j = 0; j < a.calendars.length; j++) {
      final x = a.calendars[j], y = b.calendars[j];
      if (x.id != y.id || x.name != y.name || x.enabled != y.enabled) {
        return false;
      }
    }
  }
  return true;
}

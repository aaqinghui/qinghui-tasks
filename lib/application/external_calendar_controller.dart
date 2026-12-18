import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/models/external_event.dart';
import 'sync_controller.dart';

class ExternalEventsState {
  const ExternalEventsState({
    this.events = const [],
    this.loading = false,
    this.error = '',
    this.loadedAt,
  });

  final List<ExternalEvent> events;
  final bool loading;
  final String error;
  final DateTime? loadedAt;

  ExternalEventsState copyWith({
    List<ExternalEvent>? events,
    bool? loading,
    String? error,
    DateTime? loadedAt,
  }) {
    return ExternalEventsState(
      events: events ?? this.events,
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
    final active = ref.watch(
      syncControllerProvider.select((sync) => sync.authenticated),
    );
    if (active && !_scheduled) {
      _scheduled = true;
      Future<void>.microtask(() async {
        _scheduled = false;
        await refresh();
      });
    }
    return ExternalEventsState(error: active ? '' : '登录同步账号后可读取外部日历');
  }

  Future<void> refresh() async {
    if (_requestInFlight) return;
    final sync = ref.read(syncControllerProvider);
    final token = sync.token;
    if (token == null || sync.workspaceId.isEmpty) {
      state = const ExternalEventsState(error: '登录同步账号后可读取外部日历');
      return;
    }
    _requestInFlight = true;
    state = state.copyWith(loading: true, error: '');
    try {
      final year = DateTime.now().year;
      final events = await ref
          .read(syncClientProvider)
          .fetchExternalEvents(
            serverUrl: sync.serverUrl,
            token: token,
            deviceId: sync.deviceId,
            from: DateTime(year - 1, 1, 1),
            to: DateTime(year + 1, 12, 31),
          );
      state = ExternalEventsState(events: events, loadedAt: DateTime.now());
    } on Exception catch (error) {
      state = ExternalEventsState(
        events: state.events,
        error: error.toString(),
      );
    } finally {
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
}

final externalEventsProvider =
    NotifierProvider<ExternalEventsController, ExternalEventsState>(
      ExternalEventsController.new,
    );

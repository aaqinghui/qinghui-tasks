// Online subscriptions use their own secure session, never a task lease.
// A per-dataset pointer binds the private cache to its verified principal.
// Late network results cannot replace a newer login or revoke its token.
import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../data/repositories/external_calendar_repository.dart';
import '../data/sync/qinghui_sync_client.dart';
import '../data/sync/s3_wire.dart';
import 'agent_controller.dart';
import 'task_controller.dart';
import 'sync_controller.dart';
import 'sync_session_store.dart';

final subscriptionLoginProvider =
    NotifierProvider<SubscriptionLogin, SyncStoredSession?>(
      SubscriptionLogin.new,
    );

final subscriptionAccessProvider = Provider<SyncViewState>((ref) {
  final dedicated = ref.watch(subscriptionLoginProvider);
  final task = ref.watch(syncControllerProvider);
  if (dedicated == null) {
    if (ref
            .read(taskRepositoryProvider)
            .ledger
            .get('subscriptions', 'session') !=
        null) {
      return task.copyWith(
        clearToken: true,
        workspaceId: '',
        serverUrl: '',
        email: '',
      );
    }
    return task;
  }
  return task.copyWith(
    serverUrl: dedicated.serverUrl,
    clearToken: dedicated.token.isEmpty,
    token: dedicated.token,
    workspaceId: dedicated.workspaceId,
    email: dedicated.email,
  );
});

class SubscriptionLogin extends Notifier<SyncStoredSession?> {
  @override
  bool updateShouldNotify(
    SyncStoredSession? previous,
    SyncStoredSession? next,
  ) => true;
  int _generation = 0;
  late Future<void> ready;
  SyncSessionStore _store(String key) =>
      SyncSessionStore(ref.read(agentCredentialStoreProvider), key: key);
  @override
  SyncStoredSession? build() {
    final key = ref
        .watch(taskRepositoryProvider)
        .ledger
        .get('subscriptions', 'session');
    ready = key == null
        ? Future.value()
        : Future.microtask(() => _restore(key, _generation));
    return null;
  }

  Future<void> _restore(String key, int epoch) async {
    if (!ref.mounted) return;
    final saved = await _store(key).read();
    if (!ref.mounted || epoch != _generation) return;
    final ledger = ref.read(taskRepositoryProvider).ledger;
    if (ledger.get('subscriptions', 'session') != key) return;
    if (saved == null) return;
    if (saved.source == null ||
        saved.source != ledger.get('subscriptions', 'owner')) {
      await disconnect();
      return;
    }
    // The secure record and dataset pointer agree on the cache owner.
    // Permit offline reads now, but do not expose an unverified network token.
    state = SyncStoredSession(
      token: '',
      workspaceId: saved.workspaceId,
      serverUrl: saved.serverUrl,
      email: saved.email,
      source: saved.source,
    );
    final client = ref.read(syncClientProvider);
    try {
      final identity = await client.identify(
        serverUrl: saved.serverUrl,
        token: saved.token,
        deviceId: ref.read(syncControllerProvider).deviceId,
      );
      if (!ref.mounted || epoch != _generation) return;
      final source = s3Hash(
        jsonEncode([
          'subscription',
          saved.serverUrl,
          identity.instance,
          identity.user,
          identity.workspace,
        ]),
      );
      if (source != saved.source || saved.workspaceId != identity.workspace) {
        await disconnect();
        return;
      }
      client.bindIdentity(saved.token, identity);
      state = saved;
    } on SyncApiException catch (e) {
      if (ref.mounted &&
          epoch == _generation &&
          (e.statusCode == 401 || e.code == 'SYNC_TARGET_CHANGED')) {
        await disconnect();
      }
    } on Exception {
      // Keep the original credential for a later online retry.
    }
  }

  Future<void> login({
    required String address,
    required String email,
    required String password,
    required bool Function() current,
  }) async {
    final epoch = ++_generation;
    final server = QinghuiSyncClient.normalizeServerUrl(address);
    final client = ref.read(syncClientProvider);
    final device = ref.read(syncControllerProvider).deviceId;
    final login = await client.login(
      serverUrl: server,
      email: email,
      password: password,
      deviceId: device,
    );
    if (!ref.mounted || epoch != _generation || !current()) return;
    final identity = await client.identify(
      serverUrl: server,
      token: login.token,
      deviceId: device,
    );
    if (!ref.mounted || epoch != _generation || !current()) return;
    if (login.workspaceId != identity.workspace ||
        login.instanceId != identity.instance ||
        login.userId != identity.user) {
      throw const SyncApiException('无法核实订阅账号');
    }
    final source = s3Hash(
      jsonEncode([
        'subscription',
        server,
        identity.instance,
        identity.user,
        identity.workspace,
      ]),
    );
    final key = 'calendar.session.${const Uuid().v4()}';
    final repo = ref.read(taskRepositoryProvider), ledger = repo.ledger;
    final old = ledger.get('subscriptions', 'session');
    final store = _store(key);
    await store.write(
      token: login.token,
      workspaceId: identity.workspace,
      serverUrl: server,
      email: login.email,
      source: source,
    );
    if (!ref.mounted || epoch != _generation || !current()) {
      await store.delete();
      return;
    }
    try {
      repo.runInTransaction(() {
        if (ledger.get('subscriptions', 'owner') != source) {
          ExternalCalendarRepository(ref.read(qhDatabaseProvider)).clear();
        }
        ledger.put('subscriptions', 'owner', source);
        ledger.put('subscriptions', 'session', key);
      });
    } catch (_) {
      await store.delete();
      rethrow;
    }
    client.bindIdentity(login.token, identity);
    state = SyncStoredSession(
      token: login.token,
      workspaceId: identity.workspace,
      serverUrl: server,
      email: login.email,
      source: source,
    );
    if (old != null) await _store(old).delete();
  }

  Future<void> disconnect() async {
    _generation++;
    final repo = ref.read(taskRepositoryProvider), ledger = repo.ledger;
    final key = ledger.get('subscriptions', 'session');
    if (key == null) return;
    repo.runInTransaction(() {
      ExternalCalendarRepository(ref.read(qhDatabaseProvider)).clear();
      ledger.put('subscriptions', 'owner', null);
      ledger.put('subscriptions', 'session', null);
    });
    state = null;

    await _store(key).delete();
  }
}

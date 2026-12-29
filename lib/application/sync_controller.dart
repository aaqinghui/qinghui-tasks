// Orchestrates one foreground HTTP sync round.
// Pulls remote pages, pushes task/organizer/metadata queues, applies ordered
// echoes and isolates permanent rejections. Session generations stop late
// callbacks after sign-out or workspace changes; server receipts stay idempotent.
import 'dart:async';
import 'calendar_gateway.dart';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../app/app_preferences.dart';
import '../data/repositories/task_repository.dart';
import '../data/database/sync_ledger.dart';
import '../data/sync/s3_wire.dart';
import '../data/sync/http_switch.dart';
import '../data/sync/qinghui_sync_client.dart';
import '../data/sync/habit_exchange.dart';
import '../data/repositories/navigation_repository.dart';
import '../data/sync/navigation_exchange.dart';
import '../data/sync/matrix_exchange.dart';
import 'habit_controller.dart';
import '../data/sync/project_sync.dart';
import '../domain/models/sync_state.dart';
import '../domain/services/generated/qh_control_policy.dart';
import 'agent_controller.dart';
import 'desktop_controller.dart';
import 'organizer_controller.dart';
import 'sync_session_store.dart';
import '../data/sync/nickname_exchange.dart';
import 'task_controller.dart';
import 's3_controller.dart';

final syncClientProvider = Provider<QinghuiSyncClient>(
  (ref) => QinghuiSyncClient(),
);

enum SyncPullOutcome { completed, needsAccount, failed }

class SyncViewState {
  const SyncViewState({
    required this.serverUrl,
    required this.email,
    required this.deviceId,
    required this.token,
    required this.workspaceId,
    required this.syncing,
    required this.message,
    required this.error,
    required this.syncState,
    required this.conflicts,
  });

  final String serverUrl;
  final String email;
  final String deviceId;
  final String? token;
  final String workspaceId;
  final bool syncing;
  final String message;
  final String error;
  final SyncState syncState;
  final List<SyncConflictRecord> conflicts;

  bool get authenticated => token != null && workspaceId.isNotEmpty;

  SyncViewState copyWith({
    String? serverUrl,
    String? email,
    String? token,
    bool clearToken = false,
    String? workspaceId,
    bool? syncing,
    String? message,
    String? error,
    SyncState? syncState,
    List<SyncConflictRecord>? conflicts,
  }) {
    return SyncViewState(
      serverUrl: serverUrl ?? this.serverUrl,
      email: email ?? this.email,
      deviceId: deviceId,
      token: clearToken ? null : token ?? this.token,
      workspaceId: workspaceId ?? this.workspaceId,
      syncing: syncing ?? this.syncing,
      message: message ?? this.message,
      error: error ?? this.error,
      syncState: syncState ?? this.syncState,
      conflicts: conflicts ?? this.conflicts,
    );
  }
}

/// Coordinates foreground sync and session lifecycle for the active workspace.
class SyncController extends Notifier<SyncViewState> {
  late TaskRepository _repository;
  late SharedPreferences _preferences;
  late QinghuiSyncClient _client;
  late SyncSessionStore _sessionStore;
  bool _categoryWrites = false;
  bool _unknownTimeSupported = false;
  bool _alarmFlagSupported = false;
  bool _guardedUndo = false;
  bool? _folderSyncSupported;
  bool _historyEnabled = false;
  bool _historyTextEnabled = false;
  Set<String> _habitCapabilities = {};
  int _sessionGeneration = 0;
  String? _sessionSource;
  SyncLease? _httpLease;

  Future<({String source, HttpIdentity identity})> _verify(
    String server,
    String token,
    String workspace, {
    SyncAuthSession? login,
  }) async {
    final identity = await _client.identify(
      serverUrl: server,
      token: token,
      deviceId: state.deviceId,
    );
    final source = s3Hash(
      jsonEncode([
        'http',
        server,
        identity.instance,
        identity.user,
        identity.workspace,
      ]),
    );
    final ledger = _repository.ledger;
    if (workspace != identity.workspace ||
        (login != null &&
            (login.instanceId != identity.instance ||
                login.userId != identity.user)) ||
        (ledger.httpSource.isNotEmpty && source != ledger.httpSource) ||
        (login == null && _sessionSource != null && _sessionSource != source) ||
        (ledger.httpSource.isEmpty &&
            _repository.readSyncState().workspaceId.isNotEmpty &&
            !identity.legacySession)) {
      throw const SyncApiException(
        '无法核实原服务器、账号或工作区，已暂停同步',
        code: 'SYNC_TARGET_CHANGED',
      );
    }
    _client.bindIdentity(token, identity);
    return (source: source, identity: identity);
  }

  /// Use the same principal binding on restored and interactive sessions.
  /// A late failure may only revoke the lease which issued the request.
  Future<T> withVerifiedHttpSession<T>(
    SyncLease lease,
    Future<T> Function(SyncViewState) work,
  ) async {
    await _restoreFuture;
    final generation = _sessionGeneration, token = state.token;
    final ledger = _repository.ledger;
    bool current() =>
        ref.mounted &&
        generation == _sessionGeneration &&
        state.token == token &&
        ledger.lease == lease &&
        ledger.active;
    if (token == null || lease.channel != 'http' || !current()) {
      throw const SyncApiException('请重新确认同步账号');
    }
    try {
      final bound = await _verify(state.serverUrl, token, state.workspaceId);
      if (!current() || bound.source != lease.source) {
        throw const SyncApiException('账号或服务器已变化', code: 'SYNC_TARGET_CHANGED');
      }
      final result = await work(state);
      if (!current()) throw const SyncApiException('同步目标已变化');
      return result;
    } on SyncApiException catch (e) {
      if (current() &&
          (e.statusCode == 401 || e.code == 'SYNC_TARGET_CHANGED')) {
        expireSession(e.message);
      }
      rethrow;
    }
  }

  /// The read-only comparison and final conditional write use the same lease.
  Future<MatrixSyncResult> compareMatrix(
    SyncLease lease,
    MatrixChoice choose,
  ) async {
    MatrixSyncResult? outcome;
    final ok = await withFileWriter(
      () async {
        outcome = await withVerifiedHttpSession(lease, (s) async {
          final token = s.token!, generation = _sessionGeneration;
          final meta = await _client.fetchMetadata(
            serverUrl: s.serverUrl,
            token: token,
            deviceId: s.deviceId,
          );
          _ensureSessionForToken(token, generation);
          if (!meta.capabilities.contains('matrix-rules-v1')) {
            throw const SyncApiException('服务器尚不支持矩阵方案，请先升级');
          }
          return MatrixExchange(
            _repository.matrix,
            lease,
            checkSession: () => _ensureSessionForToken(token, generation),
          ).http(
            (body) => _client.matrixRequest(
              serverUrl: s.serverUrl,
              token: token,
              deviceId: s.deviceId,
              body: body,
            ),
            choose: choose,
          );
        });
      },
      switching: false,
      fileEnabled: true,
    );
    if (!ok || outcome == null) throw const SyncApiException('同步进行中，请稍后再试');
    return outcome!;
  }

  void _pauseHttp() {
    final ledger = _repository.ledger;
    if (ledger.lease.channel == 'http') {
      MatrixExchange.revoke(ledger, ledger.lease.source);
      ledger.pause();
    }
    final token = state.token;
    if (token != null) _client.forgetBinding(token);
    _httpLease = null;
  }

  Future<void>? _activeSync;
  Future<void>? _restoreFuture;
  Future<void>? _s3Round;

  /// Reserve the same foreground writer across session restoration, HTTP
  /// login and S3. Authentication can start but cannot bind a new workspace
  /// until the current S3 database transaction and upload have completed.
  Future<bool> withFileWriter(
    Future<void> Function() action, {
    required bool switching,
    required bool fileEnabled,
  }) async {
    await _restoreFuture;
    final http = _activeSync;
    if (http != null) await http;
    if (!ref.mounted ||
        (state.authenticated && !fileEnabled && !switching) ||
        state.syncing ||
        _s3Round != null) {
      return false;
    }
    final done = Completer<void>();
    _s3Round = done.future;
    try {
      await action();
      return true;
    } finally {
      _s3Round = null;
      done.complete();
    }
  }

  @override
  SyncViewState build() {
    _repository = ref.watch(taskRepositoryProvider);
    _preferences = ref.watch(sharedPreferencesProvider);
    _client = ref.watch(syncClientProvider);
    _sessionStore = SyncSessionStore(ref.watch(agentCredentialStoreProvider));
    _restoreFuture = _restoreSession();
    var deviceId = _preferences.getString(_deviceIdKey);
    if (deviceId == null || deviceId.isEmpty) {
      deviceId = const Uuid().v4();
      _preferences.setString(_deviceIdKey, deviceId);
    }
    return SyncViewState(
      serverUrl: _preferences.getString(_serverUrlKey) ?? '',
      email: _preferences.getString(_emailKey) ?? '',
      deviceId: deviceId,
      token: null,
      workspaceId: '',
      syncing: false,
      message: '',
      error: '',
      syncState: _repository.readSyncState(),
      conflicts: _repository.listConflicts(),
    );
  }

  Future<bool> _activateHttp({
    required String url,
    required String token,
    required String workspace,
    required int generation,
    required ({String source, HttpIdentity identity}) verified,
    required ChooseHttpTarget? confirm,
  }) async {
    final ledger = _repository.ledger;
    if (ledger.undoWait > 0) throw const SyncScopeException('清除仍可撤销，请稍后再同步');
    final old = ledger.lease;
    final rev = ledger.revision;
    ledger.checkSwitch('http', verified.source);
    final already = ledger.permits('http', verified.source);
    final crossing = old.channel.isNotEmpty && old.channel != 'http';
    if (crossing && confirm == null) {
      throw const SyncScopeException('请先核对切换到清辉服务器的内容');
    }
    HttpSwitchPlan? approved;
    if (!already && confirm != null) {
      Future<HttpSwitchPlan> read() => HttpSwitchPlan.read(
        _repository,
        _client,
        source: verified.source,
        url: url,
        token: token,
        device: state.deviceId,
        identity: verified.identity,
      );
      final plan = await read();
      if (!_isCurrentSession(generation)) return false;
      if (!await confirm(plan)) {
        if (_isCurrentSession(generation)) {
          state = state.copyWith(syncing: false, message: '已取消，当前同步位置不变');
        }
        return false;
      }
      if (!_isCurrentSession(generation)) return false;
      final checked = await read();
      if (plan.summary != checked.summary ||
          checked.previous != old ||
          rev != checked.revision) {
        throw const SyncScopeException('本机或服务器内容已变化，请重新确认');
      }
      checked.decisions.addAll(plan.decisions);
      approved = checked;
    }
    if (!_isCurrentSession(generation)) return false;
    final previousSpace = _repository.readSyncState();
    // Changing transport alone keeps the physical card bindings. Invalidate
    // only after confirmation, before an actual identity change can take effect.
    if (previousSpace.workspaceId != workspace ||
        previousSpace.serverUrl != url) {
      await ref.read(desktopControllerProvider.notifier).resetScope();
      if (!_isCurrentSession(generation)) return false;
    }
    _repository.runInTransaction(() {
      _repository.configureSync(serverUrl: url, workspaceId: workspace);
      final lease = ledger.begin(
        'http',
        verified.source,
        previous: old,
        revision: rev,
      );
      // Interrupted or legacy HTTP requests can only resume under the same
      // authority. Reconciliation must never replace their immutable bodies.
      if (ledger.hasLegacy) {
        if (approved == null) throw const SyncScopeException('请先核对原服务器的旧请求');
        ledger.authorizeLegacy(
          lease,
          continuous: verified.identity.legacySession,
        );
      }
      if (approved != null && !ledger.hasUnverified && !ledger.hasConflict) {
        approved.apply(_repository);
        ledger.put(verified.source, 'pullStage', null);
      }
      if (approved == null) ledger.complete(lease);
    });
    _sessionSource = verified.source;
    _httpLease = ledger.lease;
    return true;
  }

  Future<void> selectHttp(ChooseHttpTarget confirm) async {
    await _restoreFuture;
    final token = state.token;
    if (token == null || state.syncing) return;
    final generation = _sessionGeneration;
    state = state.copyWith(syncing: true, error: '', message: '正在核对清辉服务器…');
    try {
      await _s3Round;
      if (!_isCurrentSession(generation)) return;
      final verified = await _verify(state.serverUrl, token, state.workspaceId);
      if (!_isCurrentSession(generation)) return;
      if (!await _activateHttp(
        url: state.serverUrl,
        token: token,
        workspace: state.workspaceId,
        generation: generation,
        verified: verified,
        confirm: confirm,
      )) {
        return;
      }
      await _sessionStore.write(
        token: token,
        workspaceId: state.workspaceId,
        serverUrl: state.serverUrl,
        email: state.email,
        source: verified.source,
      );
      if (_isCurrentSession(generation)) await syncNow();
    } catch (e) {
      if (_isCurrentSession(generation)) {
        state = state.copyWith(
          syncing: false,
          message: '',
          error: e is SyncScopeException || e is SyncApiException
              ? e.toString()
              : '无法切换同步位置，原数据已保留',
        );
      }
    }
  }

  Future<void> authenticate({
    required String serverUrl,
    required String email,
    required String password,
    bool register = false,
    ChooseHttpTarget? confirm,
  }) async {
    _folderSyncSupported = null;
    final generation = ++_sessionGeneration;
    final normalized = QinghuiSyncClient.normalizeServerUrl(serverUrl);
    // Keep the candidate identity private until login and workspace binding
    // succeed. Observers must never send the previous token to a new server.
    state = state.copyWith(syncing: true, message: '', error: '');
    try {
      final session = await _client.login(
        serverUrl: normalized,
        email: email,
        password: password,
        deviceId: state.deviceId,
        register: register,
      );
      if (!_isCurrentSession(generation)) return;
      final previousS3 = _s3Round;
      if (previousS3 != null) await previousS3;
      if (!_isCurrentSession(generation)) return;
      final verified = await _verify(
        normalized,
        session.token,
        session.workspaceId,
        login: session,
      );
      if (!_isCurrentSession(generation)) return;
      if (!await _activateHttp(
        url: normalized,
        token: session.token,
        workspace: session.workspaceId,
        generation: generation,
        verified: verified,
        confirm: confirm,
      )) {
        return;
      }
      await ref.read(agentHostControllerProvider.notifier).resetForWorkspace();
      if (!_isCurrentSession(generation)) return;
      await _preferences.setString(_serverUrlKey, normalized);
      await _preferences.setString(_emailKey, email.trim());
      if (!_isCurrentSession(generation)) return;
      state = state.copyWith(
        serverUrl: normalized,
        email: email.trim(),
        token: session.token,
        workspaceId: session.workspaceId,
        syncing: false,
        message: register ? '账号已创建，正在拉取任务' : '登录成功',
        syncState: _repository.readSyncState(),
      );
      await _sessionStore.write(
        token: session.token,
        workspaceId: state.workspaceId,
        serverUrl: state.serverUrl,
        email: state.email,
        source: _sessionSource,
      );
      if (!_isCurrentSession(generation)) {
        await _deleteStoredSession(onlyToken: session.token);
        return;
      }
      await syncNow();
    } on Exception catch (error) {
      if (!_isCurrentSession(generation)) return;
      state = state.copyWith(syncing: false, error: error.toString());
    }
  }

  Future<void> signOut() async {
    if (_repository.ledger.lease.channel == 'http') {
      _repository.ledger.revokeNickname(_repository.ledger.lease.source);
    }
    _pauseHttp();
    final previousToken = state.token;
    final epoch = ++_sessionGeneration;
    final desktop = ref.read(desktopControllerProvider.notifier);
    if (desktop.requiresBarrier) {
      try {
        await desktop.resetScope();
      } catch (_) {
        if (_isCurrentSession(epoch)) {
          state = state.copyWith(syncing: false, error: '无法确认桌面内容已隐藏，请重试退出');
        }
        return;
      }
      if (!_isCurrentSession(epoch)) return;
    }
    _folderSyncSupported = null;
    state = state.copyWith(
      clearToken: true,
      workspaceId: '',
      syncing: false,
      message: '已退出。本机任务保留，下次登录后继续同步。',
      error: '',
    );
    if (previousToken != null) {
      unawaited(_deleteStoredSession(onlyToken: previousToken));
    }
  }

  Future<void> expireSession(String message) async {
    _pauseHttp();
    final previousToken = state.token;
    final epoch = ++_sessionGeneration;
    final desktop = ref.read(desktopControllerProvider.notifier);
    if (desktop.requiresBarrier) {
      try {
        await desktop.resetScope();
      } catch (_) {
        message = '登录已失效，桌面保护尚未确认，请重试或移除卡片';
      }
      if (!_isCurrentSession(epoch)) return;
    }
    _folderSyncSupported = null;
    _repository.recordSyncError(message);
    state = state.copyWith(
      clearToken: true,
      workspaceId: '',
      syncing: false,
      message: '',
      error: message,
      syncState: _repository.readSyncState(),
    );
    if (previousToken != null) {
      unawaited(_deleteStoredSession(onlyToken: previousToken));
    }
  }

  Future<void> _checkProjectCapability(int id) async {
    if (_folderSyncSupported != null ||
        !state.conflicts.any((c) => c.id == id && c.entityType == 'project')) {
      return;
    }
    final token = state.token;
    if (token == null) throw const SyncApiException('请先登录同步账号');
    final generation = _sessionGeneration;
    await _pullMetadata(token, generation);
    _ensureSessionForToken(token, generation);
  }

  Future<void> resolveConflictWithServer(int conflictId) async {
    try {
      final generation = _sessionGeneration;
      await _checkProjectCapability(conflictId);
      if (!_isCurrentSession(generation)) return;
      _repository.resolveConflictWithServer(
        conflictId,
        folderSyncEnabled: _folderSyncSupported == true,
      );
      ref.read(taskControllerProvider.notifier).refresh();
      ref.read(organizerControllerProvider.notifier).refresh();
      state = state.copyWith(conflicts: _repository.listConflicts(), error: '');
    } on Exception catch (error) {
      state = state.copyWith(
        conflicts: _repository.listConflicts(),
        error: error.toString(),
      );
    }
  }

  Future<void> resolveConflictKeepingLocal(int conflictId) async {
    try {
      final generation = _sessionGeneration;
      await _checkProjectCapability(conflictId);
      if (!_isCurrentSession(generation)) return;
      _repository.resolveConflictKeepingLocal(
        conflictId,
        folderSyncEnabled: _folderSyncSupported == true,
      );
      ref.read(taskControllerProvider.notifier).refresh();
      ref.read(organizerControllerProvider.notifier).refresh();
      state = state.copyWith(
        conflicts: _repository.listConflicts(),
        message: '已保留本地版本，准备重新推送',
        error: '',
      );
      await syncNow();
    } on Exception catch (error) {
      state = state.copyWith(
        conflicts: _repository.listConflicts(),
        error: error.toString(),
      );
    }
  }

  Future<void> syncNow() {
    final active = _activeSync;
    if (active != null) return active;
    late final Future<void> tracked;
    tracked = _syncAfterRestore().whenComplete(() {
      if (identical(_activeSync, tracked)) _activeSync = null;
    });
    _activeSync = tracked;
    return tracked;
  }

  Future<void> syncNickname(SyncLease ticket) async {
    if (_activeSync != null || _s3Round != null || state.syncing) {
      throw const S3Error('请等待本次同步完成');
    }
    await withVerifiedHttpSession(ticket, (session) async {
      final meta = await _client.fetchMetadata(
        serverUrl: session.serverUrl,
        token: session.token!,
        deviceId: session.deviceId,
      );
      if (!meta.capabilities.contains('profile-nickname-v1')) {
        throw const S3Error('请升级服务器以同步昵称');
      }
      if (state.token != session.token) throw const S3Error('登录已变更');
      await _exchangeNickname(ticket, session.token!, _sessionGeneration);
    });
  }

  Future<void> _exchangeNickname(
    SyncLease ticket,
    String token,
    int generation,
  ) => NicknameExchange(_repository, ticket).http((operation) {
    if (!_isCurrentSession(generation) || state.token != token) {
      throw const S3Error('登录已变更');
    }
    return _client.profileRequest(
      serverUrl: state.serverUrl,
      token: token,
      deviceId: state.deviceId,
      change: operation,
    );
  });

  Future<SyncPullOutcome> pullToRefresh() async {
    final restore = _restoreFuture;
    if (restore != null) await restore;
    final ledger = _repository.ledger;
    final ticket = ledger.lease;
    if (ticket.channel == 'webdav' || ticket.channel == 's3') {
      final error = ticket.channel == 'webdav'
          ? await ref
                .read(webDavControllerProvider.notifier)
                .refreshTarget(ticket)
          : await ref.read(s3ControllerProvider.notifier).refreshTarget(ticket);
      if (!ref.mounted) return SyncPullOutcome.failed;
      state = state.copyWith(error: error ?? '', message: '');
      return error == null ? SyncPullOutcome.completed : SyncPullOutcome.failed;
    }
    if (!state.authenticated) return SyncPullOutcome.needsAccount;
    final active = _activeSync;
    if (active != null) {
      await active;
      if (!state.authenticated) return SyncPullOutcome.needsAccount;
    }
    await syncNow();
    return state.error.isEmpty
        ? SyncPullOutcome.completed
        : SyncPullOutcome.failed;
  }

  Future<void> _syncAfterRestore() async {
    final restore = _restoreFuture;
    if (restore != null) await restore;
    final previousS3 = _s3Round;
    if (previousS3 != null) await previousS3;
    await _syncNow();
  }

  Future<void> _syncNow() async {
    final ledger = _repository.ledger;
    if (ledger.lease.channel.isNotEmpty && ledger.lease.channel != 'http') {
      state = state.copyWith(error: '请先确认切换到清辉服务器', syncing: false);
      return;
    }
    final token = state.token;
    if (token == null || state.workspaceId.isEmpty) {
      state = state.copyWith(error: '请先登录同步账号');
      return;
    }
    final generation = _sessionGeneration;
    state = state.copyWith(syncing: true, message: '正在同步', error: '');
    try {
      final ticket = ledger.lease;
      if (ticket.channel != 'http' ||
          (!ledger.active && ledger.phase != 'installing')) {
        throw const SyncScopeException('服务器同步已暂停，请先重新确认');
      }
      _httpLease = ticket;
      final verified = await _verify(state.serverUrl, token, state.workspaceId);
      _ensureSessionForToken(token, generation);
      if (ticket.source != verified.source) {
        throw const SyncApiException('原同步位置已变化', code: 'SYNC_TARGET_CHANGED');
      }
      if (ledger.hasLegacy) throw const SyncScopeException('旧版请求尚未核实，请先核对原服务器');
      _folderSyncSupported = null;
      _habitCapabilities = {};
      final metadataFirstPull = await _pullMetadata(token, generation);
      _ensureSession(generation);
      final firstPull = await _pullAll(token, generation);
      _ensureSession(generation);
      final organizerFirstPull = await _pullOrganizerAll(token, generation);
      _ensureSession(generation);
      final hierarchy = await pushProjectHierarchy(
        repository: _repository,
        client: _client,
        serverUrl: state.serverUrl,
        token: token,
        deviceId: state.deviceId,
        enabled: _folderSyncSupported == true,
        checkSession: () => _ensureSessionForToken(token, generation),
      );
      _ensureSession(generation);
      // Register new IDs before a task can fall back to an older same-name
      // tag. Deletions must follow queued offline edits referencing old IDs.
      final tagsPushed = await _pushOrganizer(
        token,
        generation,
        createsOnly: true,
      );
      _ensureSessionForToken(token, generation);
      final pushed = await _pushPending(token, generation);
      _ensureSession(generation);
      final organizerPushed = await _pushOrganizer(token, generation);
      _ensureSession(generation);
      final metadataPushed = await _pushMetadata(token, generation);
      _ensureSession(generation);
      final secondPull = await _pullAll(token, generation);
      _ensureSession(generation);
      final organizerSecondPull = await _pullOrganizerAll(token, generation);
      _ensureSession(generation);
      final metadataSecondPull = await _pullMetadata(token, generation);
      _ensureSession(generation);
      // Committed task pages remain authoritative even if history fails.
      _refreshCommittedData();
      if (_historyEnabled) {
        await _client.exchangeHistory(
          _repository,
          serverUrl: state.serverUrl,
          token: token,
          deviceId: state.deviceId,
          target: ticket.source,
          allowText: _historyTextEnabled,
          checkSession: () => _ensureSessionForToken(token, generation),
        );
        _ensureSessionForToken(token, generation);
      }
      final habits = _repository.habits;
      final habitNotes = <String>[];
      final matrix = MatrixExchange(
        _repository.matrix,
        ticket,
        checkSession: () => _ensureSessionForToken(token, generation),
      );
      if (matrix.enabled) {
        if (!_habitCapabilities.contains('matrix-rules-v1')) {
          habitNotes.add('服务器未支持矩阵方案，已保留本机变更');
        } else {
          final result = await matrix.background(
            () => matrix.http(
              (body) => _client.matrixRequest(
                serverUrl: state.serverUrl,
                token: token,
                deviceId: state.deviceId,
                body: body,
              ),
            ),
          );
          _ensureSessionForToken(token, generation);
          if (matrix.error != null) habitNotes.add(matrix.error!);
          if (result.conflicts > 0) habitNotes.add('矩阵方案需要核对');
          if (result.pulled + result.pushed > 0) habitNotes.add('已同步矩阵方案');
        }
      }
      final before = habits.revision;
      try {
        final nav = NavigationRepository(habits.database);
        if (nav.authorized) {
          if (!_habitCapabilities.contains(navigationCapability)) {
            habitNotes.add('服务器尚不支持主导航，已保留本机变更');
          } else {
            final result = await NavigationExchange(nav, ticket).syncHttp((
              push,
              body,
            ) {
              _ensureSessionForToken(token, generation);
              return _client.navigationRequest(
                serverUrl: state.serverUrl,
                token: token,
                deviceId: state.deviceId,
                push: push,
                body: body,
              );
            });
            _ensureSessionForToken(token, generation);
            if (result.conflicts > 0) {
              habitNotes.add('主导航有待核对的设置');
            } else if (result.pulled + result.pushed > 0) {
              habitNotes.add('主导航已同步');
            }
          }
        }
        for (final scope in habitCapabilities.keys) {
          if (!HabitExchange.enabled(habits, ticket.source, scope)) continue;
          if (!_habitCapabilities.contains(habitCapabilities[scope])) {
            habitNotes.add('服务器不支持相应习惯数据，已保留本机变更');
            continue;
          }
          final stream = HabitExchange(habits, ticket, scope);
          final count = await exchangeHabitHttp(stream, (action, body) {
            _ensureSessionForToken(token, generation);
            return _client.habitRequest(
              serverUrl: state.serverUrl,
              token: token,
              deviceId: state.deviceId,
              scope: scope,
              action: action,
              body: body,
            );
          });
          _ensureSessionForToken(token, generation);
          if (count > 0) habitNotes.add('习惯同步 $count 组');
          if (stream.conflicts.isNotEmpty) habitNotes.add('习惯有待核对记录');
        }
      } finally {
        if (ref.mounted &&
            _isCurrentSession(generation) &&
            (before != habits.revision || habitNotes.isNotEmpty)) {
          ref.read(habitRevisionProvider.notifier).refresh();
        }
      }
      ref.read(taskControllerProvider.notifier).refresh();
      ref.read(organizerControllerProvider.notifier).refresh();
      final syncState = _repository.readSyncState();
      final conflicts = _repository.listConflicts();
      if (conflicts.isEmpty &&
          pushed.rejections.isEmpty &&
          _repository.ledger.pending == 0 &&
          !ledger.hasUnverified) {
        rememberHttp(_repository, verified.source);
        ledger.complete(ticket);
      }
      var nicknameError = '';
      if (ledger.active && ledger.get(ticket.source, 'nick.grant') != null) {
        try {
          if (!_habitCapabilities.contains('profile-nickname-v1')) {
            throw const S3Error('请升级服务器以同步昵称');
          }
          await _exchangeNickname(ticket, token, generation);
        } on Exception {
          nicknameError = '任务已同步，昵称同步未完成，请核对后重试';
        }
        _ensureSessionForToken(token, generation);
      }
      final calendars = await ref.read(calendarGatewayProvider).afterTasks();
      _ensureSessionForToken(token, generation);
      state = state.copyWith(
        syncing: false,
        syncState: syncState,
        conflicts: conflicts,
        message:
            '同步完成：拉取 ${firstPull + secondPull + organizerFirstPull + organizerSecondPull + metadataFirstPull + metadataSecondPull} 项，'
            '推送 ${pushed.accepted + hierarchy.accepted + tagsPushed + organizerPushed + metadataPushed} 项$calendars'
            '${habitNotes.isEmpty ? '' : '。${habitNotes.join('。')}'}'
            '${pushed.duplicates == 0 ? '' : '，重放确认 ${pushed.duplicates} 项'}'
            '${pushed.rejections.isEmpty ? '' : '，${pushed.rejections.length} 项被服务器拒绝'}'
            '${hierarchy.deferred == 0 ? '' : '，${hierarchy.deferred} 项清单或文件夹修改待重试'}'
            '${conflicts.isEmpty ? '' : '，${conflicts.length} 项冲突待处理'}'
            '${_folderSyncSupported != true && _repository.hasPendingPlacement ? '。服务器版本不支持文件夹同步，文件夹仅保存在本机' : ''}'
            '${!_historyEnabled && _repository.activities(limit: 1).isNotEmpty ? '。服务器未支持任务动态，历史尚未同步' : ''}',
        error:
            conflicts.any(
              (c) =>
                  c.entityType != "project" && c.entityType != "projectFolder",
            )
            ? '${conflicts.length} 项存在版本冲突；本地修改已保留'
            : pushed.rejections.isNotEmpty
            ? pushed.rejections.first
            : nicknameError,
      );
    } on _SessionCancelledException {
      if (_isCurrentSession(generation)) {
        state = state.copyWith(syncing: false);
      }
    } on SyncConflictException catch (conflict) {
      if (!_isCurrentSession(generation)) return;
      ref.read(taskControllerProvider.notifier).refresh();
      ref.read(organizerControllerProvider.notifier).refresh();
      final syncState = _repository.readSyncState();
      state = state.copyWith(
        syncing: false,
        syncState: syncState,
        conflicts: _repository.listConflicts(),
        error: '${conflict.conflicts.length} 项存在版本冲突；本地修改已保留',
      );
    } on SyncApiException catch (error) {
      if (!_isCurrentSession(generation)) return;
      _refreshCommittedData();
      _repository.recordSyncError(error.message);
      final clearSession = error.statusCode == 401;
      if (clearSession || error.code == 'SYNC_TARGET_CHANGED') _pauseHttp();
      if (clearSession) {
        await expireSession(error.message);
        return;
      }
      state = state.copyWith(
        syncing: false,

        error: error.message,
        syncState: _repository.readSyncState(),
      );
    } on Exception catch (error) {
      if (!_isCurrentSession(generation)) return;
      _refreshCommittedData();
      _repository.recordSyncError(error.toString());
      state = state.copyWith(
        syncing: false,
        error: error.toString(),
        syncState: _repository.readSyncState(),
      );
    }
  }

  bool _isCurrentSession(int generation) => generation == _sessionGeneration;

  Future<void> _restoreSession() async {
    final stored = await _sessionStore.read();
    if (stored == null || _sessionGeneration != 0) return;
    final syncState = _repository.readSyncState();
    if (syncState.workspaceId != stored.workspaceId ||
        syncState.serverUrl != stored.serverUrl) {
      return;
    }
    if (!ref.mounted) return;
    _sessionSource = stored.source;
    state = state.copyWith(
      serverUrl: stored.serverUrl,
      email: stored.email.isEmpty ? state.email : stored.email,
      token: stored.token,
      workspaceId: stored.workspaceId,
      syncing: false,
      error: '',
    );
  }

  Future<void> _deleteStoredSession({String? onlyToken}) {
    return _sessionStore.delete(onlyToken: onlyToken);
  }

  void _ensureSession(int generation) {
    final ticket = _httpLease;
    if (ticket != null) _repository.ledger.guard(ticket);
    if (!_isCurrentSession(generation) ||
        state.token == null ||
        state.workspaceId.isEmpty) {
      throw const _SessionCancelledException();
    }
  }

  void _ensureSessionForToken(String token, int generation) {
    _ensureSession(generation);
    if (!_isCurrentSession(generation) ||
        state.token != token ||
        state.workspaceId.isEmpty) {
      throw const _SessionCancelledException();
    }
  }

  // Earlier pages are durable even if a later request fails or stalls.
  void _refreshCommittedData() {
    ref.read(taskControllerProvider.notifier).refresh();
    ref.read(organizerControllerProvider.notifier).refresh();
    state = state.copyWith(
      syncState: _repository.readSyncState(),
      conflicts: _repository.listConflicts(),
    );
  }

  Future<int> _pullAll(String token, int generation) async {
    final ledger = _repository.ledger;
    final source = ledger.httpSource;
    final start = _repository.readSyncState().lastRevision;
    final stage = jsonDecode(ledger.get(source, 'pullStage') ?? '{}') as Map;
    final resume = stage['since'] == start;
    var cursor = resume ? stage['cursor'] as int : start;
    final changes = resume
        ? List<Map<String, dynamic>>.from(stage['changes'])
        : <Map<String, dynamic>>[];
    for (var index = 0; index < 50; index++) {
      _ensureSessionForToken(token, generation);
      final page = await _client.pull(
        serverUrl: state.serverUrl,
        token: token,
        deviceId: state.deviceId,
        sinceRevision: cursor,
      );
      _ensureSessionForToken(token, generation);
      if (page.hasMore && page.revision <= cursor) {
        throw const SyncApiException('服务器分页游标没有前进');
      }
      changes.addAll(page.changes);
      cursor = page.revision;
      if (!page.hasMore) {
        _repository.runInTransaction(() {
          _repository.applyRemotePage(
            changes,
            cursor,
            folderSyncEnabled: _folderSyncSupported == true,
            deviceId: state.deviceId,
          );
          ledger.put(source, 'pullStage', null);
        });
        // A partial revision chain is staged only. Publish the snapshot at
        // the transaction boundary, before organizer or push I/O can fail.
        if (changes.isNotEmpty) _refreshCommittedData();
        return changes.length;
      }
      ledger.put(
        source,
        'pullStage',
        jsonEncode({'since': start, 'cursor': cursor, 'changes': changes}),
      );
    }
    throw const SyncApiException('拉取分页超过安全上限');
  }

  Future<int> _pullOrganizerAll(String token, int generation) async {
    var count = 0;
    for (var pageIndex = 0; pageIndex < 50; pageIndex++) {
      _ensureSessionForToken(token, generation);
      final current = _repository.readSyncState();
      final page = await _client.pullOrganizer(
        serverUrl: state.serverUrl,
        token: token,
        deviceId: state.deviceId,
        sinceCursor: current.organizerCursor,
      );
      _ensureSessionForToken(token, generation);
      _repository.applyRemoteOrganizerPage(page.changes, page.revision);
      if (page.changes.isNotEmpty) _refreshCommittedData();
      count += page.changes.length;
      if (!page.hasMore) return count;
      if (page.revision <= current.organizerCursor) {
        throw const SyncApiException('服务器 organizer 分页游标没有前进');
      }
    }
    throw const SyncApiException('organizer 拉取分页超过安全上限');
  }

  Future<int> _pullMetadata(String token, int generation) async {
    _historyEnabled = false;
    _historyTextEnabled = false;
    try {
      final snapshot = await _client.fetchMetadata(
        serverUrl: state.serverUrl,
        token: token,
        deviceId: state.deviceId,
      );
      _ensureSessionForToken(token, generation);
      _categoryWrites = snapshot.categoryWrites;
      _guardedUndo = snapshot.capabilities.contains('guarded-import-undo-v1');
      _alarmFlagSupported = snapshot.capabilities.contains(
        'task-schedule-reminder-v1',
      );
      _unknownTimeSupported = snapshot.capabilities.contains(
        'task-time-unknown-v1',
      );
      _folderSyncSupported = snapshot.supportsFolders;
      _historyEnabled = snapshot.capabilities.contains('task-history-v1');
      _historyTextEnabled = snapshot.capabilities.contains(
        'task-history-text-v1',
      );
      _habitCapabilities = snapshot.capabilities;
      _repository.applyRemoteMetadata(snapshot.raw);
      if (snapshot.raw.isNotEmpty) _refreshCommittedData();
      var count = 0;
      for (final key in const [
        'projects',
        'categories',
        'categoryTombstones',
        'folders',
        'filters',
      ]) {
        final value = snapshot.raw[key];
        if (value is List) count += value.length;
      }
      return count;
    } on SyncApiException catch (error) {
      if (error.statusCode == 404 || error.statusCode == 405) {
        _ensureSessionForToken(token, generation);
        _folderSyncSupported = false;
        _categoryWrites = false;
        _unknownTimeSupported = false;
        _alarmFlagSupported = false;
        _guardedUndo = false;
        return 0;
      }
      rethrow;
    }
  }

  Future<_PushCounts> _pushPending(String token, int generation) async {
    var accepted = 0;
    var duplicates = 0;
    var rejected = 0;
    final rejections = <String>[];
    final held = <String>{};
    final archived = {
      for (final p in _repository.listProjects(includeArchived: true))
        if (p.archived) p.id,
    };
    // A batch can be split on a permanent rejection. A dependent create
    // must wait for its parent's acknowledgement, even on a legacy server.
    final unavailable = <String>{};
    final deferred = <String>{};
    // Intermediate creates can be acknowledged in an earlier batch. Walk
    // the persisted ancestry from each queued parent, including held rows.
    // The shared visited set bounds the walk even for a corrupt cycle.
    final referenced = <String>{};
    Map<String, String> parents = const {};
    bool canSend(Map<String, Object?> row) {
      final id = row['entity_id'] as String;
      final upsert = row['operation'] == 'upsert';
      final entity = upsert
          ? jsonDecode(row['payload'] as String) as Map
          : const {};
      var ancestor = entity['parentId'] as String?;
      while (ancestor != null &&
          ancestor.isNotEmpty &&
          referenced.add(ancestor)) {
        ancestor = parents[ancestor];
      }
      if (held.contains(id) || deferred.contains(id)) return false;
      if (row['operation'] == 'delete' && referenced.contains(id)) {
        deferred.add(id);
        return false;
      }
      if (!upsert) return true;
      if (unavailable.contains(entity['parentId'])) {
        deferred.add(id);
        return false;
      }
      String? reason;
      final repeat = entity['repeat'];
      final instances = repeat is Map ? repeat['instances'] : null;
      if (!_alarmFlagSupported &&
          (entity['scheduleReminderEnabled'] == false ||
              instances is Map &&
                  instances.values.any(
                    (v) => v is Map && v.containsKey('scheduleReminderEnabled'),
                  ))) {
        reason = '服务器需升级才能保留排程提醒设置，相关修改已留在本机';
      } else if (!_unknownTimeSupported &&
          (entity['completed'] == true || entity['status'] == 'completed') &&
          entity['completedAt'] == null) {
        reason = '服务器需升级才能保留未知完成时间，相关修改已留在本机';
      } else if (archived.contains(entity['projectId'])) {
        reason = '清单已归档，请恢复清单后重试同步';
      }
      if (reason == null) return true;
      held.add(id);
      if (!rejections.contains(reason)) rejections.add(reason);
      return false;
    }

    for (var batch = 0; batch < 50; batch++) {
      _ensureSession(generation);
      _ensureSessionForToken(token, generation);
      if (_repository.ledger.undoWait > 0) {
        throw const SyncScopeException('清除仍可撤销，请稍后再同步');
      }
      final pending = _repository.deliverableMutations();
      if (pending.isEmpty) break;
      deferred.clear();
      referenced.clear();
      parents = pending.any((row) => row['operation'] == 'delete')
          ? _repository.taskParentLinks()
          : const {};
      unavailable
        ..clear()
        ..addAll(held)
        ..addAll(
          _repository
              .listConflicts()
              .where((c) => c.entityType == 'task')
              .map((c) => c.entityId),
        )
        ..addAll(
          pending
              .where(
                (row) =>
                    row['operation'] == 'upsert' && row['base_version'] == 0,
              )
              .map((row) => row['entity_id'] as String),
        );
      // Grouped deletes stay in one workspace transaction. A held group
      // never prevents a separate task create or unrelated undo from syncing.
      final normal = <Map<String, Object?>>[];
      final groups = <String, List<Map<String, Object?>>>{};
      final blocked = <String>{};
      var bytes = 0;
      for (final row in pending) {
        final raw = row['payload'] as String;
        final group = row['operation'] == 'delete'
            ? (jsonDecode(raw) as Map)['importUndo']
            : null;
        final allowed = canSend(row);
        if (group is String) {
          (groups[group] ??= []).add(row);
          if (!allowed || unavailable.contains(row['entity_id'])) {
            blocked.add(group);
          }
        } else if (allowed && normal.length < QhControlPolicy.syncPushBatch) {
          final size = utf8.encode(raw).length + 512;
          if (bytes + size > 3800000) break;
          normal.add(row);
          bytes += size;
        }
      }
      final chunk = normal;
      if (chunk.isEmpty && groups.isNotEmpty) {
        if (!_guardedUndo) {
          rejections.add('服务器需升级才能安全撤销导入，已保留待处理记录');
        } else {
          for (final group in groups.entries) {
            if (blocked.contains(group.key)) continue;
            if (group.value.length > QhControlPolicy.syncPushBatch) {
              rejections.add('关联任务超出整组同步上限，撤销待核对');
              continue;
            }
            chunk.addAll(group.value);
            break;
          }
        }
      }
      if (chunk.isEmpty) break;
      final counts = await _pushTaskBatch(
        token,
        generation,
        chunk,
        rejections,
        held,
      );
      accepted += counts.accepted;
      duplicates += counts.duplicates;
      rejected += counts.rejected;
    }
    return _PushCounts(
      accepted: accepted,
      duplicates: duplicates,
      rejected: rejected,
      rejections: rejections,
    );
  }

  Future<_PushCounts> _pushTaskBatch(
    String token,
    int generation,
    List<Map<String, Object?>> batch,
    List<String> rejections,
    Set<String> held,
  ) async {
    batch = batch.where((row) => !held.contains(row['entity_id'])).toList();
    if (batch.isEmpty) return const _PushCounts();
    _ensureSession(generation);
    _ensureSessionForToken(token, generation);
    try {
      final current = _repository.readSyncState();
      _repository.ledger.beforeHttp(
        'sync_outbox',
        batch.map((m) => m['mutation_id'] as String),
      );
      final result = await _client.push(
        serverUrl: state.serverUrl,
        token: token,
        deviceId: state.deviceId,
        baseRevision: current.lastRevision,
        mutations: _historyEnabled ? _repository.attachHistory(batch) : batch,
      );
      _ensureSession(generation);
      _ensureSessionForToken(token, generation);
      _repository.acknowledgeTaskPush(sent: batch, entities: result.entities);
      _refreshCommittedData();
      return _PushCounts(
        accepted: result.accepted.length,
        duplicates: result.duplicates.length,
      );
    } on SyncConflictException catch (conflict) {
      _ensureSessionForToken(token, generation);
      for (final item in conflict.conflicts) {
        final mutationId = item['mutationId'] as String?;
        if (mutationId != null) {
          _repository.markMutationConflict(mutationId, item['serverEntity']);
        }
      }
      _refreshCommittedData();
      return const _PushCounts(conflicts: 1);
    } on SyncApiException catch (error) {
      _ensureSessionForToken(token, generation);
      if (error.statusCode == 401) rethrow;
      final permanent =
          error.code == 'TASK_PURGED' ||
          const {400, 404, 422}.contains(error.statusCode);
      if (!permanent && error.statusCode != 413) rethrow;
      if (batch.any(
        (row) =>
            row['operation'] == 'delete' &&
            (jsonDecode(row['payload'] as String) as Map).containsKey(
              'importUndo',
            ),
      )) {
        rethrow;
      }
      if (batch.length > 1) {
        final middle = batch.length ~/ 2;
        final left = await _pushTaskBatch(
          token,
          generation,
          batch.sublist(0, middle),
          rejections,
          held,
        );
        _ensureSession(generation);
        _ensureSessionForToken(token, generation);
        final right = await _pushTaskBatch(
          token,
          generation,
          batch.sublist(middle),
          rejections,
          held,
        );
        return _PushCounts(
          accepted: left.accepted + right.accepted,
          duplicates: left.duplicates + right.duplicates,
          rejected: left.rejected + right.rejected,
          conflicts: left.conflicts + right.conflicts,
        );
      }
      if (error.statusCode == 413 ||
          (_historyEnabled && error.statusCode == 400)) {
        // Keep the durable intent, including subsequent changes for this task.
        // Other entities and redactions must still advance in the same round.
        _repository.ledger.rejectAttempt(
          'sync_outbox',
          batch.single['mutation_id'] as String,
        );
        held.add(batch.single['entity_id'] as String);
        rejections.add('有任务暂未同步，修改已保留。请检查内容大小及字段格式');
        return const _PushCounts(rejected: 1);
      }
      final row = batch.single;
      final mutationId = row['mutation_id'] as String;
      if (error.code == 'INVARIANT' &&
          error.message.toLowerCase().contains('archived project')) {
        _repository.ledger.rejectAttempt('sync_outbox', mutationId);
        held.add(row['entity_id'] as String);
        rejections.add('服务器清单已归档，修改已保留，请恢复清单后重试同步');
        return const _PushCounts(rejected: 1);
      }
      if (error.code == 'INVARIANT' &&
          error.message.toLowerCase().contains('parent task not found')) {
        _repository.ledger.rejectAttempt('sync_outbox', mutationId);
        held.add(row['entity_id'] as String);
        rejections.add('上级任务尚未同步，子任务修改已保留');
        return const _PushCounts(rejected: 1);
      }
      final purged = error.code == 'TASK_PURGED';
      _repository.runInTransaction(() {
        _repository.ledger.rejectAttempt('sync_outbox', mutationId);
        _repository.rejectTaskMutation(mutationId, purged: purged);
      });
      _refreshCommittedData();
      rejections.add(
        purged
            ? '任务已彻底删除，无法恢复'
            : (error.message.isEmpty ? '服务器拒绝了任务修改' : error.message),
      );
      return const _PushCounts(rejected: 1);
    }
  }

  Future<int> _pushOrganizer(
    String token,
    int generation, {
    bool createsOnly = false,
  }) async {
    var accepted = 0;
    final pending = _repository.pendingOrganizerMutations();
    for (final row in pending) {
      if (createsOnly && (row['kind'] != 'tag' || row['base_version'] != 0)) {
        continue;
      }
      _ensureSessionForToken(token, generation);
      final mutationId = row['mutation_id'] as String;
      final kind = row['kind'] as String;
      final documentId = row['document_id'] as String;
      final payload = jsonDecode(row['payload'] as String);
      final data = payload is Map
          ? Map<String, dynamic>.from(payload)
          : <String, dynamic>{};
      try {
        _repository.ledger.beforeHttp('organizer_outbox', [mutationId]);
        final result = await _client.upsertOrganizer(
          serverUrl: state.serverUrl,
          token: token,
          deviceId: state.deviceId,
          kind: kind,
          documentId: documentId,
          baseVersion: row['base_version'] as int,
          mutationId: mutationId,
          data: data,
        );
        _ensureSessionForToken(token, generation);
        _repository.markOrganizerMutationsDone([mutationId]);
        if (result.entity != null) {
          _repository.applyRemoteOrganizerEntity(result.entity!);
        }
        accepted++;
      } on SyncConflictException catch (conflict) {
        _ensureSessionForToken(token, generation);
        if (kind == 'tag') {
          final serverEntity = conflict.conflicts.firstOrNull?['serverEntity'];
          if (serverEntity is Map && _tagDocumentMatches(serverEntity, data)) {
            // A task push may have created the same client-id tag first.
            // Equal tag data is already synchronized, so adopt the server
            // version instead of surfacing a false conflict.
            _repository.markOrganizerMutationsDone([mutationId]);
            _repository.applyRemoteOrganizerEntity(
              Map<String, dynamic>.from(serverEntity),
            );
            accepted++;
            continue;
          }
        }
        _repository.markOrganizerConflict(
          mutationId,
          conflict.conflicts.firstOrNull?['serverEntity'],
        );
        rethrow;
      }
    }
    return accepted;
  }

  bool _tagDocumentMatches(
    Map<Object?, Object?> server,
    Map<String, dynamic> local,
  ) {
    final remoteData = server['data'];
    if (remoteData is! Map) return false;
    String value(Object? raw) => (raw as String? ?? '').trim();
    return value(remoteData['projectId']) == value(local['projectId']) &&
        value(remoteData['name']).toLowerCase() ==
            value(local['name']).toLowerCase() &&
        (local['color'] == null ||
            value(remoteData['color']).toUpperCase() ==
                value(local['color']).toUpperCase()) &&
        (remoteData['deleted'] == true) == (local['deleted'] == true);
  }

  Future<int> _pushMetadata(String token, int generation) async {
    var accepted = 0;
    if (_categoryWrites) {
      for (final row in _repository.pendingMetadataMutations(
        entityType: 'category',
      )) {
        _ensureSessionForToken(token, generation);
        try {
          final data = row.payload;
          _repository.ledger.beforeHttp('metadata_outbox', [row.mutationId]);
          final result = await _client.upsertOrganizer(
            serverUrl: state.serverUrl,
            token: token,
            deviceId: state.deviceId,
            kind: 'category',
            documentId: row.entityId,
            baseVersion: row.baseVersion,
            mutationId: row.mutationId,
            data: {
              'name': data['name'] as String? ?? '',
              'color': data['color'] as String? ?? '#4D6EF5',
              'icon': data['icon'] as String? ?? '',
              'deleted': data['deleted'] == true,
            },
          );
          _ensureSessionForToken(token, generation);
          _repository.markMetadataMutationsDone([row.mutationId]);
          if (result.entity != null) {
            _repository.applyRemoteCategory(
              result.entity!,
              deleted: data['deleted'] == true,
            );
          }
          accepted++;
        } on SyncConflictException catch (conflict) {
          _ensureSessionForToken(token, generation);
          _repository.markMetadataConflict(
            row.mutationId,
            conflict.conflicts.firstOrNull?['serverEntity'],
          );
          rethrow;
        }
      }
    }
    final pendingFilters = _repository.pendingMetadataMutations(
      entityType: 'filter',
    );
    if (pendingFilters.isNotEmpty) {
      _ensureSessionForToken(token, generation);
      _repository.ledger.beforeHttp(
        'metadata_outbox',
        pendingFilters.map((e) => e.mutationId),
      );
      final response = await _client.syncFilters(
        serverUrl: state.serverUrl,
        token: token,
        deviceId: state.deviceId,
        filters: [
          for (final row in pendingFilters)
            {...row.payload, 'mutationId': row.mutationId},
        ],
      );
      _ensureSessionForToken(token, generation);
      _repository.markMetadataMutationsDone(
        pendingFilters.map((row) => row.mutationId),
      );
      final rawFilters = response['filters'];
      if (rawFilters is List) {
        _repository.applyRemoteFilters(
          rawFilters.whereType<Map>().map(
            (value) => Map<String, dynamic>.from(value),
          ),
        );
      }
      accepted += pendingFilters.length;
    }
    return accepted;
  }
}

final syncControllerProvider = NotifierProvider<SyncController, SyncViewState>(
  SyncController.new,
);

const _deviceIdKey = 'sync.device_id';
const _serverUrlKey = 'sync.server_url';
const _emailKey = 'sync.email';

class _PushCounts {
  const _PushCounts({
    this.accepted = 0,
    this.duplicates = 0,
    this.rejected = 0,
    this.conflicts = 0,
    this.rejections = const [],
  });

  final int accepted;
  final int duplicates;
  final int rejected;
  final int conflicts;
  final List<String> rejections;
}

class _SessionCancelledException implements Exception {
  const _SessionCancelledException();
}

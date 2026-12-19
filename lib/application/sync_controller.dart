import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../app/app_preferences.dart';
import '../data/repositories/task_repository.dart';
import '../data/sync/qinghui_sync_client.dart';
import '../domain/models/sync_state.dart';
import 'agent_controller.dart';
import 'organizer_controller.dart';
import 'task_controller.dart';

final syncClientProvider = Provider<QinghuiSyncClient>(
  (ref) => QinghuiSyncClient(),
);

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

class SyncController extends Notifier<SyncViewState> {
  late TaskRepository _repository;
  late SharedPreferences _preferences;
  late QinghuiSyncClient _client;
  bool _categoryWrites = false;

  @override
  SyncViewState build() {
    _repository = ref.watch(taskRepositoryProvider);
    _preferences = ref.watch(sharedPreferencesProvider);
    _client = ref.watch(syncClientProvider);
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

  Future<void> authenticate({
    required String serverUrl,
    required String email,
    required String password,
    bool register = false,
  }) async {
    final normalized = QinghuiSyncClient.normalizeServerUrl(serverUrl);
    state = state.copyWith(
      syncing: true,
      message: '',
      error: '',
      serverUrl: normalized,
      email: email.trim(),
    );
    try {
      final session = await _client.login(
        serverUrl: normalized,
        email: email,
        password: password,
        deviceId: state.deviceId,
        register: register,
      );
      _repository.configureSync(
        serverUrl: normalized,
        workspaceId: session.workspaceId,
      );
      await ref.read(agentHostControllerProvider.notifier).resetForWorkspace();
      await _preferences.setString(_serverUrlKey, normalized);
      await _preferences.setString(_emailKey, email.trim());
      state = state.copyWith(
        token: session.token,
        workspaceId: session.workspaceId,
        syncing: false,
        message: register ? '账号已创建，正在拉取任务' : '登录成功',
        syncState: _repository.readSyncState(),
      );
      await syncNow();
    } on Exception catch (error) {
      state = state.copyWith(syncing: false, error: error.toString());
    }
  }

  void signOut() {
    state = state.copyWith(
      clearToken: true,
      workspaceId: '',
      message: '已退出。本机任务保留，下次登录后继续同步。',
      error: '',
    );
  }

  void resolveConflictWithServer(int conflictId) {
    try {
      _repository.resolveConflictWithServer(conflictId);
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
      _repository.resolveConflictKeepingLocal(conflictId);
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

  Future<void> syncNow() async {
    if (state.syncing) return;
    final token = state.token;
    if (token == null || state.workspaceId.isEmpty) {
      state = state.copyWith(error: '请先登录同步账号');
      return;
    }
    state = state.copyWith(syncing: true, message: '正在同步', error: '');
    try {
      final metadataFirstPull = await _pullMetadata(token);
      final firstPull = await _pullAll(token);
      final organizerFirstPull = await _pullOrganizerAll(token);
      final pushed = await _pushPending(token);
      final organizerPushed = await _pushOrganizer(token);
      final metadataPushed = await _pushMetadata(token);
      final secondPull = await _pullAll(token);
      final organizerSecondPull = await _pullOrganizerAll(token);
      final metadataSecondPull = await _pullMetadata(token);
      ref.read(taskControllerProvider.notifier).refresh();
      ref.read(organizerControllerProvider.notifier).refresh();
      final syncState = _repository.readSyncState();
      state = state.copyWith(
        syncing: false,
        syncState: syncState,
        conflicts: _repository.listConflicts(),
        message:
            '同步完成：拉取 ${firstPull + secondPull + organizerFirstPull + organizerSecondPull + metadataFirstPull + metadataSecondPull} 项，'
            '推送 ${pushed.accepted + organizerPushed + metadataPushed} 项'
            '${pushed.duplicates == 0 ? '' : '，重放确认 ${pushed.duplicates} 项'}',
      );
    } on SyncConflictException catch (conflict) {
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
      _repository.recordSyncError(error.message);
      final clearSession = error.statusCode == 401;
      state = state.copyWith(
        syncing: false,
        clearToken: clearSession,
        workspaceId: clearSession ? '' : state.workspaceId,
        error: error.message,
        syncState: _repository.readSyncState(),
      );
    } on Exception catch (error) {
      _repository.recordSyncError(error.toString());
      state = state.copyWith(
        syncing: false,
        error: error.toString(),
        syncState: _repository.readSyncState(),
      );
    }
  }

  Future<int> _pullAll(String token) async {
    var count = 0;
    for (var pageIndex = 0; pageIndex < 50; pageIndex++) {
      final current = _repository.readSyncState();
      final page = await _client.pull(
        serverUrl: state.serverUrl,
        token: token,
        deviceId: state.deviceId,
        sinceRevision: current.lastRevision,
      );
      _repository.applyRemotePage(
        page.changes,
        page.revision,
        deviceId: state.deviceId,
      );
      count += page.changes.length;
      if (!page.hasMore) return count;
      if (page.revision <= current.lastRevision) {
        throw const SyncApiException('服务器分页游标没有前进');
      }
    }
    throw const SyncApiException('拉取分页超过安全上限');
  }

  Future<int> _pullOrganizerAll(String token) async {
    var count = 0;
    for (var pageIndex = 0; pageIndex < 50; pageIndex++) {
      final current = _repository.readSyncState();
      final page = await _client.pullOrganizer(
        serverUrl: state.serverUrl,
        token: token,
        deviceId: state.deviceId,
        sinceCursor: current.organizerCursor,
      );
      _repository.applyRemoteOrganizerPage(page.changes, page.revision);
      count += page.changes.length;
      if (!page.hasMore) return count;
      if (page.revision <= current.organizerCursor) {
        throw const SyncApiException('服务器 organizer 分页游标没有前进');
      }
    }
    throw const SyncApiException('organizer 拉取分页超过安全上限');
  }

  Future<int> _pullMetadata(String token) async {
    try {
      final snapshot = await _client.fetchMetadata(
        serverUrl: state.serverUrl,
        token: token,
        deviceId: state.deviceId,
      );
      _categoryWrites = snapshot.categoryWrites;
      _repository.applyRemoteMetadata(snapshot.raw);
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
      if (error.statusCode == 404 || error.statusCode == 405) return 0;
      rethrow;
    }
  }

  Future<_PushCounts> _pushPending(String token) async {
    var accepted = 0;
    var duplicates = 0;
    final projects = _repository.pendingProjectMutations();
    for (final row in projects) {
      final mutationId = row['mutation_id'] as String;
      try {
        final payload =
            jsonDecode(row['payload'] as String) as Map<String, dynamic>;
        final mutation = {
          ...payload,
          'mutationId': mutationId,
          'baseVersion': row['base_version'],
          'updatedBy': state.deviceId,
        };
        final operation = row['operation'] as String? ?? 'create';
        if (operation == 'update') {
          await _client.updateProject(
            serverUrl: state.serverUrl,
            token: token,
            deviceId: state.deviceId,
            baseRevision: _repository.readSyncState().lastRevision,
            mutation: mutation,
          );
        } else {
          await _client.createProject(
            serverUrl: state.serverUrl,
            token: token,
            deviceId: state.deviceId,
            baseRevision: _repository.readSyncState().lastRevision,
            mutation: mutation,
          );
        }
        _repository.markProjectMutationsDone([mutationId]);
        accepted++;
      } on SyncConflictException catch (conflict) {
        _repository.markProjectMutationConflict(
          mutationId,
          conflict.conflicts.firstOrNull?['serverEntity'],
        );
        rethrow;
      }
    }
    for (var batch = 0; batch < 50; batch++) {
      final pending = _repository.pendingMutations();
      if (pending.isEmpty) break;
      final current = _repository.readSyncState();
      try {
        final result = await _client.push(
          serverUrl: state.serverUrl,
          token: token,
          deviceId: state.deviceId,
          baseRevision: current.lastRevision,
          mutations: pending.take(200).toList(growable: false),
        );
        _repository.markMutationsDone([
          ...result.accepted,
          ...result.duplicates,
        ]);
        _repository.applyPushEchoes(result.entities);
        accepted += result.accepted.length;
        duplicates += result.duplicates.length;
      } on SyncConflictException catch (conflict) {
        for (final item in conflict.conflicts) {
          final mutationId = item['mutationId'] as String?;
          if (mutationId != null) {
            _repository.markMutationConflict(mutationId, item['serverEntity']);
          }
        }
        rethrow;
      }
    }
    return _PushCounts(accepted: accepted, duplicates: duplicates);
  }

  Future<int> _pushOrganizer(String token) async {
    var accepted = 0;
    final pending = _repository.pendingOrganizerMutations();
    for (final row in pending) {
      final mutationId = row['mutation_id'] as String;
      final kind = row['kind'] as String;
      final documentId = row['document_id'] as String;
      final payload = jsonDecode(row['payload'] as String);
      final data = payload is Map
          ? Map<String, dynamic>.from(payload)
          : <String, dynamic>{};
      try {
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
        _repository.markOrganizerMutationsDone([mutationId]);
        if (result.entity != null) {
          _repository.applyRemoteOrganizerEntity(result.entity!);
        }
        accepted++;
      } on SyncConflictException catch (conflict) {
        _repository.markOrganizerConflict(
          mutationId,
          conflict.conflicts.firstOrNull?['serverEntity'],
        );
        rethrow;
      }
    }
    return accepted;
  }

  Future<int> _pushMetadata(String token) async {
    var accepted = 0;
    if (_categoryWrites) {
      for (final row in _repository.pendingMetadataMutations(
        entityType: 'category',
      )) {
        try {
          final data = row.payload;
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
          _repository.markMetadataMutationsDone([row.mutationId]);
          if (result.entity != null) {
            _repository.applyRemoteCategory(
              result.entity!,
              deleted: data['deleted'] == true,
            );
          }
          accepted++;
        } on SyncConflictException catch (conflict) {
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
      final response = await _client.syncFilters(
        serverUrl: state.serverUrl,
        token: token,
        deviceId: state.deviceId,
        filters: [
          for (final row in pendingFilters)
            {...row.payload, 'mutationId': row.mutationId},
        ],
      );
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
  const _PushCounts({required this.accepted, required this.duplicates});

  final int accepted;
  final int duplicates;
}

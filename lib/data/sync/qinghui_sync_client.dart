// HTTP transport for login, pull, push, metadata and organizer sync.
// Validates every ordered response before the repository commits a cursor.
// Base-version-zero creates use the create-only sentinel; conflicts, permanent
// rejections and missing receipts remain distinct typed failures.
import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';

import 'package:http/http.dart' as http;

import '../../domain/services/generated/qh_control_policy.dart';

import '../../domain/models/external_event.dart';
import '../../domain/services/local_date.dart';
import '../../domain/services/system_timezone.dart';
import 'external_subscriptions.dart';
import 'sync_pull_validation.dart';
import 'sync_protocol.dart';
import '../repositories/task_repository.dart';
import 'history_bundle.dart';

export 'sync_protocol.dart';
part 'history_http.dart';

/// Typed HTTP client for the server sync protocol.
class QinghuiSyncClient {
  QinghuiSyncClient({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;
  final _bindings = <String, HttpIdentity>{};
  void forgetBinding(String token) => _bindings.remove(token);

  /// Consult the authenticated server, including on resume and before pushes.
  Future<HttpIdentity> identify({
    required String serverUrl,
    required String token,
    required String deviceId,
  }) async {
    final data = await _get(
      Uri.parse('${normalizeServerUrl(serverUrl)}/v1/me'),
      token: token,
      deviceId: deviceId,
    );
    final features = data['capabilities'];
    if (features is! List ||
        !features.contains('sync-target-v1') ||
        !features.contains('final-purge-v1') ||
        [
          data['instanceId'],
          data['userId'],
          data['workspaceId'],
        ].any((v) => v is! String || v.trim().isEmpty) ||
        data['revision'] is! int) {
      throw const SyncApiException(
        '服务器缺少安全切换能力，请升级后重试',
        code: 'SYNC_TARGET_CHANGED',
      );
    }
    return (
      instance: data['instanceId'] as String,
      user: data['userId'] as String,
      workspace: data['workspaceId'] as String,
      revision: data['revision'] as int,
      legacySession: data['legacySession'] == true,
    );
  }

  void bindIdentity(String token, HttpIdentity identity) {
    _bindings[token] = identity;
  }

  Map<String, String> _headers(
    String? token,
    String? deviceId, {
    bool jsonBody = false,
    bool taskTimes = false,
  }) => {
    HttpHeaders.acceptHeader: 'application/json',
    if (jsonBody) HttpHeaders.contentTypeHeader: 'application/json',
    if (token != null) HttpHeaders.authorizationHeader: 'Bearer $token',
    'X-Device-Id': ?deviceId,
    if (_bindings[token] case final identity?) ...{
      'X-Qinghui-Instance': identity.instance,
      'X-Qinghui-User': identity.user,
      'X-Qinghui-Workspace': identity.workspace,
    },
    'X-Qinghui-Capabilities': [
      'project-folder-sync',
      if (taskTimes) ...[
        'task-schedule-reminder-v1',
        'guarded-import-undo-v1',
        'profile-nickname-v1',
        'matrix-rules-v1',
      ],
      if (_bindings.containsKey(token)) ...['sync-target-v1', 'final-purge-v1'],
      if (taskTimes) 'task-time-unknown-v1',
      if (taskTimes) _historyCapabilities,
      if (taskTimes) 'navigation-preferences-v1',
    ].join(','),
  };

  static String normalizeServerUrl(String value) {
    var normalized = value.trim();
    if (normalized.isEmpty) {
      throw const SyncApiException('请输入服务器地址');
    }
    final uri = Uri.tryParse(normalized);
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
      throw const SyncApiException('服务器地址格式不正确');
    }
    final local =
        uri.host == 'localhost' ||
        uri.host == '127.0.0.1' ||
        uri.host == '10.0.2.2';
    if (uri.scheme != 'https' && !(uri.scheme == 'http' && local)) {
      throw const SyncApiException('服务器必须使用 HTTPS；本机开发地址除外');
    }
    while (normalized.endsWith('/')) {
      normalized = normalized.substring(0, normalized.length - 1);
    }
    return normalized;
  }

  Future<SyncAuthSession> login({
    required String serverUrl,
    required String email,
    required String password,
    required String deviceId,
    bool register = false,
  }) async {
    final base = normalizeServerUrl(serverUrl);
    final response = await _post(
      Uri.parse('$base/v1/auth/${register ? 'register' : 'login'}'),
      {
        'email': email.trim(),
        'password': password,
        'displayName': email.split('@').first,
        'deviceName': '清辉清单 Flutter',
      },
      deviceId: deviceId,
    );
    final token = response['token'] as String?;
    final workspace = response['workspace'];
    if (token == null || token.isEmpty || workspace is! Map) {
      throw const SyncApiException('服务器返回的登录信息不完整');
    }
    return SyncAuthSession(
      token: token,
      workspaceId: workspace['id'] as String? ?? '',
      revision: workspace['revision'] as int? ?? 0,
      email: email.trim(),
      instanceId: response['instanceId'] as String?,
      userId: response['user'] is Map
          ? response['user']['id'] as String?
          : null,
    );
  }

  Future<SyncPullPage> pull({
    required String serverUrl,
    required String token,
    required String deviceId,
    required int sinceRevision,
  }) async {
    final base = normalizeServerUrl(serverUrl);
    final response = await _post(
      Uri.parse('$base/v1/sync/pull'),
      {
        'sinceRevision': sinceRevision,
        'deviceId': deviceId,
        'limit': QhControlPolicy.syncPullLimit,
      },
      token: token,
      deviceId: deviceId,
    );
    if (!validTaskPullPage(response, sinceRevision)) {
      throw const SyncApiException('同步响应不完整，请检查服务器后重试。');
    }
    final rawChanges = response['changes'] as List;
    return SyncPullPage(
      changes: rawChanges
          .cast<Map>()
          .map((value) => Map<String, dynamic>.from(value))
          .toList(growable: false),
      revision: response['revision'] as int,
      hasMore: response['hasMore'] as bool,
    );
  }

  Future<SyncPushResult> push({
    required String serverUrl,
    required String token,
    required String deviceId,
    required int baseRevision,
    required List<Map<String, Object?>> mutations,
  }) async {
    final base = normalizeServerUrl(serverUrl);
    final payload = {
      'baseRevision': baseRevision,
      'deviceId': deviceId,
      'mutations': mutations
          .map(
            (row) => {
              'mutationId': row['mutation_id'],
              'entityType': row['entity_type'],
              'entityId': row['entity_id'],
              'op': row['operation'],
              'baseVersion': SyncProtocol.wireBaseVersion(row),
              if (row.containsKey('history')) 'history': row['history'],
              'entity': jsonDecode(row['payload'] as String),
            },
          )
          .toList(growable: false),
    };
    // Measure the final escaped JSON envelope, not just the entity column.
    const cap = 4 * 1024 * 1024;
    String? stage;
    if (utf8.encode(jsonEncode(payload)).length > cap) {
      if (mutations.length > 1) {
        throw const SyncApiException('请拆分同步批次', statusCode: 413);
      }
      final row = (payload['mutations'] as List).single as Map;
      final history = row.remove('history');
      if (history is! List ||
          history.isEmpty ||
          utf8.encode(jsonEncode(payload)).length > cap) {
        throw const SyncApiException('任务超过 4 MiB，已保留待同步修改', statusCode: 413);
      }
      final bytes = utf8.encode(jsonEncode(history));
      if (bytes.length > 16 * 1024 * 1024) {
        throw const SyncApiException('历史过大，已保留待同步修改', statusCode: 413);
      }
      stage = sha256.convert(bytes).toString();
      const size = 512 * 1024;
      for (int i = 0; i < bytes.length; i += size) {
        final receipt = await _post(
          Uri.parse('$base/v1/history/stage'),
          {
            'digest': stage,
            'mutationId': row['mutationId'],
            'index': i ~/ size,
            'count': (bytes.length + size - 1) ~/ size,
            'data': base64Encode(
              bytes.sublist(i, (i + size).clamp(0, bytes.length)),
            ),
          },
          token: token,
          deviceId: deviceId,
        );
        if (receipt['accepted'] != true) {
          throw const SyncApiException('历史分片尚未确认，已保留本机修改');
        }
      }
    }
    final response = await _post(
      Uri.parse('$base/v1/sync/push'),
      payload,
      historyStage: stage,
      token: token,
      deviceId: deviceId,
      allowConflict: true,
    );
    if (response['error'] is Map) {
      final error = response['error'] as Map;
      if (error['code'] != 'CONFLICT') {
        throw SyncApiException(
          error['message'] as String? ?? '任务同步失败',
          statusCode: 409,
          code: error['code'] as String?,
        );
      }
      final rawConflicts = response['conflicts'];
      if (rawConflicts is! List || rawConflicts.isEmpty) {
        throw const SyncApiException('冲突回执不完整，请保留待发送队列后重试');
      }
      final expectedByMutation = {
        for (final mutation in mutations)
          mutation['mutation_id'] as String: mutation['entity_id'] as String,
      };
      final conflicts = <Map<String, dynamic>>[];
      for (final rawConflict in rawConflicts) {
        if (rawConflict is! Map) {
          throw const SyncApiException('冲突回执不完整，请保留待发送队列后重试');
        }
        final conflict = Map<String, dynamic>.from(rawConflict);
        final mutationId = conflict['mutationId'];
        final entityId = conflict['entityId'];
        final serverEntity = conflict['serverEntity'];
        if (mutationId is! String ||
            expectedByMutation[mutationId] == null ||
            entityId != expectedByMutation[mutationId] ||
            serverEntity is! Map ||
            serverEntity['id'] != entityId) {
          throw const SyncApiException('冲突回执与待发送队列不匹配，请重试');
        }
        conflicts.add(conflict);
      }
      throw SyncConflictException(
        revision: response['revision'] as int? ?? baseRevision,
        conflicts: conflicts,
      );
    }
    final rawRevision = response['revision'];
    final accepted = _strictStringList(response['accepted']);
    final duplicates = _strictStringList(response['duplicates']);
    if (rawRevision is! num || accepted == null || duplicates == null) {
      throw const SyncApiException('同步回执不完整，请保留待发送队列后重试');
    }
    final expectedIds = {
      for (final mutation in mutations) mutation['mutation_id'] as String,
    };
    final returnedIds = {...accepted, ...duplicates};
    if (accepted.toSet().intersection(duplicates.toSet()).isNotEmpty ||
        returnedIds.length != expectedIds.length ||
        !returnedIds.containsAll(expectedIds)) {
      throw const SyncApiException('同步回执不完整，请保留待发送队列后重试');
    }
    final rawEntities = response['entities'];
    if (rawEntities is! List || rawEntities.length != mutations.length) {
      throw const SyncApiException('同步回执不完整，请保留待发送队列后重试');
    }
    final entities = <Map<String, dynamic>>[];
    for (var index = 0; index < mutations.length; index++) {
      final rawEntity = rawEntities[index];
      if (rawEntity is! Map ||
          rawEntity['id'] != mutations[index]['entity_id'] ||
          rawEntity['version'] is! num ||
          (rawEntity['version'] as num) <= 0) {
        throw const SyncApiException('同步回执顺序不匹配，请保留待发送队列后重试');
      }
      entities.add(Map<String, dynamic>.from(rawEntity));
    }
    return SyncPushResult(
      revision: rawRevision.toInt(),
      accepted: accepted,
      duplicates: duplicates,
      entities: entities,
    );
  }

  Future<SyncPushResult> createProject({
    required String serverUrl,
    required String token,
    required String deviceId,
    required int baseRevision,
    required Map<String, Object?> mutation,
  }) async {
    final base = normalizeServerUrl(serverUrl);
    final response = await _post(
      Uri.parse('$base/v1/projects'),
      mutation,
      token: token,
      deviceId: deviceId,
      allowConflict: true,
    );
    if (response['error'] is Map) {
      if (response['project'] is! Map) {
        throw SyncApiException(
          '服务端拒绝清单修改，请检查同步版本',
          statusCode: 409,
          code: (response['error'] as Map)['code'] as String?,
        );
      }
      throw SyncConflictException(
        revision: response['revision'] as int? ?? baseRevision,
        conflicts: [
          {
            'mutationId': mutation['mutationId'],
            'entityType': 'project',
            'entityId': mutation['id'],
            'serverEntity': response['project'],
          },
        ],
      );
    }
    final mutationId = mutation['mutationId'] as String;
    return SyncPushResult(
      revision: response['revision'] as int? ?? baseRevision,
      accepted: [mutationId],
      duplicates: const [],
      entity: response['project'] is Map
          ? Map<String, dynamic>.from(response['project'] as Map)
          : null,
    );
  }

  Future<SyncPushResult> updateProject({
    required String serverUrl,
    required String token,
    required String deviceId,
    required int baseRevision,
    required Map<String, Object?> mutation,
  }) async {
    final base = normalizeServerUrl(serverUrl);
    final id = mutation['id'] as String? ?? '';
    if (id.isEmpty) {
      throw const SyncApiException('清单 ID 不能为空');
    }
    final response = await _sendJson(
      'PATCH',
      Uri.parse('$base/v1/projects/${Uri.encodeComponent(id)}'),
      mutation,
      token: token,
      deviceId: deviceId,
      allowConflict: true,
    );
    if (response['error'] is Map) {
      if (response['project'] is! Map) {
        throw SyncApiException(
          '服务端拒绝清单修改，请检查同步版本',
          statusCode: 409,
          code: (response['error'] as Map)['code'] as String?,
        );
      }
      throw SyncConflictException(
        revision: response['revision'] as int? ?? baseRevision,
        conflicts: [
          {
            'mutationId': mutation['mutationId'],
            'entityType': 'project',
            'entityId': id,
            'serverEntity': response['project'],
          },
        ],
      );
    }
    final mutationId = mutation['mutationId'] as String;
    return SyncPushResult(
      revision: response['revision'] as int? ?? baseRevision,
      accepted: [mutationId],
      duplicates: const [],
      entity: response['project'] is Map
          ? Map<String, dynamic>.from(response['project'] as Map)
          : null,
    );
  }

  Future<SyncPullPage> pullOrganizer({
    required String serverUrl,
    required String token,
    required String deviceId,
    required int sinceCursor,
  }) async {
    final base = normalizeServerUrl(serverUrl);
    final response = await _get(
      Uri.parse(
        '$base/v1/organizer/changes',
      ).replace(queryParameters: {'since': '$sinceCursor', 'limit': '200'}),
      token: token,
      deviceId: deviceId,
    );
    final rawChanges = response['changes'];
    final rawCursor = response['nextCursor'];
    if (rawChanges is! List ||
        rawCursor is! num ||
        response['hasMore'] is! bool) {
      throw const SyncApiException('组织数据同步响应不完整，请稍后重试');
    }
    return SyncPullPage(
      changes: rawChanges
          .whereType<Map>()
          .map((value) => Map<String, dynamic>.from(value))
          .toList(growable: false),
      revision: rawCursor.toInt(),
      hasMore: response['hasMore'] as bool,
    );
  }

  Future<SyncMetadataSnapshot> fetchMetadata({
    required String serverUrl,
    required String token,
    required String deviceId,
  }) async {
    final base = normalizeServerUrl(serverUrl);
    final response = await _get(
      Uri.parse('$base/v1/metadata'),
      token: token,
      deviceId: deviceId,
    );
    return SyncMetadataSnapshot(
      revision: response['revision'] as int? ?? 0,
      categoryWrites: response['categoryWrites'] == true,
      raw: response,
    );
  }

  /// Personal preferences require the verified account binding on every request.
  Future<Map<String, dynamic>> matrixRequest({
    required String serverUrl,
    required String token,
    required String deviceId,
    Map<String, dynamic>? body,
  }) {
    if (!_bindings.containsKey(token)) {
      throw const SyncApiException('请重新核实同步账号');
    }
    final uri = Uri.parse(
      '${normalizeServerUrl(serverUrl)}/v1/me/matrix-rules',
    );
    return body == null
        ? _get(uri, token: token, deviceId: deviceId)
        : _put(
            uri,
            body,
            token: token,
            deviceId: deviceId,
            allowConflict: true,
          );
  }

  Future<Map<String, dynamic>> syncFilters({
    required String serverUrl,
    required String token,
    required String deviceId,
    required List<Map<String, dynamic>> filters,
  }) async {
    final base = normalizeServerUrl(serverUrl);
    return _post(
      Uri.parse('$base/v1/filters/sync'),
      {'filters': filters},
      token: token,
      deviceId: deviceId,
    );
  }

  Future<SyncPushResult> upsertOrganizer({
    required String serverUrl,
    required String token,
    required String deviceId,
    required String kind,
    required String documentId,
    required int baseVersion,
    required String mutationId,
    required Map<String, dynamic> data,
  }) async {
    final base = normalizeServerUrl(serverUrl);
    final response = await _put(
      Uri.parse(
        '$base/v1/organizer/${Uri.encodeComponent(kind)}/'
        '${Uri.encodeComponent(documentId)}',
      ),
      {
        'mutationId': mutationId,
        'baseVersion': baseVersion,
        'updatedAt': DateTime.now().toUtc().millisecondsSinceEpoch,
        'updatedBy': deviceId,
        // Also handle deletions already queued by previous app versions.
        // Keep their mutation ID and base version intact on retry.
        'data': kind == 'tag' && data.containsKey('id')
            ? (Map<String, dynamic>.of(data)..remove('id'))
            : data,
      },
      token: token,
      deviceId: deviceId,
      allowConflict: true,
    );
    if (response['error'] is Map) {
      final error = response['error'] as Map;
      if (error['code'] != 'CONFLICT') {
        throw SyncApiException(
          error['message'] as String? ?? '组织数据写入失败',
          statusCode: 409,
        );
      }
      throw SyncConflictException(
        revision: response['revision'] as int? ?? 0,
        conflicts: [
          {
            'mutationId': mutationId,
            'entityType': kind,
            'entityId': documentId,
            'serverEntity': response['entity'],
          },
        ],
      );
    }
    return SyncPushResult(
      revision: response['revision'] as int? ?? 0,
      accepted: [mutationId],
      duplicates: const [],
      entity: response['entity'] is Map
          ? Map<String, dynamic>.from(response['entity'] as Map)
          : null,
    );
  }

  Future<void> createExternalCalendar({
    required String serverUrl,
    required String token,
    required String deviceId,
    required String kind,
    required String name,
    required String url,
    String username = '',
    String password = '',
    String color = '#7B6DD8',
  }) async {
    final base = normalizeServerUrl(serverUrl);
    await _post(
      Uri.parse('$base/v1/external-calendars'),
      {
        'kind': kind,
        'name': name.trim(),
        'url': url.trim(),
        'username': username.trim(),
        'password': password,
        'color': color,
        'enabled': true,
      },
      token: token,
      deviceId: deviceId,
    );
  }

  Future<List<ExternalCalendarSubscription>> listExternalCalendars({
    required String serverUrl,
    required String token,
    required String deviceId,
  }) async {
    final base = normalizeServerUrl(serverUrl);
    final response = await _get(
      Uri.parse('$base/v1/external-calendars'),
      token: token,
      deviceId: deviceId,
    );
    return parseExternalSubscriptions(response['subscriptions']);
  }

  Future<void> setExternalCalendarEnabled({
    required String serverUrl,
    required String token,
    required String deviceId,
    required String id,
    required bool enabled,
  }) async {
    final base = normalizeServerUrl(serverUrl);
    await _sendJson(
      'PATCH',
      Uri.parse('$base/v1/external-calendars/$id'),
      {'enabled': enabled},
      token: token,
      deviceId: deviceId,
    );
  }

  /// Refresh the upstream provider before reloading cached events.
  Future<Map<String, dynamic>> fileCalendarRequest(
    String server,
    String token,
    String device, {
    String? id,
    Map<String, dynamic>? data,
  }) {
    final base = normalizeServerUrl(server);
    final path = id == null ? '' : '/${Uri.encodeComponent(id)}';
    return _sendJson(
      data == null ? 'GET' : 'PUT',
      Uri.parse('$base/v1/file-calendars$path'),
      data,
      token: token,
      deviceId: device,
    );
  }

  Future<void> refreshSource(
    String url,
    String token,
    String device,
    String id,
  ) async {
    final base = normalizeServerUrl(url);
    await _post(
      Uri.parse(
        '$base/v1/external-calendars/${Uri.encodeComponent(id)}/refresh',
      ),
      {},
      token: token,
      deviceId: device,
    );
  }

  Future<void> setCalendarVisible(
    String url,
    String token,
    String device,
    String id,
    String child,
    bool enabled,
  ) async {
    final base = normalizeServerUrl(url);
    await _sendJson(
      'PATCH',
      Uri.parse(
        '$base/v1/external-calendars/${Uri.encodeComponent(id)}/calendars/${Uri.encodeComponent(child)}',
      ),
      {'enabled': enabled},
      token: token,
      deviceId: device,
    );
  }

  Future<void> deleteExternalCalendar({
    required String serverUrl,
    required String token,
    required String deviceId,
    required String id,
  }) async {
    final base = normalizeServerUrl(serverUrl);
    await _sendJson(
      'DELETE',
      Uri.parse('$base/v1/external-calendars/$id'),
      null,
      token: token,
      deviceId: deviceId,
    );
  }

  Future<List<ExternalEvent>> fetchExternalEvents({
    required String serverUrl,
    required String token,
    required String deviceId,
    required DateTime from,
    required DateTime to,
  }) async {
    final base = normalizeServerUrl(serverUrl);
    final result = <String, ExternalEvent>{};
    var calls = 0;
    bool legacy = false;
    Future<void> load(DateTime lower, DateTime upper) async {
      if (++calls > 128) throw const SyncApiException('日程过多，请缩小日期范围');
      final span = calendarDayDifference(lower, upper);
      Future<Map<String, dynamic>> request(bool padded) => _get(
        Uri.parse('$base/v1/external-events').replace(
          queryParameters: {
            'from': isoDate(padded ? addCalendarDays(lower, -2) : lower),
            'to': isoDate(padded ? addCalendarDays(upper, 2) : upper),
            'startUtc': dateOnly(lower).toUtc().toIso8601String(),
            'endUtc': addCalendarDays(
              dateOnly(upper),
              1,
            ).toUtc().toIso8601String(),
            'viewerZone': systemTimezoneId(),
          },
        ),
        token: token,
        deviceId: deviceId,
      );
      if (span > 3654) {
        final middle = addCalendarDays(lower, span ~/ 2);
        await load(lower, middle);
        await load(addCalendarDays(middle, 1), upper);
        return;
      }
      var response = await request(legacy);
      if (!legacy &&
          response['instants'] != true &&
          response['truncated'] != true) {
        legacy = true;
        response = await request(true);
      }
      if (response['truncated'] == true ||
          (legacy &&
              response['events'] is List &&
              (response['events'] as List).length >= 5000)) {
        if (span < 1) throw const SyncApiException('单日记录超过上限，已保留上次完整缓存');
        final middle = addCalendarDays(lower, span ~/ 2);
        await load(lower, middle);
        await load(addCalendarDays(middle, 1), upper);
        return;
      }
      for (final e in parseExternalEvents(response['events'])) {
        if (e.endDate.isBefore(from) || e.startDate.isAfter(to)) continue;
        result['${e.subscriptionId}/${e.calendarId}/${e.id}/${e.recurrenceId}'] =
            e;
      }
    }

    await load(from, to);
    return result.values.toList()
      ..sort((a, b) => a.startDate.compareTo(b.startDate));
  }

  /// The habit stream has a separate cursor and capability per consent scope.
  Future<Map<String, dynamic>> navigationRequest({
    required String serverUrl,
    required String token,
    required String deviceId,
    required bool push,
    required Map<String, dynamic> body,
  }) => _post(
    Uri.parse(
      '${normalizeServerUrl(serverUrl)}/v1/navigation/${push ? "push" : "pull"}',
    ),
    body,
    token: token,
    deviceId: deviceId,
    capability: 'navigation-preferences-v1',
  );

  Future<Map<String, dynamic>> habitRequest({
    required String serverUrl,
    required String token,
    required String deviceId,
    required String scope,
    required String action,
    required Map<String, dynamic> body,
  }) {
    final capability = const {
      'core': 'habits-v1',
      'journal': 'habit-journal-v1',
      'preferences': 'habit-preferences-v1',
    }[scope];
    if (capability == null || !['push', 'pull'].contains(action)) {
      throw const SyncApiException('无效的习惯同步请求');
    }
    final base = normalizeServerUrl(serverUrl);
    return _post(
      Uri.parse('$base/v1/habits/$scope/$action'),
      body,
      token: token,
      deviceId: deviceId,
      capability: capability,
      allowConflict: action == 'push',
    );
  }

  Future<Map<String, dynamic>> profileRequest({
    required String serverUrl,
    required String token,
    required String deviceId,
    Map<String, Object?>? change,
  }) => _post(
    Uri.parse(
      '${normalizeServerUrl(serverUrl)}/v1/preferences/profile/${change == null ? "pull" : "push"}',
    ),
    change ?? const {},
    token: token,
    deviceId: deviceId,
    capability: 'profile-nickname-v1',
    allowConflict: change != null,
  );

  Future<Map<String, dynamic>> _post(
    Uri uri,
    Map<String, Object?> body, {
    String? historyStage,
    String? token,
    String? deviceId,
    bool allowConflict = false,
    String? capability,
  }) async {
    try {
      final headers = _headers(
        token,
        deviceId,
        jsonBody: true,
        taskTimes: uri.path.endsWith('/v1/sync/push'),
      );
      if (uri.path.endsWith('/v1/sync/pull')) {
        headers['X-Qinghui-Capabilities'] =
            "${headers['X-Qinghui-Capabilities']},task-repeat-quarantine-v1,task-schedule-reminder-v1";
      }
      if (uri.path.endsWith('/v1/projects')) {
        headers['X-Qinghui-Project-History'] = 'follow';
      }
      if (historyStage != null) {
        headers['X-Qinghui-History-Stage'] = historyStage;
      }
      if (uri.path.contains('/v1/history/')) {
        headers['X-Qinghui-Capabilities'] =
            "${headers['X-Qinghui-Capabilities']},$_historyCapabilities";
      }
      if (capability != null) {
        headers['X-Qinghui-Capabilities'] =
            "${headers['X-Qinghui-Capabilities']},$capability";
      }
      final response = await _client
          .post(uri, headers: headers, body: jsonEncode(body))
          .timeout(const Duration(seconds: 25));
      final decoded = response.body.isEmpty
          ? <String, dynamic>{}
          : Map<String, dynamic>.from(jsonDecode(response.body) as Map);
      if (response.statusCode >= 200 && response.statusCode < 300) {
        return decoded;
      }
      if (allowConflict && response.statusCode == 409) {
        return decoded;
      }
      final error = decoded['error'];
      final message = error is Map
          ? error['message'] as String? ?? '同步请求失败'
          : '服务器返回 ${response.statusCode}';
      throw SyncApiException(
        message,
        statusCode: response.statusCode,
        code: error is Map ? error['code'] as String? : null,
      );
    } on SyncApiException {
      rethrow;
    } on SocketException {
      throw const SyncApiException('无法连接服务器，请检查网络和地址');
    } on FormatException {
      throw const SyncApiException('服务器返回了无法识别的内容');
    } on Exception catch (error) {
      if (error.toString().contains('TimeoutException')) {
        throw const SyncApiException('连接服务器超时');
      }
      throw SyncApiException('同步请求失败：$error');
    }
  }

  Future<Map<String, dynamic>> _put(
    Uri uri,
    Map<String, Object?> body, {
    required String token,
    required String deviceId,
    bool allowConflict = false,
  }) async {
    try {
      final response = await _client
          .put(
            uri,
            headers: _headers(token, deviceId, jsonBody: true),
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 25));
      final decoded = response.body.isEmpty
          ? <String, dynamic>{}
          : Map<String, dynamic>.from(jsonDecode(response.body) as Map);
      if (response.statusCode >= 200 && response.statusCode < 300) {
        return decoded;
      }
      if (allowConflict && response.statusCode == 409) {
        return decoded;
      }
      final error = decoded['error'];
      final message = error is Map
          ? error['message'] as String? ?? '同步请求失败'
          : '服务器返回 ${response.statusCode}';
      throw SyncApiException(
        message,
        statusCode: response.statusCode,
        code: error is Map ? error['code'] as String? : null,
      );
    } on SyncApiException {
      rethrow;
    } on SocketException {
      throw const SyncApiException('无法连接服务器，请检查网络和地址');
    } on FormatException {
      throw const SyncApiException('服务器返回了无法识别的内容');
    } on Exception catch (error) {
      throw SyncApiException('同步请求失败：$error');
    }
  }

  Future<Map<String, dynamic>> _get(
    Uri uri, {
    required String token,
    required String deviceId,
  }) async {
    try {
      final response = await _client
          .get(
            uri,
            headers: _headers(
              token,
              deviceId,
              jsonBody: false,
              taskTimes: uri.path.endsWith('/v1/metadata'),
            ),
          )
          .timeout(const Duration(seconds: 25));
      final decoded = response.body.isEmpty
          ? <String, dynamic>{}
          : Map<String, dynamic>.from(jsonDecode(response.body) as Map);
      if (response.statusCode >= 200 && response.statusCode < 300) {
        return decoded;
      }
      final error = decoded['error'];
      throw SyncApiException(
        error is Map
            ? error['message'] as String? ?? '请求失败'
            : '服务器返回 ${response.statusCode}',
        statusCode: response.statusCode,
        code: error is Map ? error['code'] as String? : null,
      );
    } on SyncApiException {
      rethrow;
    } on SocketException {
      throw const SyncApiException('无法连接服务器，请检查网络和地址');
    } on FormatException {
      throw const SyncApiException('服务器返回了无法识别的内容');
    } on Exception catch (error) {
      throw SyncApiException('读取外部日历失败：$error');
    }
  }

  Future<Map<String, dynamic>> _sendJson(
    String method,
    Uri uri,
    Map<String, Object?>? body, {
    required String token,
    required String deviceId,
    bool allowConflict = false,
  }) async {
    try {
      final request = http.Request(method, uri)
        ..headers.addAll(_headers(token, deviceId, jsonBody: body != null));
      if (uri.path.contains('/v1/projects/')) {
        request.headers['X-Qinghui-Project-History'] = 'follow';
      }
      if (body != null) request.body = jsonEncode(body);
      final streamed = await _client
          .send(request)
          .timeout(const Duration(seconds: 25));
      final response = await http.Response.fromStream(streamed);
      final decoded = response.body.isEmpty
          ? <String, dynamic>{}
          : Map<String, dynamic>.from(jsonDecode(response.body) as Map);
      if (response.statusCode >= 200 && response.statusCode < 300) {
        return decoded;
      }
      if (allowConflict && response.statusCode == 409) {
        return decoded;
      }
      final error = decoded['error'];
      throw SyncApiException(
        error is Map
            ? error['message'] as String? ?? '请求失败'
            : '服务器返回 ${response.statusCode}',
        statusCode: response.statusCode,
        code: error is Map ? error['code'] as String? : null,
      );
    } on SyncApiException {
      rethrow;
    } on SocketException {
      throw const SyncApiException('无法连接服务器，请检查网络和地址');
    } on FormatException {
      throw const SyncApiException('服务器返回了无法识别的内容');
    } on Exception catch (error) {
      throw SyncApiException('更新外部日历失败：$error');
    }
  }

  List<String>? _strictStringList(Object? value) {
    if (value is! List) return null;
    if (value.any((item) => item is! String)) return null;
    return value.cast<String>().toList(growable: false);
  }
}

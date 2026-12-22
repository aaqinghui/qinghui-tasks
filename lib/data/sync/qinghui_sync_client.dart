// HTTP transport for login, pull, push, metadata and organizer sync.
// Validates every ordered response before the repository commits a cursor.
// Base-version-zero creates use the create-only sentinel; conflicts, permanent
// rejections and missing receipts remain distinct typed failures.
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../../domain/services/generated/qh_control_policy.dart';

import '../../domain/models/external_event.dart';
import '../../domain/services/local_date.dart';
import 'sync_pull_validation.dart';
import 'sync_protocol.dart';

export 'sync_protocol.dart';

/// Typed HTTP client for the server sync protocol.
class QinghuiSyncClient {
  QinghuiSyncClient({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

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
              'entity': jsonDecode(row['payload'] as String),
            },
          )
          .toList(growable: false),
    };
    final response = await _post(
      Uri.parse('$base/v1/sync/push'),
      payload,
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
        'data': data,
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
    final values = response['subscriptions'];
    if (values is! List) return const [];
    return [
      for (final value in values.whereType<Map>())
        ExternalCalendarSubscription(
          id: value['id']?.toString() ?? '',
          kind: value['kind'] as String? ?? 'ics',
          name: value['name'] as String? ?? '外部日历',
          color: value['color'] as String? ?? '#7B6DD8',
          enabled: value['enabled'] != false,
        ),
    ].where((item) => item.id.isNotEmpty).toList(growable: false);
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
    final response = await _get(
      Uri.parse(
        '$base/v1/external-events',
      ).replace(queryParameters: {'from': isoDate(from), 'to': isoDate(to)}),
      token: token,
      deviceId: deviceId,
    );
    final values = response['events'];
    if (values is! List) return const [];
    final events = <ExternalEvent>[];
    for (final value in values.whereType<Map>()) {
      final data = Map<String, dynamic>.from(value);
      final start = parseIsoDate(data['startDate'] as String?);
      if (start == null) continue;
      final end = parseIsoDate(data['endDate'] as String?) ?? start;
      events.add(
        ExternalEvent(
          id: data['id'] as String? ?? '',
          subscriptionId: data['subscriptionId'] as String? ?? '',
          calendarId: data['calendarId'] as String? ?? '',
          calendarName:
              data['calendarName'] as String? ??
              data['sourceName'] as String? ??
              '外部日历',
          uid: data['uid'] as String? ?? '',
          recurrenceId: data['recurrenceId'] as String? ?? '',
          title: data['title'] as String? ?? '未命名日程',
          startDate: start,
          endDate: end.isBefore(start) ? start : end,
          startTimeMinutes: _timeMinutes(data['startTime']),
          endTimeMinutes: _timeMinutes(data['endTime']),
          allDay: data['allDay'] != false,
          color: data['calendarColor'] as String? ?? '#7B6DD8',
          location: data['location'] as String? ?? '',
          description: data['description'] as String? ?? '',
          timezone: data['timezone'] as String? ?? '',
          status: data['status'] as String? ?? '',
          url: data['url'] as String? ?? '',
          sourceName: data['sourceName'] as String? ?? '',
          recurring: data['recurring'] == true,
        ),
      );
    }
    return events;
  }

  Future<Map<String, dynamic>> _post(
    Uri uri,
    Map<String, Object?> body, {
    String? token,
    String? deviceId,
    bool allowConflict = false,
  }) async {
    try {
      final headers = <String, String>{
        HttpHeaders.contentTypeHeader: 'application/json',
        HttpHeaders.acceptHeader: 'application/json',
      };
      if (token != null) {
        headers[HttpHeaders.authorizationHeader] = 'Bearer $token';
      }
      if (deviceId != null) headers['X-Device-Id'] = deviceId;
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
            headers: {
              HttpHeaders.contentTypeHeader: 'application/json',
              HttpHeaders.acceptHeader: 'application/json',
              HttpHeaders.authorizationHeader: 'Bearer $token',
              'X-Device-Id': deviceId,
            },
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
            headers: {
              HttpHeaders.acceptHeader: 'application/json',
              HttpHeaders.authorizationHeader: 'Bearer $token',
              'X-Device-Id': deviceId,
            },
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
        ..headers.addAll({
          HttpHeaders.acceptHeader: 'application/json',
          HttpHeaders.authorizationHeader: 'Bearer $token',
          'X-Device-Id': deviceId,
          if (body != null) HttpHeaders.contentTypeHeader: 'application/json',
        });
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

  static int? _timeMinutes(Object? value) {
    if (value is! String || value.isEmpty) return null;
    final parts = value.split(':');
    if (parts.length < 2) return null;
    final hour = int.tryParse(parts[0]);
    final minute = int.tryParse(parts[1]);
    if (hour == null || minute == null) return null;
    return hour * 60 + minute;
  }

  List<String>? _strictStringList(Object? value) {
    if (value is! List) return null;
    if (value.any((item) => item is! String)) return null;
    return value.cast<String>().toList(growable: false);
  }
}

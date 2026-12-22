// Authenticated HTTP bridge used by the embedded agent page.
// Injects the stored API key only for the provider origin that authorized it
// and enforces request/response size and redirect boundaries.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

typedef AgentHttpEventSink = Future<void> Function(Map<String, Object?> event);

class _AgentHttpInputException implements Exception {
  const _AgentHttpInputException(this.message);

  final String message;
}

class AgentHttpBridge {
  AgentHttpBridge({
    required Future<String?> Function() readApiKey,
    required AgentHttpEventSink dispatch,
    int maxRequestBodyBytes = 2 * 1024 * 1024,
    int maxResponseBytes = 16 * 1024 * 1024,
  }) : _readApiKey = readApiKey,
       _dispatch = dispatch,
       _maxRequestBodyBytes = maxRequestBodyBytes,
       _maxResponseBytes = maxResponseBytes;

  static const managedKeyPlaceholder = '__QH_HOST_MANAGED__';

  final Future<String?> Function() _readApiKey;
  final AgentHttpEventSink _dispatch;
  final int _maxRequestBodyBytes;
  final int _maxResponseBytes;
  final Map<String, HttpClientRequest> _requests = {};
  final Map<String, StreamSubscription<List<int>>> _streams = {};
  final Set<String> _cancelled = {};
  final Set<String> _headersSent = {};
  Future<void> _eventChain = Future<void>.value();
  bool _disposed = false;
  String? _fallbackSession;

  String _newSession() {
    final random = Random.secure();
    return 'ses_${base64UrlEncode(List.generate(18, (_) => random.nextInt(256)))}';
  }

  Future<void> start({
    required String requestId,
    required String method,
    required String url,
    required Map<String, dynamic> headers,
    required String body,
    required String api,
    required String authorizedBaseUrl,
  }) async {
    if (_disposed || requestId.isEmpty) return;
    _cancelled.remove(requestId);
    HttpClient? client;
    try {
      final parsed = Uri.tryParse(url);
      if (parsed == null ||
          parsed.host.isEmpty ||
          parsed.userInfo.isNotEmpty ||
          parsed.pathSegments.any(
            (segment) => segment == '.' || segment == '..',
          )) {
        throw const _AgentHttpInputException('模型 API 地址格式不正确');
      }
      final loopback =
          parsed.host == 'localhost' ||
          parsed.host == '127.0.0.1' ||
          parsed.host == '::1';
      if (parsed.scheme != 'https' && !(parsed.scheme == 'http' && loopback)) {
        throw const _AgentHttpInputException('只允许 HTTPS 模型接口');
      }
      if (!_isAuthorizedTarget(parsed, authorizedBaseUrl)) {
        throw const _AgentHttpInputException('模型请求地址不在当前授权端点范围内');
      }
      final requestBytes = utf8.encode(body);
      if (requestBytes.length > _maxRequestBodyBytes) {
        throw const _AgentHttpInputException('模型请求体过大');
      }
      final rawKey = await _readApiKey() ?? '';
      if (rawKey.runes.any((rune) => rune < 0x20 || rune == 0x7f)) {
        throw const _AgentHttpInputException('API Key 格式不正确，请重新填写');
      }
      final apiKey = rawKey.trim();
      if (apiKey.isEmpty) {
        throw StateError('API Key 不可用');
      }
      final outgoing = _headersFor(headers);
      final target = _authenticatedUri(parsed, api: api, apiKey: apiKey);
      outgoing.removeWhere(
        (key, _) => const {
          'authorization',
          'x-api-key',
          'x-goog-api-key',
        }.contains(key.toLowerCase()),
      );
      if (parsed.origin == 'https://opencode.ai' &&
          parsed.path.startsWith('/inference/go/') &&
          !outgoing.keys.any(
            (name) => name.toLowerCase() == 'x-opencode-session',
          )) {
        outgoing['x-opencode-session'] = _fallbackSession ??= _newSession();
      }
      if (api == 'anthropic-messages') {
        outgoing['x-api-key'] = apiKey;
        outgoing.putIfAbsent('anthropic-version', () => '2023-06-01');
      } else if (api == 'google-generative-ai') {
        if (target.queryParameters['key'] != apiKey) {
          outgoing['x-goog-api-key'] = apiKey;
        }
      } else {
        outgoing['Authorization'] = 'Bearer $apiKey';
      }
      outgoing.putIfAbsent(
        'Accept',
        () => 'text/event-stream, application/json',
      );
      if (_cancelled.contains(requestId)) return;

      client = HttpClient()..connectionTimeout = const Duration(seconds: 30);
      final request = await client
          .openUrl(method.trim().isEmpty ? 'GET' : method.trim(), target)
          .timeout(const Duration(seconds: 30));
      if (_disposed || _cancelled.contains(requestId)) {
        request.abort();
        client.close(force: true);
        return;
      }
      request.followRedirects = false;
      request.persistentConnection = false;
      _requests[requestId] = request;
      for (final entry in outgoing.entries) {
        request.headers.set(entry.key, entry.value, preserveHeaderCase: true);
      }
      if (requestBytes.isNotEmpty) request.add(requestBytes);
      final response = await request.close().timeout(
        const Duration(seconds: 120),
      );
      if (_disposed || _cancelled.contains(requestId)) return;
      final reason = switch (response.statusCode) {
        401 || 403 => '认证失败，请检查 API Key 和模型权限',
        404 => '未找到接口或模型，请检查 API 地址、协议和模型 ID',
        429 => '请求受限，请检查额度或稍后重试',
        _ => null,
      };
      if (reason != null) {
        // Provider error bodies can contain credentials or parts of a prompt.
        await _emit({
          'type': 'headers',
          'requestId': requestId,
          'status': response.statusCode,
          'headers': const {'content-type': 'application/json'},
        });
        await _emit({
          'type': 'chunk',
          'requestId': requestId,
          'data': base64Encode(
            utf8.encode(
              jsonEncode({
                'error': {'message': reason},
              }),
            ),
          ),
        });
        await _emit({'type': 'end', 'requestId': requestId});
        return;
      }
      final responseHeaders = <String, String>{};
      response.headers.forEach((name, values) {
        responseHeaders[name.toLowerCase()] = values.join(',');
      });
      await _emit({
        'type': 'headers',
        'requestId': requestId,
        'status': response.statusCode,
        'headers': responseHeaders,
      });
      _headersSent.add(requestId);

      var total = 0;
      final completer = Completer<void>();
      final subscription = response.listen(
        (chunk) {
          if (_disposed || _cancelled.contains(requestId)) return;
          if (completer.isCompleted) return;
          total += chunk.length;
          if (total > _maxResponseBytes) {
            _requests.remove(requestId)?.abort();
            unawaited(_streams.remove(requestId)?.cancel());
            if (!completer.isCompleted) {
              completer.completeError(StateError('模型响应过大'));
            }
            return;
          }
          unawaited(
            _emit({
              'type': 'chunk',
              'requestId': requestId,
              'data': base64Encode(chunk),
            }),
          );
        },
        onError: (Object error) {
          if (!completer.isCompleted) completer.completeError(error);
        },
        onDone: () {
          if (!completer.isCompleted) completer.complete();
        },
        cancelOnError: true,
      );
      _streams[requestId] = subscription;
      await completer.future;
      if (!_disposed && !_cancelled.contains(requestId)) {
        await _emit({'type': 'end', 'requestId': requestId});
      }
    } catch (error) {
      if (!_disposed && !_cancelled.contains(requestId)) {
        final message = friendlyNetworkError(error);
        if (!_headersSent.contains(requestId)) {
          await _emit({
            'type': 'headers',
            'requestId': requestId,
            'status': HttpStatus.badGateway,
            'headers': const {'content-type': 'text/plain; charset=utf-8'},
          });
          _headersSent.add(requestId);
          await _emit({
            'type': 'chunk',
            'requestId': requestId,
            'data': base64Encode(utf8.encode(message)),
          });
          await _emit({'type': 'end', 'requestId': requestId});
        } else {
          await _emit({
            'type': 'error',
            'requestId': requestId,
            'message': message,
          });
        }
      }
    } finally {
      unawaited(_streams.remove(requestId)?.cancel());
      _requests.remove(requestId);
      _cancelled.remove(requestId);
      _headersSent.remove(requestId);
      client?.close(force: true);
    }
  }

  void cancel(String requestId) {
    if (requestId.isEmpty) return;
    _cancelled.add(requestId);
    _headersSent.remove(requestId);
    unawaited(_streams.remove(requestId)?.cancel());
    _requests.remove(requestId)?.abort();
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    for (final requestId in {..._requests.keys, ..._streams.keys}.toList()) {
      cancel(requestId);
    }
  }

  Map<String, String> _headersFor(Map<String, dynamic> raw) {
    final result = <String, String>{};
    for (final entry in raw.entries) {
      final value = entry.value;
      if (entry.key.trim().isEmpty || value is! String || value.isEmpty) {
        continue;
      }
      result[entry.key] = value;
    }
    return result;
  }

  static Uri _authenticatedUri(
    Uri uri, {
    required String api,
    required String apiKey,
  }) {
    if (api != 'google-generative-ai' ||
        uri.queryParameters['key'] != managedKeyPlaceholder) {
      return uri;
    }
    final query = Map<String, String>.from(uri.queryParameters)
      ..['key'] = apiKey;
    return uri.replace(queryParameters: query);
  }

  static bool _isAuthorizedTarget(Uri request, String rawBaseUrl) {
    final base = Uri.tryParse(rawBaseUrl.trim());
    if (base == null ||
        base.host.isEmpty ||
        base.userInfo.isNotEmpty ||
        base.scheme != 'https' &&
            !(base.scheme == 'http' &&
                (base.host == 'localhost' ||
                    base.host == '127.0.0.1' ||
                    base.host == '::1'))) {
      return false;
    }
    if (request.scheme.toLowerCase() != base.scheme.toLowerCase() ||
        request.host.toLowerCase() != base.host.toLowerCase() ||
        request.port != base.port) {
      return false;
    }
    var basePath = base.path;
    while (basePath.endsWith('/') && basePath.length > 1) {
      basePath = basePath.substring(0, basePath.length - 1);
    }
    if (basePath == '/' || basePath.isEmpty) return true;
    final requestPath = request.path;
    return requestPath == basePath || requestPath.startsWith('$basePath/');
  }

  Future<void> _emit(Map<String, Object?> event) {
    _eventChain = _eventChain
        .then((_) async {
          if (!_disposed) await _dispatch(event);
        })
        .catchError((Object _) {});
    return _eventChain;
  }

  static String friendlyNetworkError(Object error) {
    if (error is _AgentHttpInputException) {
      return error.message;
    }
    if (error is FormatException) {
      return '模型请求格式不正确，请检查模型配置后重试';
    }
    if (error is StateError && error.message.toString().contains('API Key')) {
      return 'API Key 不可用，请在助手设置中更新';
    }
    if (error is StateError && error.message.toString().contains('模型响应过大')) {
      return '模型响应过大';
    }
    if (error is TimeoutException) {
      return '网络请求超时，请稍后重试';
    }
    if (error is SocketException) {
      return '网络不可用，请检查连接后重试';
    }
    if (error is HandshakeException) {
      return 'TLS 连接失败，请检查模型地址和证书';
    }
    if (error is HttpException) {
      return '模型服务连接失败，请检查网络后重试';
    }
    return '模型请求失败，请稍后重试';
  }
}

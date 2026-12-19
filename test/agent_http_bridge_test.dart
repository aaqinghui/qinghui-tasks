import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/application/agent_http_bridge.dart';

void main() {
  test(
    'streams SSE and replaces page-supplied auth with the host key',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);
      String? authorization;
      String? customHeader;
      String? requestBody;
      server.listen((request) async {
        authorization = request.headers.value(HttpHeaders.authorizationHeader);
        customHeader = request.headers.value('x-custom');
        requestBody = await utf8.decoder.bind(request).join();
        request.response.statusCode = HttpStatus.ok;
        request.response.headers.contentType = ContentType(
          'text',
          'event-stream',
        );
        request.response.add(utf8.encode('data: first\n\n'));
        await request.response.flush();
        request.response.add(utf8.encode('data: [DONE]\n\n'));
        await request.response.close();
      });

      final events = <Map<String, Object?>>[];
      final bridge = AgentHttpBridge(
        readApiKey: () async => 'sk-host-secret',
        dispatch: (event) async => events.add(event),
      );
      addTearDown(bridge.dispose);
      await bridge.start(
        requestId: 'request-1',
        method: 'POST',
        url: 'http://127.0.0.1:${server.port}/v1/chat',
        headers: const {
          'authorization': 'Bearer attacker-supplied',
          'Content-Type': 'application/json',
          'X-Custom': 'kept',
        },
        body: '{"stream":true}',
        api: 'openai-completions',
        authorizedBaseUrl: 'http://127.0.0.1:${server.port}/v1',
      );

      expect(authorization, 'Bearer sk-host-secret');
      expect(customHeader, 'kept');
      expect(requestBody, '{"stream":true}');
      expect(events.first['type'], 'headers');
      expect(events.first['status'], 200);
      expect(events.last['type'], 'end');
      final chunks = events
          .where((event) => event['type'] == 'chunk')
          .map((event) => base64Decode(event['data']! as String))
          .fold<List<int>>([], (all, chunk) => all..addAll(chunk));
      expect(utf8.decode(chunks), 'data: first\n\ndata: [DONE]\n\n');
      expect(jsonEncode(events), isNot(contains('sk-host-secret')));
    },
  );

  test(
    'replaces the managed Gemini query key without exposing it to JS',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);
      String? queryKey;
      String? headerKey;
      server.listen((request) async {
        queryKey = request.uri.queryParameters['key'];
        headerKey = request.headers.value('x-goog-api-key');
        request.response.headers.contentType = ContentType.json;
        request.response.write('{"models":[]}');
        await request.response.close();
      });

      final events = <Map<String, Object?>>[];
      final bridge = AgentHttpBridge(
        readApiKey: () async => 'google-secret',
        dispatch: (event) async => events.add(event),
      );
      addTearDown(bridge.dispose);
      await bridge.start(
        requestId: 'request-google',
        method: 'GET',
        url:
            'http://127.0.0.1:${server.port}/v1beta/models'
            '?key=${AgentHttpBridge.managedKeyPlaceholder}',
        headers: const {},
        body: '',
        api: 'google-generative-ai',
        authorizedBaseUrl: 'http://127.0.0.1:${server.port}/v1beta',
      );

      expect(queryKey, 'google-secret');
      expect(headerKey, isNull);
      expect(events.first['status'], 200);
      expect(events.last['type'], 'end');
      expect(jsonEncode(events), isNot(contains('google-secret')));
    },
  );

  test('returns an actionable error when the key is unavailable', () async {
    final events = <Map<String, Object?>>[];
    final bridge = AgentHttpBridge(
      readApiKey: () async => null,
      dispatch: (event) async => events.add(event),
    );
    addTearDown(bridge.dispose);
    await bridge.start(
      requestId: 'missing-key',
      method: 'POST',
      url: 'https://models.example.com/v1/chat',
      headers: const {},
      body: '{}',
      api: 'openai-completions',
      authorizedBaseUrl: 'https://models.example.com/v1',
    );

    expect(events.map((event) => event['type']), ['headers', 'chunk', 'end']);
    expect(events.first['status'], 502);
    final message = utf8.decode(base64Decode(events[1]['data']! as String));
    expect(message, 'API Key 不可用，请在助手设置中更新');
  });

  test('turns an oversized response into a terminating error event', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(server.close);
    server.listen((request) async {
      request.response.statusCode = HttpStatus.ok;
      request.response.add(List<int>.filled(64, 97));
      await request.response.close();
    });

    final events = <Map<String, Object?>>[];
    final bridge = AgentHttpBridge(
      readApiKey: () async => 'secret',
      dispatch: (event) async => events.add(event),
      maxResponseBytes: 8,
    );
    addTearDown(bridge.dispose);
    await bridge.start(
      requestId: 'oversized',
      method: 'GET',
      url: 'http://127.0.0.1:${server.port}/stream',
      headers: const {},
      body: '',
      api: 'openai-completions',
      authorizedBaseUrl: 'http://127.0.0.1:${server.port}/stream',
    );

    expect(events.first['type'], 'headers');
    expect(events.last['type'], 'error');
    expect(events.last['message'], '模型响应过大');
  });

  test('never echoes URI credentials in network errors', () {
    final error = HttpException(
      'connection closed',
      uri: Uri.parse('https://models.example.com/v1?key=super-secret-key'),
    );
    final message = AgentHttpBridge.friendlyNetworkError(error);
    expect(message, '模型服务连接失败，请检查网络后重试');
    expect(message, isNot(contains('super-secret-key')));
  });

  test('sanitizes invalid API keys and raw header format errors', () async {
    final events = <Map<String, Object?>>[];
    final bridge = AgentHttpBridge(
      readApiKey: () async => 'sk-secret\nleak',
      dispatch: (event) async => events.add(event),
    );
    addTearDown(bridge.dispose);
    await bridge.start(
      requestId: 'invalid-key',
      method: 'POST',
      url: 'https://models.example.com/v1/chat',
      headers: const {'authorization': 'Bearer attacker'},
      body: '{}',
      api: 'openai-completions',
      authorizedBaseUrl: 'https://models.example.com/v1',
    );

    expect(events.map((event) => event['type']), ['headers', 'chunk', 'end']);
    expect(events.first['status'], 502);
    final message = utf8.decode(base64Decode(events[1]['data']! as String));
    expect(message, 'API Key 格式不正确，请重新填写');
    expect(jsonEncode(events), isNot(contains('sk-secret')));
    expect(jsonEncode(events), isNot(contains('leak')));

    final rawFormatError = AgentHttpBridge.friendlyNetworkError(
      const FormatException('Invalid header value "Bearer sk-secret\\nleak"'),
    );
    expect(rawFormatError, '模型请求格式不正确，请检查模型配置后重试');
    expect(rawFormatError, isNot(contains('sk-secret')));
  });

  test('rejects a request outside the authorized provider endpoint', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(server.close);
    var requests = 0;
    server.listen((request) async {
      requests++;
      request.response.statusCode = HttpStatus.ok;
      await request.response.close();
    });
    final events = <Map<String, Object?>>[];
    final bridge = AgentHttpBridge(
      readApiKey: () async => 'sk-host-secret',
      dispatch: (event) async => events.add(event),
    );
    addTearDown(bridge.dispose);

    await bridge.start(
      requestId: 'outside',
      method: 'POST',
      url: 'http://127.0.0.1:${server.port}/other/chat',
      headers: const {},
      body: '{}',
      api: 'openai-completions',
      authorizedBaseUrl: 'http://127.0.0.1:${server.port}/v1',
    );
    await bridge.start(
      requestId: 'wrong-host',
      method: 'POST',
      url: 'http://localhost:${server.port}/v1/chat',
      headers: const {},
      body: '{}',
      api: 'openai-completions',
      authorizedBaseUrl: 'http://127.0.0.1:${server.port}/v1',
    );

    expect(requests, 0);
    expect(
      events.any(
        (event) =>
            event['type'] == 'chunk' &&
            utf8
                .decode(base64Decode(event['data']! as String))
                .contains('授权端点'),
      ),
      isTrue,
    );
    expect(jsonEncode(events), isNot(contains('sk-host-secret')));
  });
}

// Hidden WebView bridge that hosts the Pi runtime and its prompt shims.
// Tools are gated by argument/scope binding; HTTP credentials are injected only
// for authorized provider origins and never exposed to page scripts.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../application/agent_http_bridge.dart';
import '../application/agent_runtime_transport.dart';
import '../application/agent_tool_gate.dart';
import '../domain/models/agent.dart';
import 'agent_connectivity.dart';

class WebViewAgentRuntime implements AgentRuntimeTransport {
  WebViewAgentRuntime({
    required this.invokeTool,
    required this.onEvent,
    required Future<String?> Function() readApiKey,
    AgentConnectivityProbe connectivityProbe = const AgentConnectivityProbe(),
    AgentApprovalScope Function()? readApprovalScope,
  }) : _readApiKey = readApiKey,
       _readApprovalScope = readApprovalScope,
       _connectivityProbe = connectivityProbe {
    _interfaceReady = _initialize();
    _httpBridge = AgentHttpBridge(readApiKey: _readApiKey, dispatch: _dispatch);
  }

  static const _baseUrl = 'https://appassets.androidplatform.net/assets/agent/';

  final AgentToolInvoker invokeTool;
  final AgentEventCallback onEvent;
  final Future<String?> Function() _readApiKey;
  final AgentConnectivityProbe _connectivityProbe;
  final AgentApprovalScope Function()? _readApprovalScope;
  final WebViewController controller = WebViewController();
  final AgentToolGate _toolGate = AgentToolGate();
  late final Future<void> _interfaceReady;
  late final AgentHttpBridge _httpBridge;
  Map<String, dynamic> _config = const {};
  String _activeRequestId = '';
  final Set<String> _pendingApprovalIds = {};
  final Map<String, Map<String, dynamic>> _pendingApprovalEvents = {};
  bool _online = true;
  bool? _lastReportedOnline;
  String _onlineBaseUrl = '';
  DateTime _onlineCheckedAt = DateTime.fromMillisecondsSinceEpoch(0);
  int _connectivityGeneration = 0;
  Timer? _offlineRetryTimer;
  bool _loaded = false;
  bool _disposed = false;

  Future<void> _initialize() async {
    await controller.setJavaScriptMode(JavaScriptMode.unrestricted);
    await controller.setOnJavaScriptTextInputDialog(_handlePrompt);
    await controller.setNavigationDelegate(
      NavigationDelegate(
        onNavigationRequest: (request) {
          if (request.url == 'about:blank' ||
              request.url.startsWith(_baseUrl)) {
            return NavigationDecision.navigate;
          }
          return NavigationDecision.prevent;
        },
        onWebResourceError: (error) {
          if (error.isForMainFrame == true) {
            onEvent({
              'type': 'error',
              'error': '助手运行时加载失败：${error.description}',
            });
          }
        },
      ),
    );
  }

  @override
  Future<void> configure(Map<String, dynamic> config) async {
    if (_disposed) return;
    final previousBaseUrl = _config['baseUrl'] as String? ?? '';
    _config = Map<String, dynamic>.from(config);
    final baseUrl = _config['baseUrl'] as String? ?? '';
    await _interfaceReady;
    await WidgetsBinding.instance.endOfFrame;
    final configJson = jsonEncode(_config).replaceAll('<', r'\u003c');
    if (_loaded) {
      await controller.runJavaScript(
        'globalThis.__QH_AGENT_CONFIG__ = $configJson;',
      );
      unawaited(_checkOnline(force: previousBaseUrl != baseUrl || !_online));
      return;
    }
    final source = await rootBundle.loadString('assets/agent/index.html');
    final shim =
        '''
<script>
(function () {
  const call = (payload) => prompt('QH:' + JSON.stringify(payload)) || '';
  globalThis.QhHost = {
    callTool: (name, argsJson, operationId) => call({
      op: 'callTool', name, arguments: JSON.parse(argsJson), operationId
    }),
    approveOperation: (operationId) => call({ op: 'approveOperation', operationId }),
    getConfig: () => call({ op: 'config' }),
    getOnline: () => call({ op: 'online' }),
    startHttp: (requestId, method, url, headersJson, body) => call({
      op: 'startHttp', requestId, method, url,
      headers: JSON.parse(headersJson), body
    }),
    cancelHttp: (requestId) => call({ op: 'cancelHttp', requestId }),
    postMessage: (json) => call({ op: 'postMessage', json })
  };
  globalThis.__QH_AGENT_CONFIG__ = $configJson;
})();
</script>
''';
    final html = source.replaceFirst('<head>', '<head>$shim');
    await controller.loadHtmlString(html, baseUrl: _baseUrl);
    if (!await _waitForRuntime()) {
      throw StateError('助手运行时加载超时');
    }
    _loaded = true;
    unawaited(_checkOnline(force: true));
  }

  @override
  Future<void> sendPrompt(String text, String requestId) async {
    if (_disposed) return;
    _activeRequestId = requestId;
    _toolGate.clear();
    _pendingApprovalIds.clear();
    _pendingApprovalEvents.clear();
    await _interfaceReady;
    await controller.runJavaScript(
      'window.QhAgent && window.QhAgent.send('
      '${jsonEncode(text)}, ${jsonEncode(requestId)})',
    );
  }

  @override
  Future<void> stop() async {
    if (_disposed) return;
    _pendingApprovalIds.clear();
    _pendingApprovalEvents.clear();
    await _interfaceReady;
    await controller.runJavaScript('window.QhAgent && window.QhAgent.stop()');
  }

  @override
  Future<void> newConversation() async {
    if (_disposed) return;
    _activeRequestId = '';
    _toolGate.clear();
    _pendingApprovalIds.clear();
    _pendingApprovalEvents.clear();
    await _interfaceReady;
    await controller.runJavaScript(
      'window.QhAgent && window.QhAgent.newConversation()',
    );
  }

  @override
  Future<void> requestHistory() async {
    if (_disposed) return;
    await _interfaceReady;
    await controller.runJavaScript(
      'window.QhAgent && window.QhAgent.history()',
    );
  }

  @override
  Future<void> requestModels() async {
    if (_disposed) return;
    await _interfaceReady;
    await controller.runJavaScript('window.QhAgent && window.QhAgent.models()');
  }

  @override
  Future<void> openConversation(String id) async {
    if (_disposed || id.isEmpty) return;
    _activeRequestId = '';
    _toolGate.clear();
    _pendingApprovalIds.clear();
    _pendingApprovalEvents.clear();
    await _interfaceReady;
    await controller.runJavaScript(
      'window.QhAgent && window.QhAgent.openConversation(${jsonEncode(id)})',
    );
  }

  @override
  Future<void> renameConversation(String id, String title) async {
    if (_disposed || id.isEmpty || title.trim().isEmpty) return;
    await _interfaceReady;
    await controller.runJavaScript(
      'window.QhAgent && window.QhAgent.renameConversation('
      '${jsonEncode(id)}, ${jsonEncode(title.trim())})',
    );
  }

  @override
  Future<void> deleteConversation(String id) async {
    if (_disposed || id.isEmpty) return;
    _activeRequestId = '';
    _toolGate.clear();
    _pendingApprovalIds.clear();
    _pendingApprovalEvents.clear();
    await _interfaceReady;
    await controller.runJavaScript(
      'window.QhAgent && window.QhAgent.deleteConversation(${jsonEncode(id)})',
    );
  }

  @override
  Future<void> approve(String operationId, bool allow) async {
    if (_disposed || operationId.isEmpty) return;
    if (!_pendingApprovalIds.remove(operationId)) return;
    final pending = _pendingApprovalEvents.remove(operationId);
    if (allow && pending != null) {
      final name = pending['name'] as String? ?? '';
      final rawArguments = pending['arguments'];
      final arguments = rawArguments is Map
          ? Map<String, dynamic>.from(rawArguments)
          : <String, dynamic>{};
      final scope = _readApprovalScope?.call() ?? const AgentApprovalScope();
      _toolGate.approve(
        operationId,
        name: name,
        arguments: arguments,
        scope: scope,
      );
    } else {
      _toolGate.revoke(operationId);
    }
    await _interfaceReady;
    try {
      await controller.runJavaScript(
        'window.QhAgent && window.QhAgent.approve('
        '${jsonEncode(operationId)}, ${allow ? 'true' : 'false'})',
      );
    } catch (_) {
      _toolGate.revoke(operationId);
      onEvent({'type': 'error', 'error': '无法提交审批结果，请返回助手重试'});
    }
  }

  @override
  Future<void> clearBrowserData() async {
    if (_disposed) return;
    await _interfaceReady;
    await controller.clearLocalStorage();
    await controller.clearCache();
  }

  Future<bool> _waitForRuntime() async {
    for (var attempt = 0; attempt < 160; attempt++) {
      if (_disposed) return false;
      try {
        final ready = await controller.runJavaScriptReturningResult(
          'Boolean(window.QhAgent && window.QhAgent.send)',
        );
        if (ready == true || ready.toString() == 'true') return true;
      } catch (_) {
        // The page may still be attaching to its platform view.
      }
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    return false;
  }

  Future<String> _handlePrompt(JavaScriptTextInputDialogRequest request) async {
    if (_disposed || !request.message.startsWith('QH:')) return '';
    final Object? decoded;
    try {
      decoded = jsonDecode(request.message.substring(3));
    } on FormatException {
      return '';
    }
    if (decoded is! Map) return '';
    final payload = Map<String, dynamic>.from(decoded);
    final operation = payload['op'] as String? ?? '';
    switch (operation) {
      case 'callTool':
        return jsonEncode(
          _callTool(
            payload['name'] as String? ?? '',
            payload['arguments'] is Map
                ? Map<String, dynamic>.from(payload['arguments'] as Map)
                : <String, dynamic>{},
            payload['operationId'] as String? ?? '',
          ),
        );
      case 'approveOperation':
        // The runtime emits agentApprovalResolved before calling approveOperation.
        // Approval is therefore granted once by the user decision in approve().
        return '';
      case 'config':
        return jsonEncode(_config);
      case 'online':
        return await _checkOnline(force: !_online) ? '1' : '0';
      case 'startHttp':
        unawaited(_startHttp(payload));
        return '';
      case 'cancelHttp':
        _httpBridge.cancel(payload['requestId'] as String? ?? '');
        return '';
      case 'postMessage':
        final raw = payload['json'];
        if (raw is String) {
          _handleEvent(raw);
        }
        return '';
      default:
        return '';
    }
  }

  Map<String, dynamic> _callTool(
    String name,
    Map<String, dynamic> arguments,
    String operationId,
  ) {
    final scope = _readApprovalScope?.call() ?? const AgentApprovalScope();
    final enabled = _config['enabledTools'];
    return _toolGate.call(
      enabledTools: enabled is List
          ? enabled.whereType<String>().toSet()
          : AgentToolCatalog.names,
      name: name,
      arguments: arguments,
      operationId: operationId,
      invoke: () => invokeTool(name, arguments, operationId),
      scope: scope,
    );
  }

  void _handleEvent(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return;
      final event = Map<String, dynamic>.from(decoded);
      final type = event['type'] as String? ?? '';
      if (type == 'agentRun') {
        final phase = event['phase'] as String? ?? '';
        final requestId = event['requestId'] as String? ?? '';
        if (phase == 'submitted' &&
            requestId.isNotEmpty &&
            _activeRequestId.isEmpty) {
          _activeRequestId = requestId;
        }
        if (const {'settled', 'stopped', 'failed'}.contains(phase)) {
          if (requestId.isEmpty || requestId == _activeRequestId) {
            _toolGate.clear();
            _pendingApprovalIds.clear();
            _pendingApprovalEvents.clear();
            if (requestId.isNotEmpty) _activeRequestId = '';
          }
        }
      } else if (type == 'agentApproval') {
        final operationId = event['operationId'] as String? ?? '';
        if (operationId.isNotEmpty) {
          _pendingApprovalIds.add(operationId);
          _pendingApprovalEvents[operationId] = event;
        }
      } else if (type == 'agentApprovalResolved') {
        final operationId = event['operationId'] as String? ?? '';
        _pendingApprovalIds.remove(operationId);
        _pendingApprovalEvents.remove(operationId);
      }
      onEvent(event);
    } on FormatException {
      // A malformed runtime event must not break the host or expose raw content.
    }
  }

  Future<bool> _checkOnline({bool force = false}) async {
    final baseUrl = (_config['baseUrl'] as String? ?? '').trim();
    if (baseUrl.isEmpty) {
      _connectivityGeneration++;
      _onlineBaseUrl = '';
      _onlineCheckedAt = DateTime.now();
      _setOnline(true);
      return true;
    }
    final now = DateTime.now();
    if (!force &&
        baseUrl == _onlineBaseUrl &&
        now.difference(_onlineCheckedAt) < const Duration(seconds: 10)) {
      return _online;
    }
    final generation = ++_connectivityGeneration;
    final online = await _connectivityProbe.isReachable(baseUrl);
    if (_disposed) return online;
    if (generation != _connectivityGeneration) return _online;
    _onlineBaseUrl = baseUrl;
    _onlineCheckedAt = now;
    _setOnline(online);
    return online;
  }

  void _setOnline(bool online) {
    if (_disposed) return;
    _online = online;
    if (_lastReportedOnline != online) {
      _lastReportedOnline = online;
      onEvent({'type': 'agentConnectivity', 'online': online});
    }
    if (online) {
      _offlineRetryTimer?.cancel();
      _offlineRetryTimer = null;
    } else {
      _offlineRetryTimer ??= Timer.periodic(const Duration(seconds: 5), (_) {
        if (!_disposed) unawaited(_checkOnline(force: true));
      });
    }
  }

  Future<void> _startHttp(Map<String, dynamic> payload) async {
    final requestId = payload['requestId'] as String? ?? '';
    await _httpBridge.start(
      requestId: requestId,
      method: (payload['method'] as String? ?? 'GET').toUpperCase(),
      url: payload['url'] as String? ?? '',
      headers: payload['headers'] is Map
          ? Map<String, dynamic>.from(payload['headers'] as Map)
          : const <String, dynamic>{},
      body: payload['body'] is String ? payload['body'] as String : '',
      api: _config['api'] as String? ?? 'openai-completions',
      authorizedBaseUrl: _config['baseUrl'] as String? ?? '',
    );
  }

  Future<void> _dispatch(Map<String, Object?> event) async {
    if (_disposed) return;
    final raw = jsonEncode(event);
    try {
      await controller.runJavaScript(
        'window.QhHostHttp && window.QhHostHttp.dispatch(${jsonEncode(raw)})',
      );
    } catch (_) {
      // The page may have been disposed while a response was in flight.
    }
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _connectivityGeneration++;
    _offlineRetryTimer?.cancel();
    _offlineRetryTimer = null;
    _httpBridge.dispose();
    _toolGate.clear();
    _pendingApprovalIds.clear();
    _pendingApprovalEvents.clear();
  }
}

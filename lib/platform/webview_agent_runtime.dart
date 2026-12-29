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

class WebViewAgentRuntime implements AgentRuntimeTransport {
  WebViewAgentRuntime({
    required this.invokeTool,
    required this.onEvent,
    required Future<String?> Function() readApiKey,
    this.matrixReceipt,
    AgentApprovalScope Function()? readApprovalScope,
  }) : _readApiKey = readApiKey,
       _readApprovalScope = readApprovalScope {
    _interfaceReady = _initialize();
    _httpBridge = AgentHttpBridge(readApiKey: _readApiKey, dispatch: _dispatch);
  }

  final Map<String, dynamic>? Function(String, Map<String, dynamic>)?
  matrixReceipt;
  static const _baseUrl = 'https://appassets.androidplatform.net/assets/agent/';

  final AgentToolInvoker invokeTool;
  final AgentEventCallback onEvent;
  final Future<String?> Function() _readApiKey;
  final AgentApprovalScope Function()? _readApprovalScope;
  final WebViewController controller = WebViewController();
  final AgentToolGate _toolGate = AgentToolGate();
  late final Future<void> _interfaceReady;
  late final AgentHttpBridge _httpBridge;
  Map<String, dynamic> _config = const {};
  String _activeRequestId = '';
  final Set<String> _pendingApprovalIds = {};
  final Map<String, Map<String, dynamic>> _pendingApprovalEvents = {};
  bool _loaded = false;
  bool _disposed = false;

  Future<void> _initialize() async {
    await controller.setJavaScriptMode(JavaScriptMode.unrestricted);
    await controller.setOnJavaScriptTextInputDialog(_handlePrompt);
    // Only tool calls need synchronous replies. Streaming events and HTTP
    // requests must not block the page behind a modal JS prompt.
    await controller.addJavaScriptChannel(
      'QhEvents',
      onMessageReceived: (message) {
        if (_disposed) return;
        _handleEvent(message.message);
      },
    );
    await controller.addJavaScriptChannel(
      'QhNetwork',
      onMessageReceived: (message) {
        if (_disposed) return;
        try {
          final payload = jsonDecode(message.message);
          if (payload is! Map<String, dynamic> ||
              payload['requestId'] is! String) {
            return;
          }
          if (payload['op'] == 'cancelHttp') {
            _httpBridge.cancel(payload['requestId'] as String);
          } else if (payload['op'] == 'startHttp' &&
              payload['url'] is String &&
              payload['method'] is String) {
            unawaited(_startHttp(payload));
          }
        } on FormatException {
          // Never echo request bodies or headers.
        }
      },
    );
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
    _config = Map<String, dynamic>.from(config);
    await _interfaceReady;
    await WidgetsBinding.instance.endOfFrame;
    final configJson = jsonEncode(_config).replaceAll('<', r'\u003c');
    if (_loaded) {
      await controller.runJavaScript(
        'globalThis.__QH_AGENT_CONFIG__ = $configJson;',
      );
      return;
    }
    final source = await rootBundle.loadString('assets/agent/index.html');
    final shim =
        '''
<script>
(function () {
  const call = (payload) => prompt('QH:' + JSON.stringify(payload)) || '';
  const network = payload => QhNetwork.postMessage(JSON.stringify(payload));
  globalThis.QhHost = {
    callTool: (name, argsJson, operationId) => call({
      op: 'callTool', name, arguments: JSON.parse(argsJson), operationId
    }),
    approveOperation: (operationId) => call({ op: 'approveOperation', operationId }),
    getConfig: () => call({ op: 'config' }),
    getOnline: () => navigator.onLine === false ? '0' : '1',
    startHttp: (requestId, method, url, headersJson, body) => network({
      op: 'startHttp', requestId, method, url,
      headers: JSON.parse(headersJson), body
    }),
    cancelHttp: (requestId) => network({ op: 'cancelHttp', requestId }),
    postMessage: (json) => QhEvents.postMessage(json)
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
  }

  @override
  Future<void> sendPrompt(String text, String requestId) =>
      sendBoundPrompt(text, requestId, null);

  /// Check the runtime selection again after awaiting WebView readiness.
  Future<void> sendBoundPrompt(
    String text,
    String requestId,
    String? expectedId,
  ) async {
    if (_disposed) return;
    _activeRequestId = requestId;
    _toolGate.clear();
    _pendingApprovalIds.clear();
    _pendingApprovalEvents.clear();
    await _interfaceReady;
    final accepted = await controller.runJavaScriptReturningResult(
      '(() => { if (!window.QhAgent?.send) return false; '
      'if (${jsonEncode(expectedId)} !== null && window.QhAgent.currentId?.() !== ${jsonEncode(expectedId)}) return false; '
      'window.QhAgent.send(${jsonEncode(text)}, ${jsonEncode(requestId)}); '
      'return true; })()',
    );
    if (accepted.toString() != 'true') {
      _loaded = false;
      throw StateError('助手运行时已断开');
    }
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
    final names = enabled is List
        ? enabled.whereType<String>().toSet()
        : AgentToolCatalog.names;
    if (name.startsWith('matrix_') &&
        AgentToolCatalog.isWrite(name) &&
        AgentToolCatalog.permitted(name, names)) {
      try {
        final old = matrixReceipt?.call(name, arguments);
        if (old != null) {
          _toolGate.revoke(operationId);
          return {'ok': true, 'data': old};
        }
      } on Exception {
        return {'ok': false, 'code': 'STALE_PREVIEW', 'message': '请重新核对矩阵方案'};
      }
    }
    return _toolGate.call(
      enabledTools: names,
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
    _httpBridge.dispose();
    _toolGate.clear();
    _pendingApprovalIds.clear();
    _pendingApprovalEvents.clear();
  }
}

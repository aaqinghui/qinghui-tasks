import 'dart:io';

class AgentConnectivityProbe {
  const AgentConnectivityProbe({
    this.timeout = const Duration(milliseconds: 1200),
  });

  final Duration timeout;

  Future<bool> isReachable(String rawUrl) async {
    final uri = Uri.tryParse(rawUrl.trim());
    if (uri == null || uri.host.isEmpty) return false;
    final scheme = uri.scheme.toLowerCase();
    if (scheme != 'http' && scheme != 'https') return false;
    final port = uri.hasPort ? uri.port : (scheme == 'https' ? 443 : 80);
    Socket? socket;
    try {
      socket = await Socket.connect(uri.host, port, timeout: timeout);
      return true;
    } catch (_) {
      return false;
    } finally {
      socket?.destroy();
    }
  }
}

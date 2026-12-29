// Persists the sync login session in the platform secure credential channel.
// Tokens are never written to SharedPreferences, logs, or backups.
import 'dart:convert';

import '../platform/agent_credentials.dart';

class SyncStoredSession {
  const SyncStoredSession({
    required this.token,
    required this.workspaceId,
    required this.serverUrl,
    required this.email,
    this.source,
  });

  final String token;
  final String workspaceId;
  final String serverUrl;
  final String email;
  final String? source;
}

class SyncSessionStore {
  SyncSessionStore(this._credentials, {String key = 'sync.session.v1'})
    : _key = key;

  final String _key;
  final AgentCredentialStore _credentials;

  Future<SyncStoredSession?> read() async {
    try {
      final raw = await _credentials.read(_key);
      if (raw == null || raw.trim().isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final token = decoded['token'];
      final workspaceId = decoded['workspaceId'];
      final serverUrl = decoded['serverUrl'];
      final email = decoded['email'];
      if (token is! String ||
          token.isEmpty ||
          workspaceId is! String ||
          workspaceId.isEmpty ||
          serverUrl is! String ||
          serverUrl.isEmpty) {
        return null;
      }
      return SyncStoredSession(
        token: token,
        workspaceId: workspaceId,
        serverUrl: serverUrl,
        email: email is String ? email : '',
        source: decoded['source'] as String?,
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> write({
    required String token,
    required String workspaceId,
    required String serverUrl,
    required String email,
    String? source,
  }) {
    return _credentials.write(
      _key,
      jsonEncode({
        'token': token,
        'workspaceId': workspaceId,
        'serverUrl': serverUrl,
        'email': email,
        'source': ?source,
      }),
    );
  }

  Future<void> delete({String? onlyToken}) async {
    try {
      if (onlyToken != null) {
        final stored = await read();
        if (stored != null && stored.token != onlyToken) return;
      }
      await _credentials.delete(_key);
    } catch (_) {
      // Sign-out still clears memory; a later login overwrites stale data.
    }
  }
}

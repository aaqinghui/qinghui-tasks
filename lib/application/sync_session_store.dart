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
  });

  final String token;
  final String workspaceId;
  final String serverUrl;
  final String email;
}

class SyncSessionStore {
  SyncSessionStore(this._credentials);

  static const _key = 'sync.session.v1';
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
  }) {
    return _credentials.write(
      _key,
      jsonEncode({
        'token': token,
        'workspaceId': workspaceId,
        'serverUrl': serverUrl,
        'email': email,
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

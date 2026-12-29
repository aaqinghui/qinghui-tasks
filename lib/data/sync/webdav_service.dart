// A DAV credential belongs to its full user and root, including proxy path.
// The shared engine handles all business snapshots, leases and recovery.
// No S3 bucket path, signing secret or legacy object is sent over this adapter.
import 'package:http/http.dart' as http;
import '../../platform/agent_credentials.dart';
import '../repositories/task_repository.dart';
import 'file_sync_service.dart';
import 'webdav_config.dart';
import 'webdav_wire.dart';
import 's3_wire.dart';

class WebDavService extends FileSyncService<WebDavConfig> {
  WebDavService(
    TaskRepository repo,
    AgentCredentialStore store, {
    http.Client Function()? connect,
  }) : _connect = connect,
       super(
         repo,
         store,
         'webdav.profile.v1',
         WebDavConfig.fromJson,
         (c, a, s) =>
             WebDavWire(c, s, client: connect?.call(), ledger: repo.ledger),
       );
  final http.Client Function()? _connect;
  @override
  WebDavWire recoveryReader(WebDavConfig c, String secret) => WebDavWire(
    c,
    secret,
    client: _connect?.call(),
    ledger: repo.ledger,
    recovery: true,
  );

  /// Create only the approved missing user path, never the device folders.
  Future<bool> createDirectory(
    WebDavConfig c,
    String password,
    int first, {
    required bool reuseSaved,
    required bool Function() current,
  }) => exclusiveDraft(() async {
    final (_, secret) = credentials(
      c,
      c.username,
      password,
      reuseSaved: reuseSaved,
    );
    final before = ledger.lease;
    final client = WebDavWire(
      c,
      secret,
      client: _connect?.call(),
      ledger: ledger,
    );
    try {
      client.setGuard(() {
        if (!current() || ledger.lease != before) {
          throw const S3Error('同步位置已变化，请重新测试');
        }
      });
      return await client.createUserDirectory(first);
    } finally {
      client.close();
    }
  });

  @override
  (String, String) credentials(
    WebDavConfig c,
    String access,
    String secret, {
    bool reuseSaved = true,
  }) {
    if (access != c.username) throw const S3Error('请检查 WebDAV 用户名');
    if (reuseSaved &&
        secret.isEmpty &&
        c.storageSource == config?.storageSource &&
        c.provider == config?.provider &&
        access == profile['access']) {
      secret = profile['secret'];
    }
    if (secret.isEmpty) throw const S3Error('请输入 WebDAV 密码或应用密码');
    return (access, secret);
  }
}

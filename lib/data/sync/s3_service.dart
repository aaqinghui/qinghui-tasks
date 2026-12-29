// S3-specific credential validation and legacy addressing. The shared engine
// owns snapshot encoding, preview, scoped authorization and restart recovery.
// No WebDAV request enters the S3 signer.
import '../../platform/agent_credentials.dart';
import '../repositories/task_repository.dart';
import 'file_sync_service.dart';
import 's3_wire.dart';
import 's3_versioned_store.dart';
export 'file_sync_service.dart';

typedef S3Factory = S3Objects Function(S3Config, String, String);

class S3Service extends FileSyncService<S3Config> {
  S3Service(
    TaskRepository repo,
    AgentCredentialStore store, {
    S3Factory? factory,
    super.historyReadBudget,
  }) : super(repo, store, 's3.profile.v1', S3Config.fromJson, (c, a, s) {
         final wire = factory?.call(c, a, s) ?? S3Wire(c, a, s);
         return wire is S3Wire ? VersionedS3Store(wire, repo.ledger) : wire;
       });

  @override
  (String, String) credentials(
    S3Config c,
    String access,
    String secret, {
    bool reuseSaved = true,
  }) {
    access = access.trim();
    secret = secret.trim();
    // A provider preset may resolve to the same host as a custom endpoint.
    // A bucket or object-key change also needs a new credential decision.
    if (reuseSaved &&
        c.provider == config?.provider &&
        c.storageSource == config?.storageSource) {
      if (access.isEmpty) access = profile['access'];
      if (secret.isEmpty && access == profile['access']) {
        secret = profile['secret'];
      }
    }
    if (access.isEmpty ||
        secret.isEmpty ||
        access.contains(RegExp(r'[\s,/]')) ||
        secret.contains(RegExp(r'\s'))) {
      throw const S3Error('请完整填写 Access Key ID 和 Secret Access Key');
    }
    return (access, secret);
  }
}

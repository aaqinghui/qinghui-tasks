// Cross-target HTTP preflight. Read a complete server projection into an
// isolated database, with no writes to the real cursors or business data.
// Only an explicitly confirmed revision can rebase unsent file edits.
import 'dart:convert';
import '../database/qh_database.dart';
import '../database/sync_ledger.dart';
import '../repositories/task_repository.dart';
import 'qinghui_sync_client.dart';
import 's3_codec.dart';
import 's3_wire.dart';
import 'habit_exchange.dart';

typedef ChooseHttpTarget = Future<bool> Function(HttpSwitchPlan plan);

String businessDigest(Json p) {
  // HTTP encodes creation instants in whole seconds. SQLite retains the
  // original milliseconds on update. Keep those bytes in both payloads but
  // compare their common precision to avoid a conflict on every round trip.
  final data = {...p}..remove('updatedAt');
  if (data['createdAt'] case final int ms) data['createdAt'] = ms ~/ 1000;
  return s3Hash(canonical(data));
}

String businessKey(KeyId key) => jsonEncode([key.$1, key.$2]);

/// Only confirmed, conflict-free rounds may advance the common ancestor.
void rememberHttp(TaskRepository repo, String source) {
  final rows = snapshotRows(repo);
  final versions = repo.entityVersions();
  repo.ledger.put(
    source,
    'httpBase',
    jsonEncode({
      for (final e in rows.entries)
        businessKey(e.key): [businessDigest(e.value), versions[e.key] ?? 0],
    }),
  );
}

class HttpSwitchPlan {
  HttpSwitchPlan._(
    this.local,
    this.remote,
    this.versions,
    this.summary,
    this.revision,
    this.previous,
    this.source,
    this.pending,
    this.replay,
  );
  final bool replay;
  String habitSummary = '';
  final Payloads local, remote;
  final Map<KeyId, int> versions;
  final String summary, source;
  final int revision, pending;
  final SyncLease previous;
  final outbound = <KeyId>{}, inbound = <KeyId>{}, conflicts = <KeyId>{};
  final decisions = <KeyId, bool>{};
  int get deletions =>
      outbound.where((k) => _deleted(local[k])).length +
      inbound.where((k) => _deleted(remote[k])).length;
  static bool _deleted(Json? p) =>
      p?['deleted'] == true ||
      p?['deletedAt'] != null ||
      p?['purgedAt'] != null;

  static Future<HttpSwitchPlan> read(
    TaskRepository repo,
    QinghuiSyncClient client, {
    required String source,
    required String url,
    required String token,
    required String device,
    required HttpIdentity identity,
  }) async {
    final ledger = repo.ledger;
    final previous = ledger.lease, revision = ledger.revision;
    ledger.checkSwitch('http', source);
    final local = snapshotRows(repo);
    final scratch = QhDatabase.inMemory();
    try {
      final shadow = TaskRepository(scratch);
      final meta = await client.fetchMetadata(
        serverUrl: url,
        token: token,
        deviceId: device,
      );
      if (meta.revision != identity.revision) {
        throw const SyncScopeException('服务器内容已变化，请重新核对');
      }
      shadow.applyRemoteMetadata(meta.raw);
      for (final organizer in [false, true]) {
        var cursor = 0;
        for (var index = 0; ; index++) {
          if (index >= 100 || ledger.lease != previous) {
            throw const SyncScopeException('无法取得完整的服务器快照');
          }
          final page = organizer
              ? await client.pullOrganizer(
                  serverUrl: url,
                  token: token,
                  deviceId: device,
                  sinceCursor: cursor,
                )
              : await client.pull(
                  serverUrl: url,
                  token: token,
                  deviceId: device,
                  sinceRevision: cursor,
                );
          if (page.hasMore && page.revision <= cursor) {
            throw const SyncScopeException('同步游标没有前进');
          }
          if (organizer) {
            shadow.applyRemoteOrganizerPage(page.changes, page.revision);
          } else {
            shadow.applyRemotePage(
              page.changes,
              page.revision,
              folderSyncEnabled: meta.supportsFolders,
            );
          }
          cursor = page.revision;
          if (!page.hasMore) break;
        }
      }
      final after = await client.identify(
        serverUrl: url,
        token: token,
        deviceId: device,
      );
      if (after != identity ||
          ledger.revision != revision ||
          previous != ledger.lease) {
        throw const SyncScopeException('本机或服务器已变化，请重新核对');
      }
      final remote = snapshotRows(shadow);
      final versions = shadow.entityVersions();
      final habits = await HabitComparison.read(
        repo.habits,
        'http',
        source,
        previous,
        (stream, comparison) => comparison.readHttp(
          stream,
          meta.capabilities,
          (action, body) => client.habitRequest(
            serverUrl: url,
            token: token,
            deviceId: device,
            scope: stream.scope,
            action: action,
            body: body,
          ),
        ),
      );
      if (ledger.revision != revision || ledger.lease != previous) {
        throw const SyncScopeException('习惯已变化，请重新比较');
      }
      final signature = s3Hash(
        canonical([
          source,
          identity.revision,
          habits.digest,
          revision,
          for (final entry in remote.entries)
            [
              businessKey(entry.key),
              businessDigest(entry.value),
              versions[entry.key],
            ],
        ]),
      );
      final plan = HttpSwitchPlan._(
        local,
        remote,
        versions,
        signature,
        revision,
        previous,
        source,
        ledger.pending,
        ledger.hasUnverified,
      );
      plan.habitSummary = habits.message;
      final Json base = jsonDecode(ledger.get(source, 'httpBase') ?? '{}');
      for (final key in {...local.keys, ...remote.keys}) {
        final l = local[key], r = remote[key];
        if (l == null) {
          plan.inbound.add(key);
          continue;
        }
        if (r == null) {
          if (base.containsKey(businessKey(key))) {
            throw const SyncScopeException('原服务器记录缺失，已停止切换');
          }
          if (!_deleted(l)) plan.outbound.add(key);
          continue;
        }
        final a = businessDigest(l), b = businessDigest(r);
        if (a == b) continue;
        final old = base[businessKey(key)];
        if (old == null &&
            l['updatedAt'] == 0 &&
            (key == ('project', 'inbox') ||
                key.$1 == 'category' &&
                    {'work', 'life', 'study'}.contains(key.$2))) {
          plan.inbound.add(key);
        } else if (old != null && a == old[0]) {
          plan.inbound.add(key);
        } else if (old != null && b == old[0] && versions[key] == old[1]) {
          plan.outbound.add(key);
        } else {
          plan.conflicts.add(key);
        }
      }
      return plan;
    } finally {
      scratch.close();
    }
  }

  void apply(TaskRepository repo) {
    if (repo.ledger.hasUnverified) throw const SyncScopeException('请先核对原服务器请求');
    for (final k in conflicts) {
      final send = decisions[k];
      if (send == null) throw const SyncScopeException('请先处理切换冲突');
      if (send && remote[k]?['purgedAt'] != null ||
          !send && local[k]?['purgedAt'] != null) {
        throw const SyncScopeException('彻底清除的任务不能按原 ID 恢复');
      }
      (send ? outbound : inbound).add(k);
    }
    repo.rebaseHttp(
      local: local,
      remote: remote,
      versions: versions,
      outbound: outbound,
      inbound: inbound,
    );
  }
}

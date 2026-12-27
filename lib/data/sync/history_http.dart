// History has an independent cursor: redactions and late text may arrive even
// if no tasks changed. An opt-in text stream must start at its own watermark.
// Check session ownership after every await before committing local changes.
part of 'qinghui_sync_client.dart';

const _historyCapabilities =
    'project-folder-sync,task-history-v1,task-history-text-v1,task-history-series-v1';

/// No tokens, device IDs or emails participate in the consent key.
String historyHttpTarget(String server, String workspace) =>
    jsonEncode([QinghuiSyncClient.normalizeServerUrl(server), workspace]);

String _deliveryId(String kind, Map<String, dynamic> item) => switch (kind) {
  'events' => 'event:${item['eventId']}',
  'texts' => 'text:${item['id']}',
  _ => 'clear:${item['kind']}:${item['target']}',
};

/// The task mutation carries its facts. This stream also catches up old servers
/// after an upgrade, missing metadata, standalone purges and consent changes.
extension HistoryHttp on QinghuiSyncClient {
  Future<void> exchangeHistory(
    TaskRepository repo, {
    required String serverUrl,
    required String token,
    required String deviceId,
    required String target,
    required bool allowText,
    required void Function() checkSession,
  }) async {
    final base = QinghuiSyncClient.normalizeServerUrl(serverUrl);
    final text = allowText && repo.historyTextAllowed(target);
    repo.cleanHistory();
    var epoch = repo.historyEpoch;
    var expiry = repo.nextHistoryExpiry;
    void check() {
      checkSession();
      if (epoch != repo.historyEpoch ||
          (expiry != null && repo.historyNow >= expiry!) ||
          text != (allowText && repo.historyTextAllowed(target))) {
        throw const SyncApiException('历史文字授权已变化，请重新同步');
      }
    }

    Future<Map<String, dynamic>> post(
      String path,
      Map<String, Object?> body,
    ) async {
      check();
      final result = await _post(
        Uri.parse('$base/v1/history/$path'),
        body,
        token: token,
        deviceId: deviceId,
      );
      check();
      return result;
    }

    var seriesBaselines = false;
    Future<void> pull() async {
      var cursor = repo.historyCursor(target, text);
      for (var page = 0; page < 10000; page++) {
        final response = await post('pull', {
          'since': cursor,
          'includeText': text,
        });
        seriesBaselines = response['seriesBaselines'] == true;
        final next = response['cursor'], more = response['hasMore'];
        if (next is! int ||
            more is! bool ||
            next < cursor ||
            more && next == cursor) {
          throw const SyncApiException('历史同步游标无效');
        }
        final data = HistoryBundle.parse({
          for (final key in ['version', 'events', 'texts', 'redactions'])
            key: response[key],
        });
        if (!text && data.texts.isNotEmpty) {
          throw const SyncApiException('收到未授权历史原文');
        }
        final policy = response['effectiveRetention'];
        final versions = response['confirmedVersions'];
        if (policy != null && policy is! Map<String, dynamic> ||
            versions != null && versions is! Map<String, dynamic>) {
          throw const SyncApiException('历史版本绑定无效');
        }
        final confirmed = <String, int>{};
        if (versions is Map) {
          for (final e in data.events) {
            final v = versions[e['eventId']];
            if (v != null) {
              if (v is! int || v <= 0) {
                throw const SyncApiException('服务端历史版本无效');
              }
              confirmed[e['eventId'] as String] = v;
            }
          }
        }
        if (!data.isEmpty || next != cursor || policy != null || !more) {
          repo.commitHistoryPage(
            target,
            text,
            next,
            data,
            [
              for (final e in data.events) _deliveryId('events', e),
              for (final t in data.texts) _deliveryId('texts', t),
              for (final r in data.redactions) _deliveryId('redactions', r),
            ],
            more: more,
            effectiveRetention: policy as Map<String, dynamic>?,
            confirmedVersions: confirmed,
          );
          epoch = repo.historyEpoch;
          expiry = repo.nextHistoryExpiry;
        }
        cursor = next;
        if (!more) return;
      }
      throw const SyncApiException('历史记录分页超过上限');
    }

    await pull();
    check();
    var changed = false;
    Future<void> send(String key, Iterable<Map<String, dynamic>> data) async {
      final batch = <Map<String, dynamic>>[];
      var bytes = 0;
      Future<void> flush() async {
        if (batch.isEmpty) return;
        final response = await post('push', {key: batch});
        if (response['accepted'] != batch.length) {
          throw const SyncApiException('历史记录回执不完整');
        }
        repo.acknowledgeHistory(target, batch.map((r) => _deliveryId(key, r)));
        changed = true;
        batch.clear();
        bytes = 0;
      }

      for (final row in data) {
        check();
        // Older history servers reject unknown event kinds atomically.
        // Leave compatibility proofs unacknowledged for a later upgrade.
        if (!seriesBaselines && row['kind'] == 'seriesBaseline') continue;
        final n = utf8.encode(jsonEncode(row)).length;
        if (n > 3 * 1024 * 1024) {
          throw const SyncApiException('单份历史文字超过传输限制，已保留本机版本');
        }
        if (bytes + n > 3 * 1024 * 1024 || batch.length >= 100) await flush();
        batch.add(row);
        bytes += n + 1;
      }
      await flush();
    }

    for (final kind in ['redactions', 'events', if (text) 'texts']) {
      await send(kind, repo.pendingHistory(target, kind));
    }
    if (changed) await pull();
  }
}

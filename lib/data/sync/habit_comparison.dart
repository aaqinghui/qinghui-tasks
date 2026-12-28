// A target comparison reads only consented domains. Its ticket is tied to
// the previous active lease; no outgoing payload or remote data is installed.
// The confirmation sheet receives counts, never note text or credentials.
part of 'habit_exchange.dart';

class HabitComparison {
  final List<String> _lines = [];
  final List<String> _proof = [];
  String get message => _lines.isEmpty ? '' : '\n\n${_lines.join('\n')}';
  String get digest => s3Hash(jsonEncode(_proof));
  static const labels = {
    'core': '习惯和打卡',
    'journal': '习惯日志',
    'preferences': '习惯偏好',
  };

  static Future<HabitComparison> read(
    HabitRepository repo,
    String channel,
    String source,
    SyncLease previous,
    Future<void> Function(HabitExchange stream, HabitComparison preview) load, {
    bool samePrincipal = true,
  }) async {
    final result = HabitComparison();
    final to = (
      dataset: previous.dataset,
      channel: channel,
      source: source,
      epoch: previous.epoch,
    );
    final count = repo.db
        .select('SELECT COUNT(*) AS n FROM habits')
        .single['n'];
    if (!samePrincipal || !HabitExchange.enabled(repo, source, 'core')) {
      if (count != 0) result._lines.add('本机 $count 个习惯。此位置未授权习惯同步，确认切换不会上传。');
      result._proof.add('no-grant:$count');
      return result;
    }
    for (final scope in labels.keys) {
      final stream = HabitExchange(repo, to, scope, previewFrom: previous);
      if (stream.epoch.isEmpty) continue;
      stream.guard();
      result._proof.add('${stream.scope}:${stream.epoch}');
      if (scope == 'journal' && previous.source != source) {
        // Return to a previously authorized destination still needs fresh consent
        // before journals accumulated elsewhere are read or sent.
        result._lines.add('习惯日志将在切换后暂停，需重新确认授权。');
        continue;
      }
      await load(stream, result);
      stream.guard();
    }
    return result;
  }

  void include(HabitExchange s, List<HabitJson> remote, Object evidence) {
    final ids = {for (final g in remote) g['groupId'] as String};
    final local =
        (remote.isEmpty && s._needsSeed ? s._currentCut() : s.outgoing())
            .where((g) => !ids.contains(g['groupId']))
            .toList();
    final incoming = ids
        .where(
          (id) => s.repo.db.select(
            'SELECT 1 FROM habit_operations WHERE id=? AND scope=?',
            [id, s.scope],
          ).isEmpty,
        )
        .length;
    _lines.add('${labels[s.scope]} · 待发送 ${local.length} 组，待接收 $incoming 组');
    _proof.add(s3Hash(jsonEncode([local, remote, evidence])));
  }

  Future<void> readHttp(
    HabitExchange s,
    Set<String> capabilities,
    HabitCall call,
  ) async {
    if (!capabilities.contains(habitCapabilities[s.scope])) {
      _lines.add('${labels[s.scope]} · 服务器暂不支持');
      _proof.add('unsupported');
      return;
    }
    int cursor = 0;
    int? upper;
    final groups = <HabitJson>[];
    while (true) {
      s.guard();
      final res = await call('pull', {
        'cursor': cursor,
        'limit': 200,
        'upperRevision': ?upper,
      });
      s.guard();
      upper ??= res['upperRevision'] as int;
      requireHabit(
        upper == res['upperRevision'] && cursor <= upper,
        '习惯预览范围已变化',
      );
      for (final g in res['groups'] as List) {
        requireHabit(g['revision'] == ++cursor, '习惯预览缺页');
        groups.add(g);
      }
      requireHabit(
        res['nextCursor'] == cursor &&
            cursor <= upper &&
            res['hasMore'] == (cursor < upper),
        '习惯预览游标无效',
      );
      if (cursor == upper) break;
      requireHabit((res['groups'] as List).isNotEmpty, '习惯预览为空页');
    }
    include(s, groups, upper);
  }
}

// Operation groups are immutable. The before images are causal dependencies:
// a single conflicting member holds back the whole group and its descendants.
// No credential, local grant, command callback or target cursor is portable.
import 'dart:convert';
import 'package:collection/collection.dart';
import 'package:uuid/uuid.dart';
import '../repositories/habit_repository.dart';
import '../database/sync_ledger.dart';
import '../../domain/models/habit.dart';
import 'qinghui_sync_client.dart';
import '../../domain/services/local_date.dart';
import 's3_wire.dart' show s3Hash;
part 'habit_decisions.dart';
part 'habit_baseline.dart';
part 'habit_comparison.dart';

const _same = DeepCollectionEquality();
const habitCapabilities = {
  'core': 'habits-v1',
  'journal': 'habit-journal-v1',
  'preferences': 'habit-preferences-v1',
};

/// Only already admitted, explicitly enabled target/scope pairs can transfer.
class HabitExchange {
  HabitExchange(this.repo, this.ticket, this.scope, {this.previewFrom})
    : epoch = _epoch(repo, ticket.source, scope);
  final HabitRepository repo;
  final SyncLease ticket;
  final SyncLease? previewFrom;
  final String scope;
  final String epoch;
  String get target => ticket.source;
  static String _epoch(HabitRepository r, String target, String scope) =>
      r.ledger.get(target, 'habitGrant:$scope') ?? '';
  static bool enabled(HabitRepository r, String target, String scope) =>
      _epoch(r, target, scope).isNotEmpty;
  static void authorize(
    HabitRepository r,
    String target,
    String scope,
    bool yes,
  ) {
    requireHabit(
      target.isNotEmpty && habitCapabilities.containsKey(scope),
      '请先选择同步位置',
    );
    final ledger = r.ledger;
    r.database.transaction(() {
      final old = _epoch(r, target, scope);
      if (scope == 'journal' && old.isNotEmpty) {
        r.db.execute('DELETE FROM habit_note_grants WHERE target=?', [old]);
      }
      ledger.put(target, 'habitGrant:$scope', yes ? const Uuid().v4() : null);
      if (!yes && scope == 'core') {
        for (final section in ['journal', 'preferences']) {
          authorize(r, target, section, false);
        }
      }
    });
  }

  static void rotateCredentials(HabitRepository repo, String target) {
    if (target.isEmpty) return;
    repo.ledger.put(target, 'navigation:grant', null);
    authorize(repo, target, 'core', false);
    repo.ledger.put(target, 'habitCredentialEpoch', const Uuid().v4());
  }

  void guard() {
    if (previewFrom != null) {
      if (repo.ledger.lease != previewFrom) {
        throw const SyncScopeException('同步位置已变化');
      }
    } else {
      repo.ledger.guard(ticket);
    }
    if (epoch.isEmpty ||
        _epoch(repo, target, scope) != epoch ||
        !enabled(repo, target, 'core')) {
      throw const SyncScopeException('习惯同步授权已变化');
    }
  }

  String? get(String key) =>
      repo.db.select(
            'SELECT value FROM habit_sync_state WHERE target=? AND scope=? AND name=?',
            [target, scope, key],
          ).firstOrNull?['value']
          as String?;
  void put(String key, String? value) {
    if (previewFrom != null) throw const SyncScopeException('比较期间不可写入');
    if (value == null) {
      repo.db.execute(
        'DELETE FROM habit_sync_state WHERE target=? AND scope=? AND name=?',
        [target, scope, key],
      );
      return;
    }
    repo.db.execute('INSERT OR REPLACE INTO habit_sync_state VALUES(?,?,?,?)', [
      target,
      scope,
      key,
      value,
    ]);
  }

  List<String> pendingImports() => repo.db
      .select(
        'SELECT DISTINCT batch FROM habit_note_scope WHERE batch NOT IN (SELECT batch FROM habit_note_grants WHERE target=?)',
        [epoch],
      )
      .map((r) => r['batch'] as String)
      .toList();
  void grantImport(String batch) {
    guard();
    requireHabit(
      scope == 'journal' && pendingImports().contains(batch),
      '导入批次无效',
    );
    repo.db.execute('INSERT OR IGNORE INTO habit_note_grants VALUES(?,?)', [
      epoch,
      batch,
    ]);
  }

  bool _allowed(HabitFact f) {
    if (f.type != 'note') return true;
    final row = repo.db.select(
      'SELECT batch FROM habit_note_scope WHERE id=?',
      [f.id],
    ).firstOrNull;
    return row == null ||
        repo.db.select(
          'SELECT 1 FROM habit_note_grants WHERE target=? AND batch=?',
          [epoch, row['batch']],
        ).isNotEmpty;
  }

  List<HabitJson> get conflicts => repo.db
      .select(
        'SELECT candidate FROM habit_conflicts WHERE target=? AND scope=? ORDER BY rowid',
        [target, scope],
      )
      .map((r) => jsonDecode(r['candidate'] as String) as HabitJson)
      .toList();
  Set<String> get _held => {for (final g in conflicts) ...inspect(g).keys};
  Iterable<HabitFact> _after(HabitJson g) =>
      (g['changes'] as List).map((c) => HabitFact.read(c['after']));
  bool acknowledged(String id) => get('ack:$id') != null;

  // Journal payloads are a projection of the current row, never a replay of
  // private edits. Version references, including those from another replica,
  // allow an older slot to arrive after its successor without carrying text.
  Map<String, Set<String>> _journalLineage() {
    final byDay = <String, Set<String>>{};
    for (final row in repo.db.select(
      "SELECT changes,request FROM habit_operations WHERE scope='journal' ORDER BY seq",
    )) {
      final request = row['request'] as String;
      for (final body in [
        jsonDecode(row['changes'] as String),
        if (request.startsWith('{')) jsonDecode(request)['changes'],
      ]) {
        for (final change in body as List) {
          final after = change['after'];
          final refs = byDay.putIfAbsent(after['id'], () => <String>{});
          refs.add(after['stamp']);
          if (change['before'] != null) refs.add(change['before']['stamp']);
          if (change['parents'] != null) {
            refs.addAll((change['parents'] as List).cast<String>());
          }
        }
      }
    }
    return byDay;
  }

  List<HabitJson> _journal(bool all) {
    final held = _held;
    final versions = _journalLineage();
    final result = <HabitJson>[];
    for (final f in repo.rows('note')) {
      if (!_allowed(f) ||
          held.contains(f.key) ||
          !all && acknowledged(f.stamp)) {
        continue;
      }
      final parents = versions[f.id] ?? <String>{};
      parents.remove(f.stamp);
      result.add({
        'groupId': f.stamp,
        'changes': [
          {
            'before': null,
            'after': f.json(),
            if (parents.isNotEmpty) 'parents': parents.toList()..sort(),
          },
        ],
      });
    }
    return result;
  }

  /// Imported journals are filtered here, before serialization or hashing.
  List<HabitJson> outgoing({bool all = false}) {
    guard();
    if (scope == 'journal') return _journal(all);
    final held = _held;
    final list = _seeds(all);
    for (final row in repo.db.select(
      'SELECT id,changes,origin,request FROM habit_operations WHERE scope=? AND seq>? ORDER BY seq',
      [scope, _seedCut],
    )) {
      final id = row['id'] as String;
      if ((!all && acknowledged(id)) || get('discard:$id') != null) continue;
      final group = _wireGroup(row);
      final facts = _after(group).toList();
      final origin = row['origin'] as String;
      if (scope == 'preferences' &&
          facts.any((f) => f.id == 'tabPosition') &&
          origin.isNotEmpty &&
          origin != target &&
          origin != 'decision:$target') {
        continue;
      }
      // Already published ancestors must stay in a self-contained snapshot.
      if (facts.any(
        (f) => !_allowed(f) || held.contains(f.key) && !acknowledged(id),
      )) {
        held.addAll(facts.map((f) => f.key));
        continue;
      }
      list.add(group);
    }
    return list;
  }

  void _hold(HabitJson group) {
    repo.db.execute(
      'INSERT INTO habit_conflicts VALUES(?,?,?,?) ON CONFLICT(target,scope,id) DO UPDATE SET candidate=excluded.candidate',
      [target, scope, group['groupId'], jsonEncode(group)],
    );
  }

  HabitFact? _combine(HabitFact? current, HabitFact? before, HabitFact next) {
    if (current == null) return before == null ? next : null;
    if (current.owner != next.owner || current.day != next.day) return null;
    if (next.type != 'day') {
      // A reorder includes anchors whose value can remain identical within
      // a millisecond. Comparing values alone would split a pending group.
      if (before != null &&
          before.stamp != current.stamp &&
          !acknowledged(current.stamp) &&
          !_same.equals(current.value, next.value)) {
        final saved = repo.db.select(
          'SELECT changes FROM habit_operations WHERE id=? AND seq>?',
          [current.stamp, _seedCut],
        ).firstOrNull;
        if (saved != null &&
            (jsonDecode(saved['changes'] as String) as List).length > 1) {
          return null;
        }
      }
      if (_same.equals(current.value, next.value) ||
          _same.equals(current.value, before?.value)) {
        return next;
      }
      return null;
    }
    final a = current.value, b = next.value;
    final checks = <String, dynamic>{...a['checks'] as HabitJson};
    for (final e in (b['checks'] as HabitJson).entries) {
      if (checks.containsKey(e.key) && !_same.equals(checks[e.key], e.value)) {
        return null;
      }
      checks[e.key] = e.value;
    }
    final removed = <String>{
      ...(a['removedCheckIds'] as List).cast<String>(),
      ...(b['removedCheckIds'] as List).cast<String>(),
    };
    final skip = b['skipState'] == (before?.value['skipState'] ?? 'open')
        ? a['skipState']
        : b['skipState'];
    if (skip == 'skipped' && checks.keys.any((k) => !removed.contains(k))) {
      return null;
    }
    return next.withValues({
      'skipState': skip,
      'checks': checks,
      'removedCheckIds': removed.toList()..sort(),
    });
  }

  /// Apply accepted operations as one cut. The source does not get an echo.
  int receive(List<HabitJson> groups, {bool http = false}) {
    guard();
    return repo.database.transaction(() {
      final lineage = scope == 'journal'
          ? _journalLineage()
          : <String, Set<String>>{};
      final held = _held;
      int count = 0;
      for (final input in groups) {
        final g = Map<String, dynamic>.of(input)..remove('revision');
        final id = g['groupId'] as String;
        final changes = g['changes'] as List;
        requireHabit(
          id.isNotEmpty &&
              id.length <= 80 &&
              changes.isNotEmpty &&
              g.length == 2,
          '习惯操作组不完整',
        );
        if (get('seed:$id') != null ||
            repo.db.select('SELECT 1 FROM habit_operations WHERE id=?', [
              id,
            ]).isNotEmpty) {
          put('ack:$id', '1');
          continue;
        }
        if (get('discard:$id') != null) continue;
        final output = <HabitFact>[];
        final keys = <String>{};
        bool blocked = false;
        for (final c in changes) {
          final next = HabitFact.read(c['after']);
          final before = c['before'] == null
              ? null
              : HabitFact.read(c['before']);
          requireHabit(
            c is HabitJson &&
                (c.length == 2 ||
                    scope == 'journal' &&
                        c.length == 3 &&
                        c['parents'] is List) &&
                c.containsKey('before') &&
                next.stamp == id &&
                scope == next.scope &&
                (before == null ||
                    before.key == next.key &&
                        before.owner == next.owner &&
                        before.day == next.day) &&
                keys.add(next.key),
            '习惯操作组成员异常',
          );
          if (held.contains(next.key) || !_allowed(next)) {
            blocked = true;
            continue;
          }
          final now = repo.find(next.type, next.id);
          if (scope == 'journal') {
            final parents = (c['parents'] as List? ?? []).cast<String>();
            final refs = lineage.putIfAbsent(next.id, () => <String>{});
            if (refs.contains(id)) {
              put('ack:$id', '1');
              continue;
            }
            if (now == null ||
                parents.contains(now.stamp) ||
                before?.stamp == now.stamp ||
                _same.equals(now.value, next.value)) {
              output.add(next);
              refs.addAll([...parents, id]);
            } else {
              blocked = true;
            }
            continue;
          }
          final f = _combine(now, before, next);
          if (f == null) {
            blocked = true;
            continue;
          }
          output.add(f);
        }
        if (!blocked && output.isEmpty) continue;
        if (!blocked) blocked = !_canApply(output);
        if (blocked) {
          _hold(g);
          held.addAll(keys);
          continue;
        }
        repo.applyRows(output, id, origin: target, request: jsonEncode(g));
        put('ack:$id', '1');
        count++;
      }
      return count;
    });
  }

  bool _canApply(List<HabitFact> facts) {
    if (_invalidPairs(repo, facts).isNotEmpty) return false;
    final after = {for (final f in facts) f.key: f};
    HabitFact? read(String type, String id) =>
        after['$type/$id'] ?? repo.find(type, id);
    for (final f in facts) {
      if (f.type == 'setting') continue;
      final header = read('habit', f.owner);
      if (header == null) return false;
      final h = Habit(header);
      if (f.type == 'habit' &&
          repo.find('habit', f.id) == null &&
          read('rule', '${f.id}@${h.start}') == null) {
        return false;
      }
      if (f.type == 'rule') {
        final existing = repo
            .rows('rule', owner: f.owner)
            .where((r) => !after.containsKey(r.key));
        if ([
                  ...existing,
                  ...facts.where((n) => n.type == 'rule' && n.owner == f.owner),
                ]
                .where((r) => !r.voided && r.day.compareTo(repo.today) > 0)
                .length >
            1) {
          return false;
        }
      }
    }
    return true;
  }

  /// The decision replaces every member together after checking its observed state.
  void resolve(HabitJson group, bool useRemote, Map<String, String?> seen) =>
      _resolveGroup(group, useRemote, seen);
}

typedef HabitCall = Future<HabitJson> Function(String action, HabitJson body);

/// Acknowledgements are verified separately from the download cursor.
Future<int> exchangeHabitHttp(HabitExchange stream, HabitCall call) async {
  Future<int> pull() async {
    var cursor = int.parse(stream.get('cursor') ?? '0');
    int? upper;
    final staged = <HabitJson>[];
    while (true) {
      stream.guard();
      final res = await call('pull', {
        'cursor': cursor,
        'limit': 200,
        'upperRevision': ?upper,
      });
      stream.guard();
      upper ??= res['upperRevision'] as int;
      requireHabit(res['upperRevision'] == upper && upper >= cursor, '同步范围变化');
      for (final group in res['groups'] as List) {
        requireHabit(group['revision'] == ++cursor, '习惯同步缺页');
        staged.add(group);
      }
      requireHabit(
        res['nextCursor'] == cursor &&
            cursor <= upper &&
            res['hasMore'] == (cursor < upper),
        '习惯游标异常',
      );
      if (cursor == upper) break;
      requireHabit((res['groups'] as List).isNotEmpty, '习惯同步空页');
    }
    return stream.repo.database.transaction(() {
      if (cursor == 0) stream._freezeEmptyTarget();
      final count = stream.receive(staged, http: true);
      final flight = stream.get('httpFlight');
      if (flight != null && stream.acknowledged(flight)) {
        stream._finishFlight(flight, accepted: true);
      }
      stream.put('cursor', '$cursor');
      return count;
    });
  }

  var n = await pull();
  final held = <String>{};
  final pending = stream.outgoing();
  final prior = stream.get('httpFlight');
  if (prior != null) {
    final i = pending.indexWhere(
      (g) =>
          g['groupId'] == prior ||
          (stream.scope == 'journal' &&
              (g['changes'] as List).any(
                (v) => (v['parents'] as List? ?? []).contains(prior),
              )),
    );
    final frozen = stream.get('httpFlightRequest');
    if (frozen != null && stream.scope != 'journal') {
      final original = jsonDecode(frozen) as HabitJson;
      requireHabit(original['groupId'] == prior, '未决请求标识不一致');
      if (i >= 0) pending.removeAt(i);
      pending.insert(0, original);
    } else if (i >= 0) {
      pending.insert(0, pending.removeAt(i));
    } else {
      // Old installations stored only an ID. Recover the exact group even
      // if it is no longer eligible for ordinary outgoing selection.
      final row = stream.repo.db.select(
        'SELECT id,origin,request,changes FROM habit_operations WHERE id=? AND scope=?',
        [prior, stream.scope],
      ).firstOrNull;
      if (row == null || stream.scope == 'journal') {
        throw const SyncApiException('习惯上传结果仍需核对，请在原位置重试');
      }
      pending.insert(0, stream._wireGroup(row));
    }
  }
  for (final g in pending) {
    stream.guard();
    if (stream._after(g).any((f) => held.contains(f.key))) continue;
    if (utf8.encode(jsonEncode(g)).length > 4 * 1024 * 1024 - 1024) {
      throw const FormatException('习惯变更过大，已保留在本机');
    }
    if (stream.scope == 'journal' &&
        stream
            ._after(g)
            .any(
              (f) =>
                  stream.repo.find('note', f.id)?.stamp != f.stamp ||
                  !stream._allowed(f),
            )) {
      continue;
    }
    stream._startFlight(g);
    final reply = await call('push', g);
    stream.guard();
    final id = g['groupId'] as String;
    if (reply['conflict'] == true) {
      requireHabit(reply['groupId'] == id, '未决请求的冲突回执不匹配');
      stream._finishFlight(id, accepted: false);
      if (stream.get('discard:$id') == null) {
        held.addAll(stream._after(g).map((f) => f.key));
      }
      continue;
    }
    final rows = stream._after(reply).toList(),
        sent = stream._after(g).toList();
    requireHabit(
      reply['groupId'] == id &&
          reply['revision'] is int &&
          rows.length == sent.length,
      '习惯回执不完整',
    );
    for (int i = 0; i < rows.length; i++) {
      final f = rows[i];
      requireHabit(
        f.key == sent[i].key &&
            f.stamp == id &&
            f.owner == sent[i].owner &&
            f.day == sent[i].day &&
            (f.type == 'day' || _same.equals(f.value, sent[i].value)),
        '习惯回执不匹配',
      );
    }
    stream._finishFlight(id, accepted: true);
    n++;
  }
  n += await pull();
  if (held.isNotEmpty && stream.conflicts.isEmpty) {
    throw const SyncApiException('习惯变更需要重新比较，已保留本机内容');
  }
  return n;
}

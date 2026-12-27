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

const _same = DeepCollectionEquality();
const habitCapabilities = {
  'core': 'habits-v1',
  'journal': 'habit-journal-v1',
  'preferences': 'habit-preferences-v1',
};

/// Only already admitted, explicitly enabled target/scope pairs can transfer.
class HabitExchange {
  HabitExchange(this.repo, this.ticket, this.scope)
    : epoch = _epoch(repo, ticket.source, scope);
  final HabitRepository repo;
  final SyncLease ticket;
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
    authorize(repo, target, 'core', false);
    repo.ledger.put(target, 'habitCredentialEpoch', const Uuid().v4());
  }

  void guard() {
    repo.ledger.guard(ticket);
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
  Set<String> get _held => {
    for (final g in conflicts)
      for (final f in _after(g)) f.key,
  };
  Iterable<HabitFact> _after(HabitJson g) =>
      (g['changes'] as List).map((c) => HabitFact.read(c['after']));
  bool acknowledged(String id) => get('ack:$id') != null;

  /// Imported journals are filtered here, before serialization or hashing.
  List<HabitJson> outgoing({bool all = false}) {
    guard();
    final held = _held;
    final list = <HabitJson>[];
    for (final row in repo.db.select(
      'SELECT id,changes,origin,request FROM habit_operations WHERE scope=? ORDER BY seq',
      [scope],
    )) {
      final id = row['id'] as String;
      if ((!all && acknowledged(id)) || get('discard:$id') != null) continue;
      final group =
          row['origin'] != '' && (row['request'] as String).startsWith('{')
          ? jsonDecode(row['request']) as HabitJson
          : <String, dynamic>{
              'groupId': id,
              'changes': jsonDecode(row['changes'] as String),
            };
      final facts = _after(group).toList();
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
    repo.db.execute('INSERT OR REPLACE INTO habit_conflicts VALUES(?,?,?,?)', [
      target,
      scope,
      group['groupId'],
      jsonEncode(group),
    ]);
  }

  HabitFact? _combine(HabitFact? current, HabitFact? before, HabitFact next) {
    if (current == null) return before == null ? next : null;
    if (current.owner != next.owner || current.day != next.day) return null;
    if (next.type != 'day') {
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
        if (repo.db.select('SELECT 1 FROM habit_operations WHERE id=?', [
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
                c.length == 2 &&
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
          final f = _combine(now, before, next);
          if (f == null) {
            blocked = true;
            continue;
          }
          output.add(f);
        }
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
      if (f.voided) continue;
      if (f.type == 'entry' &&
          read('day', '${f.owner}@${f.day}')?.value['skipState'] == 'skipped') {
        return false;
      }
      if (f.type == 'day' &&
          f.value['skipState'] == 'skipped' &&
          repo
              .rows('entry', owner: f.owner, first: f.day, last: f.day)
              .any((e) => !(after[e.key] ?? e).voided)) {
        return false;
      }
    }
    return true;
  }

  /// The decision replaces every member together after checking its observed state.
  void resolve(HabitJson group, bool useRemote, Map<String, String?> seen) {
    guard();
    repo.database.transaction(() {
      final rows = _after(group).toList();
      final id = group['groupId'] as String;
      requireHabit(
        conflicts.any((g) => _same.equals(g, group)) && rows.every(_allowed),
        '请重新核对授权和候选',
      );
      final chosen = <HabitFact>[];
      final prior = <String, HabitFact>{};
      for (final row in rows) {
        final local = repo.find(row.type, row.id);
        requireHabit(
          seen.containsKey(row.key) && local?.stamp == seen[row.key],
          '本机记录已改变',
        );
        if (local != null) prior[row.key] = local;
        if (useRemote || local != null) chosen.add(useRemote ? row : local!);
      }
      requireHabit(_canApply(chosen), '请先处理依赖的冲突');
      final op = const Uuid().v4();
      final changes = [
        for (final fact in chosen)
          {
            'before': rows.firstWhere((r) => r.key == fact.key).json(),
            'after': fact.marked(op).json(),
          },
      ];
      final wire = {'groupId': op, 'changes': changes};
      for (final local in prior.values) {
        if (!acknowledged(local.stamp)) put('discard:${local.stamp}', '1');
      }
      repo.applyRows(chosen, op, origin: 'decision', request: jsonEncode(wire));
      put('discard:$id', '1');
      repo.db.execute(
        'DELETE FROM habit_conflicts WHERE target=? AND scope=? AND id=?',
        [target, scope, id],
      );
    });
  }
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
      final count = stream.receive(staged, http: true);
      stream.put('cursor', '$cursor');
      return count;
    });
  }

  var n = await pull();
  final held = <String>{};
  for (final g in stream.outgoing()) {
    stream.guard();
    if (stream._after(g).any((f) => held.contains(f.key))) continue;
    if (utf8.encode(jsonEncode(g)).length > 4 * 1024 * 1024 - 1024) {
      throw const FormatException('习惯变更过大，已保留在本机');
    }
    final reply = await call('push', g);
    stream.guard();
    final id = g['groupId'] as String;
    if (reply['conflict'] == true) {
      held.addAll(stream._after(g).map((f) => f.key));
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
    stream.put('ack:$id', '1');
    n++;
  }
  n += await pull();
  if (held.isNotEmpty && stream.conflicts.isEmpty) {
    throw const SyncApiException('习惯变更需要重新比较，已保留本机内容');
  }
  return n;
}

// The SQLite writer owns habit commands, receipts, and portable operation groups.
// Rows are replaced only after validating the entire group, not individually
// committed. Sync and backup use the same row codec as local actions.
import 'dart:convert';
import 'package:collection/collection.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:uuid/uuid.dart';
import '../database/qh_database.dart';
import '../database/sync_ledger.dart';
import '../database/habit_schema.dart';
import '../../domain/models/habit.dart';
import '../../domain/services/habit_projector.dart';
import '../../domain/services/local_date.dart';
import '../../domain/services/system_timezone.dart';

part 'habit_commands.dart';

/// Shared local-first store, with a testable clock and one database per dataset.
class HabitRepository {
  HabitRepository(this.database, {DateTime Function()? clock})
    : clock = clock ?? DateTime.now;
  final QhDatabase database;
  final DateTime Function() clock;
  Database get db => database.raw;
  SyncLedger get ledger => SyncLedger(db);
  String get today => isoDate(clock());
  int get now => clock().millisecondsSinceEpoch;
  String _uuid() => const Uuid().v4();
  int get revision =>
      db
              .select('SELECT COALESCE(MAX(seq),0) AS n FROM habit_operations')
              .single['n']
          as int;
  HabitFact _row(String type, Row r) => HabitFact(
    type,
    r['id'],
    r['habit_id'],
    r['day'],
    jsonDecode(r['value']),
    r['stamp'],
  );
  HabitFact? find(String type, String id) {
    final row = db.select('SELECT * FROM ${habitTables[type]!} WHERE id=?', [
      id,
    ]).firstOrNull;
    return row == null ? null : _row(type, row);
  }

  List<HabitFact> rows(
    String type, {
    String? owner,
    String? first,
    String? last,
  }) {
    final where = [
      if (owner != null) 'habit_id=?',
      if (first != null) 'day>=?',
      if (last != null) 'day<=?',
    ];
    final sql =
        'SELECT * FROM ${habitTables[type]!}${where.isEmpty ? '' : ' WHERE ${where.join(' AND ')}'} ORDER BY id';
    return db
        .select(sql, [?owner, ?first, ?last])
        .map((r) => _row(type, r))
        .toList();
  }

  /// Read small date windows for home, and history only for the opened reports.
  List<HabitProjector> load({
    String? owner,
    DateTime? from,
    DateTime? to,
    bool includeNotes = false,
  }) {
    final groups = <String, List<HabitFact>>{};
    final heads = rows('habit', owner: owner);
    if (heads.isEmpty) return [];
    final start = from == null ? null : isoDate(habitMonday(from));
    final end = to == null
        ? null
        : isoDate(addCalendarDays(habitMonday(to), 6));
    for (final type in [
      'rule',
      'break',
      'day',
      'entry',
      if (includeNotes) 'note',
    ]) {
      final window = type != 'rule' && type != 'break';
      for (final f in rows(
        type,
        owner: owner,
        first: window ? start : null,
        last: window ? end : null,
      )) {
        (groups[f.owner] ??= []).add(f);
      }
    }
    final conflicts = <String, Set<String>>{};
    for (final row in db.select(
      "SELECT candidate FROM habit_conflicts WHERE scope='core' AND target=?",
      [ledger.lease.source],
    )) {
      final c = jsonDecode(row['candidate'] as String) as HabitJson;
      for (final e in c['changes'] as List) {
        final f = HabitFact.read(e['after']);
        (conflicts[f.owner] ??= {}).add(
          ['day', 'entry'].contains(f.type) ? f.day : '*',
        );
      }
    }
    final current = clock();
    return [
      for (final h in heads)
        HabitProjector(
          Habit(h),
          groups[h.id] ?? [],
          current,
          conflicts: conflicts[h.id] ?? const {},
        ),
    ]..sort((a, b) {
      final c = a.habit.sortKey.compareTo(b.habit.sortKey);
      return c != 0 ? c : a.habit.id.compareTo(b.habit.id);
    });
  }

  HabitProjector one(String id, {DateTime? date, bool notes = true}) {
    final h = load(
      owner: id,
      from: date,
      to: date,
      includeNotes: notes,
    ).firstOrNull;
    if (h == null || h.rules.isEmpty) throw const FormatException('习惯已不存在');
    return h;
  }

  Object? setting(String key) => find('setting', key)?.value['value'];

  /// Commit a complete set and keep before-images for atomic reconciliation.
  void applyRows(
    List<HabitFact> facts,
    String operation, {
    String origin = '',
    String request = '',
    String receipt = '',
    List<String> anchors = const [],
  }) {
    if (facts.isEmpty) return;
    database.transaction(() {
      final scope = facts.first.scope;
      final keys = <String>{};
      final changes = <HabitJson>[];
      for (final f in facts) {
        f.validate();
        requireHabit(f.scope == scope && keys.add(f.key), '操作包含重复记录或混合授权范围');
        final previous = find(f.type, f.id);
        requireHabit(
          previous == null ||
              previous.owner == f.owner && previous.day == f.day,
          '不能更改打卡归属',
        );
        final after = f.marked(operation);
        changes.add({
          'before': previous?.json(),
          'after': after.json(),
          if (anchors.isNotEmpty) 'anchors': anchors,
        });
        db.execute(
          'INSERT OR REPLACE INTO ${habitTables[f.type]!}(id,habit_id,day,value,stamp) VALUES (?,?,?,?,?)',
          [f.id, f.owner, f.day, jsonEncode(f.value), operation],
        );
      }
      for (final id
          in facts
              .where((f) => f.type != 'setting')
              .map((f) => f.owner)
              .toSet()) {
        final h = find('habit', id);
        requireHabit(h != null, '找不到所属习惯');
        final habit = Habit(h!);
        final rules = rows('rule', owner: id).where((f) => !f.voided);
        requireHabit(
          rules.any((r) => r.day == habit.start) &&
              rules.where((r) => r.day.compareTo(today) > 0).length <= 1 &&
              rules.every(
                (r) =>
                    r.day.compareTo(habit.start) >= 0 &&
                    (habit.kind != HabitKind.check || r.value['target'] == 1) &&
                    (habit.end == null || r.day.compareTo(habit.end!) <= 0),
              ),
          '请先核对目标生效日期',
        );
      }
      db.execute(
        'INSERT INTO habit_operations(id,scope,request,changes,origin,receipt) VALUES(?,?,?,?,?,?)',
        [operation, scope, request, jsonEncode(changes), origin, receipt],
      );
      db.execute('UPDATE sync_authority SET revision=revision+1 WHERE id=1');
    });
  }

  String _write(
    String? commandId,
    List<Object?> intent,
    String Function(List<HabitFact>) build,
  ) {
    final op = commandId ?? _uuid();
    final request = jsonEncode(intent);
    return database.transaction(() {
      final old = db.select(
        'SELECT request,receipt FROM habit_operations WHERE id=?',
        [op],
      ).firstOrNull;
      if (old != null) {
        requireHabit(old['request'] == request, '操作标识已使用');
        return old['receipt'] as String;
      }
      final out = <HabitFact>[];
      final receipt = build(out);
      applyRows(out, op, request: request, receipt: receipt);
      return receipt;
    });
  }

  void setPreference(String name, Object value) =>
      _write(null, ['setting', name, value], (out) {
        out.add(HabitFact('setting', name, name, '', {'value': value}));
        return name;
      });
}

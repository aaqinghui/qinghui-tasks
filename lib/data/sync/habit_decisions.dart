// Resolve the connected local transaction, not just the incoming row.
// A skip or a rule can invalidate a different key. Compare the complete
// proposed cut, including every affected day, before acknowledging anything.
part of 'habit_exchange.dart';

class HabitDecision {
  final local = <String, HabitFact?>{};
  final remote = <String, HabitFact?>{};
  final operations = <String>{};
  final candidates = <String>{};
  final disputedDays = <String>{};
  Map<String, String?> get seen => {
    ...local.map((key, v) => MapEntry(key, v?.stamp)),
    '@candidates': jsonEncode(candidates.toList()..sort()),
  };
  Iterable<String> get keys => local.keys;
}

/// Conflicting amounts, checks and their effective calendar constraint.
Iterable<(HabitFact, HabitFact)> _invalidPairs(
  HabitRepository repo,
  List<HabitFact> updates,
) sync* {
  final overlay = {for (final f in updates) f.key: f};
  for (final owner
      in updates.where((f) => f.scope == 'core').map((f) => f.owner).toSet()) {
    final local = repo.find('habit', owner);
    final head = overlay['habit/$owner'] ?? local;
    if (head == null) continue;
    final h = Habit(head);
    final changes = updates.where((f) => f.owner == owner);
    final checkAll =
        changes.any((f) => f.type == 'rule') || local?.value['endDay'] != h.end;
    Iterable<HabitFact> rows(String type, {String? day}) sync* {
      for (final f in repo.rows(type, owner: owner, first: day, last: day)) {
        if (!overlay.containsKey(f.key)) yield f;
      }
      yield* changes.where(
        (f) => f.type == type && (day == null || f.day == day),
      );
    }

    final rules = rows('rule').where((r) => !r.voided).toList()
      ..sort((a, b) => b.day.compareTo(a.day));
    final dates = changes
        .where((f) => f.type == 'day' || f.type == 'entry')
        .map((f) => f.day)
        .toSet();
    Iterable<HabitFact> candidates(String type) sync* {
      if (checkAll) {
        yield* rows(type);
      } else {
        for (final d in dates) {
          yield* rows(type, day: d);
        }
      }
    }

    final days = {for (final d in candidates('day')) d.day: d};
    for (final f in [
      ...candidates('entry').where((e) => !e.voided),
      ...days.values.where((d) => activeChecks(d.value).isNotEmpty),
    ]) {
      final state = days[f.day];
      if (state?.value['skipState'] == 'skipped') yield (f, state!);
      final rule = rules.where((v) => v.day.compareTo(f.day) <= 0).firstOrNull;
      if (rule == null || h.end != null && h.end!.compareTo(f.day) < 0) {
        yield (f, head);
      } else if (!HabitRule.from(rule).planned(parseIsoDate(f.day)!)) {
        yield (f, rule);
      }
    }
  }
}

extension HabitDecisionSupport on HabitExchange {
  Iterable<HabitJson> get decisions sync* {
    final covered = <String>{};
    for (final group in conflicts) {
      if (covered.contains(group['groupId'])) continue;
      covered.addAll(inspect(group).candidates);
      yield group;
    }
  }

  /// Show exactly the same members that will be rechecked when saving.
  HabitDecision inspect(HabitJson group) {
    final plan = HabitDecision();
    final members = <String, HabitFact>{};
    final candidates = conflicts;
    final pending = <String, List<dynamic>>{};
    for (final row in repo.db.select(
      'SELECT id,origin,request,changes FROM habit_operations WHERE scope=? AND seq>? ORDER BY seq',
      [scope, _seedCut],
    )) {
      final id = row['id'] as String;
      if (acknowledged(id) || get('discard:$id') != null) continue;
      // A local decision has a different previous value from the one the
      // destination actually saw. Never replace that wire base with local undo.
      pending[id] = _wireGroup(row)['changes'] as List;
    }
    final related = <String, Map<String, HabitFact>>{};
    final dates = <String, Set<String>>{};
    for (final candidate in candidates) {
      final id = candidate['groupId'] as String;
      final incoming = _after(candidate).toList();
      final touched = related[id] = {for (final f in incoming) f.key: f};
      dates[id] = {};
      for (final (record, constraint) in _invalidPairs(repo, incoming)) {
        touched[record.key] = record;
        touched[constraint.key] = constraint;
        dates[id]!.add(record.day);
      }
    }
    members.addAll(related[group['groupId']]!);
    // Expand both directions until neither an incoming transaction nor an
    // unsent local successor can contribute another member or disputed day.
    var more = true;
    while (more) {
      more = false;
      for (final e in related.entries) {
        if (plan.candidates.contains(e.key) ||
            !e.value.keys.any(members.containsKey)) {
          continue;
        }
        plan.candidates.add(e.key);
        plan.disputedDays.addAll(dates[e.key]!);
        members.addAll(e.value);
        more = true;
      }
      for (final e in pending.entries) {
        if (plan.operations.contains(e.key)) continue;
        final facts = e.value.map((c) => HabitFact.read(c['after'])).toList();
        if (!facts.any((f) => members.containsKey(f.key))) continue;
        plan.operations.add(e.key);
        for (final f in facts) {
          members.putIfAbsent(f.key, () => f);
        }
        more = true;
      }
    }
    // Pull and file dependency order already place parents before successors.
    final remote = <String, HabitFact>{};
    for (final g in candidates) {
      if (!plan.candidates.contains(g['groupId'])) continue;
      for (final f in _after(g)) {
        remote[f.key] = f;
      }
    }
    final base = <String, HabitFact?>{};
    for (final operation in pending.entries) {
      if (!plan.operations.contains(operation.key)) continue;
      for (final c in operation.value) {
        final f = HabitFact.read(c['after']);
        base.putIfAbsent(
          f.key,
          () => c['before'] == null ? null : HabitFact.read(c['before']),
        );
      }
    }
    for (final entry in members.entries) {
      final f = entry.value;
      final current = repo.find(f.type, f.id);
      plan.local[f.key] = current;
      plan.remote[f.key] = remote.containsKey(f.key)
          ? remote[f.key]
          : base[f.key];
    }
    return plan;
  }

  HabitFact _absent(HabitFact f) {
    switch (f.type) {
      case 'entry':
      case 'rule':
        return f.withValues({'voidedAt': repo.now});
      case 'day':
        return f.withValues({
          'skipState': 'open',
          'removedCheckIds': <String>{
            ...(f.value['removedCheckIds'] as List).cast<String>(),
            ...(f.value['checks'] as HabitJson).keys,
          }.toList()..sort(),
        });
      case 'break':
        return f.withValues({'untilDay': f.day, 'voidedAt': repo.now});
      case 'note':
        return f.withValues({
          'cleared': true,
          'text': '',
          'updatedAt': repo.now,
        });
      default:
        throw const FormatException('请先核对习惯定义');
    }
  }

  void _resolveGroup(
    HabitJson group,
    bool useRemote,
    Map<String, String?> seen,
  ) {
    guard();
    repo.database.transaction(() {
      requireHabit(
        conflicts.any((c) => _same.equals(c, group)) &&
            _after(group).every(_allowed),
        '请重新核对授权和候选',
      );
      final decision = inspect(group);
      requireHabit(
        !seen.containsKey('@candidates') ||
            seen['@candidates'] == decision.seen['@candidates'],
        '另一端已有新记录，请重新核对',
      );
      requireHabit(
        decision.remote.values.whereType<HabitFact>().every(_allowed),
        '日志授权已变化',
      );
      final chosen = <HabitFact>[];
      for (final key in decision.keys) {
        final local = decision.local[key], remote = decision.remote[key];
        requireHabit(
          seen.containsKey(key) && seen[key] == local?.stamp,
          '本机记录已改变，请重新核对',
        );
        final wanted = useRemote ? remote : local;
        final other = useRemote ? local : remote;
        if (wanted != null) {
          if (wanted.type == 'day' && other != null) {
            // The explicit decision may remove only observations shown on screen.
            final checks = {
              ...other.value['checks'] as HabitJson,
              ...wanted.value['checks'] as HabitJson,
            };
            final live = activeChecks(wanted.value);
            final removed = <String>{
              ...(wanted.value['removedCheckIds'] as List).cast<String>(),
              ...(other.value['removedCheckIds'] as List).cast<String>(),
              ...checks.keys.where((id) => !live.contains(id)),
            };
            chosen.add(
              wanted.withValues({
                'checks': checks,
                'removedCheckIds': removed.toList()..sort(),
              }),
            );
          } else {
            chosen.add(wanted);
          }
        } else if (other != null) {
          chosen.add(_absent(other));
        }
      }
      requireHabit(chosen.isNotEmpty && _canApply(chosen), '请先处理依赖的冲突');
      final op = const Uuid().v4();
      final wire = {
        'groupId': op,
        'changes': [
          for (final f in chosen)
            {
              'before': decision.remote[f.key]?.json(),
              'after': f.marked(op).json(),
            },
        ],
      };
      repo.applyRows(
        chosen,
        op,
        origin: 'decision:$target',
        request: jsonEncode(wire),
      );
      for (final key in {...decision.operations, ...decision.candidates}) {
        put('discard:$key', '1');
      }
      for (final id in decision.candidates) {
        repo.db.execute(
          'DELETE FROM habit_conflicts WHERE target=? AND scope=? AND id=?',
          [target, scope, id],
        );
      }
    });
  }
}

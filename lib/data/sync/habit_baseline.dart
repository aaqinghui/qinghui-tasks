// A conflict decision is relative to the store on which it was made.
// Only an observed-empty destination can start from a current business cut.
// Freeze it once, before the first push, so restarts replay the same IDs.
part of 'habit_exchange.dart';

extension HabitBaseline on HabitExchange {
  void freezeEmptyFileTarget() => _freezeEmptyTarget();
  int get _seedCut => scope == 'core' ? int.parse(get('seedCut') ?? '0') : 0;

  HabitJson _wireGroup(Map<String, dynamic> row) {
    final origin = row['origin'] as String;
    final request = row['request'] as String;
    if (request.startsWith('{') &&
        (origin == target ||
            origin == 'decision:$target' ||
            origin == 'decision')) {
      return jsonDecode(request) as HabitJson;
    }
    final changes = jsonDecode(row['changes'] as String) as List;
    if (_seedCut > 0) {
      for (final c in changes) {
        final before = c['before'] as HabitJson?;
        if (before == null) continue;
        final id = get(
          "seedParent:${before['type']}/${before['id']}:${before['stamp']}",
        );
        if (id != null) before['stamp'] = id;
      }
    }
    return {'groupId': row['id'], 'changes': changes};
  }

  bool get _needsSeed {
    if (scope != 'core' ||
        _seedCut != 0 ||
        get('httpFlight') != null ||
        get('flight') != null ||
        (get('known') ?? '{}') != '{}' ||
        (get('cursor') ?? '0') != '0') {
      return false;
    }
    if (repo.db.select(
      "SELECT 1 FROM habit_sync_state WHERE target=? AND scope=? AND name LIKE 'ack:%' LIMIT 1",
      [target, scope],
    ).isNotEmpty) {
      return false;
    }
    return repo.db.select(
      "SELECT 1 FROM habit_operations WHERE scope='core' AND origin!='' AND origin!=? LIMIT 1",
      [target],
    ).isNotEmpty;
  }

  List<HabitJson> _currentCut() {
    final result = <HabitJson>[];
    void add(List<HabitFact> facts) {
      final id = s3Hash(jsonEncode([target, for (final f in facts) f.json()]));
      result.add({
        'groupId': id,
        'changes': [
          for (final f in facts) {'before': null, 'after': f.marked(id).json()},
        ],
      });
    }

    // Each definition travels with every retained rule (including tombstones).
    // No local ledger, note, grant or source-specific before image is exported.
    for (final head in repo.rows('habit')) {
      add([head, ...repo.rows('rule', owner: head.id)]);
    }
    for (final type in ['break', 'day', 'entry']) {
      for (final f in repo.rows(type)) {
        add([f]);
      }
    }
    return result;
  }

  void _freezeEmptyTarget() {
    if (!_needsSeed) return;
    guard();
    repo.database.transaction(() {
      final groups = _currentCut();
      if (groups.isEmpty) return;
      for (final g in groups) {
        put("seed:${g['groupId']}", jsonEncode(g));
        for (final f in _after(g)) {
          final local = repo.find(f.type, f.id)!;
          put('seedParent:${f.key}:${local.stamp}', f.stamp);
        }
      }
      put('seedCut', repo.revision.toString());
    });
  }

  List<HabitJson> _seeds(bool all) {
    if (_seedCut == 0) return [];
    final groups = <HabitJson>[];
    for (final row in repo.db.select(
      "SELECT value FROM habit_sync_state WHERE target=? AND scope=? AND name LIKE 'seed:%' ORDER BY rowid",
      [target, scope],
    )) {
      final g = jsonDecode(row['value'] as String) as HabitJson;
      if (all || !acknowledged(g['groupId'])) groups.add(g);
    }
    return groups;
  }

  void _finishFlight(String id, {required bool accepted}) {
    repo.database.transaction(() {
      if (accepted) put('ack:$id', '1');
      if (get('httpFlight') == id) {
        put('httpFlight', null);
        put('httpFlightRequest', null);
      }
    });
  }

  void _startFlight(HabitJson g) {
    repo.database.transaction(() {
      put('httpFlight', g['groupId']);
      // Journal retries always re-check the current, authorized text instead.
      put('httpFlightRequest', scope == 'journal' ? null : jsonEncode(g));
    });
  }
}

// Personal backup data carries portable business identities only.
// Parent-first import is additive even when the existing parent was deleted.
// Every imported note starts in local quarantine, independent of target grants.
part of 'backup_service.dart';

class HabitBackup {
  const HabitBackup(this.rows, this.duplicates);
  final List<HabitFact> rows;
  final int duplicates;
  int get count => rows.where((r) => r.type == 'habit').length;
  int get notes => rows.where((r) => r.type == 'note').length;
  int get records => rows
      .where(
        (r) =>
            r.type == 'entry' && !r.voided ||
            r.type == 'day' && activeChecks(r.value).isNotEmpty,
      )
      .length;
  static const names = {
    'habit': 'habits',
    'rule': 'rules',
    'break': 'breaks',
    'day': 'days',
    'entry': 'entries',
  };
  static HabitJson encode(
    HabitRepository r, {
    required bool notes,
    required bool preferences,
  }) {
    List<HabitJson> rows(String type) =>
        r.rows(type).map((f) => f.json(local: false)).toList();
    final settings = preferences ? rows('setting') : const [];
    final headers = rows('habit');
    if (headers.isEmpty && settings.isEmpty) return {};
    return {
      'habitData': {
        'version': 1,
        for (final n in names.entries)
          n.value: n.key == 'habit' ? headers : rows(n.key),
      },
      if (notes) 'habitNotes': rows('note'),
      if (preferences) 'habitPreferences': settings,
    };
  }

  static HabitBackup decode(HabitJson root, HabitRepository repo) {
    try {
      final data = root['habitData'] as HabitJson;
      if (data['version'] != 1 || data.length != names.length + 1) {
        throw const BackupException('不支持的习惯备份');
      }
      final facts = <HabitFact>[];
      final keys = <String>{};
      void read(String type, Object? values) {
        for (final m in values as List) {
          final f = HabitFact.read(m as HabitJson);
          requireHabit(
            m.length == 5 &&
                !m.containsKey('stamp') &&
                f.type == type &&
                keys.add(f.key),
            '重复或无效的习惯数据',
          );
          facts.add(f);
        }
      }

      for (final n in names.entries) {
        read(n.key, data[n.value]);
      }
      if (root.containsKey('habitNotes')) read('note', root['habitNotes']);
      if (root.containsKey('habitPreferences')) {
        read('setting', root['habitPreferences']);
      }
      final heads = {
        for (final f in facts)
          if (f.type == 'habit') f.id: Habit(f),
      };
      final existing = repo.rows('habit').map((f) => f.id).toSet();
      final rules = <String, List<HabitRule>>{};
      for (final f in facts) {
        if (f.type == 'setting') continue;
        final h = heads[f.owner];
        requireHabit(h != null, '习惯备份缺少所属习惯');
        if (f.type == 'rule' && !f.voided) {
          (rules[f.owner] ??= []).add(HabitRule.from(f));
          requireHabit(
            f.day.compareTo(h!.start) >= 0 &&
                (h.end == null || f.day.compareTo(h.end!) <= 0) &&
                (h.kind != HabitKind.check || f.value['target'] == 1),
            '目标日期不在计划内',
          );
        }
        if (f.type == 'entry') {
          requireHabit(h!.kind != HabitKind.check, '打卡类型不匹配');
        }
        if (f.type == 'day') {
          requireHabit(
            h!.kind == HabitKind.check || activeChecks(f.value).isEmpty,
            '计量类型不匹配',
          );
        }
      }
      for (final h in heads.values) {
        final versions = rules[h.id] ?? [];
        requireHabit(
          versions.any((v) => v.fact.day == h.start) &&
              versions
                      .where((v) => v.fact.day.compareTo(repo.today) > 0)
                      .length <=
                  1,
          '缺少起始规则或存在多个未生效目标',
        );
      }
      return HabitBackup(facts, heads.keys.where(existing.contains).length);
    } catch (e) {
      if (e is BackupException) rethrow;
      throw const BackupException('习惯备份损坏或不兼容，未导入');
    }
  }

  (int, int, int) restore(HabitRepository repo, {required bool preferences}) {
    final grouped = <String, List<HabitFact>>{};
    final settings = <HabitFact>[];
    for (final row in rows) {
      if (row.type == 'setting') {
        // The navigation repository restores position locally, outside the
        // transferable operation journal, even for old preference-only archives.
        if (preferences && row.id != 'tabPosition') settings.add(row);
        continue;
      }
      (grouped[row.owner] ??= []).add(row);
    }
    final batch = const Uuid().v4();
    var added = 0, skipped = 0;
    for (final e in grouped.entries) {
      if (repo.find('habit', e.key) != null) {
        skipped++;
        continue;
      }
      final core = e.value.where((f) => f.scope == 'core').toList();
      final notes = e.value.where((f) => f.type == 'note').toList();
      for (final row in e.value) {
        if (repo.find(row.type, row.id) != null) {
          throw const BackupException('习惯记录标识冲突，未导入');
        }
      }
      final head = core.singleWhere((f) => f.type == 'habit');
      final rules = core.where((f) => f.type == 'rule');
      repo.applyRows([head, ...rules], const Uuid().v4());
      for (final f in core.where(
        (r) => r.type != 'habit' && r.type != 'rule',
      )) {
        repo.applyRows([f], const Uuid().v4());
      }
      for (final note in notes) {
        repo.db.execute('INSERT INTO habit_note_scope(id,batch) VALUES (?,?)', [
          note.id,
          batch,
        ]);
        repo.applyRows([note], const Uuid().v4());
      }
      added++;
    }
    if (settings.isNotEmpty) repo.applyRows(settings, const Uuid().v4());
    return (added, skipped, settings.length);
  }
}

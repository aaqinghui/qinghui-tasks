// Causal merge and conflict quarantine for per-device snapshots.
// Re-read the live rows after network I/O inside BEGIN IMMEDIATE. Persist
// their exact clocks before PUT so a crash cannot reuse a clock for new data.
import 'dart:convert';
import '../../domain/services/tag_references.dart';
import '../repositories/task_repository.dart';
import '../backup/backup_service.dart';
import 's3_wire.dart';
import 's3_codec.dart';

typedef Entities = Map<KeyId, S3Entity>;

/// An unresolved decision retains all candidates, even after a peer resolves.
class S3Conflict {
  S3Conflict(this.local, this.others, this.created, {this.cycle = false});
  final S3Entity? local;
  final List<S3Entity> others;
  final int created;
  final bool cycle;
  KeyId get key => others.first.key;
  Json toJson() => {
    'local': local?.toJson(),
    'others': others.map((e) => e.toJson()).toList(),
    'created': created,
    'cycle': cycle,
  };
  factory S3Conflict.parse(Json p) => S3Conflict(
    p['local'] == null ? null : S3Entity.parse(p['local']),
    [for (final e in p['others']) S3Entity.parse(e)],
    p['created'],
    cycle: p['cycle'] == true,
  );
}

List<S3Entity> _combine(Iterable<S3Entity> all) {
  final result = <String, S3Entity>{};
  for (final e in all) {
    final old = result[e.digest];
    result[e.digest] = old == null
        ? e
        : S3Entity(e.key, e.payload, joined([old.vector, e.vector]));
  }
  return result.values.toList();
}

List<Json> entityList(Entities rows) {
  final ordered = rows.values.toList()
    ..sort((a, b) {
      final c = a.key.$1.compareTo(b.key.$1);
      return c == 0 ? a.key.$2.compareTo(b.key.$2) : c;
    });
  return ordered.map((e) => e.toJson()).toList();
}

/// Durable state belongs to one namespace and never enters personal backups.
class S3Baseline {
  S3Baseline(
    this.source,
    this.rows,
    this.pending,
    this.migrated,
    this.sequence,
  );
  final String source;
  final Entities rows;
  final Map<KeyId, S3Conflict> pending;
  bool migrated;
  int sequence;
  factory S3Baseline.read(TaskRepository repo, String source) {
    final raw = repo.readS3State(source);
    if (raw == null) return S3Baseline(source, {}, {}, false, 0);
    final j = jsonDecode(raw);
    final rows = <KeyId, S3Entity>{};
    final conflicts = <KeyId, S3Conflict>{};
    for (final value in j['entities']) {
      final e = S3Entity.parse(value);
      rows[e.key] = e;
    }
    for (final value in repo.readS3Conflicts(source)) {
      final c = S3Conflict.parse(value);
      conflicts[c.key] = c;
    }
    return S3Baseline(source, rows, conflicts, j['migrated'], j['sequence']);
  }
  void persist(TaskRepository r) => r.writeS3State(source, {
    'entities': entityList(rows),
    'migrated': migrated,
    'sequence': sequence,
  }, pending.values.map((c) => c.toJson()).toList());

  /// Do not infer deletion from an incomplete remote snapshot. Only a local
  /// folder can disappear physically, and its tombstone must be idempotent.
  Entities localRows(Payloads local, String writer) {
    final result = <KeyId, S3Entity>{};
    for (final entry in local.entries) {
      final k = entry.key, p = entry.value;
      final old = rows[k];
      final same = old != null && s3Hash(canonical(p)) == old.digest;
      result[k] = same
          ? old
          : S3Entity(k, p, increment(old?.vector ?? {}, writer));
    }
    for (final old in rows.values) {
      if (result.containsKey(old.key)) continue;
      if (old.key.$1 != 'projectFolder') throw const S3Error('本机数据不完整，已停止同步');
      result[old.key] = old.deleted
          ? old
          : S3Entity(old.key, {
              'id': old.key.$2,
              'deleted': true,
              'deletedAt': DateTime.now().millisecondsSinceEpoch,
            }, increment(old.vector, writer));
    }
    return result;
  }
}

/// Preview and merge must accept exactly the same legacy objects.
List<S3Entity> legacyEntities(TaskRepository repo, String legacy) {
  try {
    final decoded = BackupService(repo).decode(legacy);
    return snapshotRows(repo, legacy: decoded).entries.map((entry) {
      validatePayload(entry.key, entry.value);
      return S3Entity(entry.key, entry.value, {'legacy': 1});
    }).toList();
  } catch (_) {
    throw const S3Error('旧对象不是有效的清辉备份，请检查对象路径');
  }
}

/// All candidates must be validated before entering this transaction.
({int pulled, List<Json> entities, int conflicts, int sequence}) mergeS3(
  TaskRepository repo,
  String source,
  String writer,
  List<S3Entity> remote, {
  String? legacy,
  S3Conflict? decision,
  S3Entity? selected,
  int previousSequence = 0,
  Set<String> initialFolders = const {},
}) {
  return repo.runInTransaction(() {
    final state = S3Baseline.read(repo, source);
    final local = snapshotRows(repo);
    final current = state.localRows(local, writer);
    for (final id in initialFolders) {
      final k = ('projectFolder', id);
      current.putIfAbsent(
        k,
        () => S3Entity(
          k,
          {
            'id': id,
            'deleted': true,
            'deletedAt': DateTime.now().millisecondsSinceEpoch,
          },
          {writer: 1},
        ),
      );
    }
    final target = Entities.of(current);
    final locked = repo.httpLocked;
    final now = DateTime.now().millisecondsSinceEpoch;
    if (decision != null) {
      final k = decision.key;
      final conflict = state.pending[k];
      if (locked.contains(k) ||
          conflict == null ||
          canonical(conflict.toJson()) != canonical(decision.toJson())) {
        throw const S3Error('冲突已变化，请刷新后重试');
      }
      final here = current[k];
      if (selected != null &&
          (here?.digest != conflict.local?.digest ||
              !conflict.others.any((e) => e.digest == selected.digest))) {
        throw const S3Error('本地内容已变化，请重新同步后再选择');
      }
      final chosen = selected ?? here;
      if (chosen == null) throw const S3Error('此设备还没有本地版本');
      final vector = joined([
        if (here != null) here.vector,
        ...conflict.others.map((e) => e.vector),
      ]);
      target[k] = S3Entity(k, chosen.payload, increment(vector, writer));
      repo.recordS3Decision(source, conflict.toJson(), target[k]!.toJson());
      state.pending.remove(k);
    } else {
      if (!state.migrated && legacy != null) {
        remote.addAll(legacyEntities(repo, legacy));
      }
      state.migrated = true;
      final groups = <KeyId, List<S3Entity>>{};
      for (final e in remote) {
        (groups[e.key] ??= []).add(e);
      }
      for (final k in {...groups.keys, ...state.pending.keys}) {
        if (locked.contains(k)) continue;
        final old = state.pending[k], here = current[k];
        final incoming = groups[k] ?? [];
        // A fresh replica of an identical row inherits the published clock.
        // In particular, built-in rows are seeded on every install.
        final inherited =
            here != null &&
            !state.rows.containsKey(k) &&
            incoming.any((e) => e.digest == here.digest);
        final all = _combine([
          if (!inherited && here != null) here,
          ...incoming,
          ...?old?.others,
        ]);
        final candidates = old != null
            ? all
            : all
                  .where(
                    (e) =>
                        !all.any((other) => dominates(other.vector, e.vector)),
                  )
                  .toList();
        // A pristine built-in category or inbox is a seed, not a user edit.
        final seed =
            here != null &&
            !state.rows.containsKey(k) &&
            here.payload['updatedAt'] == 0 &&
            (k == ('project', 'inbox') ||
                k.$1 == 'category' && {'work', 'life', 'study'}.contains(k.$2));
        if (seed &&
            candidates.length > 1 &&
            incoming.every((e) => e.digest != here.digest)) {
          candidates.removeWhere((e) => e.digest == here.digest);
        }
        if (candidates.length == 1) {
          target[k] = candidates.single;
          if (old != null) {
            repo.recordS3Decision(
              source,
              old.toJson(),
              candidates.single.toJson(),
            );
          }
          state.pending.remove(k);
        } else {
          final others = candidates
              .where((e) => e.digest != here?.digest)
              .toList();
          if (others.isNotEmpty) {
            final matching = all
                .where((e) => e.digest == here?.digest)
                .firstOrNull;
            if (matching != null) target[k] = matching;
            state.pending[k] = S3Conflict(
              matching ?? here,
              others,
              old?.created ?? now,
              cycle: old?.cycle ?? false,
            );
          }
        }
      }
    }
    _repair(target, current, state.pending, locked, writer, now);
    if (decision != null && state.pending.containsKey(decision.key)) {
      throw const S3Error('所选版本会形成循环引用，请先调整上级关系');
    }
    final changes = target.values
        .where((e) => current[e.key]?.digest != e.digest)
        .toList();
    repo.applyS3Rows(changes);
    if (changes.isNotEmpty) {
      final stored = snapshotRows(repo);
      for (final e in changes) {
        if (e.key.$1 == 'projectFolder' && e.deleted) {
          checkS3(!stored.containsKey(e.key));
          continue;
        }
        checkS3(s3Hash(canonical(stored[e.key])) == e.digest);
      }
    }
    state.rows
      ..clear()
      ..addAll(target);
    if (previousSequence > state.sequence) state.sequence = previousSequence;
    state.sequence++;
    state.persist(repo);
    return (
      pulled: changes.length,
      entities: entityList(target),
      conflicts: state.pending.length,
      sequence: state.sequence,
    );
  });
}

void _repair(
  Entities target,
  Entities current,
  Map<KeyId, S3Conflict> conflicts,
  Set<KeyId> locked,
  String writer,
  int now,
) {
  void quarantine(KeyId k) {
    final remote = target[k]!;
    final here = current[k];
    if (here?.digest == remote.digest) return;
    conflicts[k] = S3Conflict(here, [remote], now, cycle: true);
    if (here == null) {
      target.remove(k);
    } else {
      target[k] = here;
    }
  }

  // Walk each chain iteratively so a malformed deep chain cannot exhaust
  // the call stack. Revert changed edges of cycles before deriving repairs.
  for (final kind in ['task', 'projectFolder']) {
    final seen = <KeyId>{};
    for (final start in target.keys.where((k) => k.$1 == kind).toList()) {
      final chain = <KeyId>{};
      var k = start;
      while (target.containsKey(k) && !seen.contains(k)) {
        if (!chain.add(k)) {
          for (final member in chain.skipWhile((e) => e != k)) {
            quarantine(member);
          }
          break;
        }
        final parent = target[k]!.payload['parentId'];
        if (parent == null || parent == '') break;
        k = (kind, parent as String);
      }
      seen.addAll(chain);
    }
  }
  final retired = <(String, String), S3Entity>{};
  final aliases = <(String, String), S3Entity>{};
  for (final t in target.values.where((e) => e.key.$1 == 'tag')) {
    final owner = t.payload['projectId'] as String;
    if (t.deleted) retired[(owner, t.key.$2)] = t;
    final previous = current[t.key];
    final oldName = previous?.payload['name'] ?? t.payload['name'];
    if (t.deleted || t.payload['name'] != oldName) {
      aliases[(owner, (oldName as String).toLowerCase())] = t;
    }
  }
  // A live tag reusing an old name never inherits the retired ID.
  for (final t in target.values.where((e) => e.key.$1 == 'tag' && !e.deleted)) {
    aliases.remove((
      t.payload['projectId'] as String,
      (t.payload['name'] as String).toLowerCase(),
    ));
  }
  for (final e in target.values.toList()) {
    final k = e.key;
    if (e.deleted || locked.contains(k) || conflicts.containsKey(k)) continue;
    final p = Json.of(e.payload);
    final causes = <S3Entity>[];
    void fix(
      String field,
      String kind,
      String fallback, {
      bool nullable = false,
    }) {
      final id = p[field] as String?;
      if (id == null || id.isEmpty) return;
      final ref = target[(kind, id)];
      if (ref != null && !ref.deleted) return;
      if (ref != null) causes.add(ref);
      p[field] = nullable ? null : fallback;
    }

    if (k.$1 == 'projectFolder') fix('parentId', 'projectFolder', '');
    if (k.$1 == 'project') fix('folderId', 'projectFolder', '');
    if (k.$1 == 'task') {
      fix('parentId', 'task', '', nullable: true);
      fix('projectId', 'project', 'inbox');
      final category = target[('category', p['categoryId'] as String)];
      if (category == null || category.deleted) {
        final life = target[('category', 'life')];
        if (life == null || life.deleted) {
          if (category != null && current[category.key]?.deleted == false) {
            quarantine(category.key);
            continue;
          }
          throw const S3Error('默认分类不可用，请先恢复分类');
        }
        fix('categoryId', 'category', 'life');
      }
      String? resolve(String owner, String label) {
        final cause =
            retired[(owner, label)] ?? aliases[(owner, label.toLowerCase())];
        if (cause == null) return label;
        causes.add(cause);
        return cause.deleted ? null : cause.key.$2;
      }

      final owner = p['projectId'] as String;
      p['labels'] = resolveTagList(
        List<String>.from(p['labels']),
        owner,
        resolve,
      )..sort();
      p['repeatConfig'] = resolveInstanceTags(
        Json.from(p['repeatConfig']),
        owner,
        resolve,
      );
    }
    if (canonical(p) == canonical(e.payload)) continue;
    for (final c in causes) {
      final time = c.payload['deletedAt'] ?? c.payload['updatedAt'] ?? 0;
      if (time > p['updatedAt']) p['updatedAt'] = time;
    }
    target[k] = S3Entity(
      k,
      p,
      increment(joined([e.vector, ...causes.map((v) => v.vector)]), writer),
    );
  }
}

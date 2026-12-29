// Causal merge and conflict quarantine for per-device snapshots.
// Re-read the live rows after network I/O inside BEGIN IMMEDIATE. Persist
// their exact clocks before PUT so a crash cannot reuse a clock for new data.
import 'dart:convert';
import 'delta_decisions.dart';
import '../database/delta_queue.dart';
import '../../domain/services/tag_references.dart';
import '../repositories/task_repository.dart';
import '../backup/backup_service.dart';
import 's3_wire.dart';
import 's3_codec.dart';

typedef Entities = Map<KeyId, S3Entity>;

/// An unresolved decision retains all candidates, even after a peer resolves.
class S3Conflict {
  S3Conflict(
    this.local,
    this.others,
    this.created, {
    this.cycle = false,
    this.quarantined = false,
  });
  final S3Entity? local;
  final List<S3Entity> others;
  final int created;
  final bool cycle, quarantined;
  bool get finalPurge =>
      local?.payload['purgedAt'] != null ||
      others.any((e) => e.payload['purgedAt'] != null);
  bool canChoose(S3Entity item) => finalPurge
      ? item.payload['purgedAt'] != null
      : !quarantined || item.deleted;
  KeyId get key => others.first.key;
  Json toJson() => {
    'local': local?.toJson(),
    'others': others.map((e) => e.toJson()).toList(),
    'created': created,
    'cycle': cycle,
    if (quarantined) 'quarantined': true,
  };
  factory S3Conflict.parse(Json p) => S3Conflict(
    p['local'] == null ? null : S3Entity.parse(p['local']),
    [for (final e in p['others']) S3Entity.parse(e)],
    p['created'],
    cycle: p['cycle'] == true,
    quarantined: p['quarantined'] == true,
  );
}

// Never join equal digests before removing ancestors. A join may invent a
// concurrent live version even when every original was independently deleted.
List<S3Entity> _frontier(Iterable<S3Entity> raw) {
  final unique = <String, S3Entity>{};
  for (final e in raw) {
    final key = canonical(e.vector);
    checkS3(!unique.containsKey(key) || unique[key]!.digest == e.digest);
    unique[key] = e;
  }
  return unique.values
      .where((e) => !unique.values.any((v) => dominates(v.vector, e.vector)))
      .toList();
}

List<S3Entity> _byContent(Iterable<S3Entity> all) {
  final result = <String, S3Entity>{};
  for (final e in all) {
    result.putIfAbsent(e.digest, () => e);
  }
  return result.values.toList();
}

// Old v1 deduplication could create X{A:1,B:1} from two live replicas.
// A single descendant cannot cover both parts after independent deletes.
// Keep the original for inspection; never infer two originals by splitting it.
bool _unprovenJoin(S3Entity e, List<S3Entity> versions) {
  if (e.deleted || e.vector.length < 2) return false;
  final dead = versions.where((v) => v.deleted).toList();
  return dead.length > 1 &&
      e.vector.entries.every(
        (part) => dead.any((d) => (d.vector[part.key] ?? 0) > part.value),
      );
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
  final evidence = <KeyId, List<S3Entity>>{};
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
    final baseline = S3Baseline(
      source,
      rows,
      conflicts,
      j['migrated'],
      j['sequence'],
    );
    for (final row in j['evidence'] ?? const []) {
      final e = S3Entity.parse(row);
      (baseline.evidence[e.key] ??= []).add(e);
    }
    return baseline;
  }
  void persist(TaskRepository r) => r.writeS3State(source, {
    'entities': entityList(rows),
    if (evidence.isNotEmpty)
      'evidence': [
        for (final group in evidence.values)
          for (final e in group) e.toJson(),
      ],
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
          : S3Entity(
              k,
              p,
              increment(
                joined([
                  if (old != null) old.vector,
                  for (final e in evidence[k] ?? <S3Entity>[]) e.vector,
                ]),
                writer,
              ),
            );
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
    if ((jsonDecode(legacy) as Map)['version'] != BackupService.version) {
      throw const FormatException('Unsupported legacy version');
    }
    final decoded = BackupService(repo).decode(legacy);
    if (decoded.habits.rows.isNotEmpty) throw const S3Error('请从个人备份导入习惯');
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
  Map<KeyId, S3Conflict>? preview,
  Map<KeyId, String>? choices,
  void Function(S3Conflict conflict, S3Entity selected)? onHistoryChoice,
  int previousSequence = 0,
  Set<String> initialFolders = const {},
  List<List<String>>? atomicGroups,
  Set<String> heldTasks = const {},
}) {
  return repo.runInTransaction(() {
    final state = S3Baseline.read(repo, source);
    final delta =
        atomicGroups != null ||
        repo.ledger.get(source, 'delta:enabled') != null;
    final local = snapshotRows(repo, delta: delta);
    for (final id in heldTasks) {
      final key = ('task', id);
      final old = state.rows[key];
      if (old == null) {
        local.remove(key);
      } else {
        local[key] = old.payload;
      }
    }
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
    final locked = repo.httpLocked..addAll(heldTasks.map((id) => ('task', id)));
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
      if (here?.digest != conflict.local?.digest ||
          selected != null &&
              !conflict.others.any((e) => e.digest == selected.digest)) {
        throw const S3Error('本地内容已变化，请重新同步后再选择');
      }
      final chosen = selected ?? here;
      if (chosen != null && !conflict.canChoose(chosen)) {
        throw const S3Error('旧版本待核对，不能恢复原任务，请另存为新任务');
      }
      if (chosen == null) throw const S3Error('此设备还没有本地版本');
      final vector = joined([
        if (here != null) here.vector,
        ...conflict.others.map((e) => e.vector),
      ]);
      target[k] = S3Entity(k, chosen.payload, increment(vector, writer));
      if (k.$1 == 'task') repo.chooseHistoryBranch(source, k.$2, chosen.digest);
      repo.recordS3Decision(source, conflict.toJson(), target[k]!.toJson());
      state.pending.remove(k);
      state.evidence.remove(k);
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
        final raw = [
          if (!inherited && here != null) here,
          ...incoming,
          ...?old?.others,
          ...?state.evidence[k],
        ];
        final frontier = _frontier(raw);
        final finalPurge = raw
            .where((e) => e.payload['purgedAt'] != null)
            .firstOrNull;
        if (finalPurge != null &&
            !frontier.any((e) => e.payload['purgedAt'] != null)) {
          frontier.add(finalPurge);
        }
        final suspect = frontier
            .where((e) => _unprovenJoin(e, frontier))
            .toList();
        final quarantined =
            suspect.isNotEmpty ||
            old?.quarantined == true ||
            finalPurge != null;
        final candidates = _byContent(frontier);
        // A prior unresolved choice stays visible after another device chooses,
        // unless it has been superseded by deletion on every surviving branch.
        if (old != null &&
            !quarantined &&
            candidates.every((e) => !e.deleted)) {
          for (final e in [?here, ...old.others]) {
            if (!candidates.any((v) => v.digest == e.digest)) candidates.add(e);
          }
        }
        final deleted = candidates.where((e) => e.deleted).toList();
        if (deleted.isNotEmpty &&
            (quarantined || deleted.length == candidates.length)) {
          final tombstone =
              deleted.where((e) => e.payload["purgedAt"] != null).firstOrNull ??
              deleted.first;
          target[k] = tombstone;
          final others = candidates
              .where((e) => e.digest != tombstone.digest)
              .toList();
          if (others.isNotEmpty) {
            state.pending[k] = S3Conflict(
              tombstone,
              others,
              old?.created ?? now,
              quarantined: quarantined,
            );
          } else {
            state.pending.remove(k);
          }
          state.evidence.remove(k);
          continue;
        }
        state.evidence.remove(k);
        if (frontier.length > candidates.length) {
          state.evidence[k] = frontier;
        }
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
            if (preview == null) {
              if (k.$1 == 'task') {
                repo.chooseHistoryBranch(
                  source,
                  k.$2,
                  candidates.single.digest,
                );
              }
              repo.recordS3Decision(
                source,
                old.toJson(),
                candidates.single.toJson(),
              );
            }
          }
          state.pending.remove(k);
        } else {
          final others = candidates
              .where((e) => e.digest != here?.digest)
              .toList();
          if (others.isNotEmpty) {
            final matching = candidates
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
    if (preview != null) {
      preview.addAll(state.pending);
      return (
        pulled: 0,
        entities: entityList(target),
        conflicts: state.pending.length,
        sequence: state.sequence,
      );
    }
    if (choices != null && state.pending.isNotEmpty) {
      for (final entry in state.pending.entries.toList()) {
        final k = entry.key, c = entry.value;
        final versions = [if (c.local != null) c.local!, ...c.others];
        final choice = choices[k];
        final copy =
            choice != null && choice.startsWith('copy:') && c.quarantined;
        if (copy) {
          final original = versions.singleWhere(
            (e) => e.digest == choice.substring(5),
          );
          final id = repo.copyFileCandidate(original);
          final t = repo.findById(id)!;
          target[('task', id)] = S3Entity(
            ('task', id),
            encodeTask(t),
            {writer: 1},
          );
        }
        final selected = copy
            ? c.local
            : versions.where((e) => e.digest == choice).firstOrNull;
        if (selected == null || !c.canChoose(selected)) {
          throw const S3Error('请重新核对并处理全部冲突');
        }
        onHistoryChoice?.call(c, selected);
        target[k] = S3Entity(
          k,
          selected.payload,
          increment(
            joined([
              ...versions.map((v) => v.vector),
              ...?state.evidence[k]?.map((e) => e.vector),
            ]),
            writer,
          ),
        );
        repo.recordS3Decision(source, c.toJson(), target[k]!.toJson());
        state.evidence.remove(k);
        state.pending.remove(k);
      }
      _repair(target, current, state.pending, locked, writer, now);
      if (state.pending.isNotEmpty) throw const S3Error('所选版本会造成引用冲突，请重新选择');
    }
    if (atomicGroups != null) {
      retainAtomicChoices(
        repo,
        source,
        atomicGroups,
        current,
        target,
        state.pending,
      );
    }
    if (atomicGroups != null && state.pending.isNotEmpty) {
      final held = {
        for (final key in state.pending.keys) jsonEncode([key.$1, key.$2]),
      };
      var more = true;
      while (more) {
        final count = held.length;
        for (final group in atomicGroups) {
          if (group.any(held.contains)) held.addAll(group);
        }
        more = held.length > count;
      }
      for (final k in target.keys.toList()) {
        if (!held.contains(jsonEncode([k.$1, k.$2])) ||
            target[k]?.payload['purgedAt'] != null) {
          continue;
        }
        final local = current[k];
        if (local == null) {
          target.remove(k);
        } else {
          target[k] = local;
        }
      }
    }
    final changes = target.values
        .where((e) => current[e.key]?.digest != e.digest)
        .toList();
    repo.applyS3Rows(changes, delta: delta);
    if (atomicGroups != null) DeltaQueue.discardReceiveKeys(repo.ledger.db);
    if (changes.isNotEmpty) {
      final stored = snapshotRows(repo, delta: delta);
      for (final e in changes) {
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

  // A child created on an offline replica does not advance its parent's
  // vector. Resolve the relation before generic dangling-reference repair.
  // Preserve the entire changed component as evidence rather than publishing
  // a fabricated root task or silently applying only half of a subtree.
  final protected = <KeyId>{};
  final children = <KeyId, List<KeyId>>{};
  for (final entry in target.entries) {
    if (entry.key.$1 != 'task' || entry.value.deleted) continue;
    final parent = entry.value.payload['parentId'];
    if (parent is! String || parent.isEmpty) continue;
    final parentKey = ('task', parent);
    (children[parentKey] ??= []).add(entry.key);
    if (target[parentKey]?.deleted == true) {
      protected.add(parentKey);
    }
  }
  final queue = protected.toList();
  for (var i = 0; i < queue.length; i++) {
    final key = queue[i];
    for (final child in children[key] ?? const <KeyId>[]) {
      if (protected.add(child)) queue.add(child);
    }
    if (!conflicts.containsKey(key) && target.containsKey(key)) quarantine(key);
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

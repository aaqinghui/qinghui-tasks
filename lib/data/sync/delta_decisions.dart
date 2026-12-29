// Pending groups survive process exit without exposing part of a batch.
// Decisions and their other members become visible in one SQLite transaction.
// A new local edit invalidates the old evidence and requires another merge.
import 'dart:convert';
import '../repositories/task_repository.dart';
import 's3_wire.dart';
import 's3_codec.dart';
import 's3_merge.dart';

String _key(KeyId id) => jsonEncode([id.$1, id.$2]);
String _stamp(S3Conflict c) => s3Hash(canonical(c.toJson()));

/// Store only the affected connected components, never a second full replica.
void retainAtomicChoices(
  TaskRepository repo,
  String source,
  List<List<String>> groups,
  Entities current,
  Entities target,
  Map<KeyId, S3Conflict> pending,
) {
  final book = repo.ledger;
  book.clearPrefix(source, 'delta:group:');
  if (pending.isEmpty) {
    book.clearPrefix(source, 'delta:pick:');
    return;
  }
  final unresolved = {for (final k in pending.keys) _key(k)};
  for (final first in unresolved.toList()) {
    if (!unresolved.contains(first)) continue;
    final keys = {first};
    while (true) {
      final count = keys.length;
      for (final group in groups) {
        if (group.any(keys.contains)) keys.addAll(group);
      }
      if (keys.length == count) break;
    }
    unresolved.removeAll(keys);
    if (keys.length == 1) continue;
    final conflicts = [
      for (final c in pending.values)
        if (keys.contains(_key(c.key))) _stamp(c),
    ];
    final record = jsonEncode({
      'conflicts': conflicts,
      'base': {
        for (final k in keys) k: null,
        for (final e in current.entries)
          if (keys.contains(_key(e.key))) _key(e.key): e.value.digest,
      },
      'peers': [
        for (final e in target.entries)
          if (keys.contains(_key(e.key)) && !pending.containsKey(e.key))
            e.value.toJson(),
      ],
    });
    for (final stamp in conflicts) {
      book.put(source, 'delta:group:$stamp', record);
    }
  }
}

bool isStagedChoice(TaskRepository repo, String source, S3Conflict conflict) {
  final stamp = _stamp(conflict);
  return repo.ledger.get(source, 'delta:group:$stamp') != null &&
      repo.ledger.get(source, 'delta:pick:$stamp') != null;
}

/// While multiple choices remain, persist only the decision, not the task.
bool resolveAtomicChoice(
  TaskRepository repo,
  String source,
  String writer,
  S3Conflict conflict,
  S3Entity? selected,
) {
  final book = repo.ledger;
  final stamp = _stamp(conflict);
  final raw = book.get(source, 'delta:group:$stamp');
  if (raw == null) return false;
  const stale = S3Error('同组内容已变化，请重新同步后再选择');
  final chosen = selected ?? conflict.local;
  if (chosen == null || !conflict.canChoose(chosen)) throw stale;
  final Json record = jsonDecode(raw);
  final ids = List<String>.from(record['conflicts']);
  final all = {
    for (final row in repo.readS3Conflicts(source))
      _stamp(S3Conflict.parse(row)): S3Conflict.parse(row),
  };
  final current = snapshotRows(repo, delta: true);
  for (final e in (record['base'] as Json).entries) {
    final List key = jsonDecode(e.key);
    final business = (key.first as String, key.last as String);
    final local = current[business];
    if ((local == null ? null : s3Hash(canonical(local))) != e.value ||
        repo.httpLocked.contains(business)) {
      throw stale;
    }
  }
  if (!all.keys.toSet().containsAll(ids)) throw stale;
  book.put(source, 'delta:pick:$stamp', chosen.digest);
  if (ids.any((id) => book.get(source, 'delta:pick:$id') == null)) return true;
  for (final id in ids) {
    final c = all[id]!;
    final digest = book.get(source, 'delta:pick:$id');
    final candidate = c.others.where((e) => e.digest == digest).firstOrNull;
    if (candidate == null && digest != c.local?.digest) throw stale;
    mergeS3(repo, source, writer, [], decision: c, selected: candidate);
  }
  final peers = [for (final row in record['peers']) S3Entity.parse(row)];
  if (peers.isNotEmpty) {
    mergeS3(repo, source, writer, peers);
    final stored = snapshotRows(repo, delta: true);
    for (final e in peers) {
      if (s3Hash(canonical(stored[e.key])) != e.digest) throw stale;
    }
  }
  for (final id in ids) {
    book.put(source, 'delta:group:$id', null);
    book.put(source, 'delta:pick:$id', null);
  }
  book.put(source, 'delta:idle', null);
  return true;
}

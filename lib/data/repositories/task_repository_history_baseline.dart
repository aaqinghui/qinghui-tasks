// v18 bound edits to the original millisecond and the raw repeat map.
// Preserve only provable aliases before an HTTP echo fills implicit fields.
// The portable proof contains no task text and never appears as an action.
part of 'task_repository.dart';

extension _LegacySeriesProofs on TaskRepository {
  static const _checked = 'inherited-series-proof-v1';
  static const _defaults = ['enabled', 'interval', 'type', 'until'];

  void _preserveLegacySeries() {
    if (_historySetting(_checked) != null ||
        _db.select('SELECT 1 FROM task_history_events LIMIT 1').isEmpty) {
      return;
    }
    runInTransaction(() {
      if (_historySetting(_checked) != null) return;
      final inherited = _db.select("""SELECT DISTINCT task_id,
        json_extract(body,'\$.seriesGeneration') AS original
        FROM task_history_events e WHERE original_day IS NOT NULL
        AND json_extract(body,'\$.seriesGeneration') LIKE 'baseline-%'
        AND NOT EXISTS(SELECT 1 FROM task_history_events h WHERE h.task_id=e.task_id
          AND h.kind IN ('create','repeat'))
        AND NOT EXISTS(SELECT 1 FROM history_outcomes o WHERE o.id=e.id)""");
      var needsProof = false;
      for (final row in inherited) {
        final id = row['task_id'];
        final original = row['original'];
        if (id is! String || original is! String) continue;
        final task = findById(id);
        if (task == null || task.purged || !task.repeats) continue;
        final canonical = _baseline(id, series: true);
        if (canonical == null ||
            original == canonical ||
            !canonical.startsWith('baseline-')) {
          continue;
        }
        final exact = task.createdAt.millisecondsSinceEpoch;
        if (exact < 0) continue;
        // Some transitional builds wrote a normalized map at full precision.
        // Only accept a form that reproduces the stored immutable identity.
        final omitted = [
          for (final k in _defaults)
            if (!task.repeatConfig.containsKey(k)) k,
        ];
        if (_legacyIdentity(task, exact, omitted) != original) {
          omitted.clear();
          if (_legacyIdentity(task, exact, omitted) != original) {
            if (!_hasLegacySeriesProof(task, original, canonical)) {
              needsProof = true;
            }
            continue;
          }
        }
        final key = s3Hash(
          jsonEncode([
            'seriesBaseline',
            id,
            original,
            canonical,
            exact,
            omitted,
          ]),
        );
        if (_db.select('SELECT 1 FROM task_history_events WHERE id=?', [
          key,
        ]).isNotEmpty) {
          continue;
        }
        _insertFact({
          'schema': 1,
          'kind': 'seriesBaseline',
          'eventId': key,
          'operationId': key,
          'ordinal': 0,
          'mutationId': key,
          'taskId': id,
          'source': 'unknown',
          'actorRef': 'unknown',
          'committedAtUtc': exact,
          'occurredAtUtc': exact,
          'seriesGeneration': original,
          'from': omitted,
          'to': canonical,
        });
      }
      // An older peer may already have passed the proof while its decoder
      // could not accept it. Replay once with the newly negotiated reader.
      if (needsProof) {
        _db.execute(
          "UPDATE task_history_settings SET value='0' WHERE name LIKE 'cursor:%'",
        );
      }
      _setHistorySetting(_checked, '1');
    });
  }

  String _legacyIdentity(Task task, int millis, Iterable<String> omitted) {
    final raw = Map.of(taskRepeatPayload(task)!)..remove('instances');
    for (final name in omitted) {
      raw.remove(name);
    }
    final identity = jsonEncode([
      task.id,
      millis,
      task.repeatKind.wireValue,
      task.repeatInterval,
      task.dueDate == null ? null : isoDate(task.dueDate!),
      _canonicalJson(raw),
    ]);
    return 'baseline-${s3Hash(identity)}';
  }

  bool _hasLegacySeriesProof(Task task, String expected, String canonical) {
    if (!task.repeats) return false;
    final millis = task.createdAt.millisecondsSinceEpoch;
    for (final row in _db.select(
      """SELECT body FROM task_history_events e
      WHERE task_id=? AND kind='seriesBaseline' AND NOT EXISTS(
        SELECT 1 FROM history_outcomes o WHERE o.id=e.id)""",
      [task.id],
    )) {
      final proof = jsonDecode(row['body'] as String) as Map;
      if (proof['seriesGeneration'] != expected || proof['to'] != canonical) {
        continue;
      }
      final original = proof['occurredAtUtc'] as int;
      if (millis != original && millis != original - original.remainder(1000)) {
        continue;
      }
      final omitted = (proof['from'] as List).cast<String>();
      // A mapping never grants recovery alone. Recompute the v18 identity
      // from the current rule and the attested representation details.
      if (omitted.every(_defaults.contains) &&
          _legacyIdentity(task, original, omitted) == expected) {
        return true;
      }
    }
    return false;
  }
}

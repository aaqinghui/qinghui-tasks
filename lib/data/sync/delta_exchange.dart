// Glue between causal file merges and immutable incremental publications.
// Only the exact frozen requests can leave the transfer-undo queue. Receiving
// a peer's version must not create a second remote copy of that version.
part of 'file_sync_service.dart';

bool _emptyFacts(Json? root) {
  if (root == null) return true;
  return HistoryBundle.parse(root['inline']).isEmpty &&
      _refs(root, 'text').isEmpty;
}

void _projectWriter(
  List<Json> target,
  Entities previous,
  List<S3Entity> remote,
) {
  final known = {
    for (final e in remote) canonical([e.key.$1, e.key.$2, e.vector, e.digest]),
  };
  final next = <Json>[];
  for (final e in target) {
    final key = (e['kind'] as String, e['id'] as String);
    if (!known.contains(
      canonical([key.$1, key.$2, e['vector'], e['digest']]),
    )) {
      next.add(e);
    } else if (previous.containsKey(key)) {
      // Keep this writer's existing contribution until explicit redaction.
      // A previously published task must never reappear after final purge.
      next.add(e['payload']['purgedAt'] != null ? e : previous[key]!.toJson());
    }
  }
  target
    ..clear()
    ..addAll(next);
}

List<String> _undoRequests(SyncLedger ledger, SyncLease ticket, String raw) {
  final Json slot = jsonDecode(raw);
  final ids = {
    for (final Json e in slot['entities'])
      if (e['kind'] == 'task' && e['payload']['deletedAt'] != null)
        e['id']: e['payload']['deletedAt'],
  };
  return [
    for (final row in ledger.db.select(
      '''SELECT u.request,u.entity,t.deleted_at FROM transfer_undo u
         JOIN tasks t ON t.id=u.entity JOIN sync_outbox q ON q.mutation_id=u.request
         WHERE u.channel=? AND u.target=? AND u.confirmed=0 AND q.operation='delete'
         AND t.deleted_at IS NOT NULL''',
      [ticket.channel, ticket.source],
    ))
      if (ids[row['entity']] == row['deleted_at']) row['request'] as String,
  ];
}

extension _DeltaExchange<C extends FileLocation> on FileSyncService<C> {
  // Move only business baselines and local work, never permission keys,
  // cached private blocks, writer credentials or the old automatic flag.
  void _moveDeltaBaseline(String old, String next, String? witnessed) {
    final db = ledger.db;
    if (ledger.get(old, 'upload') != witnessed) throw deltaInvalid;
    if (witnessed != null) {
      final Json oldFlight = jsonDecode(witnessed);
      if (oldFlight['attempted'] == true) {
        for (final request in oldFlight['requests']) {
          db.execute(
            'UPDATE transfer_undo SET confirmed=1 WHERE request=? AND target=? AND channel=?',
            [request, old, ledger.lease.channel],
          );
        }
        DeltaQueue.confirm(
          ledger,
          old,
          List<String>.from(oldFlight['intents']),
        );
      }
      ledger.put(old, 'upload', null);
    }
    db.execute('UPDATE s3_state SET source=? WHERE source=?', [next, old]);
    db.execute(
      "UPDATE sync_local_state SET source=? WHERE source=? AND name GLOB 'delta:q:*'",
      [next, old],
    );
    db.execute(
      'UPDATE transfer_undo SET target=? WHERE target=? AND channel=? AND confirmed=0',
      [next, old, ledger.lease.channel],
    );
    ledger.clearPrefix(old, 'delta:');
  }

  Future<bool> _publishDelta(
    C c,
    DeltaStore client,
    SyncLease ticket,
    Json flight,
  ) async {
    bool valid() =>
        repo.validHistoryFence((
          epoch: flight['fence'],
          expiry: flight['expiry'],
        )) &&
        repo.historyTextAllowed(c.source) == flight['authorized'];
    void check() {
      ledger.guard(ticket);
      final raw = ledger.get(c.source, 'upload');
      if (raw == null || jsonDecode(raw)['tip'] != flight['tip']) {
        throw deltaInvalid;
      }
      if (flight['epoch'] != ticket.epoch || !valid()) {
        throw const S3Error('授权已变化，请核对原位置');
      }
    }

    ledger.guard(ticket);
    if (!valid()) {
      // Never retry revoked material. If no commit was attempted the durable
      // local rows can be frozen again with the new authorization.
      if (flight['attempted'] != true) {
        ledger.put(c.source, 'upload', null);
        return false;
      }
      final Json tip = jsonDecode(flight['tip']);
      await client.list();
      final replica = client.replicas[tip['writer']];
      if (replica == null ||
          replica.chain.elementAtOrNull((tip['seq'] as int) - 1) !=
              s3Hash(flight['tip'])) {
        throw const S3Error('授权已变化，原上传结果待核对');
      }
    } else {
      try {
        await client.publish(flight, check: check);
      } finally {
        client.guard = () => ledger.guard(ticket);
      }
    }
    repo.runInTransaction(() {
      ledger.guard(ticket);
      final raw = ledger.get(c.source, 'upload');
      if (raw == null || jsonDecode(raw)['tip'] != flight['tip']) {
        throw deltaInvalid;
      }
      for (final request in flight['requests']) {
        ledger.db.execute(
          'UPDATE transfer_undo SET confirmed=1 WHERE confirmed=0 AND channel=? AND target=? AND request=?',
          [ticket.channel, ticket.source, request],
        );
      }
      DeltaQueue.confirm(
        ledger,
        c.source,
        List<String>.from(flight['intents']),
      );
      ledger.put(c.source, 'upload', null);
    });
    return true;
  }
}

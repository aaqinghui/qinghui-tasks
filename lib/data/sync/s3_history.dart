// Device snapshot v2 commits structured activity and the task in one PUT.
// Small fact sets stay inline. Large histories and optional private text use
// immutable blocks in a writer-owned namespace, published before their root.
part of 'file_sync_service.dart';

/// The task snapshot committed, but a recoverable history operation needs attention.
class S3HistoryWarning extends S3Error {
  const S3HistoryWarning(super.message);
}

class _HistoryInput {
  _HistoryInput(
    this.pages,
    this.authorized,
    this.bySlot,
    this.missing,
    this.deferred,
    this.verified,
    this.fence,
    this.idleRevision,
    this.unreadableDirectories,
    this.verifiedWriter,
  );
  final List<HistoryBundle> pages;
  final List<(_Slot, HistoryBundle)> bySlot;
  final bool authorized;
  final Set<String> missing, deferred, verified;
  final String? idleRevision;
  final String? verifiedWriter;
  final Set<String> unreadableDirectories;
  bool get missingText => missing.isNotEmpty;
  final ({int epoch, int? expiry}) fence;

  // A switch can resolve a conflict in the confirmation dialog, before
  // the normal pending-conflict store exists. Capture the original local
  // branch before applying remote task rows and decide after facts arrive.
  final _choices = <String, String>{};
  void stageChoice(
    TaskRepository repo,
    String source,
    S3Conflict conflict,
    S3Entity selected,
  ) {
    if (selected.key.$1 != 'task' || conflict.finalPurge) return;
    final task = selected.key.$2;
    final local = conflict.local;
    if (local != null) repo.refreshLocalCandidate(source, task, local.digest);
    for (final (slot, data) in bySlot) {
      for (final row in slot.entities.where((v) => v.key == selected.key)) {
        if (!conflict.others.any((other) => other.digest == row.digest) &&
            row.digest != local?.digest) {
          continue;
        }
        repo.markHistoryCandidate(
          source,
          task,
          row.digest,
          data.events
              .where((e) => e['taskId'] == task)
              .map((e) => e['eventId'] as String),
        );
      }
    }
    _choices[task] = selected.digest;
  }

  void importPages(TaskRepository repo, String source) {
    // Purges and clears always win, including while another task is unresolved.
    // All phases share the business transaction. Sweep exactly once when
    // obtaining the final export below, never once per private version.
    final removals = [for (final page in pages) ...page.redactions];
    if (removals.isNotEmpty) {
      repo.mergeHistory(
        HistoryBundle(redactions: removals),
        target: source,
        cleanAfter: false,
      );
    }
    for (final page in pages) {
      if (page.events.isNotEmpty) {
        repo.mergeHistory(
          HistoryBundle(events: page.events),
          target: source,
          cleanAfter: false,
        );
      }
    }
    // Several slots can carry the same ID with different deadlines. Preserve
    // the normal conflict and content checks across batch boundaries.
    final batch = <String, Json>{};
    void flush() {
      if (batch.isEmpty) return;
      repo.mergeHistory(
        HistoryBundle(texts: batch.values.toList()),
        target: source,
        cleanAfter: false,
      );
      batch.clear();
    }

    for (final page in pages) {
      for (final row in page.texts) {
        final id = row['id'] as String;
        if (batch.length >= 256 || batch.containsKey(id)) flush();
        batch[id] = row;
      }
    }
    flush();
    for (final choice in _choices.entries) {
      repo.chooseHistoryBranch(source, choice.key, choice.value);
    }
    if (authorized) repo.acceptHistoryPages(source, verified);
  }

  _HistoryOutput merge(
    TaskRepository repo,
    String source,
    String writer,
    int conflicts,
    Json? own, {
    bool delta = false,
  }) {
    final disputed = repo.disputedHistoryTasks;
    final local = <String, Set<String>>{};
    if (conflicts > 0) {
      for (final c in repo.readS3Conflicts(source)) {
        final here = c['local'];
        if (here is! Map || here['kind'] != 'task') continue;
        final task = here['id'] as String;
        repo.refreshLocalCandidate(source, task, here['digest'] as String);
      }
      for (final (slot, data) in bySlot) {
        for (final e in slot.entities.where(
          (e) => e.key.$1 == 'task' && disputed.contains(e.key.$2),
        )) {
          repo.markHistoryCandidate(
            source,
            e.key.$2,
            e.digest,
            data.events
                .where((r) => r['taskId'] == e.key.$2)
                .map((r) => r['eventId'] as String),
          );
        }
      }
      for (final id in disputed) {
        local[id] = repo.localHistoryCandidate(source, id);
      }
    }
    importPages(repo, source);
    final history = repo.historyBundle(target: source);
    if (delta) {
      final peerEvents = <String>{}, mine = <String>{};
      final peerRedactions = <String>{}, published = <String>{};
      for (final (slot, page) in bySlot) {
        final isMine = slot.device.writer == writer;
        for (final e in page.events) {
          (isMine ? mine : peerEvents).add(e['eventId']);
        }
        for (final r in page.redactions) {
          (isMine ? published : peerRedactions).add(canonical(r));
        }
      }
      peerEvents.removeAll(mine);
      peerRedactions.removeAll(published);
      history.events.removeWhere((e) => peerEvents.contains(e['eventId']));
      history.redactions.removeWhere(
        (r) => peerRedactions.contains(canonical(r)),
      );
    }
    if (delta) sortDeltaFacts(history.events, history.redactions);
    final hidden = {
      for (final e in history.events)
        if (disputed.contains(e['taskId']) &&
            local[e['taskId']]?.contains(e['eventId']) != true)
          e['eventId'],
    };
    history.events.removeWhere((e) => hidden.contains(e['eventId']));
    history.texts.removeWhere((e) => hidden.contains(e['id']));
    final blocks = <String, String>{};
    List<String> pack(HistoryBundle bundle) {
      final ids = <String>[];
      for (final part in bundle.pack()) {
        final id = s3Hash(part);
        ids.add(id);
        blocks[id] = part;
      }
      return ids;
    }

    final facts = HistoryBundle(
      events: history.events,
      redactions: history.redactions,
    );
    final small =
        delta || utf8.encode(jsonEncode(facts.toJson())).length <= 65536;
    final manifest = <String, dynamic>{
      'version': 1,
      'inline': small ? facts.toJson() : null,
      'blocks': small ? <String>[] : pack(facts),
      'text': <String>[],
    };
    if (own != null && unreadableDirectories.contains(writer)) {
      // Do not replace, forget or collect unverified live references.
      return _HistoryOutput({...own, ...manifest}, blocks);
    }
    final stamp = repo.historyClearStamp;
    final cleared = stamp != null && stamp != own?['clearStamp'];
    final groups = <Json>[];
    final invalid = repo.invalidHistoryTextIds;
    final keepIds = <String>{};
    final visible = {
      if (authorized)
        for (final event in history.events)
          if (event['text'] == true) event['eventId'] as String,
    };
    var mixedPending = false;
    var inspectedLegacy = false;
    final canReuse =
        verifiedWriter == writer && fence.epoch == repo.historyEpoch;
    if (own != null && !cleared) {
      for (final page in _textGroups(own)) {
        final ids = (page['ids'] as List).cast<String>();
        final parts = (page['parts'] as List).cast<String>();
        final stored = parts.join();
        if (ids.length != 1) inspectedLegacy = true;
        // Immutable local text can retain its published digest only while
        // the same writer, retention epoch and visible event still match.
        final reusable =
            canReuse && ids.length == 1 && visible.contains(ids.single);
        if (authorized &&
            !reusable &&
            !missing.contains(stored) &&
            !deferred.contains(stored)) {
          continue;
        }
        // Older senders packed unrelated versions together. Without consent
        // a partially revoked page cannot be repacked or safely discarded.
        if (ids.isNotEmpty && ids.every(invalid.contains)) continue;
        if (ids.isEmpty ? invalid.isNotEmpty : ids.any(invalid.contains)) {
          mixedPending = true;
        }
        groups.add(page);
        keepIds.addAll(ids);
      }
    }
    repo.holdHistoryPages(
      source,
      writer,
      mixedPending,
      inspectedLegacy: inspectedLegacy,
    );
    if (authorized) {
      visible.removeAll(keepIds);
      // Each version has a separate lifetime. A later GC can unlink exactly
      // one version without examining plaintext or re-enabling read consent.
      for (final row in repo.historyTextRows(visible)) {
        if (utf8.encode(jsonEncode(row)).length >
            HistoryBundle.maxTotal - 2048) {
          missing.add('oversize');
          continue;
        }
        groups.add({
          'ids': [row['id']],
          'parts': pack(HistoryBundle(texts: [row])),
        });
      }
    }
    return _HistoryOutput({
      'clearStamp': ?stamp,
      ...manifest,
      ..._directory(groups, blocks),
    }, blocks);
  }
}

class _HistoryOutput {
  _HistoryOutput(this.root, this.blocks);
  final Json? root;
  final Map<String, String> blocks;
}

String _blockKey(FileLocation c, String writer, String digest) {
  if (c.channel == 'webdav') return 'history-$writer-$digest.json';
  final key = c.legacyKey!;
  return digest.startsWith('index-')
      ? '$key.sync/history/v1/index/$writer/${digest.substring(6)}.json'
      : '$key.sync/history/v1/blocks/$writer/$digest.json';
}

List<Json> _textGroups(Json root) {
  final rows = root['textPages'];
  final old = _partIds(root['text']);
  if (rows == null) {
    return old.isEmpty
        ? []
        : [
            {'ids': <String>[], 'parts': old},
          ];
  }
  checkS3(rows is List && rows.length <= 100000 && old.isEmpty);
  final result = <Json>[];
  for (final page in rows as List) {
    checkS3(
      page is Json &&
          page.length == 2 &&
          page['ids'] is List &&
          (page['ids'] as List).length <= 128 &&
          (page['ids'] as List).every(
            (v) => v is String && v.isNotEmpty && v.length <= 512,
          ),
    );
    checkS3(_partIds(page['parts']).isNotEmpty);
    result.add(page as Json);
  }
  return result;
}

List<String> _refs(Json root, String key) => key == 'text'
    ? [
        if (root.containsKey('textIndex'))
          ..._partIds(root['textIndex']).map(_indexId),
        for (final group in _textGroups(root)) ..._partIds(group['parts']),
      ]
    : _partIds(root[key]);
List<String> _partIds(Object? values) {
  checkS3(
    values is List &&
        values.length <= HistoryBundle.maxTotal ~/ HistoryBundle.partBytes,
  );
  final ids = (values as List).cast<String>();
  checkS3(ids.every((id) => RegExp(r'^[0-9a-f]{64}$').hasMatch(id)));
  return ids;
}

// Do not capture the transfer guard or native SQLite handle in a worker isolate.
Future<HistoryBundle> _unpackHistory(List<String> parts) =>
    Isolate.run(() => HistoryBundle.unpack(parts));

Future<_HistoryInput> _readHistory(
  FileStore client,
  FileLocation c,
  List<_Slot> slots,
  bool authorized,
  TaskRepository repo, {
  int budget = HistoryBundle.maxTotal,
  void Function()? guard,
  String? idleRevision,
  String? verifiedWriter,
  int? auditSequence,
  String? ownWriter,
  void Function(HistoryBundle)? verifyForRemoval,
}) async {
  // A receipt proves an earlier download, not that the local copy survived
  // expiry. A destructive read visits every page, discarding it after use.
  final removing = verifyForRemoval != null;
  if (removing) {
    checkS3(
      idleRevision == null && verifiedWriter == null && auditSequence == null,
    );
  }
  final fence = repo.historyFence();
  void check() {
    guard?.call();
    if (!repo.validHistoryFence(fence) ||
        repo.historyTextAllowed(c.source) != authorized) {
      throw const S3Error("历史数据或授权已变化，请重新同步");
    }
  }

  final missing = <String>{};
  final unreadableDirectories = <String>{};
  final sources = <(_Slot, HistoryBundle)>[];
  final pages = <HistoryBundle>[];
  final read = <String, HistoryBundle>{};
  final totals = {'blocks': 0, 'text': 0};
  final deferred = <String>{}, verified = <String>{};
  final completed = !removing && authorized && idleRevision == null
      ? repo.verifiedHistoryPages(c.source)
      : <String>{};
  final todo = <(_Slot, Json, String)>[], known = <(_Slot, Json, String)>[];
  final structural = <(_Slot, Json, String)>[];
  try {
    for (final slot in slots) {
      final m = slot.history;
      if (m == null) {
        // A valid v1 device has no history root, which differs from an
        // unverified v2 root or a failed read.
        sources.add((slot, HistoryBundle()));
        continue;
      }
      checkS3(
        m.keys.every(
              const {
                'inline',
                'blocks',
                'text',
                'version',
                'textPages',
                'textIndex',
                'clearStamp',
              }.contains,
            ) &&
            (m['clearStamp'] == null || m['clearStamp'] is String) &&
            m['version'] == 1 &&
            m.containsKey('inline'),
      );
      final facts = _refs(m, 'blocks');
      if (m.containsKey('textIndex')) {
        checkS3(
          !m.containsKey('textPages') &&
              _partIds(m['text']).isEmpty &&
              _partIds(m['textIndex']).isNotEmpty,
        );
        if ((slot.device.writer == ownWriter || authorized) &&
            !await _hydrateDirectory(client, c, slot, check)) {
          unreadableDirectories.add(slot.device.writer);
          missing.add('directory:${slot.device.writer}');
        }
      }
      _refs(m, 'text');
      checkS3((m['inline'] == null) == facts.isNotEmpty);
      if (m['inline'] != null) {
        final data = HistoryBundle.parse(m['inline']);
        checkS3(data.texts.isEmpty);
        if (removing) {
          verifyForRemoval(data);
        } else {
          pages.add(data);
          sources.add((slot, data));
        }
      }
      for (final group in [
        <String, dynamic>{'parts': facts},
        if (authorized && idleRevision == null) ..._textGroups(m),
      ]) {
        final section = group.containsKey('ids') ? 'text' : 'blocks';
        final chunks = _partIds(group['parts']);
        if (chunks.isEmpty) continue;
        final fingerprint = s3Hash(canonical([slot.device.writer, group]));
        if (section == 'blocks') {
          structural.add((slot, group, fingerprint));
        } else if (verifiedWriter == slot.device.writer ||
            completed.contains(fingerprint)) {
          completed.add(fingerprint);
          known.add((slot, group, fingerprint));
        } else {
          todo.add((slot, group, fingerprint));
        }
      }
    }
    // Load every new group ahead of a rotating sample of previously verified
    // immutable pages. Removal requests (no sequence) still verify every page.
    const auditLimit = 8;
    final offset = known.isEmpty || auditSequence == null
        ? 0
        : auditSequence * auditLimit % known.length;
    for (final (slot, group, fingerprint) in [
      ...structural,
      ...todo,
      if (auditSequence == null || known.length <= auditLimit)
        ...known
      else
        for (int i = 0; i < auditLimit; i++) known[(offset + i) % known.length],
    ]) {
      final section = group.containsKey('ids') ? 'text' : 'blocks';
      final chunks = _partIds(group['parts']);
      final key = section + chunks.join();
      final cached = read[key];
      if (cached != null) {
        if (section == 'blocks') {
          sources.add((slot, cached));
        } else {
          if ((group['ids'] as List).isNotEmpty) {
            checkS3(
              canonical(group['ids']) ==
                  canonical([for (final t in cached.texts) t['id']]),
            );
          }
          verified.add(fingerprint);
        }
        continue;
      }
      final encoded = <String>[];
      var bytes = removing ? 0 : totals[section]!;
      if (!removing && section == 'text' && bytes >= budget && bytes > 0) {
        if (!completed.contains(fingerprint)) deferred.add(chunks.join());
        continue;
      }
      for (final id in chunks) {
        check();
        final path = _blockKey(c, slot.device.writer, id);
        final part = await client.read(path);
        check();
        if (!removing &&
            part != null &&
            section == 'text' &&
            totals['text']! > 0 &&
            bytes + part.length > budget) {
          if (!completed.contains(fingerprint)) deferred.add(chunks.join());
          break;
        }
        if (part == null ||
            part.length > HistoryBundle.partBytes * 2 ||
            s3Hash(part) != id ||
            section == 'blocks' &&
                bytes + part.length > HistoryBundle.maxTotal) {
          if (section == 'text') {
            missing.add(chunks.join());
            break;
          }
          throw const S3Error('动态结构分块缺失、超限或损坏，已保留本机数据');
        }
        bytes += part.length;
        encoded.add(part);
      }
      if (encoded.length != chunks.length) continue;
      final HistoryBundle bundle;
      try {
        bundle = await _unpackHistory(encoded);
      } catch (_) {
        if (section == 'text') {
          missing.add(chunks.join());
          continue;
        }
        rethrow;
      }
      check();
      checkS3(
        section == 'blocks'
            ? bundle.texts.isEmpty
            : bundle.events.isEmpty && bundle.redactions.isEmpty,
      );
      if (section == 'text' && (group['ids'] as List).isNotEmpty) {
        checkS3(
          canonical(group['ids']) ==
              canonical([for (final t in bundle.texts) t['id']]),
        );
      }
      if (removing) {
        verifyForRemoval(bundle);
        continue;
      }
      totals[section] = bytes;
      read[key] = bundle;
      pages.add(bundle);
      if (section == 'blocks') {
        sources.add((slot, bundle));
      } else {
        verified.add(fingerprint);
      }
    }
    check();
    return _HistoryInput(
      pages,
      authorized,
      sources,
      missing,
      deferred,
      verified,
      fence,
      idleRevision,
      unreadableDirectories,
      verifiedWriter,
    );
  } on S3Error {
    rethrow;
  } catch (_) {
    throw const S3Error('动态清单损坏或版本不兼容');
  }
}

Future<void> _writeBlocks(
  FileStore client,
  FileLocation c,
  String writer,
  _HistoryOutput output,
  Json? own,
  void Function() checkAccess,
) async {
  if (output.blocks.isEmpty) return;
  if (c is S3Config) {
    c.checkKeyLength(migration: true);
  } else {
    c.checkKeyLength();
  }
  final previous = {
    if (own != null) ..._refs(own, 'blocks'),
    if (own != null) ..._refs(own, 'text'),
  };
  for (final entry in output.blocks.entries) {
    checkAccess();
    if (previous.contains(entry.key)) continue;
    final key = _blockKey(c, writer, entry.key);
    final prior = await client.read(key);
    if (prior == entry.value) continue;
    if (prior != null) throw const S3Error('历史分块内容不一致');
    checkAccess();
    await client.put(key, entry.value);
    checkAccess();
    if (await client.read(key) != entry.value) throw pendingUpload;
  }
}

// A removed writer can still own staged blocks from an interrupted publish.
// Do not clear its local cleanup hint until every known key is gone.
Future<void> _removeWriterBlocks(
  FileStore client,
  FileLocation c,
  String writer,
  Json? history,
  List<String> pending,
) async {
  for (final id in {
    if (history != null) ..._refs(history, 'blocks'),
    if (history != null) ..._refs(history, 'text'),
    ...pending,
  }) {
    final path = _blockKey(c, writer, id);
    await client.remove(path);
    if (await client.read(path) != null) {
      throw const S3HistoryWarning('设备已移除，远端历史分块仍待清理');
    }
  }
}

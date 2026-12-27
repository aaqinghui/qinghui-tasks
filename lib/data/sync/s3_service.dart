// S3 operations share a single secure profile and a device-bound writer.
// No profile fields enter the business backup. Validate every slot before
// committing and compare the actual remote content after uncertain PUTs.
import 'dart:async';
import 'dart:convert';
import 'dart:isolate';
import 'package:uuid/uuid.dart';
import '../../platform/agent_credentials.dart';
import '../database/qh_database.dart';
import '../repositories/task_repository.dart';
import 's3_codec.dart';
import 's3_merge.dart';
import 's3_wire.dart';
import 'history_bundle.dart';

part 's3_history.dart';
part 's3_history_directory.dart';

typedef S3Factory = S3Objects Function(S3Config, String, String);
typedef S3Result = ({int pulled, int pushed, int conflicts});

/// Counts only. UI confirmation never needs any remote payload or secret.
typedef S3Preview = ({int local, int remote, int differing, int deleted});
typedef ConfirmS3Target = Future<bool> Function(S3Preview preview);
typedef DeviceSlot = ({
  String writer,
  String binding,
  int time,
  int sequence,
  bool mine,
  String source,
});

class _Slot {
  _Slot(this.device, this.entities, this.history);
  final Json? history;
  final DeviceSlot device;
  final List<S3Entity> entities;
}

_Slot _decode(String text, String key, S3Config c, String mine) {
  try {
    final Json j = jsonDecode(text);
    final String writer = j['writerId'], binding = j['deviceBindingId'];
    checkS3(
      j['format'] == 'qinghui.tasks.s3.sync' &&
          (j['version'] == 1 && j.length == 8 ||
              j['version'] == 2 && j.length == 9 && j['history'] is Json) &&
          j['sourceFingerprint'] is String &&
          RegExp(r'^[a-f0-9]{64}$').hasMatch(j['sourceFingerprint']) &&
          s3Uuid.hasMatch(writer) &&
          s3Uuid.hasMatch(binding) &&
          key == c.slotKey(writer) &&
          j['sequence'] is int &&
          j['sequence'] > 0 &&
          j['writtenAt'] is int &&
          (j['writtenAt'] as int).abs() <= 8640000000000000 &&
          j['entities'] is List,
    );
    final keys = <KeyId>{};
    final entities = <S3Entity>[];
    var tasks = 0;
    for (final value in j['entities']) {
      final e = S3Entity.parse(value);
      checkS3(keys.add(e.key));
      if (e.key.$1 == 'task') checkS3(++tasks <= 100000);
      entities.add(e);
    }
    return _Slot(
      (
        writer: writer,
        binding: binding,
        time: j['writtenAt'] as int,
        sequence: j['sequence'] as int,
        mine: writer == mine,
        source: j['sourceFingerprint'] as String,
      ),
      entities,
      j['version'] == 2 ? j['history'] as Json : null,
    );
  } catch (_) {
    throw const S3Error('快照损坏或版本不兼容，请检查路径或升级应用');
  }
}

// File-backed merges use a separate connection. Never send SQLite handles
// across isolates or block the UI while encoding a full device snapshot.
typedef _Frozen = ({
  int pulled,
  int pushed,
  int conflicts,
  String? body,
  _HistoryOutput history,
  String historyRevision,
  ({int epoch, int? expiry}) fence,
});
_Frozen _freeze(
  TaskRepository repo,
  String source,
  String writer,
  String binding,
  List<S3Entity> incoming,
  String? legacy,
  _Slot? own,
  Set<String> initialFolders,
  _HistoryInput history,
) {
  return repo.runInTransaction(() {
    // Validate the snapshot before business merge. A remote purge inside the
    // transaction legitimately advances the epoch for the outgoing snapshot.
    if (!repo.validHistoryFence(history.fence) ||
        repo.historyTextAllowed(source) != history.authorized) {
      throw const S3Error('历史数据或授权已变化，请重新同步');
    }
    if (repo.heldPurges.isNotEmpty) throw const S3Error('请在删除撤销提示结束后同步');
    final result = mergeS3(
      repo,
      source,
      writer,
      incoming,
      legacy: legacy,
      previousSequence: own?.device.sequence ?? 0,
      initialFolders: initialFolders,
    );
    final previous = {for (final e in own?.entities ?? <S3Entity>[]) e.key: e};
    var pushed = 0;
    for (final e in result.entities) {
      final old = previous[(e['kind'] as String, e['id'] as String)];
      if (old?.digest != e['digest'] ||
          canonical(old?.vector) != canonical(e['vector'])) {
        pushed++;
      }
    }
    final unchanged =
        own != null &&
        own.history != null &&
        pushed == 0 &&
        result.pulled == 0 &&
        result.conflicts == 0 &&
        previous.length == result.entities.length &&
        history.missing.isEmpty &&
        history.idleRevision == repo.historyReplicaRevision;
    final output = unchanged
        ? _HistoryOutput(own.history, {})
        : history.merge(repo, source, writer, result.conflicts, own?.history);
    final changed =
        own == null ||
        pushed > 0 ||
        previous.length != result.entities.length ||
        !unchanged &&
            canonical(_historyWire(own.history)) !=
                canonical(_historyWire(output.root));
    final body = changed
        ? jsonEncode({
            'format': 'qinghui.tasks.s3.sync',
            'version': output.root == null ? 1 : 2,
            if (output.root != null) 'history': _historyWire(output.root),
            'sourceFingerprint': source,
            'writerId': writer,
            'deviceBindingId': binding,
            'sequence': result.sequence,
            'writtenAt': DateTime.now().millisecondsSinceEpoch,
            'entities': result.entities,
          })
        : null;
    if (body != null && utf8.encode(body).length > S3Wire.maxBytes) {
      throw const S3Error('合并后的快照超过 25 MB，已停止同步');
    }
    return (
      pulled: result.pulled,
      pushed: pushed,
      conflicts: result.conflicts,
      body: body,
      history: output,
      historyRevision: repo.historyReplicaRevision,
      fence: repo.historyFence(),
    );
  });
}

Future<_Frozen> _background(
  String path,
  String source,
  String writer,
  String binding,
  List<S3Entity> incoming,
  String? legacy,
  _Slot? own,
  Set<String> initialFolders,
  _HistoryInput history,
) => Isolate.run(() {
  final db = QhDatabase.open(path);
  try {
    return _freeze(
      TaskRepository(db),
      source,
      writer,
      binding,
      incoming,
      legacy,
      own,
      initialFolders,
      history,
    );
  } finally {
    db.close();
  }
});

/// Owns the single credential record. Atomic replacement keeps endpoints
/// paired with the correct credentials across restarts and failed saves.
class S3Service {
  S3Service(
    this.repo,
    this._store, {
    S3Factory? factory,
    this.historyReadBudget = HistoryBundle.maxTotal,
  }) : _factory = factory ?? ((c, a, s) => S3Wire(c, a, s));

  /// Soft transfer budget in encoded bytes, independent of the per-page limit.
  final int historyReadBudget;
  static const _alias = 's3.profile.v1';
  final TaskRepository repo;
  final AgentCredentialStore _store;
  final S3Factory _factory;
  Json _profile = {};
  S3Config? config;
  bool get automatic => _profile['automatic'] == true;
  int? get last => _profile['last'] as int?;
  String get _writer => _profile['writer'];
  String get _binding => _profile['binding'];
  bool get pendingHistoryCleanup =>
      config != null && repo.historyGcPendingFor(config!.source, _writer);
  String? get otherCleanupWriter => config == null
      ? null
      : repo.otherHistoryCleanupWriter(config!.source, _writer);
  Future<S3Result>? _active;
  bool _busy = false;
  bool get busy => _busy || _active != null;
  List<S3Conflict> get conflicts {
    final c = config;
    if (c == null) return [];
    return [
      for (final value in repo.readS3Conflicts(c.source))
        S3Conflict.parse(value),
    ];
  }

  Future<T> _exclusive<T>(Future<T> Function() action) async {
    if (_busy) throw const S3Error('同步操作进行中，请稍后重试');
    _busy = true;
    try {
      return await action();
    } finally {
      _busy = false;
    }
  }

  Future<S3Config?> load() async {
    final raw = await _store.read(_alias);
    if (raw == null) return null;
    final Json data = jsonDecode(raw);
    checkS3(
      s3Uuid.hasMatch(data['writer']) && s3Uuid.hasMatch(data['binding']),
    );
    config = S3Config.fromJson(data['config']);
    _profile = data;
    return config;
  }

  Future<void> _write(Json next) async {
    await _store.write(_alias, jsonEncode(next));
    _profile = next;
  }

  (String, String) _keys(S3Config c, String access, String secret) {
    access = access.trim();
    secret = secret.trim();
    if (c.service == config?.service) {
      if (access.isEmpty) access = _profile['access'];
      if (secret.isEmpty && access == _profile['access']) {
        secret = _profile['secret'];
      }
    }
    if (access.isEmpty ||
        secret.isEmpty ||
        access.contains(RegExp(r'[\s,/]')) ||
        secret.contains(RegExp(r'\s'))) {
      throw const S3Error('请完整填写 Access Key ID 和 Secret Access Key');
    }
    return (access, secret);
  }

  Json _identity() => {
    'writer': const Uuid().v4(),
    'binding': const Uuid().v4(),
  };

  /// Provision a profile or update credentials for its existing destination.
  /// A switch must go through the confirmed read-only comparison below.
  Future<void> save(S3Config c, String access, String secret) =>
      _exclusive(() async {
        final (a, s) = _keys(c, access, secret);
        if (config != null && config!.source != c.source) {
          throw const S3Error('请先核对快照来源并确认切换位置');
        }
        await _install(c, a, s);
      });

  Future<_Slot?> _install(
    S3Config c,
    String access,
    String secret, {
    List<_Slot> confirmed = const [],
  }) async {
    final old = config;
    final switching = old != null && old.source != c.source;
    final saved = Map<String, dynamic>.of(
      _profile['cleanupWriters'] as Json? ?? const {},
    );
    if (switching && pendingHistoryCleanup) {
      // Only persist the device-bound identity in secure storage. Never
      // retain another destination's key, secret, consent or scheduler state.
      saved[old.source] = {'writer': _writer, 'binding': _binding};
    }
    final prior = saved[c.source];
    _Slot? returning;
    if (switching && prior is Json) {
      returning = confirmed
          .where(
            (slot) =>
                slot.device.source == c.source &&
                slot.device.writer == prior['writer'] &&
                slot.device.binding == prior['binding'] &&
                slot.history != null &&
                repo.historyGcPendingFor(c.source, slot.device.writer),
          )
          .firstOrNull;
      if (returning != null) saved.remove(c.source);
    }
    await _write({
      if (c.source == old?.source)
        ..._profile
      else if (returning != null) ...{
        'writer': returning.device.writer,
        'binding': returning.device.binding,
      } else
        ..._identity(),
      if (saved.isNotEmpty) 'cleanupWriters': saved,
      'config': c.toJson(),
      'access': access,
      'secret': secret,
    });
    config = c;
    return returning;
  }

  /// A cancelled preview returns null without activating the new location.
  /// Reuse the second verified read for merging, never a third, unseen copy.
  Future<S3Result?> saveAndSync(
    S3Config c,
    String access,
    String secret, {
    required ConfirmS3Target confirm,
    void Function(String)? progress,
  }) async {
    if (c.source == config?.source) {
      await save(c, access, secret);
      return sync(progress: progress);
    }
    return _exclusive(() async {
      final (a, s) = _keys(c, access, secret);
      if (conflicts.isNotEmpty) throw const S3Error('请先处理原位置的同步冲突');
      final client = _factory(c, a, s);
      try {
        final before = await _preview(c, client);
        if (!await confirm(before.counts)) return null;
        final folders = {for (final f in repo.listProjectFolders()) f.id};
        final incoming = <S3Entity>[];
        final slots = <_Slot>[];
        final after = await _preview(
          c,
          client,
          collect: incoming,
          slots: slots,
        );
        if (after.revision != before.revision) {
          throw const S3Error('本机或云端内容已变化，请重新确认同步位置');
        }
        final own = await _install(c, a, s, confirmed: slots);
        return await _apply(
          c,
          client,
          incoming,
          null,
          own,
          folders,
          progress,
          slots,
        );
      } finally {
        client.close();
      }
    });
  }

  Future<({S3Preview counts, String revision})> _preview(
    S3Config c,
    S3Objects client, {
    List<S3Entity>? collect,
    List<_Slot>? slots,
  }) async {
    final remote = <KeyId, Set<String>>{};
    final deleted = <KeyId>{};
    final revisions = <String>[];
    var total = 0;
    for (final key in await client.list()) {
      final raw = await client.read(key);
      if (raw == null) throw const S3Error('设备列表已变化，请重新同步');
      final slot = await _parseSlot(raw, key, c, '');
      slots?.add(slot);
      total += slot.entities.length;
      if (total > 500000) throw const S3Error('设备数据量过大，已停止同步');
      revisions.add(s3Hash(raw));
      collect?.addAll(slot.entities);
      for (final e in slot.entities) {
        (remote[e.key] ??= {}).add(e.digest);
        if (e.deleted) deleted.add(e.key);
      }
    }
    if (!repo.hasS3State(c.source)) {
      final legacy = await client.read(c.key);
      if (legacy != null) {
        revisions.add(s3Hash(legacy));
        for (final e in legacyEntities(repo, legacy)) {
          collect?.add(e);
          (remote[e.key] ??= {}).add(e.digest);
          if (e.deleted) deleted.add(e.key);
        }
      }
    }
    final local = snapshotRows(repo);
    var differing = 0;
    for (final entry in local.entries) {
      final hash = s3Hash(canonical(entry.value));
      final other = remote[entry.key];
      if (other != null && (other.length > 1 || !other.contains(hash))) {
        differing++;
      }
      revisions.add('${entry.key.$1}:$hash');
    }
    revisions.sort();
    return (
      counts: (
        local: local.length,
        remote: remote.length,
        differing: differing,
        deleted: deleted.length,
      ),
      revision: s3Hash(revisions.join()),
    );
  }

  Future<void> clear() => _exclusive(() async {
    await _store.delete(_alias);
    _profile = {};
    config = null;
    repo.clearS3State();
  });
  Future<void> setAutomatic(bool value) => _exclusive(() async {
    if (last == null) throw const S3Error('请先完成一次手动同步');
    await _write({..._profile, 'automatic': value});
  });
  Future<void> test(S3Config c, String access, String secret) =>
      _exclusive(() async {
        final (a, s) = _keys(c, access, secret);
        final client = _factory(c, a, s);
        try {
          await client.list();
        } finally {
          client.close();
        }
      });
  Future<T> _connected<T>(Future<T> Function(S3Config, S3Objects) action) =>
      _exclusive(() async {
        final c = config;
        if (c == null) throw const S3Error('请先配置 S3');
        final client = _factory(c, _profile['access'], _profile['secret']);
        try {
          return await action(c, client);
        } finally {
          client.close();
        }
      });
  Future<_Slot> _read(S3Objects client, String key, S3Config c) async {
    final raw = await client.read(key);
    if (raw == null) throw const S3Error('设备列表已变化，请重新同步');
    return _parseSlot(raw, key, c, _writer);
  }

  Future<_Slot> _parseSlot(
    String raw,
    String key,
    S3Config c,
    String writer,
  ) async {
    final slot = raw.length < 65536
        ? _decode(raw, key, c, writer)
        : await _parseLarge(raw, key, c, writer);
    if (slot.device.source != c.source) {
      throw const S3Error('快照来源不同，请核对另一台设备的地址、Region、桶名和对象路径');
    }
    return slot;
  }

  static Future<_Slot> _parseLarge(
    String raw,
    String key,
    S3Config c,
    String writer,
  ) => Isolate.run(() => _decode(raw, key, c, writer));
  Future<List<DeviceSlot>> devices() => _connected(
    (c, client) async => [
      for (final key in await client.list())
        (await _read(client, key, c)).device,
    ],
  );

  /// Recheck source, binding and sequence after the confirmation dialog.
  Future<void> remove(DeviceSlot slot) => _connected((c, client) async {
    if (slot.source != c.source ||
        slot.writer == _writer ||
        !s3Uuid.hasMatch(slot.writer)) {
      throw const S3Error('不能移除当前设备或其他路径的快照');
    }
    final key = c.slotKey(slot.writer);
    final raw = await client.read(key);
    if (raw == null) throw const S3Error('设备列表已变化，请重新同步');
    final latest = await _parseSlot(raw, key, c, _writer);
    if (latest.device != slot) throw const S3Error('设备快照已更新，请刷新后重新确认');
    final own = await _read(client, c.slotKey(_writer), c);
    final saved = {for (final e in own.entities) e.key: e};
    for (final e in latest.entities) {
      final here = saved[e.key];
      if (here == null ||
          !dominates(here.vector, e.vector) &&
              (here.digest != e.digest ||
                  canonical(here.vector) != canonical(e.vector))) {
        throw const S3Error('此设备还有未合并的内容，请先同步并处理冲突');
      }
    }
    repo.cleanHistory();
    final revision = repo.historyReplicaRevision, fence = repo.historyFence();
    if (latest.history != null) {
      if (_refs(latest.history!, 'text').isNotEmpty &&
          !repo.historyTextAllowed(c.source)) {
        throw const S3Error('此设备包含未核对的历史文字，请先授权并同步');
      }
      final local = repo.historyBundle();
      final ids = local.events.map((e) => e['eventId']).toSet();
      final purged = {
        for (final r in local.redactions)
          if (r['kind'] == 'task') r['target'],
      };
      final cleared = {
        for (final r in local.redactions)
          if (r['kind'] == 'text') r['target'],
      };
      final pages = await _readHistory(
        client,
        c,
        [latest],
        repo.historyTextAllowed(c.source),
        repo,
        verifyForRemoval: (page) {
          if (page.events.any(
                (e) =>
                    !ids.contains(e['eventId']) &&
                    !purged.contains(e['taskId']),
              ) ||
              page.texts.any(
                (t) =>
                    !cleared.contains(t['id']) &&
                    (!ids.contains(t['id']) || !repo.retainsHistoryText(t)),
              )) {
            throw const S3Error('此设备还有未合并的历史版本');
          }
        },
      );
      if (pages.missingText || pages.deferred.isNotEmpty) {
        throw const S3Error('历史文字尚未核对，暂不能移除设备');
      }
    }
    // Long audits can span another PUT or a local clearing operation.
    if (await client.read(key) != raw ||
        !repo.validHistoryFence(fence) ||
        repo.historyReplicaRevision != revision ||
        repo.heldPurges.isNotEmpty) {
      throw const S3Error('设备快照已更新，请刷新后重新确认');
    }
    await client.remove(key);
    if (await client.read(key) != null) throw pendingUpload;
    await _removeWriterBlocks(
      client,
      c,
      slot.writer,
      latest.history,
      repo.pendingHistoryBlocks(c.source, slot.writer),
    );
    repo.finishRemovedHistoryWriter(c.source, slot.writer);
  });
  Future<void> resolve(S3Conflict conflict, S3Entity? selected) =>
      _exclusive(() async {
        mergeS3(
          repo,
          config!.source,
          _writer,
          [],
          decision: conflict,
          selected: selected,
        );
      });
  Future<S3Result> sync({void Function(String)? progress}) {
    final active = _active;
    if (active != null) return active;
    final run =
        _connected<S3Result>((c, client) async {
          c.checkKeyLength();
          // Folders alone can vanish without leaving a SQLite tombstone.
          // Record their identities before the first network await.
          final initialFolders = {
            for (final f in repo.listProjectFolders()) f.id,
          };
          progress?.call('正在读取设备列表…');
          final keys = await client.list();
          final migrated = repo.hasS3State(c.source);
          final ownKey = c.slotKey(_writer);
          // A lost PUT response can precede a stale listing. Probe just our
          // known slot before treating it as absent and overwriting it.
          final unlisted = migrated && !keys.contains(ownKey)
              ? await client.read(ownKey)
              : null;
          final incoming = <S3Entity>[];
          final slots = <_Slot>[];
          _Slot? own;
          var count = 0;
          final all = unlisted == null ? keys : [...keys, ownKey];
          for (final key in all) {
            progress?.call('正在读取设备 ${++count}/${all.length}…');
            final slot = unlisted != null && key == ownKey
                ? await _parseSlot(unlisted, key, c, _writer)
                : await _read(client, key, c);
            slots.add(slot);
            if (slot.device.mine) {
              if (slot.device.binding != _binding || slot.history == null) {
                await _write({..._profile, ..._identity()});
              } else {
                own = slot;
              }
            }
            incoming.addAll(slot.entities);
            if (incoming.length > 500000) throw const S3Error('设备数据量过大，已停止同步');
          }
          final legacy = migrated ? null : await client.read(c.key);
          return _apply(
            c,
            client,
            incoming,
            legacy,
            own,
            initialFolders,
            progress,
            slots,
          );
        }).whenComplete(() {
          _active = null;
        });
    _active = run;
    return run;
  }

  Future<S3Result> _apply(
    S3Config c,
    S3Objects client,
    List<S3Entity> incoming,
    String? legacy,
    _Slot? own,
    Set<String> initialFolders,
    void Function(String)? progress,
    List<_Slot> slots,
  ) async {
    repo.cleanHistory();
    final authorized = repo.historyTextAllowed(c.source);
    final revision = repo.historyReplicaRevision;
    final receipt = repo.historyReplicaReceipt(c.source, _writer)?.split('.');
    final verifiedWriter =
        own != null &&
        authorized &&
        receipt?.last ==
            _writerReceipt(_writer, _binding, own.history, repo.historyEpoch);
    final idle =
        own != null &&
        verifiedWriter &&
        !pendingHistoryCleanup &&
        receipt?.first ==
            _replicaReceipt(slots, _writer, _binding, own.history, revision);
    final history = await _readHistory(
      client,
      c,
      slots,
      authorized,
      repo,
      budget: historyReadBudget,
      ownWriter: _writer,
      idleRevision: idle ? revision : null,
      verifiedWriter: verifiedWriter ? _writer : null,
      auditSequence: own?.device.sequence,
    );
    late final _Frozen result;
    void checkAccess() {
      if (!repo.validHistoryFence(result.fence) ||
          repo.historyTextAllowed(c.source) != history.authorized) {
        throw const S3Error('授权已更改，请重新同步');
      }
    }

    progress?.call('正在合并本地修改…');
    final path = repo.s3Location;
    result = path == ':memory:'
        ? _freeze(
            repo,
            c.source,
            _writer,
            _binding,
            incoming,
            legacy,
            own,
            initialFolders,
            history,
          )
        : await _background(
            path,
            c.source,
            _writer,
            _binding,
            incoming,
            legacy,
            own,
            initialFolders,
            history,
          );
    checkAccess();
    final root = result.history.root;
    final retained = <String>{
      if (root != null) ..._refs(root, 'blocks'),
      if (root != null) ..._refs(root, 'text'),
    };
    if (result.body != null) {
      repo.trackHistoryBlocks(c.source, _writer, {
        ...result.history.blocks.keys,
        if (own?.history != null) ..._refs(own!.history!, 'blocks'),
        if (own?.history != null) ..._refs(own!.history!, 'text'),
      });
      progress?.call('正在上传本机快照…');
      final key = c.slotKey(_writer);
      try {
        await _writeBlocks(
          client,
          c,
          _writer,
          result.history,
          own?.history,
          checkAccess,
        );
        checkAccess();
        await client.put(key, result.body!);
      } on S3Error {
        rethrow;
      } catch (_) {
        throw pendingUpload;
      }
      // A successful PUT alone does not establish that the account
      // can read its own slot. A retry reconciles the frozen rows above.
      if (last == null ||
          own == null ||
          result.history.blocks.isNotEmpty ||
          own.history != null) {
        progress?.call('正在核对云端快照…');
        try {
          if (await client.read(key) != result.body) throw pendingUpload;
        } catch (_) {
          throw pendingUpload;
        }
      }
    }
    final pending = repo.pendingHistoryBlocks(c.source, _writer);
    if (pending.isNotEmpty &&
        !history.unreadableDirectories.contains(_writer)) {
      // Compare the live root before garbage collection, including retries
      // after a lost PUT response. Never delete another writer's objects.
      final current = await _read(client, c.slotKey(_writer), c);
      if (canonical(current.history) != canonical(_historyWire(root)) ||
          current.device.binding != _binding) {
        throw pendingUpload;
      }
      for (final digest in pending) {
        if (!retained.contains(digest)) {
          try {
            final path = _blockKey(c, _writer, digest);
            await client.remove(path);
            if (await client.read(path) != null) throw pendingUpload;
          } catch (_) {
            throw const S3HistoryWarning('任务已同步，远端历史分块待清理，请重试');
          }
        }
        repo.confirmHistoryBlock(c.source, _writer, digest);
      }
    }
    await _write({..._profile, 'last': DateTime.now().millisecondsSinceEpoch});
    if (history.missingText || history.deferred.isNotEmpty) {
      repo.confirmHistoryReplica(c.source, _writer, '');
    }
    if (history.missingText) throw const S3HistoryWarning('任务已同步，部分历史原文暂时不可用');
    if (history.deferred.isNotEmpty) {
      throw const S3HistoryWarning('任务已同步，历史文字正在分批接收，下次同步将继续');
    }
    if (pendingHistoryCleanup) {
      throw const S3HistoryWarning('任务已同步，含有效文字的旧分块待清理，请在信任该位置时开启历史文字同步');
    }
    if (authorized &&
        result.conflicts == 0 &&
        history.missing.isEmpty &&
        history.deferred.isEmpty &&
        repo.validHistoryFence(result.fence)) {
      // Record the revision frozen with the payload. A concurrent foreground
      // edit after the freeze must not be acknowledged by this upload.
      repo.confirmHistoryReplica(
        c.source,
        _writer,
        [
          _replicaReceipt(
            slots,
            _writer,
            _binding,
            root,
            result.historyRevision,
          ),
          _writerReceipt(_writer, _binding, root, result.fence.epoch),
        ].join('.'),
      );
    }
    return (
      pulled: result.pulled,
      pushed: result.pushed,
      conflicts: result.conflicts,
    );
  }
}

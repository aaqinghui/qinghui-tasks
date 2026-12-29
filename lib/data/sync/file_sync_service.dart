// File-backed sync shares the merge algorithm across S3 and WebDAV.
// No profile fields enter the business backup. Validate every slot before
// committing and compare the actual remote content after uncertain PUTs.
import 'dart:async';
import 'dart:convert';
import 'dart:isolate';

import 'package:uuid/uuid.dart';
import 'package:sqlite3/sqlite3.dart' show Database, sqlite3;

import '../../platform/agent_credentials.dart';
import '../database/qh_database.dart';
import '../repositories/task_repository.dart';
import 's3_codec.dart';
import 's3_merge.dart';
import '../database/sync_ledger.dart';
import 'file_store.dart';
import 'webdav_wire.dart';
import 'nickname_exchange.dart';
import 'webdav_config.dart';
import 'habit_exchange.dart';
import 'habit_files.dart';
import 's3_versioned_store.dart';
import 's3_wire.dart';
import 'history_bundle.dart';
part 's3_history.dart';
part 's3_history_directory.dart';

typedef S3Result = ({int pulled, int pushed, int conflicts});

/// The UI can choose only a candidate digest from the validated preview.
class S3Preview {
  S3Preview({
    required this.local,
    required this.remote,
    required this.deleted,
    required this.differing,
    required this.conflicts,
    required this.sending,
    required this.receiving,
    required this.pending,
    required this.total,
  });
  final int local, remote, deleted, differing, pending, total;
  String habitSummary = '';
  int? directoryGap;
  final List<String> sending, receiving;
  final Map<KeyId, S3Conflict> conflicts;
  final choices = <KeyId, String>{};
  void validate() {
    for (final e in conflicts.entries) {
      final c = e.value;
      final options = [if (c.local != null) c.local!, ...c.others];
      if (!options.any(
        (v) =>
            (v.digest == choices[e.key] && c.canChoose(v)) ||
            (v.key.$1 == "task" &&
                !v.deleted &&
                c.quarantined &&
                choices[e.key] == "copy:${v.digest}"),
      )) {
        throw const S3Error('请先选择需要保留的冲突版本');
      }
    }
  }
}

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

// A legacy planner interprets every scheduled time as an alarm. Mark
// snapshots carrying opt-outs so such readers stop before applying them.
// Logical slots have a history bit (v2, v4) and a policy bit (v3, v4).
// The S3 final-purge store unwraps its physical v2 marker before decoding.
bool _needsScheduleGate(Map task) {
  final config = task['repeatConfig'];
  final instances = config is Map ? config['instances'] : null;
  return task['scheduleReminderEnabled'] == false ||
      instances is Map &&
          instances.values.any(
            (row) => row is Map && row.containsKey('scheduleReminderEnabled'),
          );
}

_Slot _decode(String text, String key, FileLocation c, String mine) {
  try {
    final Json j = jsonDecode(text);
    final String writer = j['writerId'], binding = j['deviceBindingId'];
    checkS3(
      j['format'] == c.format &&
          (const {1, 3}.contains(j['version']) && j.length == 8 ||
              const {2, 4}.contains(j['version']) &&
                  j.length == 9 &&
                  j['history'] is Json) &&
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
    final gated = entities.any(
      (e) => e.key.$1 == 'task' && _needsScheduleGate(e.payload),
    );
    checkS3(gated == (const {3, 4}.contains(j['version'])));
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
      const {2, 4}.contains(j['version']) ? j['history'] as Json : null,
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
  int revision,
  _HistoryOutput history,
  String historyRevision,
  ({int epoch, int? expiry}) fence,
  bool blocked,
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
  String format,
  SyncLease ticket,
  int? expectedRevision,
  Map<KeyId, String>? choices,
  _HistoryInput history,
) {
  return repo.runInTransaction(() {
    repo.ledger.guard(ticket);
    if (repo.ledger.undoWait > 0) throw const S3Error('清除仍可撤销，请稍后再同步');
    if (expectedRevision != null && repo.ledger.revision != expectedRevision) {
      throw const S3Error('本机内容已变化，请重新确认同步位置');
    }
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
      choices: choices,
      onHistoryChoice: (conflict, selected) =>
          history.stageChoice(repo, source, conflict, selected),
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
    final blocked =
        result.conflicts > 0 &&
        repo.readS3Conflicts(source).any((raw) {
          final conflict = S3Conflict.parse(raw as Json);
          return conflict.quarantined ||
              (conflict.key.$1 == 'task' &&
                  conflict.local?.deleted == false &&
                  conflict.others.any((e) => e.deleted));
        });
    final unchanged =
        own != null &&
        own.history != null &&
        history._choices.isEmpty &&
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
    if (blocked) pushed = 0;
    final body = !blocked && changed
        ? jsonEncode({
            'format': format,
            'version':
                result.entities.any(
                  (e) =>
                      e['kind'] == 'task' && _needsScheduleGate(e['payload']),
                )
                ? (output.root == null ? 3 : 4)
                : (output.root == null ? 1 : 2),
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
      revision: repo.ledger.revision,
      history: output,
      historyRevision: repo.historyReplicaRevision,
      fence: repo.historyFence(),
      blocked: blocked,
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
  String format,
  SyncLease ticket,
  int? expectedRevision,
  Map<KeyId, String>? choices,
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
      format,
      ticket,
      expectedRevision,
      choices,
      history,
    );
  } finally {
    db.close();
  }
});

/// Owns the single credential record. Atomic replacement keeps endpoints
/// paired with the correct credentials across restarts and failed saves.
abstract class FileSyncService<C extends FileLocation> {
  FileSyncService(
    this.repo,
    this._store,
    this._alias,
    this._decodeConfig,
    this._factory, {
    int? historyReadBudget,
  }) : historyReadBudget = historyReadBudget ?? HistoryBundle.maxTotal;
  final int historyReadBudget;
  final String _alias;
  final C Function(Json) _decodeConfig;
  final TaskRepository repo;
  SyncLedger get ledger => repo.ledger;
  final AgentCredentialStore _store;
  final FileStore Function(C, String, String) _factory;
  String get _currentKey => ledger.get(_alias, 'profile') ?? _alias;
  bool get enabled =>
      config != null && ledger.permits(config!.channel, config!.source);
  bool get pending =>
      config != null && ledger.get(config!.source, 'upload') != null;
  bool get requiresReview =>
      config != null && ledger.get(config!.source, 'rotate') != null;
  (String, String) credentials(
    C c,
    String access,
    String secret, {
    bool reuseSaved = true,
  });
  Json get profile => _profile;
  Future<T> exclusiveDraft<T>(Future<T> Function() action) =>
      _exclusive(action);

  bool get canReviewPrior =>
      config is WebDavConfig &&
      ledger.get(_alias, 'credentialSource') == config?.source &&
      ledger.get(_alias, 'prior') != null;

  Future<String> _priorSecret(C c) async {
    if (canReviewPrior && c is WebDavConfig && c.source == config?.source) {
      final raw = await _store.read(ledger.get(_alias, 'prior')!);
      if (raw != null) {
        final data = jsonDecode(raw) as Json;
        final old = _decodeConfig(data['config']);
        if (old is WebDavConfig &&
            old.provider == c.provider &&
            old.source == c.source &&
            data['access'] == c.username) {
          return data['secret'] as String;
        }
      }
    }
    throw const S3Error('原凭据不可用，请重新输入');
  }

  Json _profile = {};
  C? config;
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

  Future<C?> load() async {
    final raw = await _store.read(_currentKey);
    if (raw == null) return null;
    final Json data = jsonDecode(raw);
    checkS3(
      s3Uuid.hasMatch(data['writer']) && s3Uuid.hasMatch(data['binding']),
    );
    config = _decodeConfig(data['config']);
    _profile = data;
    return config;
  }

  Future<void> _write(Json next) async {
    await _store.write(_currentKey, jsonEncode(next));
    _profile = next;
  }

  Json _identity() => {
    'writer': const Uuid().v4(),
    'binding': const Uuid().v4(),
  };

  /// Provision a profile or update credentials for its existing destination.
  /// A switch must go through the confirmed read-only comparison below.
  Future<void> save(C c, String access, String secret) => _exclusive(() async {
    final (a, s) = credentials(c, access, secret);
    if (config != null && config!.source != c.source) {
      throw const S3Error('请先核对快照来源并确认切换位置');
    }
    await _install(c, a, s);
    if (ledger.fresh &&
        repo.readSyncState().workspaceId.isEmpty &&
        c.channel == 's3') {
      final ticket = ledger.begin(
        c.channel,
        c.source,
        previous: ledger.lease,
        revision: ledger.revision,
      );
      ledger.complete(ticket);
    }
  });

  Future<void> _install(C c, String access, String secret) async {
    if (c.source != config?.source ||
        _profile['access'] != access ||
        _profile['secret'] != secret) {
      ledger.revokeNickname(c.source);
      HabitExchange.rotateCredentials(repo.habits, c.source);
    }
    await _write({
      if (c.source == config?.source) ..._profile else ..._identity(),
      'config': c.toJson(),
      'access': access,
      'secret': secret,
    });
    config = c;
  }

  /// A cancelled preview returns null without activating the new location.
  /// Reuse the second verified read for merging, never a third, unseen copy.
  Future<S3Result?> saveAndSync(
    C c,
    String access,
    String secret, {
    required ConfirmS3Target confirm,
    bool reuseSaved = true,
    bool reviewPrior = false,
    bool Function()? current,
    void Function()? installed,
    void Function(String)? progress,
    void Function()? onCommitted,
  }) async {
    return _exclusive(() async {
      final (a, s) = credentials(
        c,
        access,
        reviewPrior ? await _priorSecret(c) : secret,
        reuseSaved: reuseSaved,
      );
      if (ledger.undoWait > 0) throw const S3Error('清除仍可撤销，请稍后再同步');
      final previous = ledger.lease;
      final revision = ledger.revision;
      ledger.checkSwitch(c.channel, c.source);
      if (conflicts.isNotEmpty && config?.source != c.source) {
        throw const S3Error('请先处理原位置的同步冲突');
      }
      final client = _factory(c, a, s);
      try {
        if (client is DirectoryStore) client.bypassCache();
        if (client is VersionedStore) await client.open(confirmMigration: true);
        final before = await _preview(c, client);
        final approvedGap = client is WebDavWire ? client.missingFrom : null;
        if (client is WebDavWire) before.counts.directoryGap = client.userGap;
        Future<HabitComparison> checkHabits() => HabitComparison.read(
          repo.habits,
          c.channel,
          c.source,
          previous,
          (stream, comparison) async {
            if (stream.scope == 'journal' &&
                c is S3Config &&
                c.origin.scheme != 'https') {
              throw const S3Error('日志传输需要 HTTPS');
            }
            await syncHabitFiles(
              c,
              client,
              stream,
              compare: (groups, hashes) =>
                  comparison.include(stream, groups, hashes),
            );
          },
          samePrincipal:
              c.source == config?.source &&
              _profile['access'] == a &&
              _profile['secret'] == s,
        );
        final initialHabits = await checkHabits();
        before.counts.habitSummary = initialHabits.message;
        if (!await confirm(before.counts)) return null;
        before.counts.validate();
        final folders = {for (final f in repo.listProjectFolders()) f.id};
        final incoming = <S3Entity>[];
        if (client is VersionedStore) await client.open(confirmMigration: true);
        final slots = <_Slot>[];
        final after = await _preview(
          c,
          client,
          collect: incoming,
          slots: slots,
        );
        final checkedHabits = await checkHabits();
        if (checkedHabits.digest != initialHabits.digest ||
            after.revision != before.revision ||
            ledger.revision != revision ||
            ledger.lease != previous) {
          throw const S3Error('本机或云端内容已变化，请重新确认同步位置');
        }
        void checkCandidate() {
          if (current?.call() == false ||
              ledger.lease != previous ||
              ledger.revision != revision) {
            throw const S3Error('本机或同步位置已变化，请重新核对');
          }
          ledger.checkSwitch(c.channel, c.source);
        }

        if (client is WebDavWire) {
          checkCandidate();
          if (client.missing &&
              (approvedGap == null || client.missingFrom! < approvedGap)) {
            throw const S3Error('同步目录已变化，请重新核对');
          }
          client.setGuard(checkCandidate);
          if (client.missing) {
            await client.initialize();
            if ((await checkHabits()).digest != initialHabits.digest) {
              throw const S3Error('同步内容已变化，请重新核对');
            }
          }
          checkCandidate();
        }
        after.counts.choices.addAll(before.counts.choices);
        after.counts.validate();
        final staged = '$_alias.${const Uuid().v4()}';
        final same = c.source == config?.source;
        // A history-aware writer must not replace a logical v1 snapshot.
        // Keep the old slot readable while publishing the upgraded one.
        final rotate =
            same &&
            (requiresReview ||
                pending ||
                (after.own != null && after.own!.history == null));
        // Reuse a pending writer only after the second confirmed read and
        // only when its binding still matches our secure device identity.
        final saved = Map<String, dynamic>.of(
          _profile['cleanupWriters'] as Json? ?? const {},
        );
        if (!same && pendingHistoryCleanup) {
          saved[config!.source] = {'writer': _writer, 'binding': _binding};
        }
        final prior = saved[c.source];
        final returning = !same && prior is Json
            ? slots
                  .where(
                    (slot) =>
                        slot.device.writer == prior['writer'] &&
                        slot.device.binding == prior['binding'] &&
                        slot.history != null &&
                        repo.historyGcPendingFor(c.source, slot.device.writer),
                  )
                  .firstOrNull
            : null;
        if (returning != null) saved.remove(c.source);
        final next = <String, dynamic>{
          if (same) ..._profile,
          if (returning != null) ...{
            'writer': returning.device.writer,
            'binding': returning.device.binding,
          } else if (!same || rotate)
            ..._identity(),
          if (saved.isNotEmpty) 'cleanupWriters': saved,
          'config': c.toJson(),
          'access': a,
          'secret': s,
        };
        if (rotate) next.remove('automatic');
        final oldKey = _currentKey;
        await _store.write(staged, jsonEncode(next));
        final SyncLease ticket;
        try {
          if (client is WebDavWire) checkCandidate();
          ticket = repo.runInTransaction(() {
            final acquired = ledger.begin(
              c.channel,
              c.source,
              previous: previous,
              revision: revision,
            );
            if (!same || _profile['access'] != a || _profile['secret'] != s) {
              ledger.revokeNickname(c.source);
              HabitExchange.rotateCredentials(repo.habits, c.source);
            }
            if (c is WebDavConfig && !canReviewPrior) {
              ledger.put(
                _alias,
                'credentialSource',
                same &&
                        config is WebDavConfig &&
                        (config as WebDavConfig).provider == c.provider &&
                        _profile['secret'] != s &&
                        last != null
                    ? c.source
                    : null,
              );
            }
            ledger.put(_alias, 'profile', staged);
            ledger.put(_alias, 'prior', ledger.get(_alias, 'prior') ?? oldKey);
            if (rotate) {
              _retire(c);
              ledger.put(c.source, 'upload', null);
              ledger.put(c.source, 'rotate', null);
            }
            return acquired;
          });
        } catch (_) {
          await _store.delete(staged);
          rethrow;
        }
        _profile = next;
        config = c;
        installed?.call();
        try {
          if (client is DirectoryStore) {
            client.setGuard(() => ledger.guard(ticket));
            if (client is! WebDavWire) await client.initialize();
          }
          final own = same && !rotate ? after.own : returning;
          if (own != null && own.device.binding != _binding) {
            throw const S3Error('设备身份已变化，请重新核对');
          }
          final result = await _apply(
            c,
            client,
            incoming,
            null,
            own,
            folders,
            progress,
            ticket,
            revision,
            after.counts.choices,
            onCommitted,
            slots,
          );

          return await _withHabits(c, client, ticket, result);
        } on DavError catch (error) {
          if (error.code == 401) ledger.pause(expected: ticket);
          rethrow;
        }
      } finally {
        client.close();
      }
    });
  }

  Future<S3Result> _withHabits(
    C c,
    FileStore client,
    SyncLease ticket,
    S3Result initial,
  ) async {
    var result = initial;
    for (final scope in habitCapabilities.keys) {
      if (!HabitExchange.enabled(repo.habits, c.source, scope)) continue;
      final stream = HabitExchange(repo.habits, ticket, scope);
      if (scope == 'journal' && c is S3Config && c.origin.scheme != 'https') {
        throw const S3Error('日志传输需要 HTTPS');
      }
      final extra = await syncHabitFiles(c, client, stream);
      result = (
        pulled: result.pulled + extra.pulled,
        pushed: result.pushed + extra.pushed,
        conflicts: result.conflicts + extra.conflicts,
      );
    }
    if (ledger.active &&
        ledger.lease == ticket &&
        ledger.get(ticket.source, 'nick.grant') != null) {
      try {
        await NicknameExchange(repo, ticket).files(c, client);
      } on DavError catch (error) {
        if (error.code == 401) ledger.pause(expected: ticket);
        throw const S3HistoryWarning('任务已同步，请核对昵称同步的访问权限');
      } on Exception {
        throw const S3HistoryWarning('任务已同步，昵称同步未完成，请核对后重试');
      }
    }
    return result;
  }

  Future<({S3Preview counts, String revision, _Slot? own})> _preview(
    C c,
    FileStore client, {
    List<S3Entity>? collect,
    Database? staging,
    List<_Slot>? slots,
  }) async {
    _Slot? own;
    final records = collect ?? <S3Entity>[];
    final remote = <KeyId, Set<String>>{};
    final deleted = <KeyId>{};
    final revisions = <String>[];
    var total = 0;
    for (final key in await client.list()) {
      final raw = await client.read(key);
      if (raw == null) throw const S3Error('设备列表已变化，请重新同步');
      final slot = await _parseSlot(
        raw,
        key,
        c,
        c.source == config?.source ? _writer : '',
      );
      slots?.add(slot);
      if (slot.device.mine) own = slot;
      if (client is DirectoryStore) {
        client.accept(key, raw, slot.entities.length);
      }
      total += slot.entities.length;
      if (total > (staging == null ? 500000 : 1000000)) {
        throw const S3Error('设备数据量过大，已停止同步');
      }
      revisions.add(s3Hash(raw));
      if (staging == null) {
        records.addAll(slot.entities);
      } else {
        final write = staging.prepare(
          'INSERT OR IGNORE INTO candidates(signature,value) VALUES(?,?)',
        );
        try {
          for (final e in slot.entities) {
            final raw = canonical(e.toJson());
            write.execute([s3Hash(raw), raw]);
          }
        } finally {
          write.dispose();
        }
      }
      for (final e in slot.entities) {
        (remote[e.key] ??= {}).add(e.digest);
        if (e.deleted) deleted.add(e.key);
      }
    }
    if (c.legacyKey != null && !repo.hasS3State(c.source)) {
      final legacy = await client.read(c.legacyKey!);
      if (legacy != null) {
        revisions.add(s3Hash(legacy));
        for (final e in legacyEntities(repo, legacy)) {
          records.add(e);
          (remote[e.key] ??= {}).add(e.digest);
          if (e.deleted) deleted.add(e.key);
        }
      }
    }
    if (staging != null) {
      final rows = staging.prepare(
        'SELECT value FROM candidates ORDER BY rowid',
      );
      try {
        final cursor = rows.selectCursor();
        while (cursor.moveNext()) {
          final row = cursor.current;
          records.add(S3Entity.parse(jsonDecode(row['value'] as String)));
        }
      } finally {
        rows.dispose();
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
    final problems = <KeyId, S3Conflict>{};
    final plan = mergeS3(
      repo,
      c.source,
      config?.source == c.source ? _writer : const Uuid().v4(),
      records,
      preview: problems,
    );
    final sending = <String>[], receiving = <String>[];
    for (final e in plan.entities) {
      final k = (e['kind'] as String, e['id'] as String);
      final p = e['payload'] as Json;
      final label =
          "${p['deletedAt'] != null || p['deleted'] == true ? '删除 · ' : ''}${p['title'] ?? p['name'] ?? k.$1}";
      if (staging == null && remote[k]?.contains(e['digest']) != true) {
        sending.add(label);
      }
      if (!local.containsKey(k) || s3Hash(canonical(local[k])) != e['digest']) {
        receiving.add(label);
      }
    }
    revisions.sort();
    return (
      own: own,
      counts: S3Preview(
        conflicts: problems,
        sending: sending,
        receiving: receiving,
        pending: ledger.pending,
        total: plan.entities.length,
        local: local.length,
        remote: remote.length,
        differing: differing,
        deleted: deleted.length,
      ),
      revision: s3Hash(revisions.join()),
    );
  }

  DirectoryStore? recoveryReader(C c, String secret) => null;

  /// The old directory is never modified. After local recovery the owner
  /// must choose and preview another destination before anything can leave.
  Future<bool> recoverReadOnly(ConfirmS3Target confirm) => _exclusive(() async {
    final c = config;
    if (c == null ||
        pending ||
        ledger.hasUnverified ||
        ledger.lease.source != c.source) {
      throw const S3Error('请先核对原位置和未完成的上传');
    }
    final ticket = ledger.lease, revision = ledger.revision;
    final reader = recoveryReader(c, _profile['secret']);
    if (reader == null) throw const S3Error('该位置不支持只读恢复');
    void guard() {
      if (ledger.lease != ticket || ledger.revision != revision) {
        throw const S3Error('恢复期间本机内容已变化，请重新核对');
      }
    }

    reader.setGuard(guard);
    reader.bypassCache();
    // SQLite creates an unnamed, private temporary database; disposing closes
    // and deletes it even if the user cancels the comparison.
    final staging = sqlite3.open('');
    try {
      staging.execute(
        'CREATE TABLE candidates(signature TEXT UNIQUE,value TEXT NOT NULL)',
      );
      staging.execute('BEGIN');
      final first = await _preview(c, reader, staging: staging);
      if (reader.missing) throw const S3Error('原同步目录缺失，无法恢复');
      await reader.verify('', null);
      if (!await confirm(first.counts)) return false;
      first.counts.validate();
      guard();
      staging.execute('DELETE FROM candidates');
      final records = <S3Entity>[];
      final slots = <_Slot>[];
      final second = await _preview(
        c,
        reader,
        slots: slots,
        staging: staging,
        collect: records,
      );
      await reader.verify('', null);
      if (second.revision != first.revision) {
        throw const S3Error('原位置已变化，已停止恢复');
      }
      final history = await _readHistory(
        reader,
        c,
        slots,
        repo.historyTextAllowed(c.source),
        repo,
        guard: guard,
        ownWriter: _writer,
      );
      if (history.missingText || history.deferred.isNotEmpty) {
        throw const S3Error('历史版本尚未读完，未恢复或写入远端');
      }
      repo.runInTransaction(() {
        guard();
        mergeS3(
          repo,
          c.source,
          _writer,
          records,
          choices: first.counts.choices,
          onHistoryChoice: (conflict, selected) =>
              history.stageChoice(repo, c.source, conflict, selected),
        );
        history.importPages(repo, c.source);
        repo.cleanHistory();
        ledger.pause(expected: ticket);
      });
      return true;
    } finally {
      staging.dispose();
      reader.close();
    }
  });

  Future<void> clear() => _exclusive(() async {
    final source = config?.source;
    if (source != null) {
      ledger.revokeNickname(source);
      HabitExchange.rotateCredentials(repo.habits, source);
    }
    if (source != null && ledger.lease.source == source) ledger.pause();
    final prior = ledger.get(_alias, 'prior');
    await _store.delete(_currentKey);
    if (prior != null) await _store.delete(prior);
    ledger.put(_alias, 'profile', null);
    ledger.put(_alias, 'credentialSource', null);
    ledger.put(_alias, 'prior', null);
    if (source != null) ledger.clearPrefix(source, 'cache:');
    _profile = {};
    config = null;
    if (source != null && repo.readS3Conflicts(source).isEmpty) {
      repo.clearS3State(source);
    }
  });
  Future<void> setAutomatic(bool value) => _exclusive(() async {
    if (last == null) throw const S3Error('请先完成一次手动同步');
    await _write({..._profile, 'automatic': value});
  });
  Future<int?> test(
    C c,
    String access,
    String secret, {
    bool reuseSaved = true,
  }) => _exclusive(() async {
    final (a, s) = credentials(c, access, secret, reuseSaved: reuseSaved);
    final client = _factory(c, a, s);
    try {
      if (client is VersionedStore) {
        await client.probe();
      } else {
        await client.list();
      }
      return client is WebDavWire ? client.userGap : null;
    } finally {
      client.close();
    }
  });
  Future<void> syncNickname(SyncLease ticket) => _exclusive(() async {
    final c = config;
    if (c == null ||
        c.source != ticket.source ||
        ledger.lease != ticket ||
        !enabled) {
      throw const S3Error('同步目标已变化');
    }
    final client = _factory(c, _profile['access'], _profile['secret']);
    try {
      await NicknameExchange(repo, ticket).files(c, client);
    } finally {
      client.close();
    }
  });
  Future<T> _connected<T>(Future<T> Function(C, FileStore) action) =>
      _exclusive(() async {
        final c = config;
        if (c == null) throw const S3Error('请先配置同步位置');
        final client = _factory(c, _profile['access'], _profile['secret']);
        try {
          if (client is VersionedStore) await client.open();
          return await action(c, client);
        } finally {
          client.close();
        }
      });
  Future<_Slot> _read(FileStore client, String key, C c) async {
    final raw = await client.read(key);
    if (raw == null) throw const S3Error('设备列表已变化，请重新同步');
    final slot = await _parseSlot(raw, key, c, _writer);
    if (client is DirectoryStore) client.accept(key, raw, slot.entities.length);
    return slot;
  }

  Future<_Slot> _parseSlot(String raw, String key, C c, String writer) async {
    final slot = raw.length < 65536
        ? _decode(raw, key, c, writer)
        : await _parseLarge(raw, key, c, writer);
    if (slot.device.source != c.source) {
      if (c.channel == 'webdav') {
        throw const S3Error('快照来源不同，请核对 WebDAV 地址、账号和目录');
      }
      throw const S3Error('快照来源不同，请核对另一台设备的地址、Region、桶名和对象路径');
    }
    return slot;
  }

  static Future<_Slot> _parseLarge(
    String raw,
    String key,
    FileLocation c,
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
    if (conflicts.isNotEmpty || pending) throw const S3Error('先处理冲突和待确认上传');
    if (!enabled) throw const S3Error('请先切换到此同步位置');
    final ticket = ledger.lease;
    if (client is DirectoryStore) client.setGuard(() => ledger.guard(ticket));
    if (slot.source != c.source ||
        slot.writer == _writer ||
        !s3Uuid.hasMatch(slot.writer)) {
      throw const S3Error('不能移除当前设备或其他路径的快照');
    }
    final key = c.slotKey(slot.writer);
    final raw = await client.read(key);
    if (raw == null) throw const S3Error('设备列表已变化，请重新同步');
    final latest = await _parseSlot(raw, key, c, _writer);
    if (client is DirectoryStore) {
      client.accept(key, raw, latest.entities.length);
    }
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
        guard: () => ledger.guard(ticket),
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
    ledger.guard(ticket);
    await client.remove(key);
    ledger.guard(ticket);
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
        if (ledger.lease.source != config?.source) {
          throw const S3Error('请先切换到此同步位置');
        }
        ledger.guard(ledger.lease);
        mergeS3(
          repo,
          config!.source,
          _writer,
          [],
          decision: conflict,
          selected: selected,
        );
      });
  Future<void> saveAsCopy(S3Conflict conflict, S3Entity candidate) =>
      _exclusive(() async {
        final c = config;
        if (c == null ||
            ledger.lease.source != c.source ||
            !conflict.quarantined ||
            !conflict.others.any((e) => e.digest == candidate.digest)) {
          throw const S3Error('请重新核对冲突');
        }
        ledger.guard(ledger.lease);
        repo.runInTransaction(() {
          repo.copyFileCandidate(candidate);
          mergeS3(repo, c.source, _writer, [], decision: conflict);
        });
      });

  void _retire(C c) {
    final raw = ledger.get(c.source, 'upload');
    if (raw == null) return;
    final Json flight = jsonDecode(raw);
    final Json retired = jsonDecode(ledger.get(c.source, 'retired') ?? '{}');
    retired[flight['key']] = {
      'hash': flight['hash'],
      'bytes': flight['bytes'],
      'count': flight['count'],
    };
    ledger.put(c.source, 'retired', jsonEncode(retired));
  }

  /// Reuse only active credentials. Never enumerate the device directory
  /// or migrate a legacy task object to discover calendars.
  Future<T> withCalendarWire<T>(Future<T> Function(Object) action) =>
      _exclusive(() async {
        final c = config;
        if (c == null || !enabled || requiresReview || pending) {
          throw const S3Error('请确认当前同步位置');
        }
        final client = _factory(c, _profile['access'], _profile['secret']);
        try {
          return await action(
            client is VersionedS3Store ? client.wire : client,
          );
        } finally {
          client.close();
        }
      });

  Future<void> _reconcile(C c, FileStore client, SyncLease ticket) async {
    final raw = ledger.get(c.source, 'upload');
    if (raw == null) return;
    final Json flight = jsonDecode(raw);
    final String key = flight['key'];
    final current = await client.read(key);
    ledger.guard(ticket);
    if (current == null || s3Hash(current) != flight['hash']) {
      _retire(c);
      ledger.put(c.source, 'rotate', 'true');
      throw const S3Error('旧上传结果待核对，请确认换用新的设备标识');
    }
    // A lost acknowledgement may still be followed by a delayed request.
    // The verified bytes need no repeat PUT. Do not publish a later version
    // under the uncertain key until the user authorizes a new writer.
    ledger.put(c.source, 'rotate', 'true');
    ledger.put(c.source, 'upload', null);
  }

  Future<S3Result> sync({
    void Function(String)? progress,
    void Function()? onCommitted,
  }) {
    final active = _active;
    if (active != null) return active;
    final run =
        _connected<S3Result>((c, client) async {
          if (ledger.undoWait > 0) throw const S3Error('清除仍可撤销，请稍后再同步');
          c.checkKeyLength();
          final ticket = ledger.lease;
          if (ticket.channel != c.channel || ticket.source != c.source) {
            throw const S3Error('该目标已暂停，请先确认同步位置');
          }
          ledger.guard(ticket);
          if (client is DirectoryStore) {
            client.setGuard(() => ledger.guard(ticket));
            if (pending) client.bypassCache();
          }
          await _reconcile(c, client, ticket);
          // Folders alone can vanish without leaving a SQLite tombstone.
          // Record their identities before the first network await.
          final initialFolders = {
            for (final f in repo.listProjectFolders()) f.id,
          };
          progress?.call('正在读取设备列表…');
          repo.cleanHistory();
          final keys = await client.list();
          final migrated = repo.hasS3State(c.source);
          final ownKey = c.slotKey(_writer);
          if (client is DirectoryStore &&
              client.verifiedListing != null &&
              migrated &&
              keys.contains(ownKey) &&
              !pending &&
              !requiresReview &&
              !pendingHistoryCleanup &&
              enabled &&
              conflicts.isEmpty) {
            final marker = ledger.get(c.source, 'verifiedListing');
            if (marker ==
                '${ledger.revision}:${repo.historyReplicaRevision}:${client.verifiedListing}') {
              ledger.guard(ticket);
              await _write({
                ..._profile,
                'last': DateTime.now().millisecondsSinceEpoch,
              });
              ledger.guard(ticket);
              return _withHabits(c, client, ticket, (
                pulled: 0,
                pushed: 0,
                conflicts: 0,
              ));
            }
          }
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
                ledger.guard(ticket);
                await _write({..._profile, ..._identity()});
              } else {
                own = slot;
              }
            }
            incoming.addAll(slot.entities);
            if (incoming.length > 500000) throw const S3Error('设备数据量过大，已停止同步');
          }
          final legacy = migrated || c.legacyKey == null
              ? null
              : await client.read(c.legacyKey!);
          final taskResult = await _apply(
            c,
            client,
            incoming,
            legacy,
            own,
            initialFolders,
            progress,
            ticket,
            null,
            null,
            onCommitted,
            slots,
          );
          return _withHabits(c, client, ticket, taskResult);
        }).whenComplete(() {
          _active = null;
        });
    _active = run;
    return run;
  }

  Future<S3Result> _apply(
    C c,
    FileStore client,
    List<S3Entity> incoming,
    String? legacy,
    _Slot? own,
    Set<String> initialFolders,
    void Function(String)? progress,
    SyncLease ticket,
    int? expectedRevision,
    Map<KeyId, String>? choices,
    void Function()? onCommitted,
    List<_Slot> slots,
  ) async {
    ledger.guard(ticket);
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
      guard: () => ledger.guard(ticket),
      budget: historyReadBudget,
      ownWriter: _writer,
      idleRevision: idle ? revision : null,
      verifiedWriter: verifiedWriter ? _writer : null,
      auditSequence: own?.device.sequence,
    );
    late final _Frozen result;
    void checkAccess() {
      ledger.guard(ticket);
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
            c.format,
            ticket,
            expectedRevision,
            choices,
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
            c.format,
            ticket,
            expectedRevision,
            choices,
            history,
          );
    ledger.guard(ticket);
    onCommitted?.call();
    checkAccess();
    final root = result.history.root;
    final retained = <String>{
      if (root != null) ..._refs(root, 'blocks'),
      if (root != null) ..._refs(root, 'text'),
    };
    final key = c.slotKey(_writer);
    final body = result.body;
    if (body != null) {
      if (requiresReview) throw const S3Error('旧设备快照已封存，请确认换用新的设备标识');
      if (client is DirectoryStore) await client.verify(key, body);
      ledger.guard(ticket);
      repo.trackHistoryBlocks(c.source, _writer, {
        ...result.history.blocks.keys,
        if (own?.history != null) ..._refs(own!.history!, 'blocks'),
        if (own?.history != null) ..._refs(own!.history!, 'text'),
      });
      progress?.call('正在上传本机快照…');
      await _writeBlocks(
        client,
        c,
        _writer,
        result.history,
        own?.history,
        checkAccess,
      );
      checkAccess();
      final flight = jsonEncode({
        'key': key,
        'hash': s3Hash(body),
        'body': body,
        'bytes': utf8.encode(body).length,
        'count': (jsonDecode(body)['entities'] as List).length,
        'epoch': ticket.epoch,
      });
      ledger.put(c.source, 'upload', flight);
      try {
        await client.put(key, body);
      } on S3Error catch (e) {
        if (e != pendingUpload) ledger.put(c.source, 'upload', null);
        rethrow;
      } catch (_) {
        throw pendingUpload;
      }
      ledger.guard(ticket);
      if (client is DirectoryStore ||
          last == null ||
          own == null ||
          result.history.blocks.isNotEmpty) {
        progress?.call('正在核对云端快照…');
        try {
          if (await client.read(key) != body) throw pendingUpload;
          if (client is DirectoryStore) {
            client.accept(
              key,
              body,
              (jsonDecode(body)['entities'] as List).length,
            );
          }
        } catch (_) {
          throw pendingUpload;
        }
      }
      ledger.guard(ticket);
      ledger.put(c.source, 'upload', null);
    }
    if (client is DirectoryStore) {
      await client.verify(key, null);
      ledger.guard(ticket);
      final stamp = client.verifiedListing;
      ledger.put(
        c.source,
        'verifiedListing',
        stamp != null &&
                result.conflicts == 0 &&
                !history.missingText &&
                history.deferred.isEmpty
            ? '${result.revision}:${result.historyRevision}:$stamp'
            : null,
      );
    }
    checkAccess();
    final pending = repo.pendingHistoryBlocks(c.source, _writer);
    if (!result.blocked &&
        pending.isNotEmpty &&
        !history.unreadableDirectories.contains(_writer)) {
      // Compare the live root before garbage collection, including retries
      // after a lost PUT response. Never delete another writer's objects.
      final current = await _read(client, c.slotKey(_writer), c);
      if (canonical(current.history) != canonical(_historyWire(root)) ||
          current.device.binding != _binding) {
        throw pendingUpload;
      }
      for (final digest in pending) {
        checkAccess();
        if (!retained.contains(digest)) {
          try {
            final path = _blockKey(c, _writer, digest);
            await client.remove(path);
            checkAccess();
            if (await client.read(path) != null) throw pendingUpload;
          } catch (_) {
            throw const S3HistoryWarning('任务已同步，远端历史分块待清理，请重试');
          }
        }
        repo.confirmHistoryBlock(c.source, _writer, digest);
      }
    }
    ledger.guard(ticket);
    if (result.conflicts == 0) {
      await _write({
        ..._profile,
        'last': DateTime.now().millisecondsSinceEpoch,
      });
      ledger.guard(ticket);
      // File destinations do not acknowledge the HTTP queue. Release the
      // purge hold only after verifying this exact revision and target.
      repo.runInTransaction(() {
        ledger.guard(ticket);
        if (ledger.revision == result.revision) {
          ledger.db.execute(
            "UPDATE transfer_undo SET confirmed=1 WHERE confirmed=0 AND channel=? AND target=?",
            [ticket.channel, ticket.source],
          );
        }
        ledger.complete(ticket);
      });
      final oldKey = ledger.get(_alias, 'prior');
      if (oldKey != null && oldKey != _currentKey) {
        await _store.delete(oldKey);
        ledger.put(_alias, 'prior', null);
        ledger.put(_alias, 'credentialSource', null);
      }
    }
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

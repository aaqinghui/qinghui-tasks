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

typedef S3Factory = S3Objects Function(S3Config, String, String);
typedef S3Result = ({int pulled, int pushed, int conflicts});
typedef DeviceSlot = ({
  String writer,
  String binding,
  int time,
  int sequence,
  bool mine,
  String source,
});

class _Slot {
  _Slot(this.device, this.entities);
  final DeviceSlot device;
  final List<S3Entity> entities;
}

_Slot _decode(String text, String key, S3Config c, String mine) {
  try {
    final Json j = jsonDecode(text);
    final String writer = j['writerId'], binding = j['deviceBindingId'];
    checkS3(
      j['format'] == 'qinghui.tasks.s3.sync' &&
          j['version'] == 1 &&
          j['sourceFingerprint'] == c.source &&
          s3Uuid.hasMatch(writer) &&
          s3Uuid.hasMatch(binding) &&
          key == '${c.prefix}$writer.json' &&
          j['sequence'] is int &&
          j['sequence'] > 0 &&
          j['writtenAt'] is int &&
          (j['writtenAt'] as int).abs() <= 8640000000000000 &&
          j.length == 8,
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
    return _Slot((
      writer: writer,
      binding: binding,
      time: j['writtenAt'] as int,
      sequence: j['sequence'] as int,
      mine: writer == mine,
      source: c.source,
    ), entities);
  } catch (_) {
    throw const S3Error('快照损坏或版本不兼容，请检查路径或升级应用');
  }
}

// File-backed merges use a separate connection. Never send SQLite handles
// across isolates or block the UI while encoding a full device snapshot.
typedef _Frozen = ({int pulled, int pushed, int conflicts, String? body});
_Frozen _freeze(
  TaskRepository repo,
  String source,
  String writer,
  String binding,
  List<S3Entity> incoming,
  String? legacy,
  _Slot? own,
  Set<String> initialFolders,
) {
  return repo.runInTransaction(() {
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
    final changed =
        own == null || pushed > 0 || previous.length != result.entities.length;
    final body = changed
        ? jsonEncode({
            'format': 'qinghui.tasks.s3.sync',
            'version': 1,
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
    );
  } finally {
    db.close();
  }
});

/// Owns the single credential record. Atomic replacement keeps endpoints
/// paired with the correct credentials across restarts and failed saves.
class S3Service {
  S3Service(this.repo, this._store, {S3Factory? factory})
    : _factory = factory ?? ((c, a, s) => S3Wire(c, a, s));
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
  Future<void> save(S3Config c, String access, String secret) =>
      _exclusive(() async {
        final (a, s) = _keys(c, access, secret);
        final same = c.source == config?.source;
        await _write({
          if (same) ..._profile else ..._identity(),
          'config': c.toJson(),
          'access': a,
          'secret': s,
        });
        config = c;
        if (!same) repo.clearS3State();
      });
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
    final writer = _writer;
    return raw.length < 65536
        ? _decode(raw, key, c, writer)
        : await _parseLarge(raw, key, c, writer);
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
    final key = '${c.prefix}${slot.writer}.json';
    final latest = await _read(client, key, c);
    if (latest.device != slot) throw const S3Error('设备快照已更新，请刷新后重新确认');
    final own = await _read(client, '${c.prefix}$_writer.json', c);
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
    await client.remove(key);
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
          // Folders alone can vanish without leaving a SQLite tombstone.
          // Record their identities before the first network await.
          final initialFolders = {
            for (final f in repo.listProjectFolders()) f.id,
          };
          progress?.call('正在读取设备列表…');
          final keys = await client.list();
          final incoming = <S3Entity>[];
          _Slot? own;
          var count = 0;
          for (final key in keys) {
            progress?.call('正在读取设备 ${++count}/${keys.length}…');
            final slot = await _read(client, key, c);
            if (slot.device.mine) {
              if (slot.device.binding != _binding) {
                await _write({..._profile, ..._identity()});
              } else {
                own = slot;
              }
            }
            incoming.addAll(slot.entities);
            if (incoming.length > 500000) throw const S3Error('设备数据量过大，已停止同步');
          }
          final migrated = repo.hasS3State(c.source);
          final legacy = migrated ? null : await client.read(c.key);
          progress?.call('正在合并本地修改…');
          final path = repo.s3Location;
          final result = path == ':memory:'
              ? _freeze(
                  repo,
                  c.source,
                  _writer,
                  _binding,
                  incoming,
                  legacy,
                  own,
                  initialFolders,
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
                );
          if (result.body != null) {
            progress?.call('正在上传本机快照…');
            await client.put('${c.prefix}$_writer.json', result.body!);
          }
          await _write({
            ..._profile,
            'last': DateTime.now().millisecondsSinceEpoch,
          });
          return (
            pulled: result.pulled,
            pushed: result.pushed,
            conflicts: result.conflicts,
          );
        }).whenComplete(() {
          _active = null;
        });
    _active = run;
    return run;
  }
}

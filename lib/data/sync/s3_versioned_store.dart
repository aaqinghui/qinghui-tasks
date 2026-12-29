// The final-purge transition never overwrites a v1 slot. Every new slot has
// a manifest bound to the exact v1 bytes and its own uploaded bytes. An old
// writer that resumes after cutover therefore stops the next exchange.
import 'dart:convert';
import '../database/sync_ledger.dart';
import 'file_store.dart';
import 's3_codec.dart';
import 's3_wire.dart';

const _moved = S3Error('旧版 S3 快照发生变化，请停止旧设备同步并重新核对');
const _invalid = S3Error('S3 迁移清单缺失或不匹配，已停止写入');

class VersionedS3Store implements VersionedStore {
  VersionedS3Store(this.wire, this.book) {
    wire.ledger = book;
  }
  final S3Wire wire;
  final SyncLedger book;
  S3Config get c => wire.config;
  String get prefix => '${c.key}.sync/v2/devices/';
  bool _open = false, _allowed = false;
  @override
  bool upgraded = false;
  Json? _base;
  List<String> _slots = [];
  String _actual(String key) => '$prefix${key.substring(c.prefix.length)}';
  String _manifest(String writer, int sequence, String hash) =>
      '${c.key}.sync/v2/migrations/$writer/$sequence-$hash.json';

  @override
  Future<void> probe() async {
    await wire.list();
  }

  Future<Json> _legacy() async {
    final keys = await wire.list()
      ..sort();
    final hashes = <String, String>{};
    for (final k in keys) {
      final raw = await wire.read(k);
      if (raw == null) throw _moved;
      hashes[k] = s3Hash(raw);
    }
    final single = await wire.read(c.key);
    return {
      'legacyObject': single == null ? null : s3Hash(single),
      'v1Slots': hashes,
    };
  }

  @override
  Future<void> open({bool confirmMigration = false}) async {
    _open = true;
    _allowed = confirmMigration;
    final keys = await wire.listSlots(prefix);
    _slots = [for (final k in keys) '${c.prefix}${k.substring(prefix.length)}'];
    upgraded = keys.isNotEmpty;
    if (!upgraded && book.get(c.source, 's3Final') != null) throw _invalid;
    if (upgraded || _allowed) {
      _base = await _legacy();
      if (upgraded) {
        final known = book.get(c.source, 's3Final');
        if (known != null && known != s3Hash(canonical(_base))) throw _moved;
      }
    }
  }

  @override
  Future<List<String>> list() async {
    if (!_open) return wire.list();
    if (upgraded) return _slots;
    return wire.list();
  }

  @override
  Future<String?> read(String key) async {
    if (key.startsWith('${c.key}.sync/history/v1/')) return wire.read(key);
    if (!upgraded || key == c.key) {
      return key == c.key && upgraded ? null : wire.read(key);
    }
    final raw = await wire.read(_actual(key));
    if (raw == null) {
      if (_slots.contains(key)) throw _invalid;
      return null;
    }
    try {
      final Json object = jsonDecode(raw);
      final writer = object['writerId'];
      if (!const {2, 3, 4}.contains(object['version']) ||
          key != c.slotKey(writer)) {
        throw _invalid;
      }
      final hash = s3Hash(raw);
      final proof = await wire.read(
        _manifest(writer, object['sequence'], hash),
      );
      if (proof == null) throw _invalid;
      final expected = _proof(writer, object['sequence'], hash);
      if (canonical(jsonDecode(proof)) != canonical(expected)) throw _moved;
      // The physical v2 manifest governs final purges. The logical
      // history envelope is independent of that storage migration.
      if (object['version'] == 2 && !object.containsKey('history')) {
        object['version'] = 1;
      }
      return jsonEncode(object);
    } on S3Error {
      rethrow;
    } catch (_) {
      throw _invalid;
    }
  }

  Json _proof(String writer, int sequence, String hash) => {
    'version': 2,
    'sourceFingerprint': c.source,
    'writerId': writer,
    'sequence': sequence,
    'snapshotSha256': hash,
    ...?_base,
  };

  @override
  Future<void> put(String key, String data) async {
    if (key.startsWith('${c.key}.sync/history/v1/')) return wire.put(key, data);
    final Json slot = jsonDecode(data);
    final terminal = (slot['entities'] as List).any(
      (e) => e['kind'] == 'task' && e['payload']['purgedAt'] != null,
    );
    if (!upgraded && !terminal) {
      if ((await wire.listSlots(prefix)).isNotEmpty) throw _moved;
      return wire.put(key, data);
    }
    if (!upgraded && !_allowed) {
      throw const S3Error('请停用旧设备，使用「保存并同步」核对并升级 S3 清除保护');
    }
    c.checkKeyLength(migration: true);
    if (_base == null || canonical(await _legacy()) != canonical(_base)) {
      throw _moved;
    }
    if (slot['version'] == 1) slot['version'] = 2;
    final raw = jsonEncode(slot), hash = s3Hash(raw);
    final String writer = slot['writerId'];
    final int sequence = slot['sequence'];
    final manifest = _manifest(writer, sequence, hash);
    final proof = canonical(_proof(writer, sequence, hash));
    final existing = await wire.read(manifest);
    if (existing != null && existing != proof) throw _invalid;
    if (existing == null) await wire.put(manifest, proof);
    if (await wire.read(manifest) != proof) throw _invalid;
    if (canonical(await _legacy()) != canonical(_base)) throw _moved;
    upgraded = true;
    await wire.put(_actual(key), raw);
    if (await read(key) != data) throw pendingUpload;
    book.put(c.source, 's3Final', s3Hash(canonical(_base)));
  }

  @override
  Future<void> remove(String key) async {
    if (key.startsWith('${c.key}.sync/history/v1/')) return wire.remove(key);
    await wire.remove(upgraded ? _actual(key) : key);
    _slots.remove(key);
  }

  @override
  void close() => wire.close();
}

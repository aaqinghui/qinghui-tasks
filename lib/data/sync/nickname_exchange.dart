// Nicknames are a separate, explicitly authorized preference stream.
// HTTP uses conditional revisions. File writes use unique immutable keys and
// writer vectors, so a delayed PUT cannot replace a later edit or reset.
// No session, display email or local grant is serialized into these records.
import 'dart:convert';
import 'package:uuid/uuid.dart';
import '../database/sync_ledger.dart';
import '../repositories/nickname_repository.dart';
import '../repositories/task_repository.dart';
import 'file_store.dart';
import 's3_codec.dart';
import 'sync_protocol.dart';
import 's3_versioned_store.dart';
import 's3_wire.dart';
import 'webdav_wire.dart';

const _bad = S3Error('昵称版本不完整，请核对同步位置');
const _path = 'preferences/v1/profile';
typedef _Head = ({Clock clock, String value, String id});
typedef ProfileHttp = Future<Json> Function(Json? change);

Clock _clock(Object? v) {
  if (v is! Map || v.length > 128) throw _bad;
  final c = <String, int>{};
  for (final e in v.entries) {
    final n = e.value;
    if (e.key is! String ||
        (!s3Uuid.hasMatch(e.key) && e.key != 'http') ||
        n is! int ||
        n < 1 ||
        n > 9007199254740991) {
      throw _bad;
    }
    c[e.key] = n;
  }
  return c;
}

class _Files {
  _Files(this.client, this.location, this.guard);
  final FileStore client;
  final FileLocation location;
  final void Function() guard;
  // Local leases include a device-specific grant. Only the shared storage
  // location and the verified space identify a record on another device.
  String get sharedSource => location.deltaSpace == null
      ? location.source
      : s3Hash(jsonEncode([location.storageSource, location.deltaSpace]));
  String get prefix => '${(location as S3Config).key}.sync/$_path/';
  S3Wire get storage {
    if (client is VersionedS3Store) return (client as VersionedS3Store).wire;
    if (client is S3Wire) return client as S3Wire;
    throw _bad;
  }

  Future<String?> read(String key) {
    guard();
    if (client case final WebDavWire dav) {
      return dav.readHabit(_path, key, guard);
    }
    return storage.read('$prefix$key');
  }

  Future<List<_Head>> heads() async {
    guard();
    final keys = client is WebDavWire
        ? await (client as WebDavWire).habitListing(_path, guard)
        : (await storage.listSlots(
            '${prefix}devices/',
            maxKeys: 512,
          )).map((s) => s.substring(prefix.length)).toList();
    final heads = <_Head>[];
    if (keys.length > 512) throw _bad;
    for (final k in keys) {
      final raw = await read(k);
      if (raw == null || raw.length > 16384) throw _bad;
      final v = jsonDecode(raw);
      if (v is! Json ||
          v['schema'] != 1 ||
          v['source'] != sharedSource ||
          k != 'devices/${v["id"]}.json' ||
          v['value'] is! String ||
          !NicknameRepository.valid(v['value'])) {
        throw _bad;
      }
      final digest = v.remove('digest');
      if (digest != s3Hash(canonical(v))) throw _bad;
      final clock = _clock(v['clock']);
      if (clock.containsKey('http') || !clock.containsKey(v['writer'])) {
        throw _bad;
      }
      if (heads.any((h) => canonical(h.clock) == canonical(clock))) throw _bad;
      if (heads.any((h) => dominates(h.clock, clock))) continue;
      heads.removeWhere((h) => dominates(clock, h.clock));
      heads.add((
        clock: clock,
        value: v['value'] as String,
        id: v['id'] as String,
      ));
    }
    return heads;
  }

  Future<void> put(Json flight) async {
    final key = 'devices/${flight["id"]}.json';
    final body = canonical({...flight, 'digest': s3Hash(canonical(flight))});
    final old = await read(key);
    if (old == body) return;
    if (old != null) throw _bad;
    guard();
    if (client case final WebDavWire dav) {
      await dav.writeHabit(_path, key, body, guard);
    } else {
      if (utf8.encode('$prefix$key').length > 1024) {
        throw const S3Error('对象路径过长，请缩短后重试');
      }
      await storage.put('$prefix$key', body);
    }
    if (await read(key) != body) throw const S3Error('昵称上传待核对，请重试');
  }
}

/// A single exchange runs inside the existing target writer fence.
class NicknameExchange {
  NicknameExchange(this.repo, this.ticket)
    : names = NicknameRepository(repo),
      grant = repo.ledger.get(ticket.source, 'nick.grant');
  final TaskRepository repo;
  final SyncLease ticket;
  final String? grant;
  final NicknameRepository names;
  String get source => ticket.source;
  String? _get(String key) => repo.ledger.get(source, 'nick.$key');
  void _put(String key, Object? data) => repo.ledger.put(
    source,
    'nick.$key',
    data == null ? null : canonical(data),
  );
  void guard() {
    repo.ledger.guard(ticket);
    if (grant == null || grant != _get('grant')) {
      throw const S3Error('昵称同步授权已变更');
    }
  }

  Future<void> files(FileLocation c, FileStore client) async {
    if (grant == null) return;
    if (c.source != source) throw _bad;
    final files = _Files(client, c, guard);
    await _run(files.heads, (flight) async {
      await files.put({...flight, 'source': files.sharedSource});
      return true;
    });
  }

  Future<void> http(ProfileHttp call) async {
    if (grant == null) return;
    await _run(
      () async {
        final response = await call(null);
        final n = response['version'],
            value = response['value'],
            id = response['id'];
        if (response['schema'] != 1 ||
            n is! int ||
            n < 0 ||
            value is! String ||
            id is! String) {
          throw _bad;
        }
        if (n == 0) {
          if (id != '' || value != '') throw _bad;
          return [];
        }
        if (!s3Uuid.hasMatch(id)) throw _bad;
        return [
          (clock: {'http': n}, value: value, id: id),
        ];
      },
      (v) async {
        final n = v['clock']['http'] as int;
        final receipt = await call({
          'schema': 1,
          'id': v['id'],
          'value': v['value'],
          'base': n - 1,
        });
        if (receipt['conflict'] == true) return false;
        if (receipt['id'] != v['id'] ||
            receipt['version'] != n ||
            receipt['schema'] != 1) {
          throw _bad;
        }
        return true;
      },
    );
  }

  Future<void> _run(
    Future<List<_Head>> Function() read,
    Future<bool> Function(Json) send,
  ) async {
    guard();
    try {
      final previous = _get('flight');
      if (previous != null) {
        final frozen = jsonDecode(previous) as Json;
        // Only the identical request may be retried after an uncertain response.
        await _publish(frozen, send);
      }
      guard();
      final heads = await read();
      guard();
      final clock = joined(heads.map((h) => h.clock));
      final base = _clock(jsonDecode(_get('base') ?? '{}'));
      // Missing history needs a new, explicit choice. Keep the old vector
      // as a causal floor so a delayed pre-recovery object cannot win later.
      final missing = !base.entries.every(
        (e) => (clock[e.key] ?? 0) >= e.value,
      );
      final invalid = heads.any((h) => !NicknameRepository.valid(h.value));
      final first = _get('first') != null;
      final local = names.value;
      final rawChoice = _get('choice');
      final decision = rawChoice == null ? null : jsonDecode(rawChoice) as Json;
      final choice =
          decision != null &&
              decision['local'] == local &&
              decision['missing'] == missing &&
              decision['invalid'] == invalid &&
              canonical(decision['clock']) == canonical(clock)
          ? decision['value'] as String
          : null;
      final remote = heads
          .map((h) => h.value)
          .where(NicknameRepository.valid)
          .toSet();
      final changed = canonical(base) != canonical(clock);
      final edited = _get('pending') != null || first && local != null;
      if (choice == null &&
          (missing ||
              invalid ||
              remote.length > 1 ||
              remote.isNotEmpty &&
                  edited &&
                  (first || changed) &&
                  !remote.contains(local))) {
        _put('conflict', {
          'values': {
            if (local != null || invalid || missing) local ?? '',
            ...remote,
          }.toList(),
          'missing': missing,
          'invalid': invalid,
          'clock': clock,
          'local': local,
        });
        _put('choice', null);
        return;
      }
      final next = choice ?? (edited ? local : remote.firstOrNull);
      final floor = _clock(jsonDecode(_get('floor') ?? '{}'));
      final covered = floor.entries.every(
        (e) => (clock[e.key] ?? 0) >= e.value,
      );
      if (next == null ||
          !missing &&
              !invalid &&
              remote.length == 1 &&
              remote.single == next &&
              covered) {
        repo.runInTransaction(() {
          if (next != null && next != local) {
            repo.ledger.put(NicknameRepository.key, 'value', next);
            repo.ledger.put(NicknameRepository.key, 'edit', heads.first.id);
          }
          _ack(clock);
        });
        return;
      }
      final writer = ticket.channel == 'http'
          ? 'http'
          : missing
          ? const Uuid().v4()
          : _get('writer') ?? const Uuid().v4();
      if (writer != 'http') repo.ledger.put(source, 'nick.writer', writer);
      final vector = increment(
        joined([clock, floor, if (missing && writer != 'http') base]),
        writer,
      );
      final flight = {
        'schema': 1,
        'source': source,
        'writer': writer,
        'clock': vector,
        'id': const Uuid().v4(),
        'value': next,
      };
      repo.runInTransaction(() {
        if (next != local) {
          repo.ledger.put(NicknameRepository.key, 'value', next);
          repo.ledger.put(
            NicknameRepository.key,
            'edit',
            flight['id'] as String,
          );
        }
        _put('pending', {'value': next, 'id': names.change});
        if (writer != 'http') _put('floor', vector);
        _put('flight', flight);
      });
      await _publish(flight, send);
    } catch (_) {
      if (grant == _get('grant')) _put('issue', true);
      rethrow;
    }
  }

  void _ack(Clock clock) {
    _put('base', clock);
    for (final key in [
      'first',
      'issue',
      'pending',
      'choice',
      'conflict',
      'flight',
    ]) {
      _put(key, null);
    }
  }

  Future<void> _publish(Json flight, Future<bool> Function(Json) send) async {
    guard();
    final bool ok;
    try {
      ok = await send(flight);
    } on SyncApiException catch (error) {
      guard();
      final code = error.statusCode;
      if (code != null &&
          code >= 400 &&
          code < 500 &&
          !const {408, 409, 429}.contains(code)) {
        // A definitive rejection cannot have committed the frozen payload.
        // Keep pending so the next edit gets a fresh operation ID.
        _put('flight', null);
      }
      rethrow;
    }
    guard();
    if (!ok) {
      _put('flight', null);
      throw const S3Error('昵称已在其他设备修改，请重新核对');
    }
    repo.runInTransaction(() {
      final pending = _get('pending');
      _ack(_clock(flight['clock']));
      if (names.value != flight['value']) {
        repo.ledger.put(source, 'nick.pending', pending);
      }
    });
  }
}

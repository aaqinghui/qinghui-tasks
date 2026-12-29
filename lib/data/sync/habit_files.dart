// File targets store independent, self-contained operation cuts per writer.
// Immutable chunks are published before the manifest. A timed-out manifest
// can never be safely reused: a delayed PUT might still replace a newer one.
import 'dart:convert';
import 'dart:math' as math;
import 'package:uuid/uuid.dart';
import 'file_store.dart';
import 'habit_exchange.dart';
import 's3_versioned_store.dart';
import 's3_wire.dart';
import 'webdav_wire.dart';
import '../../domain/models/habit.dart';

abstract interface class HabitFiles {
  Future<List<String>> list();
  Future<String?> read(String key);
  Future<void> write(String key, String body);
}

class ScopedFiles implements HabitFiles {
  ScopedFiles(this.client, this.path, this.prefix, this.guard);
  final FileStore client;
  final String path, prefix;
  final void Function() guard;
  S3Wire get s3 => (client as VersionedS3Store).wire;
  WebDavWire get dav => client as WebDavWire;
  @override
  Future<List<String>> list() async {
    guard();
    if (client is WebDavWire) return dav.groupListing(path, guard);
    if (client is! VersionedS3Store) throw const S3Error('当前存储未提供分组支持');
    final keys = await s3.listSlots('${prefix}devices/');
    return keys.map((key) => key.substring(prefix.length)).toList();
  }

  @override
  Future<String?> read(String key) async {
    guard();
    if (client is WebDavWire) return dav.readGroup(path, key, guard);
    return s3.read('$prefix$key');
  }

  @override
  Future<void> write(String key, String body) async {
    guard();
    if (client is WebDavWire) {
      return dav.writeGroup(path, key, body, guard);
    }
    if (utf8.encode('$prefix$key').length > 850) {
      throw const S3Error('分组文件路径过长');
    }
    await s3.put('$prefix$key', body);
  }
}

Future<({int pulled, int pushed, int conflicts})> syncHabitFiles(
  FileLocation location,
  FileStore client,
  HabitExchange stream, {
  void Function(List<HabitJson>, Map<String, String>)? compare,
}) async {
  final path = 'habits/v1/${stream.scope}';
  final prefix = location is S3Config ? '${location.key}.sync/$path/' : '';
  return exchangeHabitFiles(
    stream,
    ScopedFiles(client, path, prefix, stream.guard),
    compare: compare,
    sharedSource: location.sharedSource,
  );
}

const _broken = S3Error('习惯快照不完整或版本不兼容，已停止写入');
void _check(bool ok) {
  if (!ok) throw _broken;
}

final _hash = RegExp(r'^[0-9a-f]{64}$');

/// Both inline and split manifests digest the exact same UTF-8 payload.
Future<({int pulled, int pushed, int conflicts})> exchangeHabitFiles(
  HabitExchange stream,
  HabitFiles files, {
  int partBytes = 6 * 1024 * 1024,
  String? sharedSource,
  void Function(List<HabitJson>, Map<String, String>)? compare,
}) async {
  stream.guard();
  final identity = sharedSource ?? stream.target;
  final previous = stream.get('flight');
  if (previous != null && stream.get('rotate') != 'yes') {
    throw const S3Error('习惯上传结果待核对，请到同步与备份确认更换写入标识');
  }
  final raw = await files.list();
  stream.guard();
  final keys = raw.toSet();
  _check(keys.length == raw.length && keys.length <= 64);
  final known = Map<String, dynamic>.from(
    jsonDecode(stream.get('known') ?? '{}'),
  );
  final cuts = <String, HabitJson>{};
  final hashes = <String, String>{};
  final heads = <String, HabitJson>{};
  final retired = <String, Set<String>>{};
  final groups = <String, List<HabitJson>>{};
  var total = 0;
  final flight = previous == null ? null : jsonDecode(previous) as HabitJson;
  if (flight != null) keys.add(flight['key']);
  // DAV does not promise a listing order. Keep both preview reads stable
  // without dropping any writer or weakening the per-file digest checks.
  final orderedKeys = keys.toList()..sort();
  for (final key in orderedKeys) {
    _check(
      key.startsWith('devices/') && key.endsWith('.json') && key.length == 49,
    );
    final writer = key.substring(8, key.length - 5);
    _check(s3Uuid.hasMatch(writer));
    stream.guard();
    final body = await files.read(key);
    if (body == null && flight?['key'] == key) continue;
    _check(body != null);
    final m = jsonDecode(body!) as HabitJson;
    _check(
      m['format'] == 'qinghui.habits' &&
          m['version'] == 1 &&
          m['group'] == stream.scope &&
          m['source'] == identity &&
          m['writer'] == writer &&
          s3Uuid.hasMatch(m['binding']) &&
          m['sequence'] is int &&
          m['sequence'] > 0 &&
          m.containsKey('inline') != m.containsKey('parts'),
    );
    final hash = hashes[key] = s3Hash(body);
    final old = known[key];
    if (old != null) {
      _check(
        old['binding'] == m['binding'] &&
            (m['sequence'] > old['sequence'] ||
                m['sequence'] == old['sequence'] && old['hash'] == hash),
      );
    }
    for (final item in m['predecessors'] as List) {
      _check(
        s3Uuid.hasMatch(item['writer']) && s3Uuid.hasMatch(item['binding']),
      );
      final oldKey = 'devices/${item['writer']}.json';
      (retired[oldKey] ??= {}).addAll((item['hashes'] as List).cast<String>());
    }
    heads[key] = {
      'hash': hash,
      'sequence': m['sequence'],
      'binding': m['binding'],
    };
    cuts[key] = m;
  }
  for (final key in known.keys) {
    if (!heads.containsKey(key) &&
        !retired.containsKey(key) &&
        flight?['key'] != key) {
      throw _broken;
    }
  }
  for (final slot in cuts.entries) {
    final m = slot.value;
    if (retired[slot.key]?.contains(hashes[slot.key]) == true) continue;
    final bytes = <int>[];
    if (m.containsKey('inline')) {
      bytes.addAll(utf8.encode(m['inline'] as String));
    } else {
      final parts = m['parts'] as List;
      _check(parts.isNotEmpty && parts.length <= 1024);
      for (final part in parts) {
        final hash = part['hash'] as String;
        _check(
          _hash.hasMatch(hash) &&
              part['bytes'] is int &&
              part['bytes'] > 0 &&
              part['bytes'] <= 6 * 1024 * 1024,
        );
        stream.guard();
        final encoded = await files.read('parts/${m['writer']}/$hash.json');
        _check(encoded != null && s3Hash(encoded) == hash);
        final decoded = base64Decode(jsonDecode(encoded!) as String);
        _check(
          decoded.length == part['bytes'] &&
              bytes.length + decoded.length <= 128 * 1024 * 1024,
        );
        bytes.addAll(decoded);
      }
    }
    total += bytes.length;
    _check(total <= 256 * 1024 * 1024 && bytes.length == m['size']);
    final payload = utf8.decode(bytes);
    _check(s3Hash(payload) == m['digest']);
    groups[slot.key] = (jsonDecode(payload) as List).cast<HabitJson>();
  }
  stream.guard();
  var writer = stream.get('writer') ?? const Uuid().v4();
  var binding = stream.get('binding') ?? const Uuid().v4();
  final history = (jsonDecode(stream.get('history') ?? '[]') as List)
      .cast<dynamic>();
  if (flight != null) {
    final key = flight['key'] as String;
    final allowed = <String>[
      flight['hash'],
      if (flight['prior'] != null) flight['prior'],
    ];
    if (hashes[key] != null && !allowed.contains(hashes[key])) {
      throw const S3Error('旧习惯槽内容不符，请核对写入设备');
    }
    // Journal cuts intentionally omit unapproved rows. Neither an old
    // manifest nor the delayed replacement is known to be fully covered.
    // Keep both possible digests readable under the old writer; version
    // ancestry deduplicates any notes also published by the successor.
    if (stream.scope != 'journal') {
      history.add({
        'writer': writer,
        'binding': binding,
        'sequence': flight['sequence'],
        'hashes': allowed,
      });
    }
    writer = const Uuid().v4();
    binding = const Uuid().v4();
  }
  // A withdrawn import grant must not replace the only remote copy. Publish
  // unrelated notes under a fresh writer, leaving the restricted slot intact.
  if (stream.scope == 'journal' && stream.pendingImports().isNotEmpty) {
    final ownGroups = groups['devices/$writer.json'] ?? const <HabitJson>[];
    final allowed = stream
        .outgoing(all: true)
        .expand((g) => g['changes'] as List)
        .map((c) => c['after']['id'])
        .toSet();
    if (ownGroups.any(
      (g) => (g['changes'] as List).any(
        (c) => !allowed.contains(c['after']['id']),
      ),
    )) {
      if (flight != null) throw const S3Error('请先核对待授权日志和未决上传');
      writer = const Uuid().v4();
      binding = const Uuid().v4();
    }
  }
  final own = 'devices/$writer.json';
  final prior = cuts[own];
  if (prior != null) _check(prior['binding'] == binding);
  final incoming = <String, HabitJson>{};
  for (final group in groups.values.expand((list) => list)) {
    final id = group['groupId'] as String;
    // Multiple writers can carry the same operation, but never different keys.
    if (incoming.containsKey(id)) {
      final other = incoming[id]!;
      _check(
        jsonEncode(
              (other['changes'] as List)
                  .map((e) => [e['after']['type'], e['after']['id']])
                  .toList(),
            ) ==
            jsonEncode(
              (group['changes'] as List)
                  .map((e) => [e['after']['type'], e['after']['id']])
                  .toList(),
            ),
      );
    } else {
      incoming[id] = group;
    }
  }
  final sorted = <HabitJson>[];
  final visited = <String>{}, visiting = <String>{};
  void visit(String id) {
    if (visited.contains(id)) return;
    _check(visiting.add(id));
    final g = incoming[id]!;
    for (final c in g['changes'] as List) {
      final parent = c['before']?['stamp'];
      if (parent is String && incoming.containsKey(parent)) visit(parent);
    }
    visiting.remove(id);
    visited.add(id);
    sorted.add(g);
  }

  for (final g in incoming.values) {
    if ((g['changes'] as List).any(
      (e) => e['before'] == null && e['after']['type'] == 'habit',
    )) {
      visit(g['groupId']);
    }
  }
  for (final id in incoming.keys) {
    visit(id);
  }
  if (compare != null) {
    stream.guard();
    compare(sorted, hashes);
    return (pulled: 0, pushed: 0, conflicts: 0);
  }
  if (sorted.isEmpty) stream.freezeEmptyFileTarget();
  final pulled = stream.receive(sorted);
  final conflicting = stream.conflicts;
  final pending = stream.outgoing();
  final full = stream.outgoing(all: true);
  final frozenRevision = stream.repo.revision;
  void verifyConsent() {
    stream.guard();
    if (stream.scope == 'journal' && frozenRevision != stream.repo.revision) {
      throw const S3Error('日志已变化，请重新同步');
    }
  }

  if ((conflicting.isNotEmpty &&
          (stream.scope == 'journal' || flight != null)) ||
      flight == null && pending.isEmpty) {
    stream.put('known', jsonEncode(heads));
    return (pulled: pulled, pushed: 0, conflicts: conflicting.length);
  }
  final payload = jsonEncode(full);
  final bytes = utf8.encode(payload);
  _check(bytes.length <= 128 * 1024 * 1024);
  final sequence = ((prior?['sequence'] as int?) ?? 0) + 1;
  final manifest = <String, dynamic>{
    'format': 'qinghui.habits',
    'version': 1,
    'source': identity,
    'group': stream.scope,
    'writer': writer,
    'binding': binding,
    'sequence': sequence,
    'predecessors': history,
    'digest': s3Hash(payload),
    'size': bytes.length,
  };
  if (bytes.length <= partBytes) {
    manifest['inline'] = payload;
  } else {
    final parts = <HabitJson>[];
    for (int i = 0; i < bytes.length; i += partBytes) {
      final chunk = bytes.sublist(i, math.min(i + partBytes, bytes.length));
      final encoded = jsonEncode(base64Encode(chunk));
      final hash = s3Hash(encoded);
      final key = 'parts/$writer/$hash.json';
      stream.guard();
      final existing = await files.read(key);
      if (existing == null) {
        stream.guard();
        verifyConsent();
        await files.write(key, encoded);
        stream.guard();
        _check(await files.read(key) == encoded);
      } else {
        _check(existing == encoded);
      }
      parts.add({'hash': hash, 'bytes': chunk.length});
    }
    manifest['parts'] = parts;
  }
  stream.guard();
  final current = await files.read(own);
  _check(current == null ? prior == null : s3Hash(current) == hashes[own]);
  verifyConsent();
  final body = jsonEncode(manifest);
  _check(utf8.encode(body).length <= 25 * 1024 * 1024);
  stream.guard();
  stream.repo.database.transaction(() {
    stream.put('writer', writer);
    stream.put('binding', binding);
    stream.put('history', jsonEncode(history));
    stream.put('rotate', null);
    stream.put(
      'flight',
      jsonEncode({
        'key': own,
        'prior': hashes[own],
        'sequence': sequence,
        'hash': s3Hash(body),
        'body': body,
      }),
    );
  });
  await files.write(own, body);
  stream.guard();
  _check(await files.read(own) == body);
  stream.guard();
  heads[own] = {'hash': s3Hash(body), 'binding': binding, 'sequence': sequence};
  stream.repo.database.transaction(() {
    stream.put('flight', null);
    stream.put('known', jsonEncode(heads));
    for (final g in pending) {
      stream.put("ack:${g['groupId']}", '1');
    }
  });
  return (
    pulled: pulled,
    pushed: pending.length,
    conflicts: conflicting.length,
  );
}

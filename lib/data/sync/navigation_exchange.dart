// Navigation is an opt-in, two-key replica independent of task snapshots.
// Compare per-key vectors. A configuration observed after local edits must
// never acknowledge those edits unless the same values have been persisted.
import 'dart:convert';
import 'package:uuid/uuid.dart';
import 'package:collection/collection.dart';
import '../../domain/models/main_navigation.dart';
import '../database/sync_ledger.dart';
import '../repositories/navigation_repository.dart';
import 'habit_files.dart' show HabitFiles, ScopedFiles;
import 'file_store.dart';
import 's3_wire.dart';

const navigationCapability = 'navigation-preferences-v1';
typedef _Map = Map<String, dynamic>;
const _equal = DeepCollectionEquality();
const _keys = [NavigationLayout.tabsKey, NavigationLayout.modeKey];
const _invalid = S3Error('主导航数据不完整或版本不兼容，已保留本机设置');
void _check(bool value) {
  if (!value) throw _invalid;
}

_Map _join(Iterable<_Map> clocks) {
  final out = <String, int>{};
  for (final vector in clocks) {
    for (final e in vector.entries) {
      if ((out[e.key] ?? 0) < e.value) out[e.key] = e.value as int;
    }
  }
  return out;
}

bool _covers(_Map a, _Map b) =>
    b.entries.every((e) => (a[e.key] ?? 0) >= e.value);

class _Head {
  _Head(this.writer, this.seq, this.values, this.clocks, this.source);
  final String writer, source;
  final int seq;
  final _Map values, clocks;
  String get key => 'devices/$writer.json';
  String encode() {
    final body = jsonEncode({
      'format': 'qinghui.navigation',
      'version': 1,
      'source': source,
      'writer': writer,
      'sequence': seq,
      'values': values,
      'clocks': clocks,
    });
    return jsonEncode({'body': body, 'digest': s3Hash(body)});
  }

  static _Head decode(String raw, String source) {
    _check(raw.length < 65536);
    final wrapper = jsonDecode(raw) as _Map;
    final body = wrapper['body'] as String;
    _check(wrapper.length == 2 && wrapper['digest'] == s3Hash(body));
    final data = jsonDecode(body) as _Map;
    _check(
      data.length == 7 &&
          data['format'] == 'qinghui.navigation' &&
          data['version'] == 1 &&
          data['source'] == source,
    );
    final id = data['writer'] as String, seq = data['sequence'] as int;
    _check(s3Uuid.hasMatch(id) && seq > 0);
    final layout = NavigationLayout.parse(data['values']);
    final clocks = data['clocks'] as _Map;
    _check(clocks.length == 2);
    for (final key in _keys) {
      final vector = clocks[key] as _Map;
      _check(
        vector.isNotEmpty &&
            vector.length <= 64 &&
            vector.entries.every(
              (e) =>
                  s3Uuid.hasMatch(e.key) &&
                  e.value is int &&
                  e.value > 0 &&
                  e.value < 9007199254740991,
            ),
      );
      _check((vector[id] ?? 0) <= seq);
    }
    return _Head(id, seq, layout.toJson(), clocks, source);
  }
}

/// A writer only replaces a confirmed slot. An indeterminate upload retires
/// that path permanently so that a late PUT cannot overwrite a newer snapshot.
class NavigationExchange {
  NavigationExchange(this.repo, this.ticket)
    : grant = repo.book.get(ticket.source, NavigationRepository.grantKey);
  final NavigationRepository repo;
  final SyncLease ticket;
  final String? grant;
  String get source => ticket.source;
  SyncLedger get book => repo.book;
  String? _get(String key) => book.get(source, 'navigation:$key');
  void _put(String key, String? value) =>
      book.put(source, 'navigation:$key', value);
  void guard() {
    book.guard(ticket);
    if (grant == null || !repo.authorized || grant != _get('grant')) {
      throw const SyncScopeException('主导航同步授权已变化');
    }
  }

  Future<({int pulled, int pushed, int conflicts})> syncFiles(
    FileLocation location,
    FileStore client,
  ) {
    if (location.source != source) throw const SyncScopeException('导航同步位置已变化');
    const path = 'preferences/navigation/v1';
    final prefix = location is S3Config ? '${location.key}.sync/$path/' : '';
    return sync(
      ScopedFiles(client, path, prefix, guard),
      sharedSource: location.sharedSource,
    );
  }

  Future<({int pulled, int pushed, int conflicts})> syncHttp(
    Future<Map<String, dynamic>> Function(bool, Map<String, dynamic>) request,
  ) => sync(_HttpHeads(request, guard, source));

  Future<({int pulled, int pushed, int conflicts})> sync(
    HabitFiles files, {
    String? sharedSource,
  }) async {
    final identity = sharedSource ?? source;
    guard();
    final known = jsonDecode(_get('known') ?? '{}') as _Map;
    final list = await files.list();
    guard();
    _check(
      list.length <= 64 &&
          list.toSet().length == list.length &&
          list.toSet().containsAll(known.keys),
    );
    final heads = <_Head>[];
    final hashes = <String, dynamic>{};
    final flight = _get('flight');
    final uncertain = flight == null ? null : _Head.decode(flight, identity);
    var writer = _get('writer') ?? const Uuid().v4();
    for (final key in list) {
      _check(
        key.length == 49 &&
            key.startsWith('devices/') &&
            key.endsWith('.json') &&
            s3Uuid.hasMatch(key.substring(8, 44)),
      );
      guard();
      final raw = await files.read(key);
      guard();
      if (raw == null) throw _invalid;
      final head = _Head.decode(raw, identity);
      final old = known[key];
      final hash = s3Hash(raw);
      _check(
        head.key == key &&
            (old == null ||
                head.seq > old['sequence'] ||
                head.seq == old['sequence'] && hash == old['digest']),
      );
      hashes[key] = {'sequence': head.seq, 'digest': hash};
      heads.add(head);
    }
    final own = heads.where((h) => h.writer == writer).firstOrNull;
    var rotate = false;
    if (uncertain != null) {
      if (own == null || own.seq < uncertain.seq) {
        rotate = true;
        writer = const Uuid().v4();
      } else {
        _check(own.seq == uncertain.seq && own.encode() == uncertain.encode());
      }
    }
    guard();
    final local = repo.current!.toJson();
    final dirty = jsonDecode(_get('pending') ?? '{}') as _Map;
    final base = jsonDecode(_get('base') ?? '{}') as _Map;
    final review = _get('review') != null;
    final next = {...local};
    final clocks = <String, dynamic>{};
    final changed = <String>{};
    final choices = <_Map>[];
    final conflicts = <String, List<dynamic>>{};
    for (final key in _keys) {
      final possible = heads
          .where(
            (h) => !heads.any(
              (x) =>
                  _covers(x.clocks[key], h.clocks[key]) &&
                  !_covers(h.clocks[key], x.clocks[key]),
            ),
          )
          .toList();
      final observed = _join(heads.map((h) => h.clocks[key] as _Map));
      final previous = (base[key] as _Map?) ?? {};
      clocks[key] = observed;
      final variants = <dynamic>[];
      for (final h in possible) {
        for (final other in possible) {
          if (_equal.equals(h.clocks[key], other.clocks[key])) {
            _check(_equal.equals(h.values[key], other.values[key]));
          }
        }
        if (!variants.any((v) => _equal.equals(v, h.values[key]))) {
          variants.add(h.values[key]);
        }
      }
      final pending = dirty.containsKey(key);
      final theirs = variants.firstOrNull;
      final same = variants.length == 1 && _equal.equals(theirs, local[key]);
      final remoteNew = !_covers(previous, observed);
      if (variants.isEmpty) {
        if (_get('localOnly') != null && !pending) {
          conflicts[key] = [];
          continue;
        }
        changed.add(key);
      } else if (!same &&
          (review ||
              (remoteNew && pending) ||
              variants.length > 1 && (!pending || remoteNew))) {
        conflicts[key] = variants;
      } else if (pending && !same) {
        changed.add(key);
      } else if (!same) {
        next[key] = theirs;
      } else if (variants.length == 1 && possible.length > 1 && pending) {
        changed.add(key);
      }
    }
    if (conflicts.isNotEmpty) {
      var options = <_Map>[next];
      for (final e in conflicts.entries) {
        options = [
          for (final option in options)
            for (final value in [local[e.key], ...e.value])
              {...option, e.key: value},
        ];
      }
      for (final option in options) {
        if (!choices.any((v) => _equal.equals(option, v))) choices.add(option);
      }
      repo.database.transaction(() {
        guard();
        _put('choices', jsonEncode(choices));
        _put('observed', jsonEncode(clocks));
        _put('known', jsonEncode(hashes));
      });
      return (pushed: 0, pulled: 0, conflicts: 1);
    }
    final pulled = _equal.equals(next, local) ? 0 : 1;
    final publish = changed.isNotEmpty || rotate;
    if (publish) {
      final seq = rotate ? 1 : (own?.seq ?? 0) + 1;
      for (final key in _keys) {
        if (rotate) {
          clocks[key] = _join([
            clocks[key] as _Map,
            uncertain!.clocks[key] as _Map,
          ]);
        }
        if (changed.contains(key) || rotate) clocks[key][writer] = seq;
      }
      final head = _Head(writer, seq, next, clocks, identity);
      if (!hashes.containsKey(head.key)) {
        _check(hashes.length < 64);
        guard();
        _check(await files.read(head.key) == null);
        guard();
      }
      final raw = head.encode();
      repo.database.transaction(() {
        guard();
        if (!_equal.equals(repo.current!.toJson(), local) ||
            _get('flight') != flight) {
          throw const SyncScopeException('导航已变化，请重新同步');
        }
        _put('writer', writer);
        _put('flight', raw);
      });
      guard();
      await files.write(head.key, raw);
      guard();
      _check(await files.read(head.key) == raw);
      guard();
      hashes[head.key] = {'sequence': seq, 'digest': s3Hash(raw)};
    }
    repo.database.transaction(() {
      guard();
      _put('known', jsonEncode(hashes));
      _put('base', jsonEncode(clocks));
      _put('flight', null);
      if (!_equal.equals(repo.current!.toJson(), local) ||
          !_equal.equals(dirty, jsonDecode(_get('pending') ?? '{}'))) {
        return;
      }
      if (pulled != 0) repo.apply(NavigationLayout.parse(next));
      _put('review', null);
      _put('pending', null);
      _put('choices', null);
      _put('localOnly', null);
    });
    return (pulled: pulled, pushed: publish ? 1 : 0, conflicts: 0);
  }
}

/// HTTP returns the current bounded set of workspace heads in one read.
/// Successful writes echo the exact envelope accepted under the workspace lock.
class _HttpHeads implements HabitFiles {
  _HttpHeads(this.request, this.guard, this.source);
  final Future<Map<String, dynamic>> Function(bool, Map<String, dynamic>)
  request;
  final void Function() guard;
  final String source;
  final heads = <String, String>{};
  @override
  Future<List<String>> list() async {
    guard();
    final reply = await request(false, {});
    guard();
    for (final entry in reply['heads'] as List) {
      final raw = jsonEncode({
        'body': entry['body'],
        'digest': entry['digest'],
      });
      final head = _Head.decode(raw, source);
      _check(!heads.containsKey(head.key));
      heads[head.key] = raw;
    }
    return heads.keys.toList();
  }

  @override
  Future<String?> read(String key) async {
    guard();
    return heads[key];
  }

  @override
  Future<void> write(String key, String body) async {
    guard();
    final incoming = jsonDecode(body) as _Map;
    final reply = await request(true, incoming);
    guard();
    _check(_equal.equals(incoming, reply));
    heads[key] = body;
  }
}

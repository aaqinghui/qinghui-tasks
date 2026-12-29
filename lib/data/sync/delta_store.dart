// Per-writer immutable publication log, shared by S3 and WebDAV.
// A tip is published after all parts. Membership is independent of tip files.
// Cached views accelerate reads but never acknowledge local edits.
// Contract and recovery cases: docs/FILE_SYNC_INCREMENTAL_IMPLEMENTATION.md.
import 'dart:convert';
import 'dart:typed_data';
import 'package:uuid/uuid.dart';
import '../database/sync_ledger.dart';
import 'delta_codec.dart';
import 'file_store.dart';
import 's3_codec.dart';
import 's3_wire.dart';
import 's3_versioned_store.dart';

final _digest = RegExp(r'^[a-f0-9]{64}$');
final _tipName = RegExp(r'^([1-9][0-9]{0,9})-([a-f0-9]{64})\.json$');
final _member = RegExp(r'^([0-9a-f-]{36})-([a-f0-9]{64})\.json$');
const _page = 128;

DeltaWire _wire(FileStore base) {
  final io = base is VersionedS3Store ? base.wire : base;
  if (io is! DeltaWire) throw const S3Error('当前存储不支持增量同步');
  return io as DeltaWire;
}

class _Replica {
  _Replica(this.rows, this.chain, this.requires);
  DeltaRows rows;
  final List<String> chain;
  final Json requires;
  String get last => chain.last;
  int get seq => chain.length;
  Json get cache => {
    'meta': rows.meta,
    'rows': rows.rows,
    'groups': rows.groups,
    'chain': chain,
    'requires': requires,
  };
  factory _Replica.load(Json j) => _Replica(
    DeltaRows(j['meta'], Map<String, Json>.from(j['rows']), [
      for (final row in j['groups']) List<String>.from(row),
    ]),
    List<String>.from(j['chain']),
    j['requires'],
  );
}

/// A logical device snapshot is reconstructed locally. The network only
/// receives the per-key diff and the final content-addressed publication.
class DeltaStore implements FileStore {
  DeltaStore(this.base, this.c, this.ledger, {this.creating = false})
    : io = _wire(base);
  final FileStore base;
  final DeltaWire io;
  final FileLocation c;
  final SyncLedger ledger;
  final bool creating;
  String get space => c.deltaSpace!;
  String get path => 'spaces/$space';
  final replicas = <String, _Replica>{};
  final _bodies = <String, String>{};
  void Function() _guard = () {};
  void Function() get guard => _guard;
  set guard(void Function() value) {
    _guard = value;
    final delegate = base;
    if (delegate is DirectoryStore) delegate.setGuard(value);
  }

  bool rootsMissing = false;
  String? _rootHash;
  final _pages = <String, String>{};
  bool get installing =>
      ledger.lease.source == c.source &&
      ledger.phase == 'installing' &&
      ledger.get(c.source, 'delta:bootstrap') == space;

  static Future<String?> discover(FileStore client) async {
    final names = await _wire(client).deltaNames('roots');
    if (names.isEmpty) return null;
    requireDelta(names.length == 1 && names.single.endsWith('.json'));
    final id = names.single.substring(0, names.single.length - 5);
    requireDelta(s3Uuid.hasMatch(id));
    return id;
  }

  static Future<(FileLocation, bool)> bind(
    FileStore base,
    FileLocation c,
    FileLocation? previous,
    bool sameCredentials,
  ) async {
    if (base is VersionedStore) await base.open();
    if ((await base.list()).isNotEmpty ||
        (c.legacyKey != null && await base.read(c.legacyKey!) != null)) {
      throw const S3Error('原位置有旧快照，请为增量同步选择新的独立目录或对象路径');
    }
    final id = await discover(base);
    if (previous != null &&
        c.storageSource == previous.storageSource &&
        previous.deltaSpace != null) {
      if (id == null) throw deltaInvalid;
      if (previous.deltaSpace == id && sameCredentials) {
        return (previous, false);
      }
    }
    return (
      c.withDelta(id ?? const Uuid().v4(), const Uuid().v4()),
      id == null,
    );
  }

  Future<String> _readExact(String key, String? hash) async {
    guard();
    final raw = await io.deltaRead(key);
    guard();
    if (raw == null || hash != null && s3Hash(raw) != hash) throw deltaInvalid;
    return raw;
  }

  Future<void> _writeExact(String key, String content) async {
    guard();
    final existing = await io.deltaRead(key);
    guard();
    if (existing == null) {
      await io.deltaWrite(key, content, guard);
      guard();
      if (await _readExact(key, null) != content) throw deltaInvalid;
    } else if (existing != content) {
      throw deltaInvalid;
    }
  }

  String _tips(String writer, int page) => '$path/tips/$writer/$page';
  String _part(String w, String hash) =>
      '$path/parts/$w/${hash.substring(0, 3)}/$hash.json';

  _Replica? _cached(String writer) {
    final raw = ledger.get(c.source, 'delta:cache:$writer');
    if (raw == null) return null;
    try {
      if (s3Hash(raw) != ledger.get(c.source, 'delta:check:$writer')) {
        return null;
      }
      return _Replica.load(jsonDecode(raw));
    } catch (_) {
      return null;
    }
  }

  void _remember(String writer, _Replica value) {
    guard();
    final raw = jsonEncode(value.cache);
    ledger.put(c.source, 'delta:cache:$writer', raw);
    ledger.put(c.source, 'delta:check:$writer', s3Hash(raw));
    ledger.put(
      c.source,
      'delta:head:$writer',
      jsonEncode([value.seq, value.last]),
    );
  }

  Future<_Replica> _readWriter(String writer, String initial) async {
    var state = _cached(writer);
    final high = ledger.get(c.source, 'delta:head:$writer');
    if (high != null &&
        state != null &&
        high != jsonEncode([state.seq, state.last])) {
      state = null;
    }
    final start = state == null ? 0 : (state.seq - 1) ~/ _page;
    var seq = state?.seq ?? 0;
    final headers = <Json>[];
    final chain = state?.chain ?? <String>[];
    var resume = 0;
    for (var page = start; ; page++) {
      if (page >= 4096) throw deltaLimit;
      guard();
      final names = await io.deltaNames(_tips(writer, page));
      _pages[_tips(writer, page)] = s3Hash(canonical(names..sort()));
      final keys = <int, String>{};
      for (final name in names) {
        final m = _tipName.firstMatch(name);
        if (m == null) throw deltaInvalid;
        final n = int.parse(m[1]!);
        requireDelta(!keys.containsKey(n) && (n - 1) ~/ _page == page);
        keys[n] = m[2]!;
      }
      requireDelta(keys.length <= _page && keys.length + page * _page >= seq);
      for (var n = page * _page + 1; n <= page * _page + keys.length; n++) {
        final h = keys[n];
        if (h == null) throw deltaInvalid;
        if (n <= seq) {
          requireDelta(chain[n - 1] == h);
          continue;
        }
        final raw = await _readExact('${_tips(writer, page)}/$n-$h.json', h);
        requireDelta(utf8.encode(raw).length <= 262144);
        final Json desc = jsonDecode(raw);
        requireDelta(
          canonical(desc) == raw &&
              desc.length == 10 &&
              desc['version'] == 1 &&
              desc['space'] == space &&
              desc['writer'] == writer &&
              desc['seq'] == n &&
              desc['parent'] == chain.lastOrNull &&
              desc['checkpoint'] is bool &&
              desc['requires'] is Json &&
              desc['parts'] is List &&
              desc['binding'] is String &&
              s3Uuid.hasMatch(desc['binding']) &&
              _digest.hasMatch(desc['content']),
        );
        if (desc['checkpoint'] == true) resume = headers.length;
        headers.add(desc);
        chain.add(h);
        seq = n;
      }
      if (keys.length < _page) {
        // A truncated directory cannot end a stream that has a later page.
        // Only cold discovery needs the extra probe; the hot path has a
        // persisted chain and a non-regressing high water mark.
        if (start == 0 && high == null) {
          guard();
          requireDelta((await io.deltaNames(_tips(writer, page + 1))).isEmpty);
        }
        break;
      }
    }
    requireDelta(chain.isNotEmpty && chain.first == initial);
    if (high != null) {
      final List bound = jsonDecode(high);
      requireDelta(
        bound.first <= seq && chain[(bound.first as int) - 1] == bound.last,
      );
    }
    for (final h in headers.skip(resume)) {
      final parts = h['parts'] as List;
      requireDelta(parts.isNotEmpty && parts.length <= 512);
      final bytes = BytesBuilder(copy: false);
      for (final String digest in parts) {
        requireDelta(_digest.hasMatch(digest));
        final raw = await _readExact(_part(writer, digest), digest);
        requireDelta(raw.length <= 1398104);
        bytes.add(base64Decode(raw));
      }
      final raw = utf8.decode(bytes.takeBytes());
      requireDelta(s3Hash(raw) == h['content']);
      final Json data = jsonDecode(raw);
      requireDelta(canonical(data) == raw);
      final rows = DeltaRows.apply(state?.rows, data, h['checkpoint']);
      requireDelta(
        rows.meta['writerId'] == writer &&
            rows.meta['deviceBindingId'] == h['binding'] &&
            (state == null ||
                state.rows.meta['deviceBindingId'] == h['binding']),
      );
      state = _Replica(rows, chain, h['requires']);
    }
    if (state == null) throw deltaInvalid;
    if (headers.isNotEmpty) _remember(writer, state);
    return state;
  }

  @override
  Future<List<String>> list() async {
    try {
      return await _list();
    } on S3Error {
      rethrow;
    } on SyncScopeException {
      rethrow;
    } on FormatException {
      throw deltaInvalid;
    } on TypeError {
      throw deltaInvalid;
    } on RangeError {
      throw deltaInvalid;
    }
  }

  Future<List<String>> _list() async {
    replicas.clear();
    _pages.clear();
    _bodies.clear();
    guard();
    final id = await discover(base);
    guard();
    rootsMissing = id == null;
    if (rootsMissing) {
      if (!creating && !installing) throw deltaInvalid;
      return [];
    }
    requireDelta(id == space);
    final String root = await _readExact('roots/$space.json', null);
    requireDelta(utf8.encode(root).length <= 16384);
    _rootHash = s3Hash(root);
    final Json descriptor = jsonDecode(root);
    requireDelta(
      descriptor.length == 4 &&
          descriptor['version'] == 1 &&
          descriptor['space'] == space &&
          descriptor['location'] == c.storageSource &&
          s3Uuid.hasMatch(descriptor['first']),
    );
    final names = await io.deltaNames('$path/members');
    requireDelta(names.isNotEmpty && names.length <= 64);
    final old = List<String>.from(
      jsonDecode(ledger.get(c.source, 'delta:members') ?? '[]'),
    );
    requireDelta(names.toSet().containsAll(old));
    for (final name in names) {
      final m = _member.firstMatch(name);
      if (m == null || !s3Uuid.hasMatch(m[1]!) || replicas.containsKey(m[1])) {
        throw deltaInvalid;
      }
      final w = m[1]!;
      final replica = await _readWriter(w, m[2]!);
      replicas[w] = replica;
      _bodies[c.slotKey(w)] = canonical(replica.rows.materialize(c.source));
    }
    requireDelta(replicas.containsKey(descriptor['first']));
    for (final replica in replicas.values) {
      for (final e in replica.requires.entries) {
        final chain = replicas[e.key]?.chain;
        final List ref = e.value;
        requireDelta(
          chain != null &&
              ref.length == 2 &&
              ref.first is int &&
              ref.first > 0 &&
              ref.first <= chain.length &&
              chain[(ref.first as int) - 1] == ref.last,
        );
      }
    }
    guard();
    ledger.put(c.source, 'delta:members', jsonEncode(names));
    return _bodies.keys.toList()..sort();
  }

  // The certificate is tied to the exact business and history revisions
  // actually merged. Never include concurrent tips seen during read-back.
  void rememberClean(Map<String, int> applied, String writer, String revision) {
    if (_rootHash == null ||
        replicas.isEmpty ||
        replicas.entries.any(
          (e) =>
              e.value.seq != (applied[e.key] ?? 0) &&
              (e.key != writer || e.value.seq != (applied[e.key] ?? 0) + 1),
        )) {
      ledger.put(c.source, 'delta:idle', null);
      return;
    }
    final pages = <String, String>{};
    for (final e in replicas.entries) {
      final page = (e.value.seq - 1) ~/ _page;
      final dir = _tips(e.key, page);
      if (_pages[dir] == null) return;
      pages[dir] = _pages[dir]!;
      if (e.value.seq % _page == 0) {
        final next = _tips(e.key, page + 1);
        if (_pages[next] == null) return;
        pages[next] = _pages[next]!;
      }
    }
    ledger.put(
      c.source,
      'delta:idle',
      jsonEncode({
        'revision': revision,
        'root': _rootHash,
        'members': ledger.get(c.source, 'delta:members'),
        'pages': pages,
      }),
    );
  }

  Future<bool> unchanged(String revision) async {
    final raw = ledger.get(c.source, 'delta:idle');
    if (raw == null) return false;
    final Json proof;
    try {
      proof = jsonDecode(raw) as Json;
    } catch (_) {
      return false;
    }
    if (proof['revision'] != revision || proof['pages'] is! Json) return false;
    if (await discover(base) != space) throw deltaInvalid;
    await _readExact('roots/$space.json', proof['root']);
    final members = await io.deltaNames('$path/members');
    if (proof['members'] != jsonEncode(members)) return false;
    final pages = proof['pages'] as Json;
    if (pages.isEmpty || pages.length > 128) return false;
    for (final e in pages.entries) {
      guard();
      if (!e.key.startsWith('$path/tips/')) return false;
      final names = await io.deltaNames(e.key);
      if (s3Hash(canonical(names..sort())) != e.value) return false;
    }
    guard();
    return true;
  }

  // Discovery may run before a transaction fails. Never use the downloaded
  // cache as evidence that a batch was accepted by the local database.
  Map<String, int> get observed => {
    for (final e in replicas.entries) e.key: e.value.seq,
  };
  void acceptApplied(Map<String, int> applied) {
    for (final entry in applied.entries) {
      ledger.put(
        c.source,
        'delta:applied:${entry.key}',
        entry.value.toString(),
      );
    }
  }

  List<List<String>> get groups => [
    for (final entry in replicas.entries)
      for (final g in entry.value.rows.groups)
        if (int.parse(g.first) >
            (int.tryParse(
                  ledger.get(c.source, 'delta:applied:${entry.key}') ?? '',
                ) ??
                0))
          g.skip(1).map((raw) {
            final List proof = jsonDecode(raw);
            requireDelta(
              proof.length == 3 &&
                  proof[1] is String &&
                  _digest.hasMatch(proof[1]) &&
                  proof[2] is Json,
            );
            return proof[0] as String;
          }).toList(),
  ];

  @override
  Future<String?> read(String key) async {
    if (key == c.legacyKey) return null;
    if (_isSlot(key)) return _bodies[key];
    return base.read(key);
  }

  bool _isSlot(String key) =>
      key.endsWith('.json') &&
      key.length >= 41 &&
      s3Uuid.hasMatch(key.substring(key.length - 41, key.length - 5)) &&
      key == c.slotKey(key.substring(key.length - 41, key.length - 5));

  /// Renewing a credential can acknowledge an old, visible tip but must
  /// never use a new grant to replay an old authorization's private bytes.
  void verifyPrior(String raw) {
    final Json flight = jsonDecode(raw);
    if (flight['attempted'] != true) return;
    final Json tip = jsonDecode(flight['tip']);
    final seq = tip['seq'] as int;
    final chain = replicas[tip['writer']]?.chain;
    if (tip['space'] != space ||
        chain == null ||
        seq < 1 ||
        seq > chain.length ||
        chain[seq - 1] != s3Hash(flight['tip'])) {
      throw const S3Error('旧上传尚未在原位置确认，请稍后使用新凭据重新核对');
    }
  }

  /// Persist the exact proposal before writing any bytes. A crash after the
  /// server committed the tip can only replay that same immutable address.
  Json plan(
    String body,
    List<String> requests,
    Map<String, List<String>> intents,
  ) {
    final Json slot = jsonDecode(body);
    final String w = slot['writerId'];
    final old = replicas[w];
    if (old == null && replicas.length >= 64) throw deltaLimit;
    final n = (old?.seq ?? 0) + 1;
    if (n >= 4096 * _page) throw deltaLimit;
    final rows = DeltaRows.split(slot);
    final checkpoint = (n - 1) % _page == 0;
    final data = rows.diff(old?.rows, checkpoint, intents.values, n);
    final parts = deltaParts(data);
    final tip = canonical({
      'version': 1,
      'space': space,
      'writer': w,
      'binding': slot['deviceBindingId'],
      'seq': n,
      'parent': old?.last,
      'checkpoint': checkpoint,
      'parts': parts.map(s3Hash).toList(),
      'content': s3Hash(canonical(data)),
      'requires': {
        for (final e in replicas.entries)
          if (e.key != w) e.key: [e.value.seq, e.value.last],
      },
    });
    return {
      'tip': tip,
      'parts': parts,
      'root': rootsMissing,
      'requests': requests,
      'intents': intents.keys.toList(),
    };
  }

  Future<void> publish(Json flight, {required void Function() check}) async {
    guard = check;
    final String tip = flight['tip'];
    final Json doc = jsonDecode(tip);
    final String w = doc['writer'];
    final int n = doc['seq'];
    final h = s3Hash(tip);
    requireDelta(doc['space'] == space && s3Uuid.hasMatch(w) && n > 0);
    final observed = await discover(base);
    check();
    if (observed != space && !(observed == null && flight['root'] == true)) {
      throw deltaInvalid;
    }
    final folder = _tips(w, (n - 1) ~/ _page);
    final name = '$n-$h.json';
    final before = await io.deltaNames(folder);
    requireDelta(!before.any((v) => v.startsWith('$n-') && v != name));
    for (final String part in flight['parts']) {
      await _writeExact(_part(w, s3Hash(part)), part);
    }
    check();
    flight['attempted'] = true;
    ledger.put(c.source, 'upload', jsonEncode(flight));
    await _writeExact('$folder/$name', tip);
    final visible = await io.deltaNames(folder);
    requireDelta(
      visible.contains(name) &&
          !visible.any((v) => v.startsWith('$n-') && v != name),
    );
    if (n == 1) {
      final member = '$w-$h.json';
      await _writeExact(
        '$path/members/$member',
        canonical({'writer': w, 'first': h}),
      );
      requireDelta((await io.deltaNames('$path/members')).contains(member));
    }
    if (flight['root'] == true) {
      await _writeExact(
        'roots/$space.json',
        canonical({
          'space': space,
          'first': w,
          'location': c.storageSource,
          'version': 1,
        }),
      );
    }
    requireDelta(await discover(base) == space);
    check();
    // Replay the final read exactly as another device would, including hash
    // chain validation. The business receipt is written only by the caller.
    await list();
    requireDelta(replicas[w]?.chain.elementAtOrNull(n - 1) == h);
    check();
  }

  @override
  Future<void> put(String key, String data) {
    if (_isSlot(key)) throw deltaInvalid;
    return base.put(key, data);
  }

  @override
  Future<void> remove(String key) {
    if (_isSlot(key)) throw const S3Error('增量设备仍有发布记录，请保留原位置并迁移至新目录');
    return base.remove(key);
  }

  @override
  void close() => base.close();
}

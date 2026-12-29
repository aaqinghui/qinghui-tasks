// Independent private slots for WebDAV and S3. Remove ancestors before
// grouping identical content; joining equal branches during a read can
// resurrect deleted profiles. An uncertain PUT never reuses its old key.
part of 'matrix_exchange.dart';

/// Scoped object store. A missing slot is distinct from an incomplete listing.
abstract interface class MatrixFiles {
  Future<List<String>> list();
  Future<String?> read(String writer);
  Future<void> put(String writer, String data);
}

class _Head {
  _Head(this.data, this.rules, this.clock);
  final RuleJson data;
  final MatrixRules rules;
  final Clock clock;
  String get writer => data['writerId'];
  String get collection => data['collection'];
  String get digest => data['digest'];
  String get binding => data['bindingId'];
  RuleJson get witness => {
    'sequence': clock[writer],
    'digest': digest,
    'binding': binding,
  };
  static _Head parse(String text, String id, String target) {
    _require(utf8.encode(text).length <= 512 * 1024);
    final v = jsonDecode(text);
    _require(
      v is RuleJson &&
          v.length == 11 &&
          v['format'] == 'qinghui.matrix' &&
          v['version'] == 1 &&
          v['source'] == target &&
          v['writerId'] == id &&
          v['vector'] is RuleJson,
    );
    for (final key in ['writerId', 'bindingId', 'collection', 'mutationId']) {
      _require(v[key] is String && s3Uuid.hasMatch(v[key]));
    }
    final clock = <String, int>{};
    for (final e in (v['vector'] as RuleJson).entries) {
      _require(s3Uuid.hasMatch(e.key) && e.value is int && e.value > 0);
      clock[e.key] = e.value;
    }
    _require(
      clock.length <= 128 &&
          clock.containsKey(id) &&
          v['sequence'] is int &&
          v['sequence'] == clock[id],
    );
    final digest = matrixDigest(
      matrixCanonical({...v as RuleJson}..remove('digest')),
    );
    _require(digest == v['digest']);
    final rules = MatrixRules.parse(v['document']);
    _require(rules.encoded == matrixCanonical(v['document']));
    return _Head(v, rules, clock);
  }
}

class _Remote {
  _Remote(this.rows);
  final Map<String, _Head> rows;
  String? get collection => rows.values.firstOrNull?.collection;
  String get witness =>
      matrixCanonical({for (final e in rows.values) e.writer: e.witness});
  List<_Head> get frontier {
    final known = <String, _Head>{};
    for (final e in rows.values) {
      final k = matrixCanonical(e.clock);
      _require(known[k] == null || known[k]!.digest == e.digest);
      known[k] = e;
    }
    return known.values
        .where((e) => !known.values.any((v) => dominates(v.clock, e.clock)))
        .toList();
  }
}

extension MatrixFileExchange on MatrixExchange {
  Future<_Remote> _load(MatrixFiles files) async {
    _guard();
    final ids = await files.list();
    _guard();
    _require(ids.length <= 64 && ids.toSet().length == ids.length);
    final heads = <String, _Head>{};
    String? collection = _read('collection');
    for (final id in ids..sort()) {
      _require(s3Uuid.hasMatch(id));
      final raw = await files.read(id);
      _guard();
      if (raw == null) throw _broken;
      final h = _Head.parse(raw, id, _fileSource);
      collection ??= h.collection;
      _require(collection == h.collection);
      heads[id] = h;
    }
    final old = jsonDecode(_read('witness') ?? '{}') as RuleJson;
    for (final entry in old.entries) {
      final h = heads[entry.key];
      if (h == null) throw _broken;
      final prior = entry.value;
      _require(
        h.binding == prior['binding'] &&
            (h.clock[h.writer]! > prior['sequence'] ||
                h.digest == prior['digest']),
      );
    }
    return _Remote(heads);
  }

  Future<MatrixSyncResult> files(
    MatrixFiles files, {
    MatrixChoice? choose,
  }) async {
    if (!enabled && choose == null) return _idle;
    final local = _local();
    final remote = await _load(files);
    _checkVersion(local.revision);
    final last = _read('witness');
    final pending = _read('flight');
    if (pending != null && enabled && choose == null) {
      return _publish(files, remote, jsonDecode(pending), recover: true);
    }
    final byValue = <String, MatrixRules>{
      for (final h in remote.frontier) h.rules.encoded: h.rules,
    };
    final values = byValue.values.toList();
    final equal =
        values.length == 1 &&
        local.exists &&
        byValue.containsKey(local.rules.encoded);
    final dirty = local.exists && _read('revision') != '${local.revision}';
    final changed = remote.witness != last;
    final conflict =
        values.length > 1 ||
        (!equal && values.isNotEmpty && dirty && changed) ||
        conflicted;
    MatrixRules? chosen;
    if (choose != null) {
      chosen = await choose((
        local: local.exists ? local.rules : null,
        remote: values,
        conflict: conflict,
        collection: remote.collection,
      ));
      if (chosen == null) return _idle;
      _checkVersion(local.revision);
      final again = await _load(files);
      _checkVersion(local.revision);
      if (remote.witness != again.witness ||
          pending != _read('flight') ||
          last != _read('witness')) {
        throw _stale;
      }
      _approve();
    } else if (conflict) {
      _failConflict(remote.witness);
      return _conflict;
    }
    if (remote.collection != null) _set('collection', remote.collection);
    if (!local.exists && values.isEmpty) {
      _accept(local.revision, remote.witness);
      return _idle;
    }
    final next =
        chosen ?? (dirty || values.isEmpty ? local.rules : values.first);
    if (pending == null && !conflict && byValue.containsKey(next.encoded)) {
      store.database.transaction(() {
        _checkVersion(local.revision);
        final revision = equal
            ? local.revision
            : store.save(next, expected: local.revision, remote: true);
        _accept(revision, remote.witness);
      });
      return (pushed: 0, pulled: equal ? 0 : 1, conflicts: 0);
    }
    final flight = store.database.transaction(() {
      _checkVersion(local.revision);
      final revision = store.save(
        next,
        expected: local.revision,
        force: conflict,
      );
      // User choices replace an uncertain version on a *new* slot. The
      // inherited vector covers the old PUT even if it arrives afterwards.
      final retired = pending == null
          ? null
          : _Head.parse(
              jsonEncode(jsonDecode(pending)['data']),
              jsonDecode(pending)['data']['writerId'],
              _fileSource,
            );
      if (retired != null) {
        _require(retired.collection == _read('collection'));
        _set('writer', null);
        _set('binding', null);
        _set('flight', null);
      }
      final writer = _read('writer') ?? _uuid(),
          binding = _read('binding') ?? _uuid();
      final collection = remote.collection ?? _read('collection') ?? _uuid();
      _set('collection', collection);
      final own = remote.rows[writer];
      _require(own == null || own.binding == binding);
      final data = _envelope(
        writer,
        binding,
        collection,
        next,
        joined([...remote.frontier.map((e) => e.clock), ?retired?.clock]),
      );
      final f = {'revision': revision, 'data': data, 'before': remote.witness};
      _freeze(f);
      return f;
    });
    return _publish(files, remote, flight);
  }

  RuleJson _envelope(
    String writer,
    String binding,
    String collection,
    MatrixRules rules,
    Clock base,
  ) {
    final clock = increment(base, writer);
    final v = <String, dynamic>{
      'format': 'qinghui.matrix',
      'version': 1,
      'source': _fileSource,
      'collection': collection,
      'writerId': writer,
      'bindingId': binding,
      'sequence': clock[writer],
      'vector': clock,
      'mutationId': _uuid(),
      'document': rules.json,
    };
    v['digest'] = matrixDigest(matrixCanonical(v));
    return v;
  }

  Future<MatrixSyncResult> _publish(
    MatrixFiles files,
    _Remote r,
    RuleJson flight, {
    bool recover = false,
  }) async {
    _guard();
    var data = flight['data'] as RuleJson;
    var id = data['writerId'] as String;
    final prior = jsonDecode(flight['before']) as RuleJson;
    final actual = r.rows[id];
    if (actual?.digest != data['digest']) {
      _require(
        actual == null
            ? prior[id] == null
            : actual.digest == prior[id]?['digest'],
      );
      if (recover) {
        // A late PUT on the retired key is covered by the successor's vector.
        final w = _uuid();
        data = _envelope(
          w,
          _uuid(),
          data['collection'],
          MatrixRules.parse(data['document']),
          Map<String, int>.from(data['vector']),
        );
        id = w;
        flight['data'] = data;
        _set('flight', jsonEncode(flight));
      }
      _require(r.rows.length < 64 || r.rows.containsKey(id));
      final check = await files.read(id);
      _guard();
      if (check != null) {
        final head = _Head.parse(check, id, _fileSource);
        _require(prior[id]?['digest'] == head.digest);
      } else {
        _require(prior[id] == null);
      }
      _require(_read('flight') == jsonEncode(flight));
      await files.put(id, matrixCanonical(data));
      _guard();
    }
    final echoed = await files.read(id);
    _guard();
    if (echoed == null) throw _broken;
    final result = _Head.parse(echoed, id, _fileSource);
    _require(
      result.digest == data['digest'] && _read('flight') == jsonEncode(flight),
    );
    prior[id] = result.witness;
    store.database.transaction(() {
      _set('writer', id);
      _set('binding', result.binding);
      _set('collection', result.collection);
      _accept(flight['revision'], matrixCanonical(prior));
    });
    return (pushed: 1, pulled: 0, conflicts: 0);
  }
}

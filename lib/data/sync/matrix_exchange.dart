// Private preference exchange. Each target has its own grant, revision
// baseline and frozen intent. Neither shared task cursors nor timestamps
// establish provenance. Compare twice before accepting a user's choice.
import 'dart:convert';
import 'package:uuid/uuid.dart';
import '../../domain/models/matrix_rules.dart';
import '../database/sync_ledger.dart';
import '../repositories/matrix_rule_repository.dart';
import 's3_codec.dart' show Clock, dominates, increment, joined;
import 's3_wire.dart' show s3Uuid;
import 'sync_protocol.dart';

part 'matrix_files.dart';

typedef MatrixSyncResult = ({int pushed, int pulled, int conflicts});
typedef MatrixReview = ({
  MatrixRules? local,
  List<MatrixRules> remote,
  bool conflict,
  String? collection,
});
typedef MatrixChoice = Future<MatrixRules?> Function(MatrixReview review);
typedef MatrixRequest = Future<RuleJson> Function(RuleJson? body);
const _idle = (pushed: 0, pulled: 0, conflicts: 0);
const _conflict = (pushed: 0, pulled: 0, conflicts: 1);
const _stale = SyncScopeException('矩阵方案或同步位置已变化，请重新核对');
const _broken = SyncScopeException('矩阵方案版本或来源异常，已停止本组同步');
void _require(bool ok) {
  if (!ok) throw _broken;
}

String _uuid() => const Uuid().v4();

/// One exchange per active lease. A comparison callback permits initial reads,
/// but no writes until it accepts the exact content shown.
class MatrixExchange {
  MatrixExchange(
    this.store,
    this.ticket, {
    this.checkSession,
    this.sharedSource,
  }) : _grant = store.ledger.get(ticket.source, 'matrix:grant'),
       _epoch = store.ledger.get(ticket.source, 'matrix:epoch');
  final MatrixRuleRepository store;
  final SyncLease ticket;
  final void Function()? checkSession;
  String? _grant;
  final String? _epoch;
  SyncLedger get ledger => store.ledger;
  String get target => ticket.source;
  // File envelopes identify the space. Consent and in-flight writes remain
  // scoped to the local lease, including its device-specific grant.
  final String? sharedSource;
  String get _fileSource => sharedSource ?? target;
  bool get enabled => _grant != null;
  bool get conflicted => _read('conflict') != null;
  String? _read(String k) => ledger.get(target, 'matrix:$k');
  void _set(String k, String? v) => ledger.put(target, 'matrix:$k', v);

  /// Revoke prior callbacks and retire file keys. A delayed request can
  /// only affect the retired slot, never a later grant's current slot.
  static void revoke(SyncLedger ledger, String source) {
    if (source.isEmpty) return;
    ledger.put(source, 'matrix:grant', null);
    ledger.put(source, 'matrix:epoch', _uuid());
    ledger.put(source, 'matrix:writer', null);
    ledger.put(source, 'matrix:binding', null);
  }

  /// Archive the user's reviewed local pending state, never discard its bytes.
  /// A subsequent reauthorization must resolve it against the original target.
  void archivePending(String? flight, String? conflict) {
    store.database.transaction(() {
      if (ledger.lease != ticket ||
          _grant != _read('grant') ||
          _epoch != _read('epoch') ||
          flight != _read('flight') ||
          conflict != _read('conflict') ||
          (flight == null && conflict == null)) {
        throw _stale;
      }
      revoke(ledger, target);
      _set('sealed', '1');
    });
  }

  String? get error => _read('error');

  /// A damaged preference group must not abort the task or habit round.
  /// Auth failures and expired target leases still fail the entire round.
  Future<MatrixSyncResult> background(
    Future<MatrixSyncResult> Function() work,
  ) async {
    if (!enabled) return _idle;
    try {
      final result = await work();
      _guard();
      _set('error', null);
      return result;
    } catch (e) {
      ledger.guard(ticket);
      checkSession?.call();
      if (e is SyncApiException &&
          (e.statusCode == 401 || e.code == 'SYNC_TARGET_CHANGED')) {
        rethrow;
      }
      if (e is! Exception && e is! TypeError) rethrow;
      if (_grant == _read('grant') && _epoch == _read('epoch')) {
        _set('error', '矩阵方案未同步，请核对连接、版本和目录后重试');
      }
      return _idle;
    }
  }

  void verify() => _guard();
  void _guard() {
    ledger.guard(ticket);
    checkSession?.call();
    if (_grant != _read('grant') || _epoch != _read('epoch')) throw _stale;
  }

  void _approve() {
    _guard();
    _grant ??= _uuid();
    _set('grant', _grant);
    _set('sealed', null);
  }

  void _accept(int rev, String witness) {
    _guard();
    // An identical first remote document is already public to this target.
    // Undo must compensate even when no PUT was needed to establish a baseline.
    if (witness != '0' && witness != '{}') store.markExposed();
    _set('error', null);
    _set('revision', rev.toString());
    _set('witness', witness);
    _set('conflict', null);
    _set('flight', null);
  }

  void _failConflict(String witness) {
    _guard();
    _set('conflict', witness);
  }

  void _freeze(RuleJson value) {
    _guard();
    if (!enabled || _read('flight') != null) throw _stale;
    _set('flight', jsonEncode(value));
    store.markExposed();
  }

  MatrixState _local() {
    _guard();
    final state = store.read();
    if (state.readOnly) throw const SyncScopeException('本机矩阵方案只读，未同步');
    return state;
  }

  void _checkVersion(int revision) {
    if (_local().revision != revision) throw _stale;
  }

  // Preserve local edits if the server changed since the last receipt.
  Future<MatrixSyncResult> http(
    MatrixRequest request, {
    MatrixChoice? choose,
  }) async {
    if (!enabled && choose == null) return _idle;
    _guard();
    final flight = _read('flight');
    if (flight != null && enabled && choose == null) {
      final outcome = await _putHttp(request, jsonDecode(flight));
      if (outcome.conflicts > 0 && choose == null) return outcome;
    }
    final local = _local();
    final response = await request(null);
    _checkVersion(local.revision);
    final version = response['version'];
    _require(
      version is int &&
          version >= 0 &&
          (version == 0) == (response['document'] == null),
    );
    final remote = version == 0
        ? null
        : MatrixRules.parse(response['document']);
    final previous = int.tryParse(_read('witness') ?? '') ?? 0;
    _require(version >= previous);
    final same = remote?.encoded == local.rules.encoded && local.exists;
    final dirty = local.exists && _read('revision') != '${local.revision}';
    final conflict =
        !same &&
        local.exists &&
        remote != null &&
        ((dirty && previous != version) || conflicted);
    MatrixRules? selected;
    if (choose != null) {
      selected = await choose((
        local: local.exists ? local.rules : null,
        remote: [?remote],
        conflict: conflict,
        collection: null,
      ));
      if (selected == null) return _idle;
      _checkVersion(local.revision);
      final again = await request(null);
      _checkVersion(local.revision);
      if (matrixCanonical(again) != matrixCanonical(response) ||
          flight != _read('flight')) {
        throw _stale;
      }
      _approve();
    } else if (conflict) {
      _failConflict('$version');
      return _conflict;
    }
    if (local.exists == false && remote == null) {
      _accept(local.revision, '0');
      return _idle;
    }
    final resolved = selected ?? (dirty ? local.rules : remote);
    if (resolved == null) throw _broken;
    // If the old conditional request can still land, fence its base version
    // with the chosen document. Never retry a rejected draft under a new grant.
    final replacePending = choose != null && flight != null;
    final fence =
        replacePending &&
        jsonDecode(flight)['request']['baseVersion'] == version;
    if (remote?.encoded == resolved.encoded && !fence) {
      final updated = !same;
      store.database.transaction(() {
        _checkVersion(local.revision);
        final rev = updated
            ? store.save(resolved, expected: local.revision, remote: true)
            : local.revision;
        _accept(rev, '$version');
      });
      return (pushed: 0, pulled: updated ? 1 : 0, conflicts: 0);
    }
    final frozen = store.database.transaction(() {
      _checkVersion(local.revision);
      final rev = local.rules.encoded != resolved.encoded
          ? store.save(resolved, expected: local.revision)
          : local.revision;
      final body = {
        'revision': rev,
        'request': {
          'baseVersion': version,
          'mutationId': _uuid(),
          'document': resolved.json,
        },
      };
      if (replacePending) {
        _set('flight', null);
      }
      _freeze(body);
      return body;
    });
    return _putHttp(request, frozen);
  }

  Future<MatrixSyncResult> _putHttp(
    MatrixRequest request,
    RuleJson flight,
  ) async {
    _guard();
    final body = flight['request'] as RuleJson;
    final response = await request(body);
    _guard();
    if (_read('flight') != jsonEncode(flight)) throw _stale;
    if (response['error']?['code'] == 'CONFLICT') {
      store.database.transaction(() {
        _set('flight', null);
        _failConflict('stale');
      });
      return _conflict;
    }
    _require(
      response['version'] == body['baseVersion'] + 1 &&
          matrixCanonical(response['document']) ==
              matrixCanonical(body['document']),
    );
    final echo = await request(null);
    _guard();
    if (_read('flight') != jsonEncode(flight)) throw _stale;
    _require(echo['version'] is int && echo['version'] >= response['version']);
    if (echo['version'] == response['version']) {
      _require(
        matrixCanonical(echo['document']) == matrixCanonical(body['document']),
      );
    }
    store.database.transaction(
      () => _accept(flight['revision'], '${response['version']}'),
    );
    return (pushed: 1, pulled: 0, conflicts: 0);
  }
}

// Calendar snapshots need separate consent for every collection and target.
// Task snapshots, backups, credentials, and state from another lease never
// grant access. Compare vector clocks before fetching any immutable body.
import 'dart:convert';
import 'package:uuid/uuid.dart';
import '../database/qh_database.dart';
import '../database/sync_ledger.dart';
import '../sync/s3_codec.dart';
import '../sync/s3_wire.dart';
import '../sync/sync_protocol.dart';
import '../../domain/transfer/ics_codec.dart';

/// Each adapter accepts only validated IDs and checks consent around I/O.
abstract interface class CalendarPort {
  Future<List<String>> list();
  Future<List<Json>> heads(String id);
  Future<String> body(String id, Json head);
  Future<void> write(String id, Json head, String content);
}

const _conflict = FormatException('日历在两端均有修改，请先选择保留的版本');
const _corrupt = FormatException('文件日历版本、数量或内容不完整，已保留原有日程');

/// Local authorization, causal baseline and pending write identity. A revoke
/// supersedes all in-flight reads even when the same ID is authorized again.
class CalendarExchange {
  CalendarExchange(this.db) : book = SyncLedger(db.raw);
  final QhDatabase db;
  final SyncLedger book;
  static const _uuid = Uuid();
  String get _scope => 'calendar:${book.lease.dataset}:${book.lease.source}';
  // Re-selecting the same location after a pause must not restore consent.
  // Keep causal baselines across epochs, but never reuse the old grant.
  String get _grantKey => 'consent:${book.lease.epoch}';
  String get _writer {
    final existing = book.get(_scope, 'writer');
    if (existing != null) return existing;
    final id = _uuid.v4();
    book.put(_scope, 'writer', id);
    return id;
  }

  Map<String, String> get grants =>
      Map<String, String>.from(jsonDecode(book.get(_scope, _grantKey) ?? '{}'));

  void allow(String id) {
    if (!book.active || !s3Uuid.hasMatch(id)) {
      throw const FormatException('请选择并确认同步位置');
    }
    final set = grants..[id] = _uuid.v4();
    if (set.length > 256) throw _corrupt;
    book.put(_scope, _grantKey, jsonEncode(set));
  }

  void revoke(String id) {
    final set = grants..remove(id);
    book.put(_scope, _grantKey, jsonEncode(set));
    book.put(_scope, 'pending:$id', null);
  }

  void _guard(SyncLease lease, String id, String token) {
    if (!book.active || lease != book.lease || grants[id] != token) {
      throw const FormatException('日历授权已变化');
    }
  }

  static bool _includes(Map a, Map b) =>
      b.keys.every((k) => (a[k] ?? 0) >= b[k]);
  static void _check(String id, Json h) {
    final clock = h['clock'];
    if (h['id'] != id ||
        h['writer'] is! String ||
        !s3Uuid.hasMatch(h['writer']) ||
        clock is! Map ||
        clock.length > 64 ||
        !clock.containsKey(h['writer']) ||
        clock.entries.any(
          (e) => !s3Uuid.hasMatch(e.key) || e.value is! int || e.value <= 0,
        ) ||
        h['name'] is! String ||
        h['name'].length > 240 ||
        h['deleted'] is! bool ||
        !const {'calendar', 'hidden', 'tasks'}.contains(h['visibility']) ||
        !RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(h['color'] ?? '') ||
        (h['deleted'] == true
            ? h['digest'] != ''
            : !RegExp(r'^[0-9a-f]{64}$').hasMatch(h['digest'] ?? ''))) {
      throw _corrupt;
    }
  }

  /// A local change and an unrelated remote change are kept as two candidates.
  String candidateKey(Json h) => s3Hash(canonical(_fields(h)));
  final candidates = <String, List<Json>>{};

  Future<int> sync(
    CalendarPort port, {
    String? only,
    String? resolve,
    void Function()? committed,
  }) async {
    final initial = book.lease;
    final tokens = grants;
    Object? failed;
    var changed = 0;
    for (final id in tokens.keys) {
      if (only != null && only != id) continue;
      if (initial != book.lease || !book.active) {
        throw const FormatException('授权已变化');
      }
      if (grants[id] != tokens[id]) continue;
      try {
        final n = await _one(port, only: id, resolve: resolve);
        if (n != 0) {
          changed += n;
          committed?.call();
        }
      } on Exception catch (e) {
        if (e is SyncApiException &&
            (e.statusCode == 401 || e.code == 'SYNC_TARGET_CHANGED')) {
          rethrow;
        }
        failed ??= e;
      }
    }
    if (failed != null) throw failed;
    return changed;
  }

  Future<int> _one(
    CalendarPort port, {
    required String only,
    String? resolve,
  }) async {
    final lease = book.lease;
    if (!book.active) return 0;
    var changed = 0;
    for (final e in grants.entries) {
      final id = e.key;
      if (id != only) continue;
      void check() => _guard(lease, id, e.value);
      check();
      final heads = await port.heads(id);
      check();
      if (heads.length > 64) throw _corrupt;
      final previous = jsonDecode(book.get(_scope, 'ack:$id') ?? '{}') as Map;
      final before = previous['clock'] as Map? ?? {};
      final union = <String, int>{};
      for (final h in heads) {
        _check(id, h);
        (h['clock'] as Map).forEach((k, v) {
          if ((union[k] ?? 0) < v) union[k] = v;
        });
      }
      if (!_includes(union, before)) throw _corrupt;
      final top = heads.where((h) => _includes(h['clock'], union)).toList();
      if (top.length > 1 && top.map(canonical).toSet().length > 1) {
        throw _corrupt;
      }
      var remote = top.firstOrNull;
      final frontier = heads
          .where(
            (h) => !heads.any(
              (other) =>
                  _includes(other['clock'], h['clock']) &&
                  !_includes(h['clock'], other['clock']),
            ),
          )
          .toList();
      final alternatives = frontier.map(candidateKey).toList()..sort();
      final marker = canonical([union, alternatives]);
      final multiple = heads.isNotEmpty && remote == null;
      final rows = db.raw.select(
        'SELECT * FROM file_calendars WHERE id=? AND dataset=?',
        [id, lease.dataset],
      );
      final row = rows.firstOrNull;
      final version = row?['version'] as int? ?? 0;
      final localChanged = version != (previous['version'] ?? 0);
      final remoteChanged = !_includes(before, union);
      final pending = book.get(_scope, 'pending:$id');
      final pendingData = pending == null ? null : jsonDecode(pending) as Map;
      final acknowledged =
          pendingData != null &&
          remote != null &&
          canonical(pendingData['head']) == canonical(_fields(remote));
      if (acknowledged) {
        book.put(
          _scope,
          'ack:$id',
          jsonEncode({'version': pendingData['version'], 'clock': union}),
        );
        book.put(_scope, 'pending:$id', null);
        book.put(_scope, 'conflict:$id', null);
        continue;
      }
      final localRemoved = row?['deleted'] == 1;
      if ((heads.isNotEmpty && remote == null) ||
          (localChanged && remoteChanged) ||
          (localRemoved && remote?['deleted'] == false && remoteChanged)) {
        if (resolve == null) {
          candidates[id] = frontier;
          book.put(_scope, 'conflict:$id', marker);
          throw _conflict;
        }
        if (marker != book.get(_scope, 'conflict:$id')) {
          throw _conflict;
        }
      }
      final selected = resolve?.startsWith('candidate:') == true;
      if (selected) {
        remote = frontier
            .where((h) => candidateKey(h) == resolve!.substring(10))
            .firstOrNull;
        if (remote == null || book.get(_scope, 'conflict:$id') != marker) {
          throw _conflict;
        }
      }
      if (resolve == 'remote' && remote == null) throw _conflict;
      final tombstone = frontier.where((h) => h['deleted'] == true).firstOrNull;
      if (multiple &&
          resolve == 'local' &&
          row?['deleted'] != 1 &&
          tombstone != null) {
        throw _conflict;
      }
      if ((remoteChanged && !localChanged || resolve == 'remote' || selected) &&
          remote != null) {
        final deleted = remote['deleted'] == true;
        String content = '';
        if (!deleted) {
          if (localRemoved && resolve != 'remote' && !selected) {
            throw _conflict;
          }
          if (row != null && s3Hash(row['content']) == remote['digest']) {
            content = row['content'];
          } else {
            check();
            content = await port.body(id, remote);
            check();
            if (utf8.encode(content).length > 2 * 1024 * 1024 ||
                s3Hash(content) != remote['digest']) {
              throw _corrupt;
            }
            final parsed = IcsCodec.parse(content);
            if (parsed.issues.isNotEmpty || parsed.content != content) {
              throw _corrupt;
            }
          }
        }
        // A selected remote head must dominate all concurrent heads.
        // Never substitute the local row, or bring a removed identity back.
        final saveSeparate = (localRemoved || tombstone != null) && !deleted;
        final winner = saveSeparate
            ? (tombstone ??
                  <String, dynamic>{
                    ..._fields(remote),
                    'deleted': true,
                    'digest': '',
                    'name': '',
                  })
            : remote;
        if (multiple || saveSeparate) {
          check();
          if ((db.raw.select(
                    'SELECT version FROM file_calendars WHERE id=? AND dataset=?',
                    [id, lease.dataset],
                  ).firstOrNull?['version'] ??
                  0) !=
              version) {
            throw _conflict;
          }
          final writer = _writer;
          union[writer] = (union[writer] ?? 0) + 1;
          final outgoing = {
            ..._fields(winner),
            'writer': writer,
            'clock': union,
          };
          _check(id, outgoing);
          check();
          await port.write(id, outgoing, saveSeparate ? '' : content);
          check();
          final verify = await port.heads(id);
          check();
          if (!verify.any((e) => candidateKey(e) == candidateKey(outgoing))) {
            throw _corrupt;
          }
        }
        db.transaction(() {
          check();
          final current =
              db.raw.select(
                'SELECT version FROM file_calendars WHERE id=? AND dataset=?',
                [id, lease.dataset],
              ).firstOrNull?['version'] ??
              0;
          if (current != version) throw _conflict;
          if (saveSeparate) {
            db.raw.execute(
              'INSERT INTO file_calendars(dataset,id,name,color,visibility,content,version) VALUES(?,?,?,?,?,?,1)',
              [
                lease.dataset,
                _uuid.v4(),
                remote!['name'],
                remote['color'],
                'hidden',
                content,
              ],
            );
          }
          db.raw.execute(
            '''INSERT INTO file_calendars(dataset,id,name,color,visibility,content,version,deleted)
            VALUES(?,?,?,?,?,?,?,?) ON CONFLICT(id) DO UPDATE SET name=excluded.name,color=excluded.color,
            visibility=excluded.visibility,content=excluded.content,version=excluded.version,deleted=excluded.deleted
            WHERE file_calendars.dataset=excluded.dataset''',
            [
              lease.dataset,
              id,
              winner['name'],
              winner['color'],
              winner['visibility'],
              saveSeparate ? '' : content,
              version + 1,
              winner['deleted'] == true ? 1 : 0,
            ],
          );
          if (db.raw.updatedRows != 1) throw _conflict;
          book.put(
            _scope,
            'ack:$id',
            jsonEncode({'clock': union, 'version': version + 1}),
          );
          book.put(_scope, 'pending:$id', null);
          book.put(_scope, 'conflict:$id', null);
        });
        changed++;
        continue;
      }
      if (!localChanged && resolve == null) continue;
      if (row == null || (remote?['deleted'] == true && row['deleted'] == 0)) {
        throw _conflict;
      }
      final deleted = row['deleted'] == 1;
      final writer = _writer;
      final content = deleted ? '' : row['content'] as String;
      union[writer] = (union[writer] ?? 0) + 1;
      if (union.length > 64) throw _corrupt;
      final head = <String, dynamic>{
        'writer': writer,
        'clock': union,
        'id': id,
        'deleted': deleted,
        'name': deleted ? '' : row['name'],
        'color': row['color'],
        'visibility': row['visibility'],
        'digest': deleted ? '' : s3Hash(content),
      };
      _check(id, head);
      check();
      book.put(
        _scope,
        'pending:$id',
        jsonEncode({'head': head, 'version': version}),
      );
      await port.write(id, head, content);
      check();
      final actual = await port.heads(id);
      check();
      if (!actual.any((h) => canonical(_fields(h)) == canonical(head))) {
        throw _corrupt;
      }
      book.put(
        _scope,
        'ack:$id',
        jsonEncode({'clock': union, 'version': version}),
      );
      book.put(_scope, 'pending:$id', null);
      book.put(_scope, 'conflict:$id', null);
      changed++;
    }
    return changed;
  }

  static Json _fields(Json h) => {
    for (final k in [
      'writer',
      'clock',
      'id',
      'deleted',
      'name',
      'color',
      'visibility',
      'digest',
    ])
      k: h[k],
  };
}

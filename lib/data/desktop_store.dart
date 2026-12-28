// Local, non-exportable bindings for the current installation, separate from
// every task database. The host creates a fresh random key per placement, even
// when a launcher recycles a numeric id. Only the Dart application opens this DB.
import 'dart:convert';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';
import '../domain/models/desktop_widget.dart';

/// Platform inventory entry. A guard changes before the old render is revoked.
class DeskHost {
  const DeskHost(
    this.key,
    this.kind,
    this.size,
    this.guard, {
    this.request = '',
    this.legacy = false,
    this.width = 0,
    this.height = 0,
    this.scale = 1,
  });
  final String key, size, guard, request;
  final DeskKind kind;
  final bool legacy;
  final double width, height, scale;
  DeskHost withGuard(String value) => DeskHost(
    key,
    kind,
    size,
    value,
    request: request,
    legacy: legacy,
    width: width,
    height: height,
    scale: scale,
  );
  factory DeskHost.fromJson(Map<String, dynamic> j) => DeskHost(
    j['key'] as String,
    DeskKind.values.byName(j['kind']),
    j['size'] ?? '',
    j['guard'] ?? '',
    request: j['request'] ?? '',
    legacy: j['legacy'] == true,
    width: (j['width'] as num?)?.toDouble() ?? 0,
    height: (j['height'] as num?)?.toDouble() ?? 0,
    scale: (j['fontScale'] as num?)?.toDouble() ?? 1,
  );
}

/// A visible ordinal is not an authority to update the host.
class DeskCard {
  const DeskCard(
    this.host,
    this.number,
    this.revision,
    this.config,
    this.pending, [
    this.retained,
  ]);
  final DesktopConfig? retained;
  DesktopConfig get initial => config ?? retained ?? DesktopConfig(host.kind);
  final DeskHost host;
  final int number, revision;
  final DesktopConfig? config;
  final bool pending;
  String get id => host.key;
  String get label => number.toString().padLeft(2, '0');
}

/// A newer foreground owner took over while the other engine awaited I/O.
class DesktopWriterChanged implements Exception {
  const DesktopWriterChanged();
}

/// Inventory reconciliation and add drafts use a single local transaction.
class DesktopStore {
  DesktopStore(String root)
    : _db = root == ':memory:'
          ? sqlite3.openInMemory()
          : sqlite3.open(p.join(root, 'desktop_settings.sqlite')) {
    _db.execute('PRAGMA busy_timeout=3000');
    final previous = _db.userVersion;
    if (previous > 2) {
      _db.dispose();
      throw const FormatException('请更新应用后再配置小组件');
    }
    _db.execute('''
 CREATE TABLE IF NOT EXISTS placements(
 number INTEGER PRIMARY KEY AUTOINCREMENT, host TEXT NOT NULL UNIQUE,
 kind TEXT NOT NULL, size TEXT NOT NULL, guard TEXT NOT NULL, scope TEXT NOT NULL,
 revision INTEGER NOT NULL DEFAULT 0, config TEXT, pending INTEGER NOT NULL DEFAULT 0);
 CREATE TABLE IF NOT EXISTS requests(id TEXT PRIMARY KEY, scope TEXT NOT NULL, draft TEXT NOT NULL, previous TEXT NOT NULL, expires INTEGER NOT NULL);
 CREATE TABLE IF NOT EXISTS appearance(host TEXT PRIMARY KEY, value TEXT NOT NULL);
 CREATE TABLE IF NOT EXISTS guards(name TEXT PRIMARY KEY,value INTEGER NOT NULL);
 INSERT OR IGNORE INTO guards VALUES ('writer',0),('sequence',4000000000000000),('reminders',0),('migration',0);
 ''');
    if (previous < 2) {
      for (final row in _db.select(
        'SELECT host,config FROM placements WHERE config IS NOT NULL',
      )) {
        _saveStyle(row['host'], _decode(row['config']));
      }
      if (_db.select('SELECT 1 FROM placements LIMIT 1').isNotEmpty) {
        _set('migration', 1);
      }
      _db.userVersion = 2;
    }
  }
  final Database _db;
  Map<String, DeskHost> _metrics = {};
  void close() => _db.dispose();
  int _value(String name) => _db.select(
    'SELECT value FROM guards WHERE name=?',
    [name],
  ).single['value'];
  void _set(String name, int v) =>
      _db.execute('UPDATE guards SET value=? WHERE name=?', [v, name]);
  int _increment(String key) => _db.select(
    'UPDATE guards SET value=value+1 WHERE name=? RETURNING value',
    [key],
  ).single['value'];
  // The first sequence is above old wall-clock values and below JS's 2^53.
  int nextSequence() => _increment('sequence');
  bool get needsReminders => _value('reminders') != 0;
  void markReminders(bool dirty) => _set('reminders', dirty ? 1 : 0);
  bool get mayMigrate => _value('migration') == 0;
  void finishMigration() => _set('migration', 1);
  int? _writer;
  void acquire() {
    _writer = _increment('writer');
  }

  bool get owns => _writer == null || _value('writer') == _writer;
  void _requireWriter() {
    if (!owns) throw const DesktopWriterChanged();
  }

  /// Exclude a new owner only during the final synchronous task transaction.
  T authorized<T>(T Function() fn) {
    _db.execute('BEGIN IMMEDIATE');
    try {
      _requireWriter();
      final value = fn();
      _db.execute('COMMIT');
      return value;
    } catch (_) {
      _db.execute('ROLLBACK');
      rethrow;
    }
  }

  void _saveStyle(String host, DesktopConfig c) => _db.execute(
    'INSERT OR REPLACE INTO appearance VALUES(?,?)',
    [host, jsonEncode(c.appearanceOnly.toJson())],
  );
  void retire(DeskCard card, String guard) => authorized(() {
    _db.execute(
      'UPDATE placements SET config=NULL, guard=?,revision=revision+1,pending=1 WHERE host=? AND revision=? AND guard=?',
      [guard, card.id, card.revision, card.host.guard],
    );
    if (_db.updatedRows != 1) throw const DesktopWriterChanged();
  });
  void forgetSpace(String next) => authorized(() {
    discard();
    finishMigration();
    _db.execute(
      'UPDATE placements SET config=NULL,revision=revision+1,scope=?,pending=1',
      [next],
    );
  });
  DesktopConfig _decode(String value) =>
      DesktopConfig.decode(jsonDecode(value) as Map<String, dynamic>);
  Row? get _request => _db.select('SELECT * FROM requests WHERE expires>?', [
    DateTime.now().millisecondsSinceEpoch,
  ]).firstOrNull;
  String? get requestId => _request?['id'];
  DesktopConfig? get draft {
    final row = _request;
    return row == null ? null : _decode(row['draft']);
  }

  void discard() => _db.execute('DELETE FROM requests');
  void request(
    DesktopConfig c,
    String scope,
    List<DeskHost> before,
    String id,
  ) {
    if (requestId != null) throw StateError('请先完成或放弃上次添加');
    _db.execute('INSERT INTO requests VALUES(?,?,?,?,?)', [
      id,
      scope,
      jsonEncode(c.toJson()),
      jsonEncode(before.map((e) => e.key).toList()),
      DateTime.now().add(const Duration(days: 1)).millisecondsSinceEpoch,
    ]);
  }

  List<DeskHost> candidates(List<DeskHost> hosts) {
    final r = _request;
    if (r == null) return const [];
    final before = (jsonDecode(r['previous']) as List).toSet();
    final kind = draft!.kind;
    return hosts
        .where(
          (h) =>
              h.kind == kind &&
              !before.contains(h.key) &&
              get(h.key)?.config == null &&
              (h.request.isEmpty || h.request == requestId),
        )
        .toList();
  }

  List<DeskCard> get cards => _db
      .select('SELECT * FROM placements ORDER BY number')
      .map(_read)
      .toList();
  DeskCard _read(Row row) => DeskCard(
    _metrics[row['host']]?.withGuard(row['guard']) ??
        DeskHost(
          row['host'],
          DeskKind.values.byName(row['kind']),
          row['size'],
          row['guard'],
        ),
    row['number'],
    row['revision'],
    row['config'] == null ? null : _decode(row['config']),
    row['pending'] == 1,
    _style(row['host'], row['kind']),
  );
  DesktopConfig? _style(String host, String kind) {
    final row = _db.select('SELECT value FROM appearance WHERE host=?', [
      host,
    ]).firstOrNull;
    if (row == null) return null;
    final style = _decode(row['value']);
    return style.kind.name == kind ? style : null;
  }

  DeskCard? get(String id) {
    final row = _db.select('SELECT * FROM placements WHERE host=?', [
      id,
    ]).firstOrNull;
    return row == null ? null : _read(row);
  }

  void reconcile(List<DeskHost> hosts, String scope, {required bool complete}) {
    _db.execute('BEGIN IMMEDIATE');
    try {
      _requireWriter();
      _db.execute('DELETE FROM requests WHERE scope<>? OR expires<=?', [
        scope,
        DateTime.now().millisecondsSinceEpoch,
      ]);
      _db.execute(
        'UPDATE placements SET config=NULL, revision=revision+1, scope=?,pending=1 WHERE scope<>?',
        [scope, scope],
      );
      _metrics = {for (final h in hosts) h.key: h};
      final ids = hosts.map((e) => e.key).toSet();
      if (complete) {
        for (final row in _db.select('SELECT host FROM placements')) {
          if (!ids.contains(row['host'])) {
            _db.execute('DELETE FROM placements WHERE host=?', [row['host']]);
            _db.execute('DELETE FROM appearance WHERE host=?', [row['host']]);
          }
        }
      }
      for (final h in hosts) {
        final old = get(h.key);
        if (old == null) {
          _db.execute(
            'INSERT INTO placements(host,kind,size,guard,scope) VALUES(?,?,?,?,?)',
            [h.key, h.kind.name, h.size, h.guard, scope],
          );
        } else if (old.host.guard != h.guard || old.host.kind != h.kind) {
          // A process may have died after the native privacy barrier but before bind.
          // No stale configuration can republish into this binding.
          _db.execute(
            'UPDATE placements SET guard=?,kind=?,size=?,config=NULL,pending=1,revision=revision+1 WHERE host=?',
            [h.guard, h.kind.name, h.size, h.key],
          );
        } else if (old.host.size != h.size) {
          _db.execute('UPDATE placements SET size=?,pending=1 WHERE host=?', [
            h.size,
            h.key,
          ]);
        }
      }
      _db.execute('COMMIT');
    } catch (_) {
      _db.execute('ROLLBACK');
      rethrow;
    }
  }

  void bind(
    DeskCard card,
    DesktopConfig config,
    String guard,
    String scope, {
    String? requestId,
  }) {
    if (config.kind != card.host.kind) throw StateError('小组件类型不符');
    _db.execute('BEGIN IMMEDIATE');
    try {
      _requireWriter();
      _saveStyle(card.id, config);
      _db.execute(
        'UPDATE placements SET guard=?,config=?,revision=revision+1,pending=1 WHERE host=? AND revision=? AND scope=? AND guard=?',
        [
          guard,
          jsonEncode(config.toJson()),
          card.id,
          card.revision,
          scope,
          card.host.guard,
        ],
      );
      if (_db.updatedRows != 1) throw StateError('小组件已变化，请重新打开');
      if (requestId != null) {
        _db.execute(
          'DELETE FROM requests WHERE id=? AND scope=? AND expires>?',
          [requestId, scope, DateTime.now().millisecondsSinceEpoch],
        );
        if (_db.updatedRows != 1) throw StateError('添加请求已过期');
      }
      _db.execute('COMMIT');
    } catch (_) {
      _db.execute('ROLLBACK');
      rethrow;
    }
  }

  void published(DeskCard card, {bool failed = false}) => _db.execute(
    'UPDATE placements SET pending=? WHERE host=? AND revision=?',
    [failed ? 1 : 0, card.id, card.revision],
  );
}

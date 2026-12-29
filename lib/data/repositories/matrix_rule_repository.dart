// Atomic personal matrix snapshots, revision guards and single-step undo.
// A remote replacement must not consume local undo, and an unpublished first
// edit can be undone without creating a new portable empty collection.
import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:uuid/uuid.dart';
import '../../domain/services/matrix.dart';
import '../database/qh_database.dart';
import '../database/sync_ledger.dart';

String matrixDigest(String value) =>
    sha256.convert(utf8.encode(value)).toString();

/// Local state for one dataset. Absent and explicitly empty are distinct.
class MatrixState {
  const MatrixState(
    this.rules,
    this.revision, {
    this.exists = false,
    this.readOnly = false,
    this.previous,
    this.undoRevision,
    this.mutation,
    this.exposed = false,
  });
  final MatrixRules rules;

  /// Monotonic local guard, independent of any remote version.
  final int revision;
  final bool exists, readOnly, exposed;

  /// Recoverable local preimage. Never synchronized or exported.
  final MatrixRules? previous;
  final int? undoRevision;
  final String? mutation;
}

/// Transaction owner for rule documents, guarded undo and local receipts.
class MatrixRuleRepository {
  const MatrixRuleRepository(this.database);
  final QhDatabase database;
  SyncLedger get ledger => SyncLedger(database.raw);
  String get space => ledger.lease.dataset;
  MatrixState read() {
    final row = database.raw.select(
      'SELECT * FROM matrix_rule_sets WHERE dataset=?',
      [space],
    ).firstOrNull;
    if (row == null) return MatrixState(MatrixRules.empty, 0);
    final encoded = row['document'] as String?;
    MatrixRules? decode(String? value) {
      if (value == null) return null;
      try {
        return MatrixRules.parse(jsonDecode(value));
      } on FormatException {
        return null;
      }
    }

    MatrixRules? checked(String? v) =>
        v != null && matrixDigest(v) == row['digest'] ? decode(v) : null;
    final current = checked(encoded);
    final hasValue = encoded != null || row['digest'] != null;
    final previous = row['previous'] as String?;
    return MatrixState(
      current ?? checked(row['verified'] as String?) ?? MatrixRules.empty,
      row['revision'] as int,
      exists: hasValue,
      readOnly: hasValue && current == null,
      previous: previous == '' ? MatrixRules.empty : decode(previous),
      undoRevision: row['undo_revision'] as int?,
      mutation: row['mutation'] as String?,
      exposed: row['exposed'] == 1,
    );
  }

  /// Mark transmission before I/O so an interrupted first write is compensated.
  void markExposed() {
    database.raw.execute(
      'UPDATE matrix_rule_sets SET exposed=1 WHERE dataset=? AND exposed=0',
      [space],
    );
  }

  /// Returns the committed revision. Command retries never replay side effects.
  int save(
    MatrixRules rules, {
    required int expected,
    String? commandId,
    int? inputRevision,
    bool remote = false,
    bool restore = false,
    bool force = false,
  }) {
    return database.transaction(() {
      final command = commandId ?? const Uuid().v4();
      final intent = matrixDigest(
        '$expected:$restore:$remote:$force:${rules.encoded}',
      );
      final old = database.raw.select(
        'SELECT intent,revision FROM matrix_rule_commands WHERE dataset=? AND command=?',
        [space, command],
      ).firstOrNull;
      if (old != null) {
        if (old['intent'] != intent) {
          throw const FormatException('同一操作不能重复用于不同规则');
        }
        return old['revision'] as int;
      }
      final state = read();
      if (state.readOnly) throw const FormatException('规则无法读取，已保留原始数据，请先修复或升级');
      if (state.revision != expected ||
          inputRevision != null && ledger.revision != inputRevision) {
        throw const FormatException('数据已变化，请重新预览');
      }
      final prior =
          database.raw.select(
                'SELECT previous FROM matrix_rule_sets WHERE dataset=?',
                [space],
              ).firstOrNull?['previous']
              as String?;
      if (restore && state.previous?.encoded != rules.encoded) {
        throw const FormatException('上一份方案已变化，请重新核对');
      }
      final absent = restore && prior == '' && !state.exposed;
      final same =
          state.rules.encoded == rules.encoded && state.exists == !absent;
      final revision = state.revision + (same && !force ? 0 : 1);
      if (revision != state.revision) {
        final encoded = absent ? null : rules.encoded;
        final keep = remote || same;
        database.raw.execute(
          '''INSERT OR REPLACE INTO matrix_rule_sets
 (dataset,revision,document,verified,digest,previous,undo_revision,mutation,exposed)
 VALUES (?,?,?,?,?,?,?,?,?)''',
          [
            space,
            revision,
            encoded,
            encoded,
            encoded == null ? null : matrixDigest(encoded),
            keep
                ? prior
                : state.exists
                ? state.rules.encoded
                : '',
            keep ? state.undoRevision : revision,
            remote || absent ? null : const Uuid().v4(),
            remote || state.exposed ? 1 : 0,
          ],
        );
      }
      database.raw.execute('INSERT INTO matrix_rule_commands VALUES(?,?,?,?)', [
        space,
        command,
        intent,
        revision,
      ]);
      return revision;
    });
  }

  int undo(int revision) {
    final state = read();
    if (state.previous == null ||
        state.undoRevision != revision ||
        state.revision != revision) {
      throw const FormatException('方案已改变，请先比较上一份');
    }
    return save(state.previous!, expected: revision, restore: true);
  }
}

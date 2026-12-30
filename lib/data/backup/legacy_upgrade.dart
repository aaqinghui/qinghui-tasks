// Startup boundary for the last native releases. The original is read-only.
// Snapshot SQLite (including WAL), build a separate Flutter store and verify
// it after reopening. Only a single rename exposes it to foreground or widgets.
import 'dart:convert';
import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

import '../../domain/models/task.dart';
import '../database/qh_database.dart';
import '../repositories/task_repository.dart';
import 'backup_service.dart';
import 'legacy_payload.dart';

/// Existing means two unrelated stores: never mix them automatically.
enum LegacyResult { absent, migrated, completed, existing }

/// One app-private migration. No path is derived from backup contents.
class LegacyUpgrade {
  const LegacyUpgrade({
    required this.sources,
    required this.destination,
    required this.vault,
  });
  final List<String> sources;
  final String destination;
  final String vault;

  /// Local recovery copy only. Never offer the raw database for sharing.
  File get snapshot => File(p.join(vault, 'native.snapshot'));
  File get _kept => File(p.join(vault, 'keep-existing'));

  /// Explicitly keep both stores separate when a Flutter installation exists.
  void keepExisting() {
    if (!File(destination).existsSync() || !snapshot.existsSync()) {
      throw StateError('missing store');
    }
    _kept.writeAsStringSync('1', flush: true);
  }

  /// Export only user data using the personal JSON contract, never native state.
  String exportSnapshot() {
    final db = sqlite3.open(snapshot.path, mode: OpenMode.readOnly);
    try {
      _verifyFile(db);
      return LegacyPayload(db).encode();
    } finally {
      db.dispose();
    }
  }

  /// Runs before any Flutter database is opened by the foreground application.
  Future<LegacyResult> run() async {
    final found = sources
        .toSet()
        .where((path) => File(path).existsSync())
        .toList();
    if (found.isEmpty) {
      if (sources.any(_sidecars)) throw const LegacyDataError('旧版数据库文件不完整。');
      return LegacyResult.absent;
    }
    if (found.length != 1) throw const LegacyDataError('发现多份旧版数据库，暂未合并。');
    final target = File(destination);
    if (target.existsSync() &&
        _kept.existsSync() &&
        _kept.readAsStringSync() == '1') {
      return LegacyResult.completed;
    }
    Directory(vault).createSync(recursive: true);
    // A SQLite lock also serializes engines in the same process. It is released
    // on process death; a stale lock file must never be treated as success.
    final lock = sqlite3.open(p.join(vault, 'upgrade.lock'));
    try {
      lock.execute('BEGIN IMMEDIATE');
      if (target.existsSync() && _hasReceipt()) return LegacyResult.completed;
      await _snapshot(found.single);
      if (target.existsSync()) return LegacyResult.existing;
      if (_sidecars(destination)) {
        throw const LegacyDataError('现有数据文件不完整，已停止升级。');
      }
      final raw = exportSnapshot();
      final stage = Directory(p.join(target.parent.path, '.qh-native-upgrade'));
      if (stage.existsSync()) stage.deleteSync(recursive: true);
      stage.createSync();
      try {
        final next = File(p.join(stage.path, 'candidate.sqlite'));
        _restore(next, raw);
        if (target.existsSync() || _sidecars(destination)) {
          return LegacyResult.existing;
        }
        next.renameSync(destination);
        return LegacyResult.migrated;
      } finally {
        if (stage.existsSync()) stage.deleteSync(recursive: true);
      }
    } finally {
      lock.dispose();
    }
  }

  bool _sidecars(String path) =>
      _hasJournal(path) || File('$path-shm').existsSync();

  // Some SQLite builds leave an empty WAL index (-shm) after switching to
  // DELETE mode. It contains no transaction pages and is never published.
  bool _hasJournal(String path) =>
      ['-wal', '-journal'].any((suffix) => File(path + suffix).existsSync());

  bool _hasReceipt() {
    final db = sqlite3.open(destination, mode: OpenMode.readOnly);
    try {
      return db
              .select(
                "SELECT 1 FROM sqlite_master WHERE type='table' AND name='native_upgrade_receipt'",
              )
              .isNotEmpty &&
          db
              .select('SELECT 1 FROM native_upgrade_receipt WHERE complete=1')
              .isNotEmpty;
    } finally {
      db.dispose();
    }
  }

  void _verifyFile(Database db) {
    if (db.select('PRAGMA quick_check').single.values.single != 'ok') {
      throw const LegacyDataError('数据库完整性检查未通过。');
    }
  }

  Future<void> _snapshot(String path) async {
    final source = sqlite3.open(path, mode: OpenMode.readOnly);
    final tmp = File(p.join(vault, 'snapshot.pending'));
    try {
      // The binding retries SQLITE_BUSY indefinitely in backup_step. Pin
      // a read snapshot first with a bounded wait, before creating any output.
      source.execute('PRAGMA busy_timeout=1000');
      source.execute('BEGIN');
      final version = source.userVersion;
      for (final suffix in ['', '-wal', '-shm', '-journal']) {
        final file = File(tmp.path + suffix);
        if (file.existsSync()) file.deleteSync();
      }
      final output = sqlite3.open(tmp.path);
      try {
        // Never copy only the main file. A killed app may still have committed
        // pages in its WAL. A single step gives us a consistent snapshot.
        await source.backup(output, nPage: -1).drain<void>();
        _check(
          output.select('PRAGMA journal_mode=DELETE').single.values.first ==
              'delete',
        );
        _verifyFile(output);
        if (output.userVersion != version ||
            output
                .select("SELECT 1 FROM sqlite_master WHERE name='tasks'")
                .isEmpty) {
          throw const LegacyDataError('旧版数据库无法识别。');
        }
      } finally {
        output.dispose();
      }
      if (_hasJournal(tmp.path)) throw const LegacyDataError('旧版备份尚未写完。');
      tmp.renameSync(snapshot.path);
    } finally {
      source.dispose();
    }
  }

  void _restore(File file, String raw) {
    final fresh = QhDatabase.open(file.path);
    late final BackupDecodeResult expected;
    try {
      final service = BackupService(TaskRepository(fresh));
      expected = service.decode(raw, preserveTagIds: true);
      fresh.transaction(() {
        // Only the pristine candidate contains a synthetic inbox. The
        // additive importer intentionally leaves existing projects untouched.
        if (expected.metadata.projects.any((p) => p.id == 'inbox')) {
          fresh.raw.execute("DELETE FROM projects WHERE id='inbox'");
        }
        final result = service.importJson(raw);
        // A user-edited category may share its id with a fresh default.
        // Only this unpublished database may replace a seeded ordering.
        for (final category in expected.metadata.categories) {
          fresh.raw.execute('UPDATE categories SET sort_order=? WHERE id=?', [
            category.sortOrder,
            category.id,
          ]);
        }
        _check(result.skipped == 0 && result.imported == expected.tasks.length);
        // This receipt belongs to the installation, not a task or sync target.
        // Publishing the database publishes the receipt in the same operation.
        fresh.raw.execute(
          'CREATE TABLE native_upgrade_receipt(complete INTEGER NOT NULL)',
        );
        fresh.raw.execute('INSERT INTO native_upgrade_receipt VALUES(1)');
      });
    } finally {
      fresh.close();
    }
    final reopened = QhDatabase.open(file.path);
    try {
      _verifyFile(reopened.raw);
      _check(reopened.raw.select('PRAGMA foreign_key_check').isEmpty);
      _verifyRecords(TaskRepository(reopened), expected);
      _check(
        reopened.raw
                .select('PRAGMA wal_checkpoint(TRUNCATE)')
                .single
                .values
                .first ==
            0,
      );
      _check(
        reopened.raw.select('PRAGMA journal_mode=DELETE').single.values.first ==
            'delete',
      );
    } finally {
      reopened.close();
    }
    _check(!_hasJournal(file.path));
  }
}

void _check(bool valid) {
  if (!valid) throw const LegacyDataError('迁移前后的记录不一致，已保留原数据。');
}

// Compare the records that the user will reopen. Local revisions, mutation
// receipts and remapped step ids are intentionally not portable.
void _verifyRecords(TaskRepository repo, BackupDecodeResult before) {
  final all = {for (final t in repo.listAllForBackup()) t.id: t};
  _check(all.length == before.tasks.length);
  final projects = {
    for (final v in repo.listProjects(includeArchived: true)) v.id: v,
  };
  final categories = {
    for (final v in repo.listCategories(includeDeleted: true)) v.id: v,
  };
  final folders = {
    for (final v in repo.listProjectFolders(includeDeleted: true)) v.id: v,
  };
  final filters = {
    for (final v in repo.listSavedFilters(includeDeleted: true)) v.id: v,
  };
  final tags = {for (final v in repo.listTags(includeDeleted: true)) v.id: v};
  final meta = before.metadata;
  for (final p in meta.projects) {
    final stored = projects[p.id];
    _check(
      stored != null &&
          stored.name == p.name.trim() &&
          stored.folderId == p.folderId &&
          stored.sortOrder == p.sortOrder &&
          stored.color == p.color &&
          stored.archived == p.archived,
    );
    _check(p.folderId.isEmpty || folders.containsKey(p.folderId));
  }
  for (final c in meta.categories) {
    final actual = categories[c.id];
    _check(
      actual != null &&
          actual.name == c.name.trim() &&
          actual.color == c.color &&
          actual.icon == c.icon &&
          actual.sortOrder == c.sortOrder &&
          actual.deletedAt == c.deletedAt,
    );
  }
  for (final f in meta.folders) {
    _check(
      folders[f.id]?.name == f.name.trim() &&
          folders[f.id]?.parentId == f.parentId &&
          folders[f.id]?.sortOrder == f.sortOrder &&
          folders[f.id]?.icon == f.icon &&
          folders[f.id]?.collapsed == f.collapsed,
    );
  }
  for (final t in meta.tags) {
    _check(
      tags[t.id]?.name == t.name.trim() &&
          tags[t.id]?.projectId == t.projectId &&
          tags[t.id]?.color == t.color &&
          tags[t.id]?.deleted == t.deleted,
    );
  }
  for (final f in meta.filters) {
    _check(
      filters[f.id]?.name == f.name.trim() &&
          filters[f.id]?.deleted == f.deleted &&
          filters[f.id]?.version == (f.version < 1 ? 1 : f.version) &&
          jsonEncode(filters[f.id]?.criteria.toJson()) ==
              jsonEncode(f.criteria.toJson()),
    );
  }
  for (final entry in before.organizer) {
    final stored = repo.findOrganizerDocument(
      entry.kind,
      entry.id,
      includeDeleted: true,
    );
    _check(stored != null && jsonEncode(stored.data) == jsonEncode(entry.data));
  }
  for (final task in before.tasks) {
    final stored = all[task.id];
    _check(stored != null && _fields(stored) == _fields(task));
  }
}

String _fields(Task t) => jsonEncode([
  t.id,
  t.title,
  t.note,
  t.projectId,
  t.categoryId,
  t.parentId,
  t.priority.name,
  t.pinned,
  t.status.name,
  t.deletedAt?.millisecondsSinceEpoch,
  t.purgedAt?.millisecondsSinceEpoch,
  t.completedAt?.millisecondsSinceEpoch,
  t.createdAt.millisecondsSinceEpoch,
  t.updatedAt.millisecondsSinceEpoch,
  t.dueDate?.toIso8601String(),
  t.dueTimeMinutes,
  t.endDate?.toIso8601String(),
  t.endTimeMinutes,
  t.deadlineDate?.toIso8601String(),
  t.timezone,
  t.url,
  t.kanbanColumnId,
  t.sortOrder,
  t.repeatKind.name,
  t.repeatConfig,
  t.completedOccurrences.toList()..sort(),
  t.labels.toList()..sort(),
  for (final s in t.checklistItems) [s.title, s.completed],
  // Persisted reminders are ordered by wall time, not entry order.
  [for (final r in t.reminders) '${r.minuteOfDay}/${r.anchor}']..sort(),
]);

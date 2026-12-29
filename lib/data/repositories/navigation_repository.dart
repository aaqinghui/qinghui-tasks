// Main navigation is a single local projection backed by an existing SQLite store.
// Legacy habit positions are consumed by operation ID, never on every refresh.
// Remote projections must not generate local operations for another destination.
import 'dart:convert';
import 'package:uuid/uuid.dart';
import '../../domain/models/main_navigation.dart';
import '../database/qh_database.dart';
import '../database/sync_ledger.dart';
import 'habit_repository.dart';

/// Navigation writes share the habit transaction and destination lease.
class NavigationRepository {
  NavigationRepository(this.database);
  final QhDatabase database;
  SyncLedger get book => SyncLedger(database.raw);
  HabitRepository get habits => HabitRepository(database);
  static const grantKey = 'navigation:grant';
  static const dirtyKey = 'navigation:pending';
  String get space => 'navigation:${book.lease.dataset}';
  String get target => book.lease.source;
  bool get authorized =>
      book.active && target.isNotEmpty && book.get(target, grantKey) != null;
  NavigationLayout? get current {
    final raw = book.get(space, 'layout');
    if (raw == null) return null;
    try {
      return NavigationLayout.parse(jsonDecode(raw));
    } on FormatException {
      return null;
    } on TypeError {
      return null;
    }
  }

  String? get legacyStamp => habits.find('setting', 'tabPosition')?.stamp;
  NavigationLayout initialize(NavigationLayout old) {
    final initialized = current;
    if (initialized != null) return reconcile() ?? initialized;
    final broken = book.get(space, 'layout');
    final pos = habits.setting('tabPosition');
    final next = broken == null && pos is int ? old.withPosition(pos) : old;
    database.transaction(() {
      if (broken != null) {
        // Do not publish a fallback that may omit destinations from a newer client.
        book.put(space, 'quarantinedLayout', broken);
        book.put(space, 'legacyCandidate', null);
        if (target.isNotEmpty) {
          book.put(target, grantKey, null);
          book.put(target, dirtyKey, null);
          book.put(target, 'navigation:choices', null);
          book.put(target, 'navigation:localOnly', 'yes');
          book.put(target, 'navigation:review', '1');
        }
      }
      apply(next);
    });
    return next;
  }

  List<NavigationLayout> get candidates => [
    for (final data
        in jsonDecode(book.get(target, 'navigation:choices') ?? '[]') as List)
      NavigationLayout.parse(data),
  ];
  void authorize(bool yes) {
    if (!book.active || target.isEmpty || current == null) {
      throw const SyncScopeException('请先选择同步位置');
    }
    database.transaction(() {
      book.put(target, grantKey, yes ? const Uuid().v4() : null);
      book.put(target, 'navigation:review', '1');
      book.put(target, 'navigation:choices', null);
      book.put(space, 'legacyCandidate', null);
      book.put(space, 'legacy', legacyStamp);
    });
  }

  void choose(NavigationLayout selected) {
    if (!authorized ||
        !candidates.any(
          (e) => jsonEncode(e.toJson()) == jsonEncode(selected.toJson()),
        )) {
      throw const SyncScopeException('主导航偏好已变化');
    }
    database.transaction(() {
      apply(selected);
      book.put(target, 'navigation:choices', null);
      book.put(target, 'navigation:review', null);
      book.put(
        target,
        'navigation:base',
        book.get(target, 'navigation:observed'),
      );
      book.put(
        target,
        dirtyKey,
        jsonEncode({
          for (final k in selected.toJson().keys) k: const Uuid().v4(),
        }),
      );
    });
  }

  /// Only local user edits may enqueue changes for an authorized target.
  void save(NavigationLayout next, {NavigationLayout? expected}) {
    database.transaction(() {
      final old = current;
      if (expected != null &&
          jsonEncode(old?.toJson()) != jsonEncode(expected.toJson())) {
        throw StateError('导航设置已改变');
      }
      final data = next.toJson();
      final changed = data.keys
          .where((k) => jsonEncode(old?.toJson()[k]) != jsonEncode(data[k]))
          .toList();
      if (changed.isEmpty) return;
      final pos = next.tabs.indexOf(MainTab.habits);
      if (old?.tabs.indexOf(MainTab.habits) != pos) {
        if (NavigationLayout.canMirrorPosition(pos)) {
          habits.setPreference('tabPosition', pos);
        }
        book.put(space, 'legacyCandidate', null);
      }
      apply(next);
      if (authorized) {
        book.put(target, 'navigation:choices', null);
        final dirty = jsonDecode(book.get(target, dirtyKey) ?? '{}') as Map;
        for (final key in changed) {
          dirty[key] = const Uuid().v4();
        }
        book.put(target, dirtyKey, jsonEncode(dirty));
      }
    });
  }

  /// A projection received from sync or backup never writes the habit outbox.
  void apply(NavigationLayout next) {
    book.put(space, 'layout', jsonEncode(next.toJson()));
    final candidate = int.tryParse(book.get(space, 'legacyCandidate') ?? '');
    if (candidate != null &&
        next.withPosition(candidate).tabs.indexOf(MainTab.habits) ==
            next.tabs.indexOf(MainTab.habits)) {
      book.put(space, 'legacyCandidate', null);
    }
    book.put(space, 'legacy', legacyStamp);
  }

  /// An import is local. Reconcile against the target before any later push.
  void restoreLocal(NavigationLayout next) {
    apply(next);
    book.put(space, 'legacyCandidate', null);
    if (authorized) {
      book.put(target, 'navigation:choices', null);
      book.put(target, dirtyKey, null);
      book.put(target, 'navigation:localOnly', 'yes');
      book.put(target, 'navigation:review', '1');
    }
  }

  NavigationLayout? reconcile() {
    final value = current;
    final stamp = legacyStamp;
    if (value == null || stamp == null || stamp == book.get(space, 'legacy')) {
      return value;
    }
    final pos = habits.setting('tabPosition');
    if (pos is! int) return value;
    return database.transaction(() {
      final moved = value.withPosition(pos);
      book.put(space, 'legacy', stamp);
      if (authorized) {
        book.put(
          space,
          'legacyCandidate',
          value.tabs.indexOf(MainTab.habits) == pos ? null : '$pos',
        );
        return value;
      }
      apply(moved);
      return moved;
    });
  }
}

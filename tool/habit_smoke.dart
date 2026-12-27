// Real loopback service, two durable SQLite replicas and independent sessions.
// Exercise HTTP group receipts and staged reads without touching user storage.
// Called only by the repository integration fixture.
import 'dart:io';
import 'dart:convert';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/habit_repository.dart';
import 'package:qinghui_tasks/data/sync/habit_exchange.dart';
import 'package:qinghui_tasks/data/sync/qinghui_sync_client.dart';
import 'package:qinghui_tasks/domain/models/habit.dart';

Future<void> habitSmoke(
  QinghuiSyncClient client,
  String server,
  String ta,
  String tb,
) async {
  final dir = Directory.systemTemp.createTempSync('qh_habits_');
  final a = HabitRepository(QhDatabase.open('${dir.path}/a.db'));
  final b = HabitRepository(QhDatabase.open('${dir.path}/b.db'));
  const source = 'loopback';
  final journalRequests = <String>[];
  try {
    for (final repo in [a, b]) {
      final ledger = repo.ledger;
      ledger.complete(
        ledger.begin(
          'http',
          source,
          previous: ledger.lease,
          revision: ledger.revision,
        ),
      );
      for (final scope in habitCapabilities.keys) {
        HabitExchange.authorize(repo, source, scope, true);
      }
    }
    Future<void> sync(
      HabitRepository repo, {
      bool replay = false,
      bool expectConflict = false,
    }) async {
      final first = repo == a;
      for (final scope in habitCapabilities.keys) {
        final stream = HabitExchange(repo, repo.ledger.lease, scope);
        await exchangeHabitHttp(stream, (action, body) async {
          if (scope == 'journal' && action == 'push') {
            journalRequests.add(jsonEncode(body));
          }
          Future<HabitJson> call() => client.habitRequest(
            serverUrl: server,
            token: first ? ta : tb,
            deviceId: first ? 'habit-a' : 'habit-b',
            scope: scope,
            action: action,
            body: body,
          );
          if (replay && action == 'push') await call();
          return call();
        });
        if (stream.conflicts.isNotEmpty && !expectConflict) {
          throw StateError('Unexpected habit conflict: $scope');
        }
      }
    }

    final water = a.create(
      const HabitDraft(name: '喝水', kind: HabitKind.quantity, target: 8),
    );
    final early = a.create(const HabitDraft(name: '早起'));
    HabitExchange.authorize(a, source, 'journal', false);
    a.note(early, a.today, 'never-transfer-cleared');
    a.note(early, a.today, '');
    a.note(water, a.today, 'never-transfer-replaced');
    a.note(water, a.today, 'fixture');
    HabitExchange.authorize(a, source, 'journal', true);
    a.setPreference('todayVisible', true);
    await sync(a, replay: true);
    await sync(b);
    if (b.one(water).notes[b.today]?.value['text'] != 'fixture' ||
        b.setting('todayVisible') != true) {
      throw StateError('Missing journal or preference');
    }
    final raw = await client.habitRequest(
      serverUrl: server,
      token: tb,
      deviceId: 'habit-b',
      scope: 'journal',
      action: 'pull',
      body: {'cursor': 0},
    );
    if (journalRequests.join().contains('never-transfer-') ||
        jsonEncode(raw).contains('never-transfer-')) {
      throw StateError('private history was transmitted');
    }
    a.note(water, a.today, 'edited');
    await sync(a, replay: true);
    await sync(b);
    if (b.one(water).notes[b.today]?.value['text'] != 'edited') {
      throw StateError('Note edit not applied');
    }
    final entry = a.record(water, a.today);
    b.record(water, b.today);
    final aid = a.record(early, a.today);
    a.removeObserved(early, a.today, {aid});
    b.record(early, b.today);
    await sync(b);
    await sync(a, replay: true);
    await sync(b);
    if (a.one(water).day(DateTime.now()).amount != 2 ||
        b.one(water).day(DateTime.now()).amount != 2 ||
        !a.one(early).day(DateTime.now()).done ||
        !b.one(early).day(DateTime.now()).done) {
      throw StateError('Offline observations did not merge');
    }
    a.changeEntry(a.find('entry', entry)!, null);
    await sync(a);
    await sync(b);
    final remaining = b.one(water).entries[b.today]!.single;
    b.changeEntry(remaining, 3);
    b.lifecycle(early, 'pause');
    b.lifecycle(early, 'resume');
    await sync(b);
    await sync(a);
    if (a.one(water).day(DateTime.now()).amount != 3 ||
        a.one(early).state != HabitState.active) {
      throw StateError('Reverse habit merge failed');
    }
    Future<void> choose(HabitRepository replica, bool remote) async {
      final stream = HabitExchange(replica, replica.ledger.lease, 'core');
      final conflict = stream.decisions.single;
      stream.resolve(conflict, remote, stream.inspect(conflict).seen);
      await sync(replica);
      await sync(replica == a ? b : a);
    }

    final ids = [
      for (final name in ['甲', '乙', '丙']) a.create(HabitDraft(name: name)),
    ];
    await sync(a);
    await sync(b);
    a.reorder(ids.reversed.toList());
    b.edit(ids[1], const HabitDraft(name: '乙改'));
    b.edit(ids[1], const HabitDraft(name: '乙再改'));
    await sync(b);
    await sync(a, expectConflict: true);
    await choose(a, false);
    if (b
            .load()
            .where((p) => ids.contains(p.habit.id))
            .map((p) => p.habit.name)
            .join() !=
        '丙乙甲') {
      throw StateError('Lost reorder member');
    }
    for (final keepProgress in [true, false]) {
      final h = a.create(
        const HabitDraft(name: '饮水', kind: HabitKind.quantity, target: 8),
      );
      await sync(a);
      await sync(b);
      a.setSkipped(h, a.today, true);
      b.record(h, b.today, amount: 2);
      b.record(h, b.today, amount: 1);
      await sync(b);
      await sync(a, expectConflict: true);
      await choose(a, keepProgress);
      for (final peer in [a, b]) {
        final d = peer.one(h).day(DateTime.now());
        if (d.skipped == keepProgress || d.amount != (keepProgress ? 3 : 0)) {
          throw StateError('Inconsistent day choice');
        }
      }
    }
    // Exercise the HTTP fence when the first request never reached Go, and
    // when Go committed the mutation but its response never reached Flutter.
    for (final delivered in [false, true]) {
      final id = a.create(const HabitDraft(name: '待核对'));
      await sync(a);
      await sync(b);
      a.edit(id, const HabitDraft(name: '离线改名'));
      final stream = HabitExchange(a, a.ledger.lease, 'core');
      try {
        await exchangeHabitHttp(stream, (action, body) async {
          if (action == 'push' && !delivered) {
            throw const SocketException('before delivery');
          }
          final response = await client.habitRequest(
            serverUrl: server,
            token: ta,
            deviceId: 'habit-a',
            scope: 'core',
            action: action,
            body: body,
          );
          if (action == 'push') throw const SocketException('lost receipt');
          return response;
        });
        throw StateError('fault did not trigger');
      } on SocketException {
        if (stream.get('httpFlight') == null) {
          throw StateError('missing pending request');
        }
      }
      if (delivered) await sync(b);
      b.edit(id, const HabitDraft(name: '另一端'));
      await sync(b);
      await sync(a, expectConflict: true);
      if (!delivered) await choose(a, false);
      await sync(a);
      await sync(b);
      if (a.one(id).habit.name != b.one(id).habit.name ||
          stream.get('httpFlight') != null) {
        throw StateError('HTTP did not reconcile');
      }
      a.ledger.checkSwitch('webdav', 'another');
    }
    final mon = DateTime(2026, 12, 7);
    final aa = HabitRepository(a.database, clock: () => mon);
    final bb = HabitRepository(b.database, clock: () => DateTime(2026, 12, 8));
    for (final keepRule in [false, true]) {
      final id = aa.create(
        const HabitDraft(name: '旧规则', kind: HabitKind.quantity),
      );
      await sync(a);
      await sync(b);
      aa.edit(
        id,
        const HabitDraft(name: '旧规则', kind: HabitKind.quantity, mask: 4),
      );
      bb.record(id, bb.today);
      bb.record(id, bb.today, amount: 2);
      await sync(b);
      await sync(a, expectConflict: true);
      await choose(a, !keepRule);
      for (final peer in [a, b]) {
        final d = peer.one(id).day(DateTime(2026, 12, 8));
        if (d.planned == keepRule || d.amount != (keepRule ? 0 : 3)) {
          throw StateError('Inconsistent historical day');
        }
      }
    }
    stdout.writeln(
      'Habit HTTP: privacy, replay, double edits, multi-entry decisions, historical rules and uncertain writes passed',
    );
  } finally {
    a.database.close();
    b.database.close();
    dir.deleteSync(recursive: true);
  }
}

// Real loopback service, two durable SQLite replicas and independent sessions.
// Exercise HTTP group receipts and staged reads without touching user storage.
// Called only by the repository integration fixture.
import 'dart:io';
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
    Future<void> sync(HabitRepository repo, {bool replay = false}) async {
      final first = repo == a;
      for (final scope in habitCapabilities.keys) {
        final stream = HabitExchange(repo, repo.ledger.lease, scope);
        await exchangeHabitHttp(stream, (action, body) async {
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
        if (stream.conflicts.isNotEmpty) {
          throw StateError('Unexpected habit conflict: $scope');
        }
      }
    }

    final water = a.create(
      const HabitDraft(name: '喝水', kind: HabitKind.quantity, target: 8),
    );
    final early = a.create(const HabitDraft(name: '早起'));
    a.note(water, a.today, 'fixture');
    a.setPreference('todayVisible', true);
    await sync(a, replay: true);
    await sync(b);
    if (b.one(water).notes[b.today]?.value['text'] != 'fixture' ||
        b.setting('todayVisible') != true) {
      throw StateError('Missing journal or preference');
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
    stdout.writeln(
      'Habit HTTP A/B replay, check removal, notes and quantity passed',
    );
  } finally {
    a.database.close();
    b.database.close();
    dir.deleteSync(recursive: true);
  }
}

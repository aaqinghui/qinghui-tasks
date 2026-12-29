// Second-review combinations. Every scenario uses file SQLite databases,
// closes the deciding replica before publication, and checks a third reader.
// The HTTP double enforces the server's before-image and replay contract.
import 'dart:io';
import 'package:collection/collection.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/habit_repository.dart';
import 'package:qinghui_tasks/data/sync/habit_exchange.dart';
import 'package:qinghui_tasks/data/sync/habit_files.dart';
import 'package:qinghui_tasks/domain/models/habit.dart';
import 'habit_files_test.dart' show MemoryFiles;
import 'habit_review_sync_test.dart' show decoded;

class Replica {
  Replica(this.dir, this.name, this.clock) {
    open();
  }
  final Directory dir;
  final String name;
  final DateTime Function() clock;
  late HabitRepository repo;
  void open() {
    repo = HabitRepository(
      QhDatabase.open('${dir.path}/$name.db'),
      clock: clock,
    );
  }

  void restart() {
    repo.database.close();
    open();
  }

  HabitExchange stream(String channel, [String scope = 'core']) {
    final l = repo.ledger;
    if (l.lease.channel != channel) {
      l.complete(
        l.begin(channel, channel, previous: l.lease, revision: l.revision),
      );
    }
    for (final kind in {'core', scope}) {
      if (!HabitExchange.enabled(repo, channel, kind)) {
        HabitExchange.authorize(repo, channel, kind, true);
      }
    }
    return HabitExchange(repo, l.lease, scope);
  }
}

class Target {
  Target(this.channel);
  final String channel;
  final files = MemoryFiles();
  final history = <HabitJson>[];
  final rows = <String, HabitFact>{};
  String? lose;
  int get writes => history.length + files.writes;
  Future<HabitJson> call(String action, HabitJson body) async {
    if (action == 'pull') {
      final n = body['cursor'] as int;
      return {
        'upperRevision': history.length,
        'nextCursor': history.length,
        'hasMore': false,
        'groups': history.sublist(n),
      };
    }
    final old = history
        .where((e) => e['groupId'] == body['groupId'])
        .firstOrNull;
    if (old != null) return old;
    if (lose == 'before') {
      lose = null;
      throw const SocketException('before');
    }
    final staged = <String, HabitFact>{};
    for (final c in body['changes'] as List) {
      final f = HabitFact.read(c['after']);
      final prior = rows[f.key]?.value;
      const eq = DeepCollectionEquality();
      if (!eq.equals(prior, c['before']?['value']) &&
          !eq.equals(prior, f.value)) {
        return {
          'conflict': true,
          'groupId': body['groupId'],
          'current': rows[f.key]?.json(),
        };
      }
      staged[f.key] = f;
    }
    rows.addAll(staged);
    history.add({...body, 'revision': history.length + 1});
    if (lose == 'after') {
      lose = null;
      throw const SocketException('after');
    }
    return history.last;
  }

  Future<void> sync(Replica p) async {
    final stream = p.stream(channel);
    if (channel == 'http') {
      await exchangeHabitHttp(stream, call);
    } else {
      await exchangeHabitFiles(stream, files, partBytes: 240);
    }
  }
}

void main() {
  late Directory dir;
  late DateTime now;
  late Replica a, b, c;
  setUp(() {
    now = DateTime(2026, 12, 28, 10);
    dir = Directory.systemTemp.createTempSync('habit-review-');
    a = Replica(dir, 'a', () => now);
    b = Replica(dir, 'b', () => now);
    c = Replica(dir, 'c', () => now);
  });
  tearDown(() {
    for (final p in [a, b, c]) {
      p.repo.database.close();
    }
    dir.deleteSync(recursive: true);
  });
  void decide(HabitExchange stream, bool remote) {
    final pending = stream.conflicts.length;
    for (int n = 0; n < pending && stream.conflicts.isNotEmpty; n++) {
      final g = stream.conflicts.first;
      stream.resolve(g, remote, stream.inspect(g).seen);
    }
    expect(stream.conflicts, isEmpty);
  }

  for (final channel in ['http', 's3', 'webdav']) {
    test('HUI25 $channel 从指定星期到跨端补记撤销，重开保留配置和清空', () async {
      now = DateTime(2026, 12, 29, 10);
      final store = Target(channel);
      const start = '2026-12-01', past = '2026-12-22';
      const plan = HabitDraft(
        name: '喝水',
        kind: HabitKind.quantity,
        unit: '毫升',
        target: 2000,
        step: 250,
        mask: 10,
        start: start,
        reminders: [540, 960],
        icon: 3,
      );
      final id = a.repo.create(plan);
      await store.sync(a);
      await store.sync(b);
      b.restart();
      final remote = b.repo.one(id);
      expect(remote.habit.reminders, [540, 960]);
      expect(remote.rule(past).mask, 10);
      expect(remote.habit.step, 250);
      expect(remote.habit.unit, '毫升');
      b.repo.edit(
        id,
        const HabitDraft(
          name: '温水',
          kind: HabitKind.quantity,
          unit: '毫升',
          target: 2000,
          step: 250,
          mask: 10,
          start: start,
          icon: 3,
        ),
      );
      await store.sync(b);
      await store.sync(a);
      expect(a.repo.one(id).habit.name, '温水');
      expect(a.repo.one(id).habit.reminders, isEmpty);
      a.repo.record(id, past, amount: 250);
      await store.sync(a);
      await store.sync(b);
      final entry = b.repo.one(id).entries[past]!.single;
      expect(entry.value['backfilled'], isTrue);
      expect(entry.value['amount'], 250);
      b.repo.changeEntry(entry, null);
      await store.sync(b);
      await store.sync(a);
      for (final peer in [a, b]) {
        peer.restart();
        final saved = peer.repo.one(id);
        expect(saved.day(DateTime(2026, 12, 22)).amount, 0);
        expect(saved.rule(past).target, 2000);
        expect(saved.habit.icon, 3);
        expect(saved.habit.reminders, isEmpty);
        expect(peer.stream(channel).conflicts, isEmpty);
      }
    });
  }
  for (final ch in ['s3', 'webdav']) {
    for (final timing in ['prior', 'delayed', 'lost']) {
      test('C02 $ch 撤回批次授权并轮换 $timing', () async {
        final store = Target(ch);
        final id = a.repo.create(const HabitDraft(name: 'X'));
        final y = a.repo.create(const HabitDraft(name: 'Y'));
        await store.sync(a);
        await store.sync(c);
        final notes = MemoryFiles();
        Future<void> push(Replica p) async {
          await exchangeHabitFiles(
            p.stream(ch, 'journal'),
            notes,
            partBytes: 180,
          );
        }

        final day = a.repo.today;
        a.repo.note(id, day, 'old-granted-X');
        a.repo.db.execute('INSERT INTO habit_note_scope VALUES (?,?)', [
          '$id@$day',
          'import',
        ]);
        a.stream(ch, 'journal').grantImport('import');
        await push(a);
        a.repo.note(y, day, 'visible-Y');
        notes.hold = true;
        await expectLater(push(a), throwsA(isA<SocketException>()));
        if (timing == 'lost') notes.release!();
        HabitExchange.authorize(a.repo, ch, 'journal', false);
        a.restart();
        a.repo.note(id, day, 'new-private-X');
        a.stream(ch, 'journal').put('rotate', 'yes');
        await push(a);
        if (timing == 'delayed') notes.release!();
        await push(c);
        expect(c.repo.one(id).notes[day]?.value['text'], 'old-granted-X');
        expect(c.repo.one(y).notes[day]?.value['text'], 'visible-Y');
        expect(decoded(notes), isNot(contains('new-private-X')));
        expect(c.stream(ch, 'journal').conflicts, isEmpty);
      });
    }
  }
  for (final ch in ['s3', 'webdav', 'http']) {
    for (final remote in [true, false]) {
      for (final scenario in ['C03', 'C04', 'C05']) {
        test('$scenario $ch 连续两个候选及重启 remote=$remote', () async {
          final store = Target(ch);
          final ids = [
            for (final name in ['甲', '乙', '丙'])
              a.repo.create(HabitDraft(name: name, kind: HabitKind.quantity)),
          ];
          final id = ids[1];
          await store.sync(a);
          await store.sync(b);
          if (scenario == 'C03') {
            a.repo.reorder(ids.reversed.toList());
            for (final title in ['乙改一次', '乙改两次']) {
              b.repo.edit(
                id,
                HabitDraft(name: title, kind: HabitKind.quantity),
              );
            }
          } else {
            if (scenario == 'C04') {
              a.repo.setSkipped(id, a.repo.today, true);
            } else {
              a.repo.edit(
                id,
                const HabitDraft(name: '乙', kind: HabitKind.quantity, mask: 4),
              );
              now = DateTime(2026, 12, 29, 12);
            }
            b.repo.record(id, b.repo.today, amount: 1);
            b.repo.record(id, b.repo.today, amount: 2);
          }
          await store.sync(b);
          await store.sync(a);
          a.restart();
          expect(a.stream(ch).conflicts, isNotEmpty);
          decide(a.stream(ch), remote);
          a.restart();
          await store.sync(a);
          await store.sync(b);
          await store.sync(c);
          for (final replica in [a, b, c]) {
            replica.restart();
            expect(replica.stream(ch).conflicts, isEmpty);
            if (scenario == 'C03') {
              expect(
                replica.repo.load().map((h) => h.habit.name),
                remote ? ['甲', '乙改两次', '丙'] : ['丙', '乙', '甲'],
              );
            } else {
              final d = replica.repo.one(id).day(now);
              expect(d.amount, remote ? 3 : 0);
              if (scenario == 'C04') expect(d.skipped, !remote);
              if (scenario == 'C05') expect(d.planned, remote);
            }
          }
          final count = store.writes;
          await store.sync(a);
          await store.sync(b);
          expect(store.writes, count);
        });
      }
    }
  }
  for (final lose in ['before', 'after']) {
    test('C06 HTTP 未决 $lose、并发改名及裁决后可切换', () async {
      final h = Target('http');
      final id = a.repo.create(const HabitDraft(name: '原名'));
      await h.sync(a);
      await h.sync(b);
      a.repo.edit(id, const HabitDraft(name: '本机'));
      h.lose = lose;
      await expectLater(h.sync(a), throwsA(isA<SocketException>()));
      a.restart();
      expect(
        () => a.repo.ledger.checkSwitch('s3', 's3'),
        throwsA(isA<Exception>()),
      );
      if (lose == 'after') await h.sync(b);
      b.repo.edit(id, const HabitDraft(name: '另一端'));
      await h.sync(b);
      try {
        await h.sync(a);
      } on Exception {
        if (a.stream('http').conflicts.isEmpty) rethrow;
      }
      if (lose == 'before') decide(a.stream('http'), false);
      a.restart();
      await h.sync(a);
      await h.sync(b);
      await h.sync(c);
      expect(a.stream('http').get('httpFlight'), isNull);
      expect(a.repo.one(id).habit.name, lose == 'before' ? '本机' : '另一端');
      expect(b.repo.one(id).habit.name, c.repo.one(id).habit.name);
      a.repo.ledger.checkSwitch('s3', 's3');
    });
  }
  for (final src in ['http', 's3', 'webdav']) {
    for (final dest in ['http', 's3', 'webdav']) {
      if (src == dest) continue;
      test('C06 $src → $dest 丢弃远端新增后的空目标及第三库', () async {
        final from = Target(src), to = Target(dest);
        // A previously visited but still empty destination must also bootstrap.
        await to.sync(a);
        final id = a.repo.create(
          const HabitDraft(name: '水', kind: HabitKind.quantity),
        );
        await from.sync(a);
        await from.sync(b);
        a.repo.setSkipped(id, a.repo.today, true);
        b.repo.record(id, b.repo.today);
        await from.sync(b);
        await from.sync(a);
        decide(a.stream(src), false);
        await from.sync(a);
        await from.sync(b);
        a.restart();
        await to.sync(a);
        await to.sync(c);
        c.restart();
        expect(c.stream(dest).conflicts, isEmpty);
        expect(c.repo.one(id).day(now).skipped, isTrue);
        expect(c.repo.one(id).day(now).amount, 0);
        final count = to.writes;
        for (var i = 0; i < 2; i++) {
          await to.sync(a);
          await to.sync(c);
        }
        expect(to.writes, count);
        c.repo.edit(
          id,
          const HabitDraft(name: '换目标后改名', kind: HabitKind.quantity),
        );
        await to.sync(c);
        await to.sync(a);
        expect(a.stream(dest).conflicts, isEmpty);
        expect(a.repo.one(id).habit.name, '换目标后改名');
      });
    }
  }
}

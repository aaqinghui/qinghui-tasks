import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/habit_repository.dart';
import 'package:qinghui_tasks/data/sync/habit_exchange.dart';
import 'package:qinghui_tasks/data/sync/habit_files.dart';
import 'package:qinghui_tasks/data/sync/s3_wire.dart';
import 'package:qinghui_tasks/domain/models/habit.dart';

class MemoryFiles implements HabitFiles {
  final map = <String, String>{};
  int writes = 0;
  bool hold = false;
  void Function()? release;
  @override
  Future<List<String>> list() async =>
      map.keys.where((k) => k.startsWith('devices/')).toList();
  @override
  Future<String?> read(String key) async => map[key];
  @override
  Future<void> write(String key, String body) async {
    writes++;
    if (hold && key.startsWith('devices/')) {
      hold = false;
      release = () {
        map[key] = body;
      };
      throw const SocketException('delayed');
    }
    map[key] = body;
  }
}

HabitExchange endpoint(String scope, {String channel = 's3'}) {
  final db = QhDatabase.inMemory();
  addTearDown(db.close);
  final r = HabitRepository(db), l = r.ledger;
  l.complete(
    l.begin(channel, 'fixture', previous: l.lease, revision: l.revision),
  );
  HabitExchange.authorize(r, 'fixture', 'core', true);
  if (scope != 'core') HabitExchange.authorize(r, 'fixture', scope, true);
  return HabitExchange(r, l.lease, scope);
}

void main() {
  test(
    'a switch preview ignores DAV listing order but still compares all versions',
    () async {
      final files = MemoryFiles(), a = endpoint('core'), b = endpoint('core');
      a.repo.create(const HabitDraft(name: '阅读'));
      await exchangeHabitFiles(a, files);
      b.repo.create(const HabitDraft(name: '散步'));
      await exchangeHabitFiles(b, files);
      Future<String> preview() async {
        var digest = '';
        await exchangeHabitFiles(
          a,
          files,
          compare: (changes, hashes) {
            expect(hashes.length, greaterThanOrEqualTo(2));
            digest = s3Hash(jsonEncode([changes, hashes]));
          },
        );
        return digest;
      }

      final expected = await preview();
      final reversed = files.map.entries.toList().reversed.toList();
      files.map
        ..clear()
        ..addEntries(reversed);
      expect(await preview(), expected);
    },
  );
  for (final channel in ['s3', 'webdav']) {
    test('R1 $channel 封存迟到清单与分块，空库看到后继且不回退', () async {
      final files = MemoryFiles();
      final a = endpoint('core', channel: channel),
          c = endpoint('core', channel: channel);
      final id = a.repo.create(
        const HabitDraft(name: '喝水', kind: HabitKind.quantity, target: 8),
      );
      Future<void> sync(HabitExchange stream) async {
        await exchangeHabitFiles(stream, files, partBytes: 250);
      }

      await sync(a);
      a.repo.record(id, a.repo.today);
      files.hold = true;
      await expectLater(sync(a), throwsA(isA<SocketException>()));
      await expectLater(sync(a), throwsA(isA<S3Error>()));
      a.put('rotate', 'yes');
      a.repo.record(id, a.repo.today);
      await sync(a);
      files.release!();
      await sync(c);
      expect(c.repo.one(id).day(DateTime.now()).amount, 2);
      final n = files.writes;
      await sync(c);
      await sync(a);
      expect(files.writes, n);
      final newest = files.map['devices/${a.get('writer')}.json']!;
      final hash = jsonDecode(newest)['parts'][0]['hash'];
      files.map.remove('parts/${a.get('writer')}/$hash.json');
      await expectLater(sync(c), throwsA(isA<S3Error>()));
      expect(c.repo.one(id).day(DateTime.now()).amount, 2);
    });
    test('R3 $channel 并发勾选和已见撤销，独立增量和无变化零写', () async {
      final files = MemoryFiles();
      final a = endpoint('core', channel: channel),
          b = endpoint('core', channel: channel);
      final id = a.repo.create(const HabitDraft(name: '早起'));
      final w = a.repo.create(
        const HabitDraft(name: '水', kind: HabitKind.quantity, target: 8),
      );
      Future<void> sync(HabitExchange stream) async {
        await exchangeHabitFiles(stream, files);
      }

      await sync(a);
      await sync(b);
      final date = a.repo.today;
      final own = a.repo.record(id, date);
      a.repo.removeObserved(id, date, {own});
      final other = b.repo.record(id, date);
      a.repo.record(w, date);
      b.repo.record(w, date);
      await sync(b);
      await sync(a);
      await sync(b);
      for (final s in [a, b]) {
        expect(activeChecks(s.repo.one(id).days[date]!.value), {other});
        expect(s.repo.one(w).day(DateTime.now()).amount, 2);
      }
      b.repo.removeObserved(id, date, {other});
      await sync(b);
      await sync(a);
      expect(a.repo.one(id).day(DateTime.now()).done, isFalse);
      final n = files.writes;
      await sync(a);
      await sync(b);
      expect(files.writes, n);
    });
  }
  test('R2 跨块重排有冲突，整组隔离，其他习惯继续发送', () async {
    final files = MemoryFiles(), a = endpoint('core'), b = endpoint('core');
    Future<void> sync(HabitExchange s) async {
      await exchangeHabitFiles(s, files, partBytes: 280);
    }

    final ids = [
      for (final name in ['甲', '乙', '丙', '丁'])
        a.repo.create(HabitDraft(name: name)),
    ];
    await sync(a);
    await sync(b);
    a.repo.reorder([ids[2], ids[1], ids[0]]);
    b.repo.edit(ids[1], const HabitDraft(name: '乙改'));
    await sync(a);
    b.repo.record(ids[3], b.repo.today);
    await sync(b);
    expect(b.conflicts, hasLength(1));
    expect(b.repo.load().map((p) => p.habit.name), ['甲', '乙改', '丙', '丁']);
    await sync(a);
    expect(a.repo.one(ids[3]).day(DateTime.now()).done, isTrue);
    expect(a.repo.load().map((p) => p.habit.name), ['丙', '乙', '甲', '丁']);
    final seen = {
      for (final id in ids) 'habit/$id': b.repo.find('habit', id)?.stamp,
    };
    b.resolve(b.conflicts.single, false, seen);
    await sync(b);
    await sync(a);
    final c = endpoint('core');
    await sync(c);
    for (final peer in [a, b, c]) {
      expect(peer.repo.load().map((p) => p.habit.name), ['甲', '乙改', '丙', '丁']);
      expect(peer.conflicts, isEmpty);
      expect(peer.repo.one(ids[3]).day(DateTime.now()).done, isTrue);
    }
  });
  test('R5 日志批次复核、编辑及同路径换凭据失效', () async {
    final a = endpoint('journal');
    final files = MemoryFiles();
    final id = a.repo.create(const HabitDraft(name: '阅读'));
    a.repo.note(id, a.repo.today, 'fixture');
    a.repo.db.execute("INSERT INTO habit_note_scope VALUES (?,?)", [
      '$id@${a.repo.today}',
      'batchA',
    ]);
    a.repo.note(id, a.repo.today, 'secret-mark');
    await exchangeHabitFiles(a, files);
    expect(files.map, isEmpty);
    a.grantImport('batchA');
    await exchangeHabitFiles(a, files);
    expect(files.map.values.join(), contains('secret-mark'));
    HabitExchange.rotateCredentials(a.repo, 'fixture');
    expect(() => a.outgoing(), throwsA(isA<Exception>()));
    HabitExchange.authorize(a.repo, 'fixture', 'core', true);
    HabitExchange.authorize(a.repo, 'fixture', 'journal', true);
    final next = HabitExchange(a.repo, a.ticket, 'journal');
    expect(next.pendingImports(), ['batchA']);
    expect(next.outgoing(all: true), isEmpty);
  });
}

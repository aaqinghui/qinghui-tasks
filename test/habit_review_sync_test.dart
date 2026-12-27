// Regression vectors for the original implementation review. Independent
// replicas use the real SQLite writer and the public exchange entry points.
// Files are chunked deliberately so an atomic decision must survive reload.
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/data/repositories/habit_repository.dart';
import 'package:qinghui_tasks/data/sync/habit_exchange.dart';
import 'package:qinghui_tasks/data/sync/habit_files.dart';
import 'package:qinghui_tasks/domain/models/habit.dart';
import 'habit_files_test.dart' show MemoryFiles, endpoint;

HabitExchange journal(HabitExchange peer) {
  HabitExchange.authorize(peer.repo, peer.target, 'journal', true);
  return HabitExchange(peer.repo, peer.ticket, 'journal');
}

Map<String, String?> observed(HabitExchange p) => {
  for (final type in ['habit', 'rule', 'day', 'entry', 'break', 'note'])
    for (final f in p.repo.rows(type)) f.key: f.stamp,
  for (final g in p.conflicts)
    for (final c in g['changes'] as List)
      HabitFact.read(c['after']).key: p.repo
          .find(c['after']['type'], c['after']['id'])
          ?.stamp,
};
Future<void> send(HabitExchange peer, MemoryFiles cloud) async {
  await exchangeHabitFiles(peer, cloud, partBytes: 350);
}

String decoded(MemoryFiles files) =>
    files.map.entries.where((e) => e.key.startsWith('devices/')).map((e) {
      final m = jsonDecode(e.value);
      if (m.containsKey('inline')) return m['inline'] as String;
      return utf8.decode([
        for (final part in m['parts'])
          ...base64Decode(
            jsonDecode(files.map["parts/${m['writer']}/${part['hash']}.json"]!),
          ),
      ]);
    }).join();
void main() {
  for (final channel in ['http', 's3', 'webdav']) {
    test('C01 $channel 首次授权及重开仅传获准的当前值', () async {
      final a = endpoint('core', channel: channel);
      final id = a.repo.create(const HabitDraft(name: '记事'));
      final day = a.repo.today;
      a.repo.note(id, day, 'PRIVATE-ERASED');
      a.repo.note(id, day, '');
      final notes = journal(a), files = MemoryFiles();
      final requests = <String>[];
      Future<void> publish(HabitExchange s) async {
        if (channel == 'http') {
          await exchangeHabitHttp(s, (action, body) async {
            if (action == 'pull') {
              return {
                'nextCursor': 0,
                'upperRevision': 0,
                'groups': [],
                'hasMore': false,
              };
            }
            requests.add(jsonEncode(body));
            return {...body, 'revision': 1};
          });
        } else {
          await send(s, files);
          requests.add(decoded(files));
        }
      }

      await publish(notes);
      expect(requests.join(), isNot(contains('PRIVATE-ERASED')));
      a.repo.note(id, day, 'authorized');
      await publish(notes);
      HabitExchange.authorize(a.repo, a.target, 'journal', false);
      a.repo.note(id, day, 'PRIVATE-OFFLINE');
      a.repo.note(id, day, 'final-approved');
      requests.clear();
      await publish(journal(a));
      expect(requests.join(), contains('final-approved'));
      expect(requests.join(), isNot(contains('PRIVATE-OFFLINE')));
      expect(requests.join(), isNot(contains('authorized')));
    });
  }
  for (final channel in ['s3', 'webdav']) {
    test('C02 $channel 撤销批次授权后保留原文件且不重发受限内容', () async {
      final a = endpoint('core', channel: channel),
          c = endpoint('core', channel: channel);
      final core = MemoryFiles(), notes = MemoryFiles();
      final x = a.repo.create(const HabitDraft(name: '已导入')),
          y = a.repo.create(const HabitDraft(name: '普通'));
      final day = a.repo.today;
      await send(a, core);
      await send(c, core);
      a.repo.note(x, day, 'original-X');
      a.repo.db.execute('INSERT INTO habit_note_scope VALUES(?,?)', [
        '$x@$day',
        'import-1',
      ]);
      final initial = journal(a)..grantImport('import-1');
      await send(initial, notes);
      final prior = Map.of(notes.map);
      HabitExchange.authorize(a.repo, a.target, 'journal', false);
      final reopened = journal(a);
      a.repo.note(x, day, 'hidden-X');
      a.repo.note(y, day, 'visible-Y');
      await send(reopened, notes);
      for (final e in prior.entries) {
        expect(notes.map[e.key], e.value);
      }
      expect(decoded(notes), isNot(contains('hidden-X')));
      await send(journal(c), notes);
      expect(c.repo.one(x).notes[day]!.value['text'], 'original-X');
      expect(c.repo.one(y).notes[day]!.value['text'], 'visible-Y');
    });
  }
  for (final remote in [false, true]) {
    test('C03 另一端先改名，重排裁决后新库同序 remote=$remote', () async {
      final a = endpoint('core'),
          b = endpoint('core'),
          c = endpoint('core'),
          cloud = MemoryFiles();
      final ids = [
        for (final name in ['甲', '乙', '丙'])
          a.repo.create(HabitDraft(name: name)),
      ];
      await send(a, cloud);
      await send(b, cloud);
      a.repo.reorder(ids.reversed.toList());
      b.repo.edit(ids[1], const HabitDraft(name: '乙改'));
      await send(b, cloud);
      await send(a, cloud);
      expect(a.conflicts, hasLength(1));
      a.resolve(a.conflicts.single, remote, observed(a));
      await send(a, cloud);
      await send(b, cloud);
      await send(c, cloud);
      for (final p in [a, b, c]) {
        expect(p.conflicts, isEmpty);
        expect(
          p.repo.load().map((v) => v.habit.name),
          remote ? ['甲', '乙改', '丙'] : ['丙', '乙', '甲'],
        );
      }
    });
    for (final skipFirst in [true, false]) {
      test('C04 跳过与加量冲突 skipFirst=$skipFirst remote=$remote', () async {
        final a = endpoint('core'),
            b = endpoint('core'),
            c = endpoint('core'),
            cloud = MemoryFiles();
        final id = a.repo.create(
              const HabitDraft(name: '水', kind: HabitKind.quantity, target: 3),
            ),
            day = a.repo.today;
        await send(a, cloud);
        await send(b, cloud);
        a.repo.setSkipped(id, day, true);
        b.repo.record(id, day, amount: 2);
        final first = skipFirst ? a : b, second = skipFirst ? b : a;
        await send(first, cloud);
        await send(second, cloud);
        expect(second.conflicts, hasLength(1));
        second.resolve(second.conflicts.single, remote, observed(second));
        await send(second, cloud);
        await send(first, cloud);
        await send(c, cloud);
        final skipped = remote == skipFirst;
        for (final p in [a, b, c]) {
          expect(p.conflicts, isEmpty);
          final result = p.repo.one(id).day(DateTime.now());
          expect(result.skipped, skipped);
          expect(result.amount, skipped ? 0 : 2);
        }
      });
    }
  }
  for (final ruleFirst in [true, false]) {
    test('C05 离线旧计划有效打卡须核对，保留进度 ruleFirst=$ruleFirst', () async {
      var now = DateTime(2026, 12, 28);
      HabitExchange peer() {
        final s = endpoint('core');
        return HabitExchange(
          HabitRepository(s.repo.database, clock: () => now),
          s.ticket,
          'core',
        );
      }

      final a = peer(), b = peer(), c = peer(), cloud = MemoryFiles();
      final id = a.repo.create(
        const HabitDraft(name: '运动', kind: HabitKind.count),
      );
      await send(a, cloud);
      await send(b, cloud);
      a.repo.edit(
        id,
        const HabitDraft(name: '运动', kind: HabitKind.count, mask: 4),
      );
      now = DateTime(2026, 12, 29);
      b.repo.record(id, b.repo.today);
      final first = ruleFirst ? a : b, second = ruleFirst ? b : a;
      await send(first, cloud);
      await send(second, cloud);
      expect(second.conflicts, hasLength(1));
      second.resolve(second.conflicts.single, !ruleFirst, observed(second));
      await send(second, cloud);
      await send(first, cloud);
      await send(c, cloud);
      for (final p in [a, b, c]) {
        expect(p.conflicts, isEmpty);
        final d = p.repo.one(id).day(now);
        expect(d.planned, isTrue);
        expect(d.done, isTrue);
        expect(d.amount, 1);
      }
    });
  }
  test('C06 旧目标待核对及上传不明时阻断切换，读取不跨目标', () {
    final a = endpoint('core'), l = a.repo.ledger;
    final id = a.repo.create(const HabitDraft(name: '早起'));
    final g = a.outgoing().first;
    a.repo.db.execute('INSERT INTO habit_conflicts VALUES(?,?,?,?)', [
      'other',
      'core',
      'old',
      jsonEncode(g),
    ]);
    expect(a.repo.one(id).day(DateTime.now()).conflict, isFalse);
    a.repo.db.execute("UPDATE habit_conflicts SET target='fixture'");
    expect(() => l.checkSwitch('webdav', 'new'), throwsA(isA<Exception>()));
    a.repo.db.execute('DELETE FROM habit_conflicts');
    a.put('flight', 'pending');
    expect(() => l.checkSwitch('webdav', 'new'), throwsA(isA<Exception>()));
  });
}

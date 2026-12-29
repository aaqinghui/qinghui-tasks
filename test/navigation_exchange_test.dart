import 'dart:io';
import 'dart:convert';
import 'package:qinghui_tasks/domain/models/habit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/navigation_repository.dart';
import 'package:qinghui_tasks/data/sync/navigation_exchange.dart';
import 'package:qinghui_tasks/data/sync/habit_exchange.dart';
import 'package:qinghui_tasks/domain/models/main_navigation.dart';
import 'habit_files_test.dart' show MemoryFiles;
import 'webdav_roundtrip_test.dart' show DavCloud;
import 'webdav_transport_test.dart' as dav;
import 'package:qinghui_tasks/data/sync/webdav_wire.dart';

void main() {
  final base = NavigationLayout(MainTab.defaults, BottomMode.scroll);
  final more = NavigationLayout(MainTab.defaults, BottomMode.more);
  final reverse = NavigationLayout(
    MainTab.defaults.reversed.toList(),
    BottomMode.scroll,
  );
  NavigationRepository make(String channel) {
    final db = QhDatabase.inMemory();
    addTearDown(db.close);
    final r = NavigationRepository(db)..initialize(base);
    final l = r.book;
    l.complete(
      l.begin(channel, 'fixture', previous: l.lease, revision: l.revision),
    );
    r.authorize(true);
    return r;
  }

  for (final main in [false, true]) {
    for (final old in [false, true]) {
      test('双向授权分组 main=$main habits=$old', () async {
        final n = make("s3");
        final h = n.habits;
        if (!main) n.authorize(false);
        if (old) {
          HabitExchange.authorize(h, n.target, 'core', true);
          HabitExchange.authorize(h, n.target, 'preferences', true);
        }
        n.save(n.current!.withPosition(2));
        final files = MemoryFiles();
        if (n.authorized) await NavigationExchange(n, n.book.lease).sync(files);
        final legacy = HabitExchange(h, n.book.lease, 'preferences');
        if (old) {
          final out = legacy.outgoing();
          expect(out, isNotEmpty);
          expect(jsonEncode(out), isNot(contains('shell.main_tabs')));
        } else {
          expect(() => legacy.outgoing(), throwsA(anything));
        }
        expect(files.writes, main ? 1 : 0);
      });
    }
  }
  test('旧位置接收后切换目标不会转发', () {
    final n = make('s3')..authorize(false);
    final h = n.habits;
    HabitExchange.authorize(h, n.target, 'core', true);
    HabitExchange.authorize(h, n.target, 'preferences', true);
    h.applyRows(
      [
        const HabitFact('setting', 'tabPosition', 'tabPosition', '', {
          'value': 0,
        }),
      ],
      'previous',
      origin: 'fixture',
    );
    expect(n.reconcile()!.tabs.first, MainTab.habits);
    final l = n.book;
    l.complete(l.begin('webdav', 'b', previous: l.lease, revision: l.revision));
    HabitExchange.authorize(h, 'b', 'core', true);
    HabitExchange.authorize(h, 'b', 'preferences', true);
    final next = HabitExchange(h, l.lease, 'preferences');
    expect(next.outgoing(all: true), isEmpty);
  });
  test('主导航先到与旧位置先到均不会回退', () async {
    for (final legacyFirst in [true, false]) {
      final a = make('s3'), b = make('s3');
      HabitExchange.authorize(b.habits, b.target, 'core', true);
      HabitExchange.authorize(b.habits, b.target, 'preferences', true);
      final f = MemoryFiles();
      Future<void> sync(NavigationRepository n) async {
        await NavigationExchange(n, n.book.lease).sync(f);
      }

      await sync(a);
      await sync(b);
      void old() {
        b.habits.applyRows(
          [
            const HabitFact('setting', 'tabPosition', 'tabPosition', '', {
              'value': 1,
            }),
          ],
          'other-end',
          origin: 'fixture',
        );
        b.reconcile();
      }

      if (legacyFirst) old();
      a.save(base.withPosition(3));
      await sync(a);
      await sync(b);
      if (!legacyFirst) old();
      expect(b.current!.tabs[3], MainTab.habits);
      expect(b.book.get(b.space, 'legacyCandidate'), '1');
      await sync(b);
      expect(f.writes, 2);
      b.authorize(false);
      b.authorize(true);
      b.reconcile();
      expect(b.current!.tabs[3], MainTab.habits);
    }
  });
  test('评审 R4 主导航到达后消除已经一致的旧位置候选', () async {
    final a = make('s3'), b = make('s3');
    final files = MemoryFiles();
    Future<void> sync(NavigationRepository r) async {
      await NavigationExchange(r, r.book.lease).sync(files);
    }

    await sync(a);
    await sync(b);
    b.habits.setPreference('tabPosition', 1);
    b.reconcile();
    expect(b.book.get(b.space, 'legacyCandidate'), '1');
    a.save(base.withPosition(1));
    await sync(a);
    await sync(b);
    expect(b.current!.tabs[1], MainTab.habits);
    expect(b.book.get(b.space, 'legacyCandidate'), isNull);
    expect(b.book.get(b.target, NavigationRepository.dirtyKey), isNull);
  });
  for (final channel in ['s3', 'webdav', 'http']) {
    test('$channel 仅主导航授权双向收敛，并发不同键合并，同键保留双方', () async {
      final a = make(channel), b = make(channel);
      final files = MemoryFiles();
      Future<void> sync(NavigationRepository r) async {
        await NavigationExchange(r, r.book.lease).sync(files);
      }

      await sync(a);
      await sync(b);
      expect(files.writes, 1);
      a.save(more);
      b.save(reverse);
      await sync(a);
      await sync(b);
      await sync(a);
      expect(a.current!.tabs, reverse.tabs);
      expect(b.current!.mode, BottomMode.more);
      expect(a.current!.toJson(), b.current!.toJson());
      final one = NavigationLayout([MainTab.mine], BottomMode.more);
      final two = NavigationLayout([MainTab.calendar], BottomMode.more);
      a.save(one);
      b.save(two);
      await sync(a);
      await sync(b);
      expect(b.candidates, isNotEmpty);
      expect(b.current!.tabs, two.tabs);
      b.choose(b.current!);
      await sync(b);
      await sync(a);
      expect(a.current!.tabs, two.tabs);
      final n = files.writes;
      await sync(a);
      await sync(b);
      expect(files.writes, n);
    });
  }
  test('仅恢复本地不主动回声，撤权后旧实例不能写入', () async {
    final a = make('s3');
    final f = MemoryFiles();
    final s = NavigationExchange(a, a.book.lease);
    await s.sync(f);
    a.restoreLocal(more);
    await s.sync(f);
    expect(f.writes, 1);
    expect(a.current!.mode, BottomMode.more);
    expect(a.candidates, isNotEmpty);
    a.authorize(false);
    a.authorize(true);
    await expectLater(s.sync(f), throwsA(anything));
  });
  test('WebDAV 导航 PUT 超时后晚到，仍以新顺序为准', () async {
    final cloud = DavCloud();
    final config = dav.config();
    cloud.dirs.add(config.target.path);
    NavigationRepository endpoint() {
      final db = QhDatabase.inMemory();
      addTearDown(db.close);
      final repo = NavigationRepository(db)..initialize(base);
      final l = repo.book;
      l.complete(
        l.begin(
          'webdav',
          config.source,
          previous: l.lease,
          revision: l.revision,
        ),
      );
      repo.authorize(true);
      return repo;
    }

    Future<void> exchange(NavigationRepository repo) async {
      final client = WebDavWire(
        config,
        'fixture',
        client: cloud.connect(),
        ledger: repo.book,
      );
      try {
        client.setGuard(() => repo.book.guard(repo.book.lease));
        await NavigationExchange(
          repo,
          repo.book.lease,
        ).syncFiles(config, client);
      } finally {
        client.close();
      }
    }

    final a = endpoint(), b = endpoint();
    await exchange(a);
    await exchange(b);
    a.save(more);
    cloud.delay = true;
    await expectLater(exchange(a), throwsA(isA<Exception>()));
    expect(cloud.release, isNotNull);
    a.save(reverse);
    await exchange(a);
    cloud.release!();
    await exchange(b);
    expect(cloud.files.keys, hasLength(2));
    expect(
      cloud.files.keys.every(
        (k) => k.contains('/preferences/navigation/v1/devices/'),
      ),
      isTrue,
    );
    expect(b.current!.toJson(), reverse.toJson());
    expect(b.candidates, isEmpty);
  });
  test('超时 PUT 晚到不能覆盖更新，目录缺项停写', () async {
    final a = make('s3'), b = make('s3');
    final f = MemoryFiles();
    Future<void> sync(NavigationRepository r) async {
      await NavigationExchange(r, r.book.lease).sync(f);
    }

    await sync(a);
    await sync(b);
    a.save(more);
    f.hold = true;
    await expectLater(sync(a), throwsA(isA<SocketException>()));
    a.save(reverse);
    await sync(a);
    f.release!();
    await sync(b);
    expect(b.current!.toJson(), reverse.toJson());
    f.map.clear();
    await expectLater(sync(b), throwsA(anything));
  });
  test('旧位置不会抖动，未授权和主导航授权场景分开处理', () {
    final a = make('http');
    a.habits.setPreference('tabPosition', 1);
    expect(a.reconcile()!.tabs, base.tabs);
    expect(a.reconcile()!.tabs, base.tabs);
    expect(a.book.get(a.space, 'legacyCandidate'), '1');
    a.authorize(false);
    a.habits.setPreference('tabPosition', 3);
    expect(a.reconcile()!.tabs[3], MainTab.habits);
    expect(HabitExchange.enabled(a.habits, a.target, 'preferences'), false);
  });
}

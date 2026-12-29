// Opt-in two-device loopback integration. Build tools/webdav-test-server
// to a temporary path with Go first, then pass it as QH_DAV_TEST_SERVER.
// Trust only this process's test certificate, with no verification bypass.
import 'dart:convert';
import 'calendar_exchange_smoke.dart';
import 'package:qinghui_tasks/data/transfer/calendar_ports.dart';
import 'dart:io';
import 'desktop_roundtrip.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/io_client.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/data/sync/s3_wire.dart';
import 'package:qinghui_tasks/data/sync/webdav_config.dart';
import 'package:qinghui_tasks/data/sync/webdav_service.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';
import 'package:qinghui_tasks/domain/models/habit.dart';
import 'package:qinghui_tasks/data/sync/habit_exchange.dart';
import 'package:qinghui_tasks/data/repositories/habit_repository.dart';
import 'package:qinghui_tasks/platform/agent_credentials.dart';

void main() {
  test(
    'HTTPS DAV XML, Unicode folders, wrong password, two-way and recovery',
    () async {
      final server = await Process.start(
        Platform.environment['QH_DAV_TEST_SERVER']!,
        [],
      );
      addTearDown(() async {
        await server.stdin.close();
        expect(await server.exitCode, 0);
      });
      final init = jsonDecode(
        await utf8.decoder
            .bind(server.stdout)
            .transform(const LineSplitter())
            .first,
      );
      final url = init['url'] as String;
      expect(Uri.parse(url).host, '127.0.0.1');
      final trust = SecurityContext(withTrustedRoots: false)
        ..setTrustedCertificatesBytes(utf8.encode(init['certificate']));
      final dir = await Directory.systemTemp.createTemp('dav-loop-');
      addTearDown(() => dir.deleteSync(recursive: true));
      final cfg = WebDavConfig(
        address: url,
        username: 'fixture',
        directory: '清辉 + 100%/待办',
      );
      final stores = [
        MemoryAgentCredentialStore(),
        MemoryAgentCredentialStore(),
      ];
      final open = <int, QhDatabase>{};
      addTearDown(() {
        for (final db in open.values) {
          db.close();
        }
      });
      Future<WebDavService> device(int index) async {
        open[index]?.close();
        final db = open[index] = QhDatabase.open('${dir.path}/$index.sqlite');
        final service = WebDavService(
          TaskRepository(db),
          stores[index],
          connect: () => IOClient(HttpClient(context: trust)),
        );
        await service.load();
        return service;
      }

      var a = await device(0), b = await device(1);
      await expectLater(
        a.test(cfg, 'fixture', 'wrong'),
        throwsA(
          isA<S3Error>().having(
            (e) => e.message,
            'login',
            contains('用户名和应用密码'),
          ),
        ),
      );
      final gap = await a.test(cfg, 'fixture', 'test only');
      expect(gap, 0);
      expect(
        await a.createDirectory(
          cfg,
          'test only',
          gap!,
          reuseSaved: false,
          current: () => true,
        ),
        isTrue,
      );
      expect(await a.test(cfg, 'fixture', 'test only'), isNull);
      expect(a.config, isNull);
      expect(a.repo.ledger.lease.channel, isEmpty);
      final f = a.repo.saveProjectFolder(name: '安排');
      final p = a.repo.createProject(name: '行程', folderId: f.id);
      final t = a.repo.createTask(TaskDraft(title: '飞机', projectId: p.id));
      await a.saveAndSync(
        cfg,
        'fixture',
        'test only',
        confirm: (_) async => true,
      );
      await b.saveAndSync(
        cfg,
        'fixture',
        'test only',
        confirm: (_) async => true,
      );
      b = await device(1);
      expect(b.repo.listActive().single.projectId, p.id);
      b.repo.saveTask(b.repo.findById(t.id)!.copyWith(title: '火车'));
      await b.sync();
      a = await device(0);
      await a.sync();
      expect(a.repo.listActive().single.title, '火车');
      HabitExchange.authorize(a.repo.habits, cfg.source, 'core', true);
      HabitExchange.authorize(b.repo.habits, cfg.source, 'core', true);
      final habit = a.repo.habits.create(const HabitDraft(name: '拉伸'));
      await a.sync();
      await b.sync();
      b = await device(1);
      expect(b.repo.habits.find('habit', habit)?.value['name'], '拉伸');
      b.repo.habits.record(habit, b.repo.habits.today);
      await b.sync();
      await a.sync();
      expect(a.repo.habits.one(habit).day(DateTime.now()).done, isTrue);
      // A note replaced or cleared before first consent must never reach
      // another replica, even as a before-image in the operation journal.
      final day = a.repo.habits.today;
      a.repo.habits.note(habit, day, 'not-approved-body');
      a.repo.habits.note(habit, day, '');
      for (final device in [a, b]) {
        HabitExchange.authorize(
          device.repo.habits,
          cfg.source,
          'journal',
          true,
        );
      }
      await a.sync();
      await b.sync();
      final notes = b.repo.habits.db.select(
        "SELECT changes,request FROM habit_operations WHERE scope='journal'",
      );
      expect(notes, isNotEmpty);
      expect(
        notes.map((row) => '${row['changes']}${row['request']}').join(),
        isNot(contains('not-approved-body')),
      );
      expect(b.repo.habits.one(habit).notes[day]!.value['cleared'], isTrue);
      a.repo.habits.note(habit, day, 'approved');
      await a.sync();
      await b.sync();
      expect(b.repo.habits.one(habit).notes[day]!.value['text'], 'approved');
      a.repo.moveToTrash(t.id);
      await a.sync();
      await b.sync();
      expect(b.repo.listTrash().single.id, t.id);
      b.repo.restoreFromTrash(t.id);
      await b.sync();
      await a.sync();
      expect(a.repo.listActive().single.title, '火车');
      expect((await a.sync()).pushed, 0);
      expect(await a.devices(), hasLength(2));
      await desktopRoundTrip(
        a.repo,
        b.repo,
        () async {
          await a.sync();
        },
        () async {
          await b.sync();
        },
      );
      expect(a.conflicts, isEmpty);
      expect(b.conflicts, isEmpty);
      await a.withCalendarWire(
        (left) => b.withCalendarWire(
          (right) => checkCalendarExchange(
            open[0]!,
            open[1]!,
            FileCalendarPort(left, (_) {}),
            FileCalendarPort(right, (_) {}),
          ),
        ),
      );
    },
  );
}

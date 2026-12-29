// Two independent SQLite files and the real DAV adapter exercise the boundary.
// A successful local save may precede process exit or a lost publication reply.
// The fixture records actual bodies; item counts are not a transport metric.
import 'dart:convert';
import 'dart:io';
import 'package:qinghui_tasks/domain/services/matrix.dart';
import 'package:qinghui_tasks/data/repositories/navigation_repository.dart';
import 'package:qinghui_tasks/domain/models/main_navigation.dart';

import 'package:qinghui_tasks/data/repositories/nickname_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:qinghui_tasks/application/agent_controller.dart';
import 'package:qinghui_tasks/application/task_controller.dart';
import 'package:qinghui_tasks/app/app_preferences.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/data/sync/webdav_service.dart';
import 'package:qinghui_tasks/platform/agent_credentials.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/application/s3_controller.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';
import 'webdav_roundtrip_test.dart' show DavCloud, DavDevice;
import 'webdav_transport_test.dart' as dav;

void main() {
  test(
    'WebDAV unsafe delete disables cleanup but keeps incremental publishing',
    () async {
      final cloud = DavCloud()..obeyDelete = false;
      final db = QhDatabase.inMemory();
      addTearDown(db.close);
      final service = WebDavService(
        TaskRepository(db),
        MemoryAgentCredentialStore(),
        connect: cloud.connect,
      );
      final repo = service.repo;
      final c = dav.config();
      final id = repo.createTask(const TaskDraft(title: 'one')).id;
      await service.saveAndSync(
        c,
        c.username,
        'fixture',
        incremental: true,
        confirm: (_) async => true,
      );
      await expectLater(
        service.recoverReadOnly((_) async => true),
        throwsA(isA<Exception>()),
      );
      repo.allowHistoryText(service.config!.source, true);
      repo.saveTask(repo.findById(id)!.copyWith(title: 'two'));
      await service.sync();
      repo.cleanHistory(clearText: true);
      await service.sync();
      expect(service.maintenanceLimited, isTrue);
      cloud.requests.clear();
      repo.saveTask(repo.findById(id)!.copyWith(title: 'three'));
      expect((await service.sync()).pushed, 1);
      expect(cloud.requests.where((r) => r.method == 'DELETE'), isEmpty);
      expect(service.queued, isFalse);
    },
  );
  testWidgets(
    'real repository commit triggers DAV without advancing five seconds and resumes after background',
    (tester) async {
      final cloud = DavCloud();
      final db = QhDatabase.inMemory();
      final secure = MemoryAgentCredentialStore();
      final service = WebDavService(
        TaskRepository(db),
        secure,
        connect: cloud.connect,
      );
      final c = dav.config();
      await service.saveAndSync(
        c,
        c.username,
        'test',
        incremental: true,
        confirm: (_) async => true,
      );
      await service.setAutomatic(true);
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final navigation = NavigationRepository(db)
        ..initialize(NavigationLayout(MainTab.defaults, BottomMode.scroll));
      final providers = ProviderContainer(
        overrides: [
          navigationRepositoryProvider.overrideWithValue(navigation),
          sharedPreferencesProvider.overrideWithValue(prefs),
          qhDatabaseProvider.overrideWithValue(db),
          agentCredentialStoreProvider.overrideWithValue(secure),
          webDavServiceProvider.overrideWithValue(service),
        ],
      );
      addTearDown(() {
        providers.dispose();
        db.close();
      });
      final controller = providers.read(webDavControllerProvider.notifier);
      await controller.ready;
      await tester.pump(Duration.zero);
      await tester.pump(Duration.zero);
      cloud.requests.clear();
      service.repo.createTask(const TaskDraft(title: 'immediate'));
      await tester.pump(Duration.zero);
      await tester.pump(Duration.zero);
      expect(cloud.uploads, greaterThan(0));
      expect(service.queued, isFalse);
      cloud.requests.clear();
      final names = NicknameRepository(service.repo);
      final source = service.config!.source;
      names.grant(source, true);
      names.edit('立秋');
      await tester.pump(Duration.zero);
      await tester.pump(Duration.zero);
      expect(cloud.files.values.join(), contains('立秋'));
      expect(service.ledger.get(source, 'nick.pending'), isNull);
      cloud.requests.clear();
      navigation.authorize(true);
      providers
          .read(appPreferencesProvider.notifier)
          .saveNavigation(NavigationLayout(MainTab.defaults, BottomMode.more));
      await tester.pump(Duration.zero);
      await tester.pump(Duration.zero);
      expect(service.ledger.get(source, NavigationRepository.dirtyKey), isNull);
      expect(
        cloud.requests.any(
          (r) => r.method == 'PUT' && r.url.path.contains('/navigation/'),
        ),
        isTrue,
      );
      cloud.requests.clear();
      await service.compareMatrix(
        service.ledger.lease,
        (review) async => MatrixRules.empty,
      );
      service.repo.matrix.save(
        MatrixRules.empty.activate(MatrixRules.deadlineId),
        expected: 0,
      );
      await tester.pump(Duration.zero);
      await tester.pump(Duration.zero);
      expect(
        cloud.requests.any(
          (r) => r.method == 'PUT' && r.url.path.contains('/matrix-rules/'),
        ),
        isTrue,
      );
      cloud.requests.clear();
      controller.foreground(false);
      service.repo.createTask(const TaskDraft(title: 'resume'));
      await tester.pump(const Duration(minutes: 2));
      expect(cloud.uploads, 0);
      expect(service.queued, isTrue);
      controller.foreground(true);
      await tester.pump(Duration.zero);
      await tester.pump(Duration.zero);
      expect(cloud.uploads, greaterThan(0));
      expect(service.queued, isFalse);
      cloud.requests.clear();
      await tester.pump(const Duration(minutes: 2));
      expect(cloud.uploads, 0);
      expect(cloud.requests, isEmpty);
    },
  );
  testWidgets(
    'first saved change wakes sync without waiting after a recent round',
    (tester) async {
      var rounds = 0;
      final schedule = S3Schedule(() async {
        rounds++;
      }, clock: () => tester.binding.clock.now());
      schedule.immediate = true;
      schedule.last = tester.binding.clock.now();
      schedule.request(edit: true);
      await tester.pump(Duration.zero);
      expect(rounds, 1);
    },
  );
  test(
    'editing a title does not transmit unrelated task data after restart',
    () async {
      final dir = await Directory.systemTemp.createTemp('delta-test-');
      final cloud = DavCloud();
      final a = DavDevice('${dir.path}/a', cloud),
          b = DavDevice('${dir.path}/b', cloud);
      await a.open();
      await b.open();
      addTearDown(() {
        a.db.close();
        b.db.close();
        dir.deleteSync(recursive: true);
      });
      final c = dav.config();
      final t = a.repo.createTask(const TaskDraft(title: 'before'));
      a.repo.createTask(const TaskDraft(title: 'UNRELATED_BODY'));
      for (final d in [a, b]) {
        await d.service.saveAndSync(
          c,
          c.username,
          'fixture',
          incremental: true,
          confirm: (_) async => true,
        );
      }
      cloud.requests.clear();
      a.repo.saveTask(a.repo.findById(t.id)!.copyWith(title: 'after'));
      await a.restart();
      await a.service.sync();
      final puts = cloud.requests.where((r) => r.method == 'PUT').toList();
      expect(puts, isNotEmpty);
      final data = puts
          .where((r) => r.url.path.contains('/parts/'))
          .map((r) => utf8.decode(base64Decode(utf8.decode(r.bodyBytes))))
          .join();
      expect(data, contains('after'));
      expect(data, isNot(contains('UNRELATED_BODY')));
      cloud.requests.clear();
      await b.service.sync();
      await b.restart();
      expect(b.repo.findById(t.id)!.title, 'after');
      expect(cloud.uploads, 0);
      b.repo.saveTask(b.repo.findById(t.id)!.copyWith(title: 'confirmed'));
      cloud.lose = true;
      await expectLater(b.service.sync(), throwsA(anything));
      expect(b.service.pending, isTrue);
      await b.restart();
      await b.service.sync();
      await a.service.sync();
      expect(a.repo.findById(t.id)!.title, 'confirmed');
      expect(b.service.pending, isFalse);
    },
  );
}

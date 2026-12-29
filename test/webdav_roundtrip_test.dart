// The in-memory HTTP target understands WebDAV, not the business payload.
// Each device uses a separate SQLite file and credential store.
// A lost response may precede the remote write or follow it.
import 'dart:convert';
import 'package:qinghui_tasks/data/repositories/nickname_repository.dart';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/data/sync/s3_wire.dart';
import 'package:qinghui_tasks/domain/models/habit.dart';
import 'package:qinghui_tasks/data/sync/habit_exchange.dart';
import 'package:qinghui_tasks/data/repositories/habit_repository.dart';
import 'package:qinghui_tasks/data/sync/webdav_config.dart';
import 'package:qinghui_tasks/data/sync/webdav_service.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';
import 'package:qinghui_tasks/domain/models/organizer.dart';
import 'package:qinghui_tasks/domain/models/task.dart';
import 'package:qinghui_tasks/data/backup/backup_service.dart';
import 'package:qinghui_tasks/platform/agent_credentials.dart';
import '../tool/task_interaction_roundtrip.dart';
import 'webdav_transport_test.dart' as dav;

class DavCloud {
  final files = <String, String>{};
  final dirs = <String>{'/proxy/data/'};
  final requests = <http.Request>[];
  bool lose = false, delay = false, deny = false;
  bool obeyDelete = true;
  void Function()? release;
  int get uploads => requests.where((r) => r.method == 'PUT').length;
  http.Client connect() => MockClient((req) async {
    requests.add(req);
    final path = req.url.path;
    http.Response reply(int code, [String body = '']) => http.Response.bytes(
      utf8.encode(body),
      code,
      headers: {
        if (files.containsKey(path)) 'ETag': '"${s3Hash(files[path]!)}"',
      },
    );
    if (req.method == 'PROPFIND') {
      if (!dirs.contains(path)) return reply(404);
      final xml = StringBuffer(dav.entry(path, folder: true));
      if (req.headers['depth'] == '1') {
        for (final d in dirs.where(
          (d) =>
              d != path &&
              d.startsWith(path) &&
              !d.substring(path.length, d.length - 1).contains('/'),
        )) {
          xml.write(dav.entry(d, folder: true));
        }
        for (final f in files.keys.where(
          (f) => f.startsWith(path) && !f.substring(path.length).contains('/'),
        )) {
          xml.write(dav.entry(f, tag: '"${s3Hash(files[f]!)}"'));
        }
      }
      return reply(207, dav.listing(xml.toString()));
    }
    if (req.method == 'MKCOL') {
      dirs.add(path);
      return reply(201);
    }
    if (req.method == 'GET') {
      return files.containsKey(path) ? reply(200, files[path]!) : reply(404);
    }
    if (req.method == 'DELETE') {
      if (!files.containsKey(path)) return reply(404);
      if (obeyDelete &&
          req.headers['if-match'] != '"${s3Hash(files[path]!)}"') {
        return reply(412);
      }
      files.remove(path);
      return reply(204);
    }
    if (req.method == 'PUT') {
      if (deny) return reply(403);
      void apply() {
        files[path] = utf8.decode(req.bodyBytes);
      }

      if (delay) {
        release = apply;
        delay = false;
        throw const SocketException('write queued');
      }
      apply();
      if (lose) {
        lose = false;
        throw const SocketException('reply lost');
      }
      return reply(204);
    }
    return reply(405);
  });
}

class DavDevice {
  DavDevice(this.path, this.cloud);
  final String path;
  final DavCloud cloud;
  final store = MemoryAgentCredentialStore();
  late QhDatabase db;
  late WebDavService service;
  TaskRepository get repo => service.repo;
  Future<void> open() async {
    db = QhDatabase.open(path);
    service = WebDavService(TaskRepository(db), store, connect: cloud.connect);
    await service.load();
  }

  Future<void> restart() async {
    db.close();
    await open();
  }

  Future<void> confirm(WebDavConfig c) async {
    final result = await service.saveAndSync(
      c,
      c.username,
      'fake password',
      confirm: (_) async => true,
    );
    expect(result, isNotNull);
  }
}

void main() {
  final c = dav.config();
  late DavCloud cloud;
  late DavDevice a, b;
  test(
    'missing remote nickname requires explicit recovery without reviving late files',
    () async {
      await a.confirm(c);
      final names = NicknameRepository(a.repo), lease = a.repo.ledger.lease;
      names.grant(c.source, true);
      names.edit('第一次');
      await a.service.syncNickname(lease);
      final before = Map.of(cloud.files);
      names.edit('第二次');
      await a.service.syncNickname(lease);
      final delayed = Map.of(cloud.files);
      cloud.files.removeWhere(
        (key, _) => key.contains('/preferences/v1/profile/'),
      );
      final writes = cloud.uploads;
      await a.service.syncNickname(lease);
      expect(cloud.uploads, writes);
      final conflict = a.repo.ledger.get(c.source, 'nick.conflict')!;
      expect(jsonDecode(conflict)['missing'], true);
      names.choose(c.source, '第二次', conflict);
      await a.service.syncNickname(lease);
      cloud.files.addAll(before);
      cloud.files.addAll(delayed);
      await a.service.syncNickname(lease);
      expect(names.value, '第二次');
      expect(names.choices(c.source), isEmpty);
    },
  );
  test(
    'nickname-only edits reach DAV, conflict rather than overwrite, and clear after restart',
    () async {
      await a.confirm(c);
      await b.confirm(c);
      NicknameRepository names(DavDevice d) => NicknameRepository(d.repo);
      names(a).edit('小满');
      await a.service.sync();
      expect(cloud.files.values.join(), isNot(contains('小满')));
      for (final d in [a, b]) {
        names(d).grant(c.source, true);
        await d.service.sync();
      }
      await b.restart();
      expect(names(b).value, '小满');
      names(b).edit('小雪');
      await b.service.sync();
      names(a).edit('立春');
      await a.service.sync();
      expect(a.repo.ledger.get(c.source, 'nick.conflict'), isNotNull);
      expect(names(a).value, '立春');
      names(a).edit('惊蛰');
      expect(names(a).choices(c.source), isNot(contains('立春')));
      await a.service.syncNickname(a.repo.ledger.lease);
      expect(names(a).choices(c.source), containsAll(['惊蛰', '小雪']));
      final conflict = a.repo.ledger.get(c.source, 'nick.conflict')!;
      names(a).choose(c.source, '小雪', conflict);
      await a.service.sync();
      expect(names(a).value, '小雪');
      names(b).edit('');
      await b.service.sync();
      await b.restart();
      expect(names(b).value, '');
      await a.service.sync();
      expect(names(a).value, '');
    },
  );

  test(
    'revocation and a delayed profile PUT cannot resurrect an older nickname',
    () async {
      await a.confirm(c);
      await b.confirm(c);
      NicknameRepository names(DavDevice d) => NicknameRepository(d.repo);
      names(a).grant(c.source, true);
      names(a).edit('旧昵称');
      cloud.delay = true;
      await expectLater(
        a.service.syncNickname(a.repo.ledger.lease),
        throwsA(isA<S3Error>()),
      );
      expect(a.repo.ledger.get(c.source, 'nick.flight'), isNotNull);
      names(a).grant(c.source, false);
      names(a).edit('');
      await a.restart();
      final before = cloud.requests.length;
      await a.service.syncNickname(a.repo.ledger.lease);
      expect(cloud.requests.length, before);
      names(a).grant(c.source, true);
      await a.service.syncNickname(a.repo.ledger.lease);
      cloud.release!();
      names(b).grant(c.source, true);
      await b.service.syncNickname(b.repo.ledger.lease);
      expect(names(b).value, '');
    },
  );
  setUp(() async {
    final dir = await Directory.systemTemp.createTemp('qh-dav-');
    cloud = DavCloud();
    a = DavDevice('${dir.path}/a', cloud);
    b = DavDevice('${dir.path}/b', cloud);
    await a.open();
    await b.open();
    addTearDown(() {
      a.db.close();
      b.db.close();
      dir.deleteSync(recursive: true);
    });
  });
  test(
    'delta nickname DAV authorization stays local while name and task travel',
    () async {
      final task = a.repo.createTask(const TaskDraft(title: 'new'));
      for (final d in [a, b]) {
        await d.service.saveAndSync(
          c,
          c.username,
          'fixture',
          incremental: true,
          confirm: (_) async => true,
        );
      }
      final sa = a.service.config!.source, sb = b.service.config!.source;
      expect(sa, isNot(sb));
      expect(a.service.config!.deltaSpace, b.service.config!.deltaSpace);
      final names = NicknameRepository(a.repo);
      names.edit('芒种');
      names.grant(sa, true);
      await a.service.sync();
      await b.service.sync();
      expect(NicknameRepository(b.repo).value, isNull);
      NicknameRepository(b.repo).grant(sb, true);
      await b.service.syncNickname(b.repo.ledger.lease);
      expect(NicknameRepository(b.repo).value, '芒种');
      b.repo.saveTask(b.repo.findById(task.id)!.copyWith(title: 'received'));
      NicknameRepository(b.repo).edit('夏至');
      await b.service.sync();
      await a.restart();
      await a.service.sync();
      expect(NicknameRepository(a.repo).value, '夏至');
      expect(a.repo.findById(task.id)!.title, 'received');
    },
  );
  test(
    'delta directory creation requires the approved paths and current draft',
    () async {
      final original = {...cloud.dirs};
      Future<void> save(bool accept, bool current) async {
        await a.service.saveAndSync(
          c,
          c.username,
          'fixture',
          incremental: true,
          current: () => current,
          confirm: (preview) async {
            expect(preview.directoryGap, isNotNull);
            return accept;
          },
        );
      }

      await save(false, true);
      expect(cloud.dirs, original);
      await expectLater(save(true, false), throwsA(isA<S3Error>()));
      expect(a.service.config, isNull);
      expect(cloud.dirs, original);
      expect(cloud.uploads, 0);
      await save(true, true);
      expect(a.service.incremental, isTrue);
      expect(cloud.uploads, greaterThan(1));
    },
  );
  test('收集箱看板、标签及筛选 WebDAV 双向与个人备份', () async {
    await a.confirm(c);
    await b.confirm(c);
    await checkInteractionRoundTrip(
      a.repo,
      b.repo,
      () async {
        await a.service.sync();
      },
      () async {
        await b.service.sync();
      },
    );
  });
  test('C06 仅习惯差异也进入确认，取消零写，确认期间远端有新打卡则停止', () async {
    await a.confirm(c);
    await b.confirm(c);
    for (final d in [a, b]) {
      HabitExchange.authorize(d.repo.habits, c.source, 'core', true);
    }
    final id = a.repo.habits.create(
      const HabitDraft(name: '测试', kind: HabitKind.quantity),
    );
    await a.service.sync();
    final before = cloud.uploads;
    final result = await b.service.saveAndSync(
      c,
      c.username,
      'fake password',
      confirm: (p) async {
        expect(p.habitSummary, contains('待接收 1 组'));
        return false;
      },
    );
    expect(result, isNull);
    expect(cloud.uploads, before);
    expect(b.repo.habits.load(), isEmpty);
    await expectLater(
      b.service.saveAndSync(
        c,
        c.username,
        'fake password',
        confirm: (p) async {
          a.repo.habits.record(id, a.repo.habits.today);
          await a.service.sync();
          return true;
        },
      ),
      throwsA(isA<S3Error>()),
    );
    expect(b.repo.habits.load(), isEmpty);
    await b.service.sync();
    expect(b.repo.habits.one(id).day(DateTime.now()).amount, 1);
  });
  test(
    'all portable families survive two SQLite restarts, return edits and backup',
    () async {
      final folder = a.repo.saveProjectFolder(name: '差旅');
      final p = a.repo.createProject(name: '路线', folderId: folder.id);
      final category = a.repo.createCategory(name: '交通');
      final tag = a.repo.saveTag(projectId: p.id, name: '铁路');
      final filter = a.repo.saveSavedFilter(
        name: '行程',
        criteria: TaskFilterCriteria(categoryId: category.id),
      );
      for (final kind in TaskRepository.organizerKinds) {
        a.repo.saveOrganizerDocument(
          kind: kind,
          id: 'plan',
          data: {'title': '安排'},
        );
      }
      final t = a.repo.createTask(
        TaskDraft(
          title: '车票',
          projectId: p.id,
          categoryId: category.id,
          labels: [tag.name],
          dueDate: DateTime(2026, 12, 27),
          repeatKind: TaskRepeatKind.daily,
          reminders: const [TaskReminder(id: 'alert', minuteOfDay: 450)],
          checklistItems: const [TaskChecklistItem(id: 'seat', title: '选座')],
        ),
      );
      a.repo.setOccurrenceCompleted(t.id, '2026-12-27', true);
      await a.confirm(c);
      await b.confirm(c);
      await b.restart();
      final other = b.repo.findById(t.id)!;
      expect(other.completedOccurrences, contains('2026-12-27'));
      expect(other.checklistItems.single.title, '选座');
      expect(other.reminders.single.minuteOfDay, 450);
      expect(other.categoryId, category.id);
      expect(other.labels, [tag.name]);
      expect(b.repo.listSavedFilters().single.id, filter.id);
      for (final kind in TaskRepository.organizerKinds) {
        expect(b.repo.findOrganizerDocument(kind, 'plan')!.data['title'], '安排');
        b.repo.saveOrganizerDocument(
          kind: kind,
          id: 'plan',
          data: {'title': '新安排'},
        );
      }
      b.repo.setOccurrenceCompleted(t.id, '2026-12-27', false);
      b.repo.deleteSavedFilter(filter.id);
      b.repo.deleteTag(tag.id);
      b.repo.deleteProjectFolder(folder.id);
      await b.service.sync();
      await a.service.sync();
      await a.restart();
      expect(
        a.repo.listProjects().singleWhere((v) => v.id == p.id).folderId,
        isEmpty,
      );
      expect(a.repo.findById(t.id)!.completedOccurrences, isEmpty);
      expect(a.repo.findById(t.id)!.labels, isEmpty);
      expect(a.repo.listSavedFilters(), isEmpty);
      for (final kind in TaskRepository.organizerKinds) {
        expect(
          a.repo.findOrganizerDocument(kind, 'plan')!.data['title'],
          '新安排',
        );
      }
      final backup = BackupService(a.repo).exportJson();
      expect(backup, isNot(contains('fake password')));
      expect(backup, isNot(contains(c.source)));
      expect(BackupService(a.repo).decode(backup).tasks.single.id, t.id);
    },
  );
  test(
    'verified warm DAV round only lists once and invalidates on edits',
    () async {
      final t = a.repo.createTask(const TaskDraft(title: '列表无变化'));
      await a.confirm(c);
      await a.restart();
      cloud.requests.clear();
      await a.service.sync();
      expect(cloud.requests.map((r) => r.method), ['PROPFIND']);
      a.repo.saveTask(a.repo.findById(t.id)!.copyWith(title: '本机有变化'));
      await a.service.sync();
      expect(cloud.uploads, 1);
      await b.confirm(c);
      b.repo.saveTask(b.repo.findById(t.id)!.copyWith(title: '另一台修改'));
      await b.service.sync();
      await a.service.sync();
      expect(a.repo.findById(t.id)!.title, '另一台修改');
    },
  );
  for (final obey in [true, false]) {
    test(
      'device removal checks stale preconditions before touching the remote slot $obey',
      () async {
        a.repo.createTask(const TaskDraft(title: '证据'));
        await a.confirm(c);
        await b.confirm(c);
        await a.service.sync();
        final other = (await a.service.devices()).singleWhere((d) => !d.mine);
        final existing = {...cloud.files};
        cloud.obeyDelete = obey;
        if (obey) {
          await a.service.remove(other);
          expect(cloud.files.length, 1);
          expect((await a.service.devices()).single.mine, isTrue);
        } else {
          await expectLater(a.service.remove(other), throwsA(isA<S3Error>()));
          expect(cloud.files, existing);
        }
      },
    );
  }
  test('a 65th slot fails preflight without a single extra PUT', () async {
    await a.confirm(c);
    final original = jsonDecode(cloud.files.values.single);
    final prefix = cloud.files.keys.single
        .split('/')
        .takeWhile((p) => !p.endsWith('.json'))
        .join('/');
    for (var n = 1; n < 64; n++) {
      final writer = '00000000-0000-4000-8000-${n.toString().padLeft(12, "0")}';
      cloud.files['$prefix/$writer.json'] = jsonEncode({
        ...original,
        'writerId': writer,
      });
    }
    final before = cloud.uploads;
    await expectLater(b.confirm(c), throwsA(isA<S3Error>()));
    expect(cloud.uploads, before);
    expect(b.service.last, isNull);
    await a.service.sync();
    expect(cloud.uploads, before);
    const extra = 'f9e01eae-24e4-42aa-a7d2-3a6538bb7942';
    cloud.files['$prefix/$extra.json'] = jsonEncode({
      ...original,
      'writerId': extra,
    });
    await expectLater(a.service.sync(), throwsA(isA<S3Error>()));
    final old = {...cloud.files};
    expect(await a.service.recoverReadOnly((_) async => false), isFalse);
    expect(await a.service.recoverReadOnly((_) async => true), isTrue);
    expect(a.repo.ledger.phase, 'paused');
    expect(cloud.files, old);
    expect(cloud.uploads, before);
  });
  test(
    'final purge defeats concurrent active edit without reviving the old ID',
    () async {
      final task = a.repo.createTask(const TaskDraft(title: '原任务'));
      await a.confirm(c);
      await b.confirm(c);
      b.repo.saveTask(b.repo.findById(task.id)!.copyWith(title: '离线改期'));
      a.repo.moveToTrash(task.id);
      a.repo.purgeFromTrash(task.id);
      await a.service.sync();
      await b.service.sync();
      expect(b.repo.findById(task.id)!.purged, isTrue);
      final conflict = b.service.conflicts.single;
      expect(conflict.quarantined, isTrue);
      expect(conflict.others.any((e) => e.title == '离线改期'), isTrue);
      await expectLater(
        b.service.resolve(
          conflict,
          conflict.others.singleWhere((e) => !e.deleted),
        ),
        throwsA(isA<S3Error>()),
      );
      await b.restart();
      expect(b.repo.listActive(), isEmpty);
      final saved = b.service.conflicts.single;
      final candidate = saved.others.singleWhere((e) => !e.deleted);
      await b.service.saveAsCopy(saved, candidate);
      await b.service.sync();
      await a.service.sync();
      await a.restart();
      expect(a.repo.findById(task.id)!.purged, isTrue);
      expect(a.repo.listActive().single.title, '离线改期');
      expect(a.repo.listActive().single.id, isNot(task.id));
      await b.service.sync();
      await a.service.sync();
      expect(a.repo.listActive(), hasLength(1));
    },
  );
  test('undoable purge never leaves the device before local undo', () async {
    final task = a.repo.createTask(const TaskDraft(title: '可撤销'));
    await a.confirm(c);
    a.repo.moveToTrash(task.id);
    final undo = a.repo.purgeTasksFromTrash([task.id]);
    final count = cloud.uploads;
    await expectLater(a.service.sync(), throwsA(isA<S3Error>()));
    expect(cloud.uploads, count);
    a.repo.restorePurgedTasks(undo);
    await a.service.sync();
    await b.confirm(c);
    expect(b.repo.listTrash().single.id, task.id);
    expect(b.repo.listTrash().single.purged, isFalse);
  });
  test(
    'conflicting initial versions cannot be published by count-only approval',
    () async {
      final task = a.repo.createTask(const TaskDraft(title: '旧标题'));
      await a.confirm(c);
      b.repo.createTask(const TaskDraft(title: '独立编辑'), id: task.id);
      final before = cloud.uploads;
      await expectLater(
        b.service.saveAndSync(
          c,
          c.username,
          'test',
          confirm: (_) async => true,
        ),
        throwsA(isA<S3Error>()),
      );
      expect(b.repo.findById(task.id)!.title, '独立编辑');
      expect(cloud.uploads, before);
      expect(b.service.config, isNull);
    },
  );
  test(
    'read-only probe and cancellation cannot create folders or save a draft',
    () async {
      await a.service.test(c, c.username, 'fixture');
      expect(
        await a.service.saveAndSync(
          c,
          c.username,
          'fixture',
          confirm: (_) async => false,
        ),
        isNull,
      );
      expect(cloud.requests.every((r) => r.method == 'PROPFIND'), isTrue);
      expect(a.service.config, isNull);
      expect(cloud.dirs, hasLength(1));
    },
  );
  test(
    'two SQLite devices exchange, edit, delete and restore; unchanged rounds never PUT',
    () async {
      final folder = a.repo.saveProjectFolder(name: '行程');
      final project = a.repo.createProject(name: '购票', folderId: folder.id);
      final t = a.repo.createTask(
        TaskDraft(title: '出发', projectId: project.id),
      );
      await a.confirm(c);
      expect(cloud.files, hasLength(1));
      final raw = cloud.files.values.single;
      expect(jsonDecode(raw)['format'], 'qinghui.tasks.webdav.sync');
      expect(raw, isNot(contains('fake password')));
      await b.confirm(c);
      await b.restart();
      expect(b.repo.findProjectFolder(folder.id)!.name, '行程');
      final task = b.repo.findById(t.id)!;
      b.repo.saveTask(task.copyWith(title: '到达'));
      await b.service.sync();
      await a.restart();
      await a.service.sync();
      expect(a.repo.findById(t.id)!.title, '到达');
      a.repo.moveToTrash(t.id);
      await a.service.sync();
      await b.service.sync();
      expect(b.repo.listTrash().single.id, t.id);
      b.repo.restoreFromTrash(t.id);
      await b.service.sync();
      await a.service.sync();
      expect(a.repo.listActive().single.title, '到达');
      final count = cloud.uploads;
      await a.service.sync();
      await b.service.sync();
      expect(cloud.uploads, count);
      expect(cloud.files, hasLength(2));
    },
  );
  test(
    'unknown PUT survives restart and is reconciled before a second write',
    () async {
      final t = a.repo.createTask(const TaskDraft(title: '原稿'));
      await a.confirm(c);
      a.repo.saveTask(a.repo.findById(t.id)!.copyWith(title: '网盘已接收'));
      cloud.lose = true;
      await expectLater(a.service.sync(), throwsA(isA<S3Error>()));
      final count = cloud.uploads;
      await a.restart();
      await a.service.sync();
      expect(cloud.uploads, count);
      expect(a.repo.ledger.hasUpload, isFalse);
    },
  );
  test(
    'late acceptance cannot overwrite the successor on a different key',
    () async {
      final t = a.repo.createTask(const TaskDraft(title: '原稿'));
      await a.confirm(c);
      void change(String title) =>
          a.repo.saveTask(a.repo.findById(t.id)!.copyWith(title: title));
      change('迟到的旧请求');
      cloud.delay = true;
      await expectLater(a.service.sync(), throwsA(isA<S3Error>()));
      await a.restart();
      change('最新标题');
      final count = cloud.uploads;
      await expectLater(a.service.sync(), throwsA(isA<S3Error>()));
      expect(cloud.uploads, count);
      await a.confirm(c);
      cloud.release!();
      expect(cloud.files, hasLength(2));
      await b.confirm(c);
      expect(b.repo.listActive().single.title, '最新标题');
      expect(b.service.conflicts, isEmpty);
    },
  );
}

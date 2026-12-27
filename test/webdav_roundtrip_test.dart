// The in-memory HTTP target understands WebDAV, not the business payload.
// Each device uses a separate SQLite file and credential store.
// A lost response may precede the remote write or follow it.
import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/data/sync/s3_wire.dart';
import 'package:qinghui_tasks/data/sync/webdav_config.dart';
import 'package:qinghui_tasks/data/sync/webdav_service.dart';
import 'package:qinghui_tasks/data/sync/webdav_wire.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';
import 'package:qinghui_tasks/platform/agent_credentials.dart';
import 'webdav_transport_test.dart' as dav;

class DavCloud {
  final files = <String, String>{};
  final dirs = <String>{'/proxy/data/'};
  final requests = <http.Request>[];
  bool lose = false, delay = false, deny = false;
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
    if (req.method == 'GET')
      return files.containsKey(path) ? reply(200, files[path]!) : reply(404);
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

// Synthetic native rows only. No production databases or account state.
// The fixture exercises both released column layouts, the real importer,
// and the on-disk startup path, including failures before publication.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:qinghui_tasks/data/backup/legacy_upgrade.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';

import 'package:qinghui_tasks/data/sync/s3_service.dart';
import 'package:qinghui_tasks/platform/agent_credentials.dart';
import 's3_sync_test.dart' as s3;
import 'webdav_roundtrip_test.dart' as dav;
import 'webdav_transport_test.dart' as wire;

void main() {
  late Directory dir;
  late File source, target;
  late LegacyUpgrade upgrade;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('qh-upgrade-');
    addTearDown(() => dir.deleteSync(recursive: true));
    source = File('${dir.path}/native/qinghui_tasks.db')..parent.createSync();
    target = File('${dir.path}/files/qinghui_tasks.sqlite')
      ..parent.createSync();
    upgrade = LegacyUpgrade(
      sources: [source.path],
      destination: target.path,
      vault: '${dir.path}/private',
    );
  });
  test('新安装不创建替代库', () async {
    expect(await upgrade.run(), LegacyResult.absent);
    expect(target.existsSync(), isFalse);
  });
  for (final harmony in [false, true]) {
    test('同应用升级、独立备份、重启不重放 harmony=$harmony', () async {
      _seed(source, harmony: harmony);
      final bytes = source.readAsBytesSync();
      expect(await upgrade.run(), LegacyResult.migrated);
      expect(source.readAsBytesSync(), bytes);
      final backup = sqlite3.open(
        upgrade.snapshot.path,
        mode: OpenMode.readOnly,
      );
      expect(
        backup.select('select count(*) from tasks').single.values.first,
        4,
      );
      backup.dispose();
      final db = QhDatabase.open(target.path);
      final repo = TaskRepository(db);
      expect(repo.listAllForBackup(), hasLength(4));
      final parent = repo.findById('a')!;
      expect(parent.labels, ['tag1']);
      expect(parent.reminders.single.minuteOfDay, 540);
      expect(parent.dueTimeMinutes, 555);
      expect(parent.note, '原文');
      expect(parent.pinned, isTrue);
      expect(parent.checklistItems.single.completed, isTrue);
      expect(
        repo.findById('b')!.checklistItems.single.id,
        isNot(parent.checklistItems.single.id),
      );
      expect(repo.findById('b')!.parentId, 'a');
      expect(repo.findById('b')!.completed, isTrue);
      expect(repo.findById('c')!.deleted, isTrue);
      expect(repo.findById('d')!.completedOccurrences, contains('2026-12-30'));
      expect(repo.listTags().single.name, '旧标签');
      expect(repo.listProjectFolders().single.name, '文件夹');
      expect(repo.listSavedFilters().single.name, '筛选');
      expect(
        repo.listOrganizerDocuments('boardColumns').single.data['columns'],
        isNotEmpty,
      );
      expect(
        db.raw.select('SELECT channel FROM sync_authority').single['channel'],
        '',
      );
      expect(db.raw.select('SELECT * FROM sync_outbox'), hasLength(3));
      db.raw.execute("UPDATE tasks SET title='已经编辑' WHERE id='a'");
      db.close();
      expect(await upgrade.run(), LegacyResult.completed);
      final again = QhDatabase.open(target.path);
      expect(TaskRepository(again).findById('a')!.title, '已经编辑');
      expect(again.raw.select('select * from sync_outbox'), hasLength(3));
      again.close();
    });
  }
  for (final mode in ['S3', 'WebDAV', 'HTTP payload']) {
    test('迁移完成后显式连接 $mode，另一端子步骤互不覆盖', () async {
      _seed(source);
      await upgrade.run();
      final a = QhDatabase.open(target.path), b = QhDatabase.inMemory();
      addTearDown(a.close);
      addTearDown(b.close);
      final first = TaskRepository(a), second = TaskRepository(b);
      final original = first.findById('a')!;
      final changed = first.findById('b')!;
      if (mode == 'S3') {
        final bucket = s3.Bucket();
        Future<S3Service> connect(TaskRepository repo) async {
          final svc = S3Service(
            repo,
            MemoryAgentCredentialStore(),
            factory: (_, _, _) => bucket,
          );
          await svc.save(s3.config, 'fixture', 'fixture');
          await svc.sync();
          return svc;
        }

        final left = await connect(first), right = await connect(second);
        second.saveTask(second.findById('a')!.copyWith(title: '另一端修改'));
        await right.sync();
        await left.sync();
      } else if (mode == 'WebDAV') {
        final cloud = dav.DavCloud();
        final left = dav.DavDevice(target.path, cloud),
            right = dav.DavDevice('${dir.path}/other.sqlite', cloud);
        await left.open();
        await right.open();
        addTearDown(left.db.close);
        addTearDown(right.db.close);
        await left.confirm(wire.config());
        await right.confirm(wire.config());
        _checkPeer(
          right.repo,
          original.checklistItems.single.id,
          changed.checklistItems.single.id,
        );
        right.repo.saveTask(right.repo.findById('a')!.copyWith(title: '另一端修改'));
        await right.service.sync();
        await left.service.sync();
      } else {
        // Exercise the two client codecs, without starting an HTTP service.
        second.ensureProjectMetadata(id: 'pr', name: '旧清单');
        final outbound = first.pendingMutations();
        second.applyRemotePage([
          for (final m in outbound)
            {
              'entityType': 'task',
              'entityId': m['entity_id'],
              'entityVersion': 1,
              'entity': {
                ...jsonDecode(m['payload'] as String) as Map<String, dynamic>,
                'version': 1,
                'updatedAt': '2026-12-30T00:00:00Z',
              },
            },
        ], 1);
      }
      if (mode != 'WebDAV') {
        _checkPeer(
          second,
          original.checklistItems.single.id,
          changed.checklistItems.single.id,
        );
      }
      if (mode != 'HTTP payload') expect(first.findById('a')!.title, '另一端修改');
    });
  }
  void edit(String sql) {
    final raw = sqlite3.open(source.path);
    try {
      raw.execute(sql);
    } finally {
      raw.dispose();
    }
  }

  test('旧版多个提醒按分钟核对，已停用的重复不应再次展开', () async {
    _seed(source);
    edit(
      '''UPDATE tasks SET reminder_times_json='["19:00","08:30"]',
      repeat_json='{"enabled":false,"type":"daily","interval":1}' WHERE id='a' ''',
    );
    expect(await upgrade.run(), LegacyResult.migrated);
    final db = QhDatabase.open(target.path);
    addTearDown(db.close);
    final task = TaskRepository(db).findById('a')!;
    expect(task.reminders.map((r) => r.minuteOfDay), [510, 1140]);
    expect(task.repeats, isFalse);
  });
  test('被删除的父项保留在回收站，子项仍可单独编辑，未遗失旧关系副本', () async {
    _seed(source);
    edit("UPDATE tasks SET deleted=1,deleted_at=1796860800000 WHERE id='a'");
    expect(await upgrade.run(), LegacyResult.migrated);
    final db = QhDatabase.open(target.path);
    addTearDown(db.close);
    final repo = TaskRepository(db);
    expect(repo.findById('a')!.deleted, isTrue);
    final child = repo.findById('b')!;
    expect(child.parentId, isNull);
    repo.saveTask(child.copyWith(title: '单独编辑'));
    final copy = sqlite3.open(upgrade.snapshot.path, mode: OpenMode.readOnly);
    addTearDown(copy.dispose);
    expect(
      copy
          .select("SELECT parent_id FROM tasks WHERE id='b'")
          .single['parent_id'],
      'a',
    );
  });
  test('缺少删除时间与有效更新时间不能把旧回收站记录变成待办', () async {
    _seed(source);
    edit("UPDATE tasks SET deleted_at=NULL,updated_at=0 WHERE id='c'");
    await expectLater(upgrade.run(), throwsA(anything));
    expect(target.existsSync(), isFalse);
  });
  test('临时库的默认收集箱不得覆盖旧版自定义属性', () async {
    _seed(source);
    edit(
      "INSERT INTO metadata_projects VALUES('inbox','个人收集箱','',0,2,'#abcdef',10)",
    );
    expect(await upgrade.run(), LegacyResult.migrated);
    final db = QhDatabase.open(target.path);
    addTearDown(db.close);
    final inbox = TaskRepository(
      db,
    ).listProjects().singleWhere((p) => p.id == 'inbox');
    expect([inbox.name, inbox.color, inbox.sortOrder], ['个人收集箱', '#abcdef', 2]);
  });
  test('旧库独占时限时返回，释放后可以再试', () async {
    _seed(source);
    final writer = sqlite3.open(source.path);
    writer.execute('BEGIN EXCLUSIVE');
    try {
      final attempt = upgrade.run();
      await expectLater(
        attempt.timeout(const Duration(seconds: 3)),
        throwsA(isA<SqliteException>()),
      );
      expect(target.existsSync(), isFalse);
    } finally {
      writer.dispose();
    }
    expect(await upgrade.run(), LegacyResult.migrated);
  });
  test('原生展示层覆盖旧清单与标签，补回仅存在于组织表的清单', () async {
    _seed(source);
    edit('''INSERT INTO organizer VALUES
      ('tag','tag1','{"name":"新标签","color":"#abcdef","projectId":"pr"}',5,0,''),
      ('project','pr','{"name":"新的清单","archived":true,"color":"#654321"}',5,0,''),
      ('project','new','{"name":"仅组织表"}',6,0,'');''');
    expect(await upgrade.run(), LegacyResult.migrated);
    final db = QhDatabase.open(target.path);
    addTearDown(db.close);
    final repo = TaskRepository(db);
    final tag = repo.listTags().single;
    expect([tag.name, tag.color], ['新标签', '#abcdef']);
    final pr = repo
        .listProjects(includeArchived: true)
        .singleWhere((p) => p.id == 'pr');
    expect(
      [pr.name, pr.archived, pr.color, pr.folderId],
      ['新的清单', true, '#654321', 'fo'],
    );
    expect(repo.listProjects().any((p) => p.name == '仅组织表'), isTrue);
  });
  test('旧版标签删除再同名新建时不复活或错绑，隐藏旧标签不重新显示', () async {
    _seed(source);
    edit(
      '''INSERT INTO metadata_project_tags VALUES('tag2','旧标签','pr','#aaaaaa');
      INSERT INTO metadata_project_tags VALUES('hidden','隐藏','pr','#ffffff');
      INSERT INTO organizer VALUES('tag','tag1','{"projectId":"pr","deleted":true,"name":"旧标签"}',10,0,''),
      ('tag','hidden','{"projectId":"pr","name":"隐藏"}',10,1,'');
      UPDATE tasks SET tag_ids_json='["tag2"]';''',
    );
    expect(await upgrade.run(), LegacyResult.migrated);
    final db = QhDatabase.open(target.path);
    addTearDown(db.close);
    final repo = TaskRepository(db);
    expect(repo.listTags().single.id, 'tag2');
    expect(
      repo
          .listTags(includeDeleted: true)
          .singleWhere((t) => t.id == 'tag1')
          .deleted,
      isTrue,
    );
    expect(repo.findById('a')!.labels, ['tag2']);
  });
  for (final harmony in [false, true]) {
    test('原生对象型提醒、标签、重复例外、步骤状态和看板列 harmony=$harmony', () async {
      _seed(source, harmony: harmony);
      final reminders = harmony ? 'reminders_json' : 'reminder_times_json';
      final steps = harmony ? 'checklist_json' : 'checklist_items_json';
      edit(
        '''UPDATE tasks SET $reminders='[{"time":"08:10"}]',tag_ids_json='[{"id":"tag1"}]',
        $steps='[{"id":"s","text":"核对","status":"done"}]',
        kanban_status='${harmony ? 'pr__' : ''}col',
        repeat_json='{"enabled":true,"type":"daily","instances":{"2026-12-30":{"reminderTimes":[{"time":"10:25"}]}}}' WHERE id='a';''',
      );
      expect(await upgrade.run(), LegacyResult.migrated);
      final db = QhDatabase.open(target.path);
      addTearDown(db.close);
      final task = TaskRepository(db).findById('a')!;
      expect(task.labels, ['tag1']);
      expect(task.checklistItems.single.completed, isTrue);
      expect(task.kanbanColumnId, 'col');
      expect(task.reminders.single.minuteOfDay, 490);
      expect(task.repeatConfig['instances']['2026-12-30']['reminderTimes'], [
        '10:25',
      ]);
    });
  }
  test('目录缺失的清单归到根目录，保留归档、排序和颜色', () async {
    _seed(source);
    edit("UPDATE metadata_projects SET folder_id='missing',archived=1");
    expect(await upgrade.run(), LegacyResult.migrated);
    final db = QhDatabase.open(target.path);
    addTearDown(db.close);
    final project = TaskRepository(
      db,
    ).listProjects(includeArchived: true).singleWhere((p) => p.id == 'pr');
    expect(
      [project.folderId, project.sortOrder, project.archived, project.color],
      ['', 1, true, '#123456'],
    );
  });
  test('原生分类排序、图标、颜色与文件夹折叠状态重开一致', () async {
    _seed(source);
    edit(
      '''ALTER TABLE metadata_categories ADD COLUMN sort_index INTEGER DEFAULT 0;
      UPDATE metadata_categories SET icon='云', sort_index=9;
      UPDATE metadata_project_folders SET collapsed=1,icon='树',sort=6;''',
    );
    expect(await upgrade.run(), LegacyResult.migrated);
    final db = QhDatabase.open(target.path);
    addTearDown(db.close);
    final repo = TaskRepository(db);
    final life = repo.listCategories().singleWhere((e) => e.id == 'life');
    expect([life.sortOrder, life.icon, life.color], [9, '云', '#345678']);
    final folder = repo.listProjectFolders().single;
    expect([folder.collapsed, folder.icon, folder.sortOrder], [true, '树', 6]);
  });
  test('仅 WAL 中的已提交修改进入副本', () async {
    _seed(source);
    final handle = sqlite3.open(source.path);
    addTearDown(handle.dispose);
    handle.execute('PRAGMA journal_mode=WAL');
    handle.execute("UPDATE tasks SET title='WAL' WHERE id='a'");
    expect(await upgrade.run(), LegacyResult.migrated);
    final db = QhDatabase.open(target.path);
    expect(TaskRepository(db).findById('a')!.title, 'WAL');
    db.close();
  });
  test('已有 Flutter 数据始终保留，另存旧数据不带冲突内容', () async {
    _seed(source);
    QhDatabase.open(target.path).close();
    final bytes = target.readAsBytesSync();
    expect(await upgrade.run(), LegacyResult.existing);
    expect(target.readAsBytesSync(), bytes);
    final exported = upgrade.exportSnapshot();
    expect(exported, isNot(contains('私人标识')));
    expect(jsonDecode(exported)['tasks'], hasLength(4));
    upgrade.keepExisting();
    expect(await upgrade.run(), LegacyResult.completed);
    expect(target.readAsBytesSync(), bytes);
  });
  test('失败回滚不留半库，修复后再试', () async {
    _seed(source);
    final raw = sqlite3.open(source.path);
    raw.execute("UPDATE tasks SET parent_id='missing' WHERE id='b'");
    raw.dispose();
    await expectLater(upgrade.run(), throwsA(anything));
    expect(target.existsSync(), isFalse);
    expect(upgrade.snapshot.existsSync(), isTrue);
    final fixed = sqlite3.open(source.path);
    fixed.execute("UPDATE tasks SET parent_id='a' WHERE id='b'");
    fixed.dispose();
    expect(await upgrade.run(), LegacyResult.migrated);
  });
  test('未支持的旧版本、损坏字段或源冲突不得以空库启动', () async {
    _seed(source);
    for (final sql in [
      'PRAGMA user_version=99',
      "PRAGMA user_version=21; UPDATE tasks SET tag_ids_json='bad' WHERE id='a'",
      "UPDATE tasks SET tag_ids_json='[]',conflict_remote_json='{}' WHERE id='a'",
    ]) {
      final raw = sqlite3.open(source.path);
      raw.execute(sql);
      raw.dispose();
      await expectLater(upgrade.run(), throwsA(anything));
      expect(target.existsSync(), isFalse);
    }
  });
}

void _seed(File file, {bool harmony = false}) {
  final db = sqlite3.open(file.path);
  final prefix = harmony ? '' : 'metadata_';
  final day = harmony ? 'schedule' : 'due';
  final tag = harmony ? 'id' : 'tag_id';
  final checklist = harmony ? 'checklist_json' : 'checklist_items_json';
  final reminders = harmony ? 'reminders_json' : 'reminder_times_json';
  final filters = harmony ? 'task_filters' : 'metadata_saved_filters';
  final created = harmony ? '1796860800000' : "'2026-12-10T00:00:00Z'";
  db.execute("""
 PRAGMA user_version=${harmony ? 15 : 21};
 CREATE TABLE ${prefix}projects(id TEXT,name TEXT,folder_id TEXT,archived INTEGER,sort INTEGER,color TEXT,${harmony ? 'updated_at' : 'modified_at'} INTEGER);
 INSERT INTO ${prefix}projects VALUES('pr','旧清单','fo',0,1,'#123456',10);
 CREATE TABLE ${prefix}categories(id TEXT,name TEXT,icon TEXT,color TEXT,updated_at INTEGER,deleted_at INTEGER);
 INSERT INTO ${prefix}categories VALUES('life','生活','','#345678',1,0);
 CREATE TABLE ${prefix}project_folders(id TEXT,name TEXT,sort INTEGER,parent_id TEXT,collapsed INTEGER,icon TEXT);
 INSERT INTO ${prefix}project_folders VALUES('fo','文件夹',1,'',0,'');
 CREATE TABLE ${harmony ? 'tags' : 'metadata_project_tags'}($tag TEXT,name TEXT,project_id TEXT,color TEXT);
 INSERT INTO ${harmony ? 'tags' : 'metadata_project_tags'} VALUES('tag1','旧标签','pr','#123456');
 CREATE TABLE $filters(id TEXT,name TEXT,criteria_json TEXT,version INTEGER,updated_at INTEGER,deleted INTEGER);
 INSERT INTO $filters VALUES('filter','筛选','{"projectId":"pr","dateScope":"Next7Days"}',1,1,0);
 CREATE TABLE tasks(id TEXT PRIMARY KEY,title TEXT,note TEXT DEFAULT '原文',project_id TEXT DEFAULT 'pr',category_id TEXT DEFAULT 'life',
 parent_id TEXT,completed INTEGER DEFAULT 0,completed_at INTEGER,pinned INTEGER DEFAULT 1,
 ${day}_date TEXT DEFAULT '2026-12-30',${day}_time TEXT DEFAULT '09:15',
 end_date TEXT DEFAULT '',end_time TEXT DEFAULT '',deadline_date TEXT DEFAULT '',
 timezone TEXT DEFAULT 'Asia/Shanghai',all_day INTEGER DEFAULT 0,priority TEXT DEFAULT 'high',
 url TEXT DEFAULT '',kanban_status TEXT DEFAULT 'col',sort_order INTEGER DEFAULT 0,
 created_at DEFAULT $created,updated_at INTEGER DEFAULT 1796860800000,
 deleted INTEGER DEFAULT 0,deleted_at INTEGER,purged_at INTEGER,
 tag_ids_json TEXT DEFAULT '["tag1"]',$checklist TEXT DEFAULT '[{"id":"same","title":"读书","completed":true}]',
 $reminders TEXT DEFAULT '["09:00"]',repeat_json TEXT DEFAULT '',
 ${harmony ? "conflict_json TEXT DEFAULT '',restore_json TEXT DEFAULT ''" : "conflict_remote_json TEXT DEFAULT '',http_conflict_remote_json TEXT DEFAULT '',conflict_remote_deleted INTEGER DEFAULT 0,http_conflict_remote_deleted INTEGER DEFAULT 0,restore_pending INTEGER DEFAULT 0"},
 remote_json TEXT DEFAULT '私人标识');
 INSERT INTO tasks(id,title) VALUES('a','父');
 INSERT INTO tasks(id,title,parent_id,completed,completed_at) VALUES('b','子','a',1,1796860800000);
 INSERT INTO tasks(id,title,deleted,deleted_at) VALUES('c','删除',1,1796860800000);
 INSERT INTO tasks(id,title,repeat_json) VALUES('d','重复','{"type":"daily","enabled":true,"interval":1,"instances":{"2026-12-30":{"completed":true}}}');
 """);
  if (harmony) {
    db.execute(
      """CREATE TABLE organizer_entities(kind TEXT,id TEXT,data_json TEXT,modified_at INTEGER,remote_json TEXT);
 INSERT INTO organizer_entities VALUES('boardColumns','pr','{"columns":[{"id":"col","name":"自定义"}]}',2,'');""",
    );
  } else {
    db.execute(
      """CREATE TABLE metadata_kanban_statuses(project_id TEXT,id TEXT,name TEXT,color TEXT,icon TEXT,is_fixed INTEGER,sort INTEGER);
 INSERT INTO metadata_kanban_statuses VALUES('pr','col','自定义','#123456','',0,1);
 CREATE TABLE organizer(kind TEXT,id TEXT,data TEXT,edited_at INTEGER,hidden INTEGER,conflict TEXT);""",
    );
  }
  db.dispose();
}

void _checkPeer(TaskRepository repo, String left, String right) {
  expect(repo.findById('a')!.checklistItems.single.id, left);
  expect(repo.findById('b')!.checklistItems.single.id, right);
  expect(repo.findById('b')!.parentId, 'a');
  expect(repo.findById('d')!.completedOccurrences, contains('2026-12-30'));
}

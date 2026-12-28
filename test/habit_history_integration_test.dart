// Both earlier v2 backups remain valid independently. A combined backup
// must not lose journal consent, text recovery or tag identity on restore.
// Validate the same SQLite transaction and menu as the product entry points.
import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/data/backup/backup_service.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/habit_repository.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/design/material.dart';
import 'package:qinghui_tasks/domain/models/habit.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';
import 'habit_flow_test.dart' show pumpHabits;

void main() {
  test('历史和习惯独立的 v2 备份都能读取，组合备份恢复原文和日志各自的授权', () {
    final db = QhDatabase.inMemory();
    addTearDown(db.close);
    final repo = TaskRepository(db), service = BackupService(repo);
    final t = repo.createTask(const TaskDraft(title: '文章', note: '历史原文样例'));
    repo.saveTask(t.copyWith(note: '新稿'));
    final historyOnly = service.exportJson(
      includeHistory: true,
      includeHistoryText: true,
    );
    expect(jsonDecode(historyOnly)['version'], 2);
    expect(service.decode(historyOnly).history!.events, isNotEmpty);
    final id = repo.habits.create(const HabitDraft(name: '散步'));
    final day = repo.habits.today;
    repo.habits.record(id, day);
    repo.habits.note(id, day, '习惯日志样例');
    final habitsOnly = service.exportJson();
    expect(jsonDecode(habitsOnly)['version'], 2);
    expect(service.decode(habitsOnly).history, isNull);
    expect(service.decode(habitsOnly).habits.count, 1);
    for (final historyText in [false, true]) {
      for (final journal in [false, true]) {
        final json = service.exportJson(
          includeHistory: true,
          includeHistoryText: historyText,
          includeHabitNotes: journal,
        );
        expect(jsonDecode(json)['version'], 3);
        expect(json.contains('习惯日志样例'), journal);
        final target = QhDatabase.inMemory();
        addTearDown(target.close);
        final dest = TaskRepository(target), imports = BackupService(dest);
        final result = imports.importJson(json);
        expect(result.importedHabits, 1);
        expect(result.imported, 1);
        expect(dest.habits.one(id).day(DateTime.now()).done, isTrue);
        expect(
          dest.habits.one(id).notes[day]?.value['text'],
          journal ? '习惯日志样例' : null,
        );
        expect(target.raw.select('SELECT * FROM habit_note_grants'), isEmpty);
        final edits = dest.activities(
          taskId: t.id,
          kinds: {'note'},
          includeText: true,
        );
        expect(edits.single.before, historyText ? '历史原文样例' : isNull);
        expect(dest.findById(t.id)!.note, '新稿');
        expect(imports.importJson(json).importedHabits, 0);
        expect(dest.activities(taskId: t.id, kinds: {'note'}), hasLength(1));
        for (final key in ['habitData', 'history']) {
          final broken = jsonDecode(json) as Map<String, dynamic>..remove(key);
          expect(
            () => imports.importJson(jsonEncode(broken)),
            throwsA(isA<BackupException>()),
          );
        }
      }
    }
  });
  test('v17 习惯与 v20 任务动态均能无损升级，重启保留目标、历史和待发记录', () {
    final dir = Directory.systemTemp.createTempSync('habit-activity-merge-');
    addTearDown(() => dir.deleteSync(recursive: true));
    for (final v in [17, 20]) {
      final file = '${dir.path}/$v.sqlite';
      final old = QhDatabase.open(file);
      final repo = TaskRepository(old);
      final task = repo.createTask(const TaskDraft(title: '保留任务', note: '旧稿'));
      repo.saveTask(task.copyWith(note: '新稿'));
      final habit = repo.habits.create(const HabitDraft(name: '运动'));
      repo.habits.record(habit, repo.habits.today);
      final lease = repo.ledger.begin(
        'webdav',
        'prior',
        previous: repo.ledger.lease,
        revision: repo.ledger.revision,
      );
      repo.ledger.complete(lease);
      repo.ledger.put('prior', 'upload', 'uncertain');
      old.raw.execute('PRAGMA foreign_keys=OFF');
      final names = old.raw.select(
        "SELECT name FROM sqlite_master WHERE type='table'",
      );
      for (final r in names) {
        final name = r['name'] as String;
        if (v == 17
            ? name.startsWith('history_') || name.startsWith('task_history_')
            : name.startsWith('habit_') || name == 'habits') {
          old.raw.execute('DROP TABLE "$name"');
        }
      }
      old.raw.execute('PRAGMA user_version=$v');
      old.close();
      for (int round = 0; round < 2; round++) {
        final current = QhDatabase.open(file);
        final store = TaskRepository(current);
        expect(current.userVersion, greaterThan(20));
        expect(store.ledger.lease, lease);
        expect(store.ledger.get('prior', 'upload'), 'uncertain');
        expect(store.findById(task.id)!.note, '新稿');
        if (v == 17) {
          expect(store.habits.one(habit).day(DateTime.now()).done, isTrue);
          expect(store.habits.revision, greaterThan(0));
          expect(store.activities(), isEmpty);
        } else {
          expect(store.habits.load(), isEmpty);
          expect(
            store
                .activities(taskId: task.id, kinds: {'note'}, includeText: true)
                .single
                .before,
            '旧稿',
          );
        }
        expect(current.raw.select('PRAGMA foreign_key_check'), isEmpty);
        expect(
          current.raw.select('PRAGMA integrity_check').single.values.single,
          'ok',
        );
        current.close();
      }
    }
  });
  testWidgets('今天的更多菜单保留回顾和习惯开关，切换后任务列表仍可操作', (tester) async {
    final db = QhDatabase.inMemory();
    addTearDown(db.close);
    final r = HabitRepository(db);
    r.create(const HabitDraft(name: '散步'));
    await pumpHabits(tester, db);
    Future<void> tap(Finder f) async {
      await tester.tap(f);
      await tester.pumpAndSettle();
    }

    await tap(find.byTooltip('打开清单导航'));
    await tap(
      find.descendant(of: find.byType(Drawer), matching: find.text('今天')),
    );
    await tap(find.byTooltip('更多操作').first);
    expect(find.text('每周回顾'), findsOneWidget);
    expect(find.text('在今天显示习惯'), findsOneWidget);
    await tap(
      find.ancestor(
        of: find.text('在今天显示习惯'),
        matching: find.byType(CheckedPopupMenuItem<VoidCallback>),
      ),
    );
    expect(find.text('散步'), findsOneWidget);
    expect(r.setting('todayVisible'), isTrue);
    expect(find.byTooltip('添加任务'), findsOneWidget);
  });
}

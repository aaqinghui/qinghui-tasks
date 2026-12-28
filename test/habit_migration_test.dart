import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';

void main() {
  test('H05 v16 升级后保留原任务并可逐日查习惯明细', () {
    final dir = Directory.systemTemp.createTempSync('habit_upgrade_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final path = '${dir.path}/before.db';
    final before = QhDatabase.open(path);
    final task = TaskRepository(
      before,
    ).createTask(const TaskDraft(title: '保留原任务'));
    for (final table in before.raw.select(
      "SELECT name FROM sqlite_master WHERE type='table' AND (name LIKE 'habit_%' OR name='habits')",
    )) {
      before.raw.execute('DROP TABLE "${table["name"]}"');
    }
    before.raw.execute('PRAGMA user_version = 16');
    before.close();
    final db = QhDatabase.open(path);
    addTearDown(db.close);
    expect(TaskRepository(db).findById(task.id)!.title, '保留原任务');
    final tables = db.raw
        .select("SELECT name FROM sqlite_master WHERE type='table'")
        .map((row) => row['name']);
    expect(
      tables,
      containsAll([
        'habits',
        'habit_entries',
        'habit_days',
        'habit_breaks',
        'habit_notes',
        'habit_rules',
      ]),
    );
    expect(db.raw.select('SELECT * FROM habit_entries'), isEmpty);
    expect(db.userVersion, greaterThan(16));
  });
}

// The native assistant generated step ids from position and text, not task id.
// Two separate lists can therefore contain identical identifiers.
// Exercise both a single backup and imports into an existing collection.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/data/backup/backup_service.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';

String _backup(List<String> ids) => jsonEncode({
  'version': 1,
  'format': BackupService.format,
  'tasks': [
    for (final id in ids)
      {
        'id': id,
        'title': '安排$id',
        'checklistItemsJson': jsonEncode([
          {'id': 'checklist_01234567', 'title': '确认时间', 'completed': true},
        ]),
      },
  ],
});

void main() {
  test('个人 JSON 识别旧版 done 和对象型提醒、标签与单次提醒', () {
    final db = QhDatabase.inMemory();
    addTearDown(db.close);
    final repo = TaskRepository(db);
    final data = jsonDecode(_backup(['demo']));
    final task = data['tasks'][0];
    task['checklistItemsJson'] = '[{"id":"s","text":"完成","status":"done"}]';
    task['tagIdsJson'] = '[{"id":"tag1"}]';
    task['reminderTimesJson'] = '[{"time":"09:15"}]';
    task['repeatJson'] =
        '{"enabled":true,"type":"daily","instances":{"2026-12-30":{"reminderTimes":[{"time":"09:00"}]}}}';
    task['dueDate'] = '2026-12-30';
    BackupService(repo).importJson(jsonEncode(data));
    final row = repo.findById('demo')!;
    expect(row.checklistItems.single.completed, isTrue);
    expect(row.reminders.single.minuteOfDay, 555);
    expect(row.labels, ['tag1']);
    expect(row.repeatConfig['instances']['2026-12-30']['reminderTimes'], [
      '09:00',
    ]);
  });

  for (final separate in [false, true]) {
    test('旧助手不同任务的相同子步骤独立恢复，分次导入=$separate', () {
      final db = QhDatabase.inMemory();
      addTearDown(db.close);
      final repo = TaskRepository(db);
      final service = BackupService(repo);
      if (separate) service.importJson(_backup(['a']));
      final raw = _backup([if (!separate) 'a', 'b']);
      expect(service.importJson(raw, save: false).imported, separate ? 1 : 2);
      expect(service.importJson(raw).imported, separate ? 1 : 2);
      final a = repo.findById('a')!.checklistItems.single;
      final b = repo.findById('b')!.checklistItems.single;
      expect(a.id, 'checklist_01234567');
      expect(b.id, isNot(a.id));
      expect([a.title, b.title], ['确认时间', '确认时间']);
      expect([a.completed, b.completed], [true, true]);
      expect(service.importJson(_backup(['a', 'b'])).skipped, 2);
      expect(repo.findById('b')!.checklistItems.single.id, b.id);
      final dst = QhDatabase.inMemory();
      addTearDown(dst.close);
      final restored = TaskRepository(dst);
      BackupService(restored).importJson(service.exportJson());
      expect(restored.findById('b')!.checklistItems.single.id, b.id);
    });
  }
}

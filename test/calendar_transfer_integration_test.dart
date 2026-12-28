// Exercise the boundaries that previously shared database and backup versions.
// Migration fixtures remove the other branch's tables before reopening a real
// file. No migration is allowed to replace the user's current sync target.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/data/backup/backup_service.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/habit_repository.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/domain/models/habit.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';

const _id = '3e7b05d5-c934-4217-b49b-d3ad4e109c01';
const _file = {
  'id': _id,
  'content':
      'BEGIN:VCALENDAR\r\nVERSION:2.0\r\nBEGIN:VEVENT\r\nUID:transfer\r\nDTSTART;VALUE=DATE:20270101\r\nSUMMARY:假日见面\r\nEND:VEVENT\r\nEND:VCALENDAR\r\n',
  'name': '仅选中的文件日历',
  'color': '#1177EE',
  'visibility': 'calendar',
};

void main() {
  test('v4 一起恢复任务层级、静音、动态、打卡和勾选的日历，重复导入不覆盖', () {
    final a = QhDatabase.inMemory(), b = QhDatabase.inMemory();
    addTearDown(a.close);
    addTearDown(b.close);
    final source = TaskRepository(a), dest = TaskRepository(b);
    final writer = BackupService(source), reader = BackupService(dest);
    final task = source.createTask(
      TaskDraft(
        title: '会议',
        note: '历史备注',
        dueDate: DateTime(2027, 1, 1),
        dueTimeMinutes: 540,
        scheduleReminderEnabled: false,
      ),
    );
    source.saveTask(task.copyWith(note: '当前备注'));
    final child = source.createTask(TaskDraft(title: '参会', parentId: task.id));
    source.appendCalendar(_file);
    final habit = source.habits.create(const HabitDraft(name: '散步'));
    source.habits.record(habit, source.habits.today);
    source.habits.note(habit, source.habits.today, '私人日志');
    final noFile = writer.exportJson();
    expect(jsonDecode(noFile)['version'], 4);
    expect(noFile, isNot(contains('假日见面')));
    expect(noFile, isNot(contains('私人日志')));
    expect(reader.decode(noFile).history, isNull);
    final raw = writer.exportJson(
      fileIds: {_id},
      includeHistory: true,
      includeHistoryText: true,
    );
    final doc = jsonDecode(raw) as Map;
    expect(doc['version'], 4);
    expect(raw, isNot(contains('私人日志')));
    for (final downgraded in [1, 2, 3]) {
      expect(
        () => reader.importJson(jsonEncode({...doc, 'version': downgraded})),
        throwsA(isA<BackupException>()),
      );
    }
    expect(dest.findById(task.id), isNull);
    expect(dest.selectedCalendars({_id}), isEmpty);
    expect(dest.habits.load(), isEmpty);
    final added = reader.importJson(raw);
    expect(added.imported, 2);
    expect(added.importedHabits, 1);
    expect(added.importedCalendars, 1);
    expect(dest.findById(task.id)!.scheduleReminderEnabled, isFalse);
    expect(dest.findById(child.id)!.parentId, task.id);
    expect(
      dest
          .activities(taskId: task.id, kinds: {'note'}, includeText: true)
          .single
          .before,
      '历史备注',
    );
    expect(dest.habits.one(habit).day(DateTime.now()).done, isTrue);
    expect(dest.selectedCalendars({_id}).single['content'], contains('假日见面'));
    expect(b.raw.select('SELECT * FROM device_calendar_choices'), isEmpty);
    expect(reader.exportJson(), isNot(contains('假日见面')));
    final again = reader.importJson(raw);
    expect(again.imported, 0);
    expect(again.importedHabits, 0);
    expect(again.importedCalendars, 0);
    expect(dest.activities(taskId: task.id, kinds: {'note'}), hasLength(1));
  });

  for (final oldVersion in [18, 21]) {
    test('打开 v$oldVersion 保留数据集、历史或文件日历，并重建单次完成的变更监听', () {
      final dir = Directory.systemTemp.createTempSync('calendar-merge-');
      addTearDown(() => dir.deleteSync(recursive: true));
      final path = '${dir.path}/old.db';
      final old = QhDatabase.open(path);
      final before = TaskRepository(old);
      final task = before.createTask(
        TaskDraft(title: '旧任务', scheduleReminderEnabled: oldVersion != 18),
      );
      old.raw.execute(
        "UPDATE sync_authority SET channel='webdav',source='original',phase='active',epoch=7",
      );
      final lease = before.ledger.lease;
      String? habit;
      if (oldVersion == 21) {
        habit = before.habits.create(const HabitDraft(name: '散步'));
        before.habits.record(habit, before.habits.today);
        before.saveTask(task.copyWith(note: '保留文字'));
        old.raw.execute('''
          DROP TABLE transfer_members;
          DROP TABLE transfer_batches;
          DROP TABLE transfer_undo;
          DROP TABLE transfer_undo_result;
          DROP TABLE file_calendars;
          DROP TABLE device_calendar_choices;
          DROP TABLE calendar_match_keys;
          ALTER TABLE task_extras DROP COLUMN schedule_reminder_enabled;
          ALTER TABLE external_events_cache DROP COLUMN start_utc;
          ALTER TABLE external_events_cache DROP COLUMN end_utc;
          ALTER TABLE external_calendar_subscriptions DROP COLUMN source_sync_at;
          DROP TABLE task_occurrence_completions;
          CREATE TABLE task_occurrence_completions(
            task_id TEXT NOT NULL REFERENCES tasks(id) ON DELETE CASCADE,
            occurrence_date TEXT NOT NULL, completed_at INTEGER NOT NULL,
            PRIMARY KEY(task_id,occurrence_date));
        ''');
      } else {
        before.appendCalendar(_file);
        old.raw.execute(
          'DROP TABLE task_history_events; DROP TABLE habits; DROP TABLE habit_operations;',
        );
      }
      old.raw.execute(
        "INSERT INTO task_occurrence_completions(task_id,occurrence_date,completed_at) VALUES(?,'2027-01-01',1234)",
        [task.id],
      );
      old.raw.execute('PRAGMA user_version=$oldVersion');
      old.close();
      final now = QhDatabase.open(path);
      addTearDown(now.close);
      final after = TaskRepository(now);
      expect(now.userVersion, QhDatabase.schemaVersion);
      expect(after.ledger.lease, lease);
      expect(now.raw.select('PRAGMA foreign_key_check'), isEmpty);
      expect(
        after.findById(task.id)!.scheduleReminderEnabled,
        oldVersion == 21,
      );
      final row = now.raw
          .select('SELECT * FROM task_occurrence_completions')
          .single;
      if (oldVersion == 21) {
        expect(row['historical_time'], 1234);
        expect(row['completed_at'], isNull);
        expect(after.habits.one(habit!).day(DateTime.now()).done, isTrue);
        expect(
          after.activities(taskId: task.id, kinds: {'note'}),
          hasLength(1),
        );
        expect(after.appendCalendar(_file), isTrue);
      } else {
        expect(row['completed_at'], 1234);
        expect(after.activities(taskId: task.id), isEmpty);
        expect(after.habits.load(), isEmpty);
      }
      expect(after.selectedCalendars({_id}).single['name'], _file['name']);
      final revision = after.ledger.revision;
      now.raw.execute(
        "INSERT INTO task_occurrence_completions(task_id,occurrence_date) VALUES(?,'2027-01-02')",
        [task.id],
      );
      expect(after.ledger.revision, revision + 1);
    });
  }
}

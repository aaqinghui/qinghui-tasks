import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/transfer/transfer_store.dart';
import 'package:qinghui_tasks/domain/transfer/ics_codec.dart';
import 'package:qinghui_tasks/domain/transfer/task_csv.dart';
import 'package:qinghui_tasks/domain/transfer/csv_table.dart';
import 'package:qinghui_tasks/domain/models/task.dart';

void main() {
  test(
    'reject oversized relationship lists before the repository trims them',
    () {
      final input =
          'title,labels,checklist\n${csvLine(["超限", jsonEncode(List.generate(33, (i) => "tag$i")), "[]"])}\n${csvLine([
            "检查项",
            "[]",
            jsonEncode(List.generate(201, (i) => {"title": "step$i"})),
          ])}';
      final result = TaskCsv.parse(input);
      expect(result.rows, isEmpty);
      expect(result.issues, hasLength(2));
    },
  );
  test(
    'changing a task and then changing back protects it from batch rollback',
    () {
      final db = QhDatabase.inMemory();
      addTearDown(db.close);
      final store = TransferStore(db);
      const text = 'title\n开会';
      final receipt = store.commit(store.preview(TaskCsv.parse(text), text));
      final task = store.tasks.listActive().single;
      final updated = store.tasks.saveTask(task.copyWith(title: '有过改动'));
      store.tasks.saveTask(updated.copyWith(title: task.title));
      expect(store.undo(receipt.id), 0);
      expect(store.tasks.listActive().single.title, '开会');
    },
  );
  test(
    'a cancelled occurrence without DTSTART refers only to its original slot',
    () {
      final calendar = IcsCodec.parse(
        'BEGIN:VCALENDAR\nVERSION:2.0\nBEGIN:VEVENT\nUID:one\nSUMMARY:周会\nDTSTART:20270101T180000Z\nRRULE:FREQ=DAILY;COUNT=3\nEND:VEVENT\nBEGIN:VEVENT\nUID:one\nRECURRENCE-ID:20270102T180000Z\nSTATUS:CANCELLED\nEND:VEVENT\nEND:VCALENDAR',
      );
      final events = calendar.events(
        DateTime(2027),
        DateTime(2027, 1, 4),
        zone: 'UTC',
      );
      expect(events.map((e) => e.startDate.day), [1, 3]);
    },
  );
  test(
    'a detached change without a recurring series is rejected before commit',
    () {
      expect(
        () => IcsCodec.parse(
          'BEGIN:VCALENDAR\nVERSION:2.0\nBEGIN:VEVENT\nUID:one\nSUMMARY:旧标题\nDTSTART:20270101T180000Z\nEND:VEVENT\nBEGIN:VEVENT\nUID:one\nRECURRENCE-ID:20270102T180000Z\nSUMMARY:新标题\nEND:VEVENT\nEND:VCALENDAR',
        ),
        throwsFormatException,
      );
    },
  );
  test(
    'a weekly New York export embeds its timezone and preserves local hours',
    () {
      final t = Task(
        id: 'local',
        title: '纽约周会',
        createdAt: DateTime(2027),
        updatedAt: DateTime(2027),
        dueDate: DateTime(2027, 3, 8),
        dueTimeMinutes: 540,
        timezone: 'America/New_York',
        repeatKind: TaskRepeatKind.weekly,
      );
      final ics = IcsCodec.exportTasks([t]);
      expect(ics, contains('BEGIN:VTIMEZONE'));
      expect(ics, contains('TZID:America/New_York'));
      final parsed = IcsCodec.parse(ics);
      final rows = parsed.events(
        DateTime(2027, 3, 8),
        DateTime(2027, 3, 15),
        zone: 'America/New_York',
      );
      expect(rows.map((r) => r.startUtc!.hour), [14, 13]);
    },
  );
}

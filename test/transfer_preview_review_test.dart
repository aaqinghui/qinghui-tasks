// Exercise ambiguous input, source identity and rollback counts on real
// repositories. Source keys and preview details must remain device-local.
// UI tests exercise the same option fields through the file picker.
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/transfer/transfer_store.dart';
import 'package:qinghui_tasks/domain/transfer/task_csv.dart';
import 'package:qinghui_tasks/domain/transfer/ics_codec.dart';
import 'package:qinghui_tasks/domain/transfer/csv_table.dart';
import 'package:qinghui_tasks/domain/models/task.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';

void main() {
  late QhDatabase db;
  late TransferStore store;
  setUp(() {
    db = QhDatabase.inMemory();
    store = TransferStore(db);
  });
  tearDown(() => db.close());
  test(
    'R18 same title columns use positions; date and priority direction are explicit',
    () {
      const text =
          'title,title,start_date,priority\nwrong,correct,03/04/2027,1';
      final mapped = TaskCsv.parse(
        text,
        mapping: const {
          '#0': 'note',
          '#1': 'title',
          '@date': 'dmy',
          '@priority': 'highFirst',
          '@zone': 'UTC',
        },
      );
      final t = mapped.rows.single.task;
      expect(t.title, 'correct');
      expect(t.note, 'wrong');
      expect(t.dueDate, DateTime(2027, 4, 3));
      expect(t.priority, TaskPriority.high);
      expect(t.timezone, 'UTC');
      final other = TaskCsv.parse(
        text,
        mapping: const {
          '#0': '',
          '#1': 'title',
          '@date': 'mdy',
          '@priority': 'lowFirst',
        },
      );
      expect(other.rows.single.task.dueDate, DateTime(2027, 3, 4));
      expect(other.rows.single.task.priority, TaskPriority.low);
      final unknown = TaskCsv.parse('title,priority\none,5', dida: true);
      expect(unknown.dida, false);
      expect(unknown.issues, isNotEmpty);
    },
  );
  test(
    'R19 changed occurrence is compared by original slot, not treated as a new file',
    () {
      String content(int day) =>
          'BEGIN:VCALENDAR\nVERSION:2.0\nBEGIN:VEVENT\nUID:user@private.invalid\nDTSTART:20270101T090000Z\nRRULE:FREQ=DAILY;COUNT=2\nSUMMARY:会议\nEND:VEVENT\nBEGIN:VEVENT\nUID:user@private.invalid\nRECURRENCE-ID:20270102T090000Z\nDTSTART:2027010${day}T090000Z\nSUMMARY:改期\nEND:VEVENT\nEND:VCALENDAR';
      final prior = IcsCodec.parse(content(3)),
          later = IcsCodec.parse(content(4));
      const id = '10000000-0000-4000-8000-000000000001';
      store.addFile(prior, '工作', id);
      expect(store.compareCalendar(later).changed, 1);
      expect(store.compareCalendar(later).same, 1);
      expect(store.compareCalendar(later).added, 0);
      expect(
        () =>
            store.addFile(later, '新工作', '10000000-0000-4000-8000-000000000002'),
        throwsFormatException,
      );
      expect(store.files, hasLength(1));
      store.changeFile(store.files.single, remove: true);
      expect(store.compareCalendar(later).matched, isNull);
      expect(db.raw.select('SELECT * FROM calendar_match_keys'), isEmpty);
    },
  );
  test(
    'P2-02 only selected active rows including single alarms contribute to preview',
    () {
      final r = csvLine([
        'title',
        'start_date',
        'repeat_kind',
        'repeat_config',
      ]);
      final config = jsonEncode({
        'instances': {
          '2027-01-02': {'time': '12:30', 'scheduleReminderEnabled': true},
        },
      });
      final csv = '$r\n${csvLine(["早班", "2027-01-01", "daily", config])}';
      final data = TaskCsv.parse(csv);
      final p = store.preview(data, csv);
      expect(p.alarmCount(), 1);
      expect(p.alarmCount(mute: true), 0);
      store.commit(p);
      expect(store.preview(data, csv).alarmCount(keepDuplicates: true), 0);
    },
  );
  test(
    'P2-03 undo preview explains references and edits; final counts survive a fresh store',
    () {
      const text = 'title\n带子项\n用户编辑\n可撤销';
      final r = store.commit(store.preview(TaskCsv.parse(text), text));
      final rows = store.tasks.listActive();
      store.tasks.createTask(
        TaskDraft(
          title: '外来',
          parentId: rows.firstWhere((t) => t.title == '带子项').id,
        ),
      );
      store.tasks.saveTask(
        rows.firstWhere((t) => t.title == '用户编辑').copyWith(title: '改过'),
      );
      final preview = store.undoSummary(r.id);
      expect(preview.removed, 1);
      expect(preview.edited, 1);
      expect(preview.referenced, 1);
      store.undo(r.id);
      final after = TransferStore(db).undoSummary(r.id);
      expect(after.removed, 1);
      expect(after.edited, 1);
      expect(after.referenced, 1);
    },
  );
}

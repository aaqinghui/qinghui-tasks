// Regression vectors from the import/export code review. Each case exercises
// a user-facing business path against a real database or an exported file.
// No real user data or external credentials are required.
import 'dart:convert';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/backup/backup_service.dart';
import 'package:qinghui_tasks/data/sync/task_sync_payload.dart';
import 'package:qinghui_tasks/data/transfer/transfer_store.dart';
import 'package:qinghui_tasks/domain/transfer/task_csv.dart';
import 'package:qinghui_tasks/domain/transfer/ics_codec.dart';
import 'package:qinghui_tasks/domain/transfer/csv_table.dart';
import 'package:qinghui_tasks/domain/models/task.dart';
import 'package:qinghui_tasks/domain/services/recurrence.dart';

void main() {
  late QhDatabase db;
  late TransferStore store;
  setUp(() {
    db = QhDatabase.inMemory();
    store = TransferStore(db);
  });
  tearDown(() => db.close());
  ImportPlan plan(String s) => store.preview(TaskCsv.parse(s), s);
  test('R05 same list name in two folders produces two distinct lists', () {
    const s = 'title,folder_path,project\none,甲,工作\ntwo,乙,工作';
    store.commit(plan(s));
    expect(
      store.tasks.listActive().map((t) => t.projectId).toSet(),
      hasLength(2),
    );
    expect(store.tasks.listProjectFolders(), hasLength(2));
    expect(
      () => TaskCsv.parse('title,project,project_key\none,a,p\ntwo,b,p'),
      throwsFormatException,
    );
  });
  test(
    'R06 only the skipped child is added on reimport and keeps its original parent',
    () {
      const s = 'id,title,parent_id,project,reminder\np,父,,项目,\nc,子,p,项目,旧提醒';
      store.commit(plan(s));
      final parent = store.tasks.listActive().single;
      final next = plan(s);
      store.commit(next, convert: true);
      store.commit(next, convert: true);
      final rows = store.tasks.listActive();
      expect(rows, hasLength(2));
      final child = rows.firstWhere((t) => t.title == '子');
      expect(child.parentId, parent.id);
      expect(child.projectId, parent.projectId);
    },
  );
  test(
    'R10 single occurrence tag overrides and cancellation stay intact across CSV',
    () {
      final start = DateTime(2027);
      final t = Task(
        id: 'a',
        title: '周会',
        createdAt: start,
        updatedAt: start,
        dueDate: start,
        repeatKind: TaskRepeatKind.daily,
        repeatConfig: const {
          'instances': {
            '2027-01-02': {
              'kanbanStatus': 'abandoned',
              'tagIds': ['new'],
            },
            '2027-01-03': {'tagIds': <String>[]},
          },
        },
        labels: const ['old'],
      );
      final s = TaskCsv.encode([t]);
      store.commit(plan(s));
      final series = store.tasks.listActive().single;
      final item = RecurrenceProjector.occurrenceAt(
        series,
        DateTime(2027, 1, 2),
      )!;
      expect(item.status, TaskStatus.cancelled);
      expect(item.labels, ['new']);
      expect(
        RecurrenceProjector.occurrenceAt(series, DateTime(2027, 1, 3))!.labels,
        isEmpty,
      );
    },
  );
  test(
    'R11 completed=true alone is canonicalized and completedTime loss is disclosed',
    () {
      final header = csvLine([
        'title',
        'start_date',
        'repeat_kind',
        'repeat_config',
      ]);
      final body = csvLine([
        '审核',
        '2027-01-01',
        'daily',
        jsonEncode({
          'instances': {
            '2027-01-01': {
              'completed': true,
              'completedTime': '2027-01-01T00:30:00Z',
            },
          },
        }),
      ]);
      final p = plan('$header\n$body');
      expect(p.data.rows.single.warnings, isNotEmpty);
      store.commit(p, convert: true);
      final t = store.tasks.listActive().single;
      expect(t.completedOccurrences, contains('2027-01-01'));
      expect(
        (taskSyncPayload(t, tags: const [])['repeat']
            as Map)['instances']['2027-01-01']['completed'],
        true,
      );
      final backup = BackupService(store.tasks);
      expect(
        backup.decode(backup.exportJson()).tasks.single.completedOccurrences,
        contains('2027-01-01'),
      );
    },
  );
  test(
    'R12 finite series exported by original key includes changes outside its bounds',
    () {
      final d = DateTime(2027, 1, 1);
      final t = Task(
        id: 'a',
        title: '每日',
        createdAt: d,
        updatedAt: d,
        dueDate: d,
        repeatKind: TaskRepeatKind.daily,
        repeatUntil: DateTime(2027, 1, 3),
        repeatConfig: const {
          'instances': {
            '2027-01-03': {'date': '2027-01-05'},
            '2027-01-01': {'date': '2026-12-31'},
          },
        },
      );
      final series = IcsCodec.parse(IcsCodec.exportTasks([t]));
      expect(
        series
            .events(DateTime(2026, 12, 30), DateTime(2027, 1, 6))
            .map((e) => e.startDate.day),
        [31, 2, 5],
      );
    },
  );
  test('R09 nonexistent local occurrence does not hide other events', () {
    final c = IcsCodec.parse(
      'BEGIN:VCALENDAR\nVERSION:2.0\nBEGIN:VEVENT\nUID:a\nDTSTART;TZID=America/New_York:20270313T023000\nRRULE:FREQ=DAILY;COUNT=3\nSUMMARY:早班\nEND:VEVENT\nBEGIN:VEVENT\nUID:b\nDTSTART;VALUE=DATE:20270314\nSUMMARY:其他\nEND:VEVENT\nEND:VCALENDAR',
    );
    final items = c.events(
      DateTime(2027, 3, 12),
      DateTime(2027, 3, 17),
      zone: 'America/New_York',
    );
    expect(items.where((e) => e.title == '其他'), hasLength(1));
    expect(items.where((e) => e.title == '早班').map((e) => e.startDate.day), [
      13,
      15,
      16,
    ]);
  });
  test(
    'R15 backups reject 257 file calendars before writing an unreadable backup',
    () {
      const content =
          'BEGIN:VCALENDAR\r\nVERSION:2.0\r\nBEGIN:VEVENT\r\nUID:q\r\nDTSTART;VALUE=DATE:20270101\r\nEND:VEVENT\r\nEND:VCALENDAR\r\n';
      final ids = <String>{};
      for (int i = 0; i < 257; i++) {
        final id = '00000000-0000-4000-8000-${i.toString().padLeft(12, '0')}';
        store.tasks.appendCalendar({
          'id': id,
          'content': content,
          'color': '#1177EE',
          'visibility': 'calendar',
          'name': '日历',
        });
        ids.add(id);
      }
      final service = BackupService(store.tasks);
      expect(
        () => service.exportJson(fileIds: ids),
        throwsA(isA<BackupException>()),
      );
      expect(
        service
            .decode(service.exportJson(fileIds: ids.take(256).toSet()))
            .calendars,
        hasLength(256),
      );
    },
  );
}

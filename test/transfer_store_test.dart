import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/data/backup/backup_service.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/data/transfer/transfer_store.dart';
import 'package:qinghui_tasks/domain/transfer/task_csv.dart';
import 'package:qinghui_tasks/domain/transfer/ics_codec.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';

void main() {
  test(
    'a partial transfer reports all skipped and invalid rows again after reopening history',
    () {
      final db = QhDatabase.inMemory();
      addTearDown(db.close);
      final store = TransferStore(db);
      const raw =
          'title,start_date,repeat\n真实任务,2027-02-01,\n无法识别,2027-02-30,\n省略重复,2027-01-20,FREQ=monthly';
      final plan = store.preview(TaskCsv.parse(raw), raw);
      store.commit(plan);
      final receipt = TransferStore(db).history.single;
      expect(receipt.count, 1);
      expect(receipt.skipped, 1);
      expect(receipt.invalid, 1);
    },
  );

  test(
    'a calendar must be explicitly selected for backup and never reconnects',
    () {
      final a = QhDatabase.inMemory(), b = QhDatabase.inMemory();
      addTearDown(a.close);
      addTearDown(b.close);
      final sender = TransferStore(a), target = TransferStore(b);
      final item = IcsCodec.parse(
        'BEGIN:VCALENDAR\nVERSION:2.0\nBEGIN:VEVENT\nUID:cal-user@example.org\nDTSTART;VALUE=DATE:20270101\nSUMMARY:课表专属标记\nEND:VEVENT\nEND:VCALENDAR',
      );
      const id = '00000000-0000-4000-8000-111111111111';
      sender.addFile(item, '日程', id);
      final service = BackupService(sender.tasks);
      expect(service.exportJson(), isNot(contains('课表专属标记')));
      final data = service.exportJson(fileIds: {id});
      expect(data, contains('课表专属标记'));
      expect(data, isNot(contains('cal-user@example.org')));
      BackupService(target.tasks).importJson(data);
      expect(target.files.single.id, id);
      expect(target.tasks.listActive(), isEmpty);
      expect(target.tasks.pendingMutations(), isEmpty);
      BackupService(target.tasks).importJson(data);
      expect(target.files, hasLength(1));
    },
  );

  late QhDatabase db;
  late TaskRepository repo;
  late TransferStore store;
  setUp(() {
    db = QhDatabase.inMemory();
    repo = TaskRepository(db);
    store = TransferStore(db);
  });
  tearDown(() => db.close());
  const csv = 'id,parent_id,title,project\nb,a,子项,工作\na,,父项,工作\nc,,其他,工作';
  test('import, replay and partial undo preserve active parent links', () {
    final plan = store.preview(TaskCsv.parse(csv), csv);
    final result = store.commit(plan);
    expect(result.count, 3);
    expect(store.commit(plan).id, result.id);
    expect(store.preview(TaskCsv.parse(csv), csv).duplicates.length, 3);
    final parent = repo.listActive().firstWhere((t) => t.title == '父项');
    final child = repo.listActive().firstWhere((t) => t.title == '子项');
    expect(child.parentId, parent.id);
    repo.saveTask(child.copyWith(title: '改过'));
    expect(store.undo(result.id), 1);
    expect(store.undo(result.id), 0);
    expect(
      repo.listActive().map((t) => t.title),
      unorderedEquals(['改过', '父项']),
    );
    expect(repo.listTrash().single.title, '其他');
  });
  test(
    'stale preview and invalid graph cannot partially modify the database',
    () {
      final plan = store.preview(TaskCsv.parse(csv), csv);
      repo.createTask(const TaskDraft(title: '已变化'));
      expect(() => store.commit(plan), throwsA(anything));
      const cycle = 'id,parent_id,title\na,b,父\nb,a,子';
      expect(
        () => store.commit(store.preview(TaskCsv.parse(cycle), cycle)),
        throwsA(anything),
      );
      expect(repo.listActive().single.title, '已变化');
      expect(repo.listProjects(), hasLength(1));
      expect(store.history, isEmpty);
    },
  );
  test('file calendars stay separate from task sync and stats', () {
    final c = IcsCodec.parse(
      'BEGIN:VCALENDAR\nVERSION:2.0\nBEGIN:VEVENT\nUID:source\nDTSTART;VALUE=DATE:20270101\nSUMMARY:学校\nEND:VEVENT\nEND:VCALENDAR',
    );
    final saved = store.addFile(c, '课表', 'file-1');
    expect(store.files.single.name, '课表');
    expect(store.addFile(c, '课表', 'file-1').id, saved.id);
    expect(repo.listActive(), isEmpty);
    expect(repo.pendingMutations(), isEmpty);
    expect(store.undo(saved.id), 1);
    expect(store.files, isEmpty);
  });
}

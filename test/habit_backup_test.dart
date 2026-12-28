import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/data/backup/backup_service.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/habit_repository.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/domain/models/habit.dart';

void main() {
  test('R5 日志仅主动导出，恢复带不可外发标记，损坏引用整批拒绝', () {
    final a = QhDatabase.inMemory(), b = QhDatabase.inMemory();
    addTearDown(a.close);
    addTearDown(b.close);
    final r = HabitRepository(a), s = HabitRepository(b);
    final source = BackupService(TaskRepository(a)),
        dest = BackupService(TaskRepository(b));
    final id = r.create(const HabitDraft(name: '跑步'));
    r.note(id, r.today, 'private-test');
    r.setPreference('calendarVisible', true);
    final raw = source.exportJson(
      includeHabitNotes: true,
      includeHabitPreferences: true,
    );
    expect(raw, contains('private-test'));
    final broken = jsonDecode(raw);
    broken['habitNotes'][0]['owner'] = 'missing';
    expect(
      () => dest.importJson(jsonEncode(broken)),
      throwsA(isA<BackupException>()),
    );
    expect(s.load(), isEmpty);
    final result = dest.importJson(raw, restoreHabitPreferences: true);
    expect(result.importedHabits, 1);
    expect(s.one(id).notes[s.today]!.value['text'], 'private-test');
    expect(s.setting('calendarVisible'), isTrue);
    expect(b.raw.select('SELECT * FROM habit_note_scope'), hasLength(1));
    expect(b.raw.select('SELECT * FROM habit_note_grants'), isEmpty);
    expect(dest.exportJson(), isNot(contains('private-test')));
  });

  test('H10 仅有习惯的新备份重开保留数量、作废与规则，旧档和重复导入不覆盖', () {
    final a = QhDatabase.inMemory(), b = QhDatabase.inMemory();
    addTearDown(a.close);
    addTearDown(b.close);
    final r = HabitRepository(a), s = HabitRepository(b);
    final source = BackupService(TaskRepository(a)),
        dest = BackupService(TaskRepository(b));
    final v1 = source.exportJson();
    final id = r.create(
      const HabitDraft(name: '喝水', kind: HabitKind.quantity, target: 8),
    );
    r.record(id, r.today, amount: 4);
    r.note(id, r.today, 'secret-journal-fixture');
    r.lifecycle(id, 'pause');
    r.lifecycle(id, 'resume');
    final raw = source.exportJson();
    expect(jsonDecode(raw)['version'], 2);
    expect(raw, isNot(contains('secret-journal-fixture')));
    dest.importJson(raw);
    expect(s.one(id).day(DateTime.now()).amount, 4);
    expect(s.rows('break').single.voided, isTrue);
    s.lifecycle(id, 'delete');
    dest.importJson(raw);
    dest.importJson(v1);
    expect(s.one(id).state, HabitState.deleted);
    expect(s.rows('entry'), hasLength(1));
  });
}

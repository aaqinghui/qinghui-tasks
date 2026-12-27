import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/habit_repository.dart';
import 'package:qinghui_tasks/data/repositories/habit_reports.dart';
import 'package:qinghui_tasks/domain/models/habit.dart';
import 'package:qinghui_tasks/domain/services/local_date.dart';

void main() {
  late DateTime now;
  late QhDatabase db;
  late HabitRepository repo;
  late String path;
  setUp(() {
    final dir = Directory.systemTemp.createTempSync('habit_records_');
    path = '${dir.path}/facts.db';
    now = DateTime(2026, 12, 25, 18);
    db = QhDatabase.open(path);
    repo = HabitRepository(db, clock: () => now);
    addTearDown(() {
      db.close();
      dir.deleteSync(recursive: true);
    });
  });
  void reopen() {
    db.close();
    db = QhDatabase.open(path);
    repo = HabitRepository(db, clock: () => now);
  }

  test('H07 文件库四年统计从只读快照返回，期间补记不复用旧结果', () async {
    final id = repo.create(
      const HabitDraft(
        name: '阅读',
        kind: HabitKind.minutes,
        target: 10,
        start: '2023-01-01',
      ),
    );
    repo.record(id, '2023-12-23', amount: 13);
    repo.record(id, '2026-12-21', amount: 10);
    final query = (selected: now, period: 2, owner: id);
    final a = await habitReports(repo, query);
    expect(a.single.periods.map((p) => p.amount), [13, 0, 0, 10]);
    repo.record(id, '2025-12-23', amount: 14);
    final b = await habitReports(repo, query);
    expect(b.single.periods.map((p) => p.amount), [13, 0, 14, 10]);
  });
  test('H04 周一到周五按有效计划计数，跳过中性，补记回算历史', () {
    final monday = DateTime(2026, 12, 21);
    final id = repo.create(
      const HabitDraft(
        name: '阅读',
        kind: HabitKind.minutes,
        mask: 31,
        target: 30,
        start: '2026-12-21',
      ),
    );
    repo.record(id, '2026-12-21', amount: 30);
    repo.setSkipped(id, '2026-12-22', true);
    repo.record(id, '2026-12-23', amount: 10);
    repo.record(id, '2026-12-24', amount: 35);
    final a = repo.one(id).stats(monday, now);
    expect([a.daySuccess, a.dayCount, a.dayStreak, a.amount], [2, 3, 1, 75]);
    repo.record(id, '2026-12-23', amount: 20);
    final b = repo.one(id).stats(monday, now);
    expect([b.daySuccess, b.dayCount, b.dayStreak, b.amount], [3, 3, 3, 95]);
    expect(
      () => repo.setSkipped(id, '2026-12-24', true),
      throwsFormatException,
    );
    expect(() => repo.record(id, '2026-12-26'), throwsFormatException);
  });
  test('H04 任选周按不同日期，短周免考核，跨年计入周日所在月份', () {
    final id = repo.create(
      const HabitDraft(name: '运动', kind: HabitKind.count, quota: 3),
    );
    now = DateTime(2026, 12, 27);
    repo.setSkipped(id, '2026-12-26', true);
    expect(repo.one(id).week(now).assessed, isFalse);
    now = DateTime(2027, 1, 4);
    for (final d in [
      '2026-12-28',
      '2026-12-28',
      '2026-12-30',
      '2027-01-01',
      '2027-01-03',
    ]) {
      repo.record(id, d);
    }
    final p = repo.one(id);
    expect(p.week(DateTime(2027, 1, 1)).done, 4);
    final dec = p.stats(DateTime(2026, 12), DateTime(2026, 12, 31));
    final jan = p.stats(DateTime(2027), now);
    expect([dec.weekCount, dec.achievedDays, dec.amount], [0, 2, 3]);
    expect([jan.weekCount, jan.weekSuccess, jan.weekStreak], [1, 1, 1]);
  });
  test('R4 同键替换、跨键改期和当日暂停恢复留下有效版本', () {
    String id = repo.create(
      const HabitDraft(name: '书', kind: HabitKind.minutes, target: 10),
    );
    repo.record(id, repo.today, amount: 10);
    for (final target in [20, 30]) {
      repo.edit(
        id,
        HabitDraft(name: '书', kind: HabitKind.minutes, target: target),
      );
    }
    expect(repo.one(id).day(now).done, isTrue);
    expect(repo.one(id).pending!.target, 30);
    expect(repo.one(id).rules, hasLength(2));
    repo.edit(
      id,
      const HabitDraft(
        name: '书',
        kind: HabitKind.minutes,
        target: 30,
        quota: 3,
      ),
    );
    repo.lifecycle(id, 'pause');
    reopen();
    expect(repo.one(id).state, HabitState.paused);
    repo.lifecycle(id, 'resume');
    reopen();
    final p = repo.one(id);
    expect(p.state, HabitState.active);
    expect(p.pending!.fact.day, '2026-12-28');
    expect(repo.rows('rule').where((r) => r.voided).single.day, '2026-12-26');
    expect(repo.rows('break').single.voided, isTrue);
    expect(p.needsReminder(now), isFalse);
    expect(p.needsReminder(addCalendarDays(now, 1)), isTrue);
  });
  test('H03 定量每笔独立、重复命令幂等，日志独立于撤销', () {
    final id = repo.create(
      const HabitDraft(name: '喝水', kind: HabitKind.quantity, target: 8),
    );
    final first = repo.record(id, repo.today, commandId: 'intent-1');
    expect(repo.record(id, repo.today, commandId: 'intent-1'), first);
    expect(
      () => repo.record(id, repo.today, amount: 2, commandId: 'intent-1'),
      throwsFormatException,
    );
    repo.record(id, repo.today, amount: 8);
    repo.note(id, repo.today, '跑步后');
    final old = repo.find('entry', first)!;
    repo.changeEntry(old, 3);
    expect(() => repo.changeEntry(old, null), throwsFormatException);
    expect(repo.one(id).day(now).amount, 11);
    repo.changeEntry(repo.find('entry', first)!, null);
    expect(repo.one(id).day(now).amount, 8);
    expect(repo.one(id).notes[repo.today]!.value['text'], '跑步后');
  });
  test('H05 删除与恢复不解除其他暂停，归档保留历史', () {
    final id = repo.create(const HabitDraft(name: '拉伸'));
    final key = repo.record(id, repo.today);
    repo.removeObserved(id, repo.today, {key});
    expect(repo.one(id).day(now).done, isFalse);
    repo.record(id, repo.today);
    repo.lifecycle(id, 'pause', until: '2026-12-29');
    repo.lifecycle(id, 'archive');
    repo.lifecycle(id, 'delete');
    now = DateTime(2026, 12, 27);
    reopen();
    repo.lifecycle(id, 'restore');
    expect(repo.one(id).state, HabitState.archived);
    repo.lifecycle(id, 'unarchive');
    expect(repo.one(id).state, HabitState.paused);
    repo.lifecycle(id, 'resume');
    final p = repo.one(id);
    expect(p.day(DateTime(2026, 12, 25)).done, isTrue);
    expect(p.day(DateTime(2026, 12, 26)).eligible, isFalse);
    expect(p.day(now).writable, isTrue);
  });
  test('写入回执失败会回滚所有同组行，冷启动重试仅一次', () {
    db.raw.execute(
      "CREATE TRIGGER stop_op BEFORE INSERT ON habit_operations BEGIN SELECT RAISE(ABORT, 'blocked'); END",
    );
    const draft = HabitDraft(name: '跑步');
    expect(
      () => repo.create(draft, commandId: 'one'),
      throwsA(isA<Exception>()),
    );
    expect(repo.rows('habit'), isEmpty);
    expect(repo.rows('rule'), isEmpty);
    db.raw.execute('DROP TRIGGER stop_op');
    final id = repo.create(draft, commandId: 'one');
    reopen();
    expect(repo.create(draft, commandId: 'one'), id);
    expect(repo.revision, 1);
  });
}

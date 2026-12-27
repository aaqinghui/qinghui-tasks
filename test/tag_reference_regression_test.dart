// Verify database references independently of presentation names.
// Restore and replay must not generate extra writes, including for tombstones.
// Fixtures use isolated SQLite databases and synthetic tasks.
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/data/backup/backup_service.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/domain/models/organizer.dart';
import 'package:qinghui_tasks/domain/models/task.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';
import 'package:qinghui_tasks/domain/services/local_date.dart';
import 'package:qinghui_tasks/domain/services/recurrence.dart';

TaskRepository repo() {
  final db = QhDatabase.inMemory();
  addTearDown(db.close);
  return TaskRepository(db);
}

void main() {
  final day = DateTime(2026, 12, 20);
  test('导入前检查完整映射，禁止来源的两个标签 ID 折叠为一个', () {
    final a = repo(), b = repo();
    final x = a.saveTag(projectId: 'inbox', name: '校对');
    BackupService(b).importJson(BackupService(a).exportJson());
    b.saveTag(id: x.id, projectId: 'inbox', name: '终审');
    final y = a.saveTag(projectId: 'inbox', name: '终审');
    for (final t in [x, y]) {
      a.createTask(TaskDraft(title: t.name, labels: [t.id]));
      a.saveSavedFilter(
        name: '按${t.name}',
        criteria: TaskFilterCriteria(tagId: t.id),
      );
    }
    final raw = BackupService(a).exportJson();
    final oldQueue = b
        .pendingOrganizerMutations()
        .map((r) => r['mutation_id'])
        .toList();
    for (final save in [false, true]) {
      expect(
        () => BackupService(b).importJson(raw, save: save),
        throwsA(isA<BackupException>()),
      );
      expect(b.listActive(), isEmpty);
      expect(b.listSavedFilters(), isEmpty);
      expect(b.listTags().single.id, x.id);
      expect(b.pendingMutations(), isEmpty);
      expect(b.pendingMetadataMutations(entityType: 'filter'), isEmpty);
      expect(
        b.pendingOrganizerMutations().map((r) => r['mutation_id']),
        oldQueue,
      );
    }
  });
  for (final reused in [false, true]) {
    test('按来源名称还原改名后的稳定标签和单次任务，旧名复用 $reused', () {
      final a = repo(), b = repo();
      final x = a.saveTag(projectId: 'inbox', name: '校对');
      BackupService(b).importJson(BackupService(a).exportJson());
      b.saveTag(id: x.id, projectId: 'inbox', name: '终审');
      if (reused) {
        b.saveTag(projectId: 'inbox', name: '校对');
      }
      final task = a.createTask(
        TaskDraft(
          title: '旧库',
          labels: [x.name],
          repeatKind: TaskRepeatKind.daily,
          dueDate: day,
        ),
      );
      a.setOccurrenceOverride(task.id, isoDate(day), {
        'tagNames': [x.name],
        'note': '保留',
      });
      a.saveSavedFilter(
        name: '校对条件',
        criteria: TaskFilterCriteria(tagId: x.id),
      );
      final raw = BackupService(a).exportJson();
      expect(BackupService(b).importJson(raw, save: false).imported, 1);
      expect(b.listActive(), isEmpty);
      BackupService(b).importJson(raw);
      final saved = b.findById(task.id)!;
      final occ = RecurrenceProjector.occurrenceAt(saved, day)!;
      expect(saved.labels, [x.id]);
      expect(occ.labels, [x.id]);
      expect(occ.note, '保留');
      expect(b.listSavedFilters().single.criteria.tagId, x.id);
      final payload = jsonDecode(
        b.pendingMutations().last['payload'] as String,
      );
      expect(payload['tagIds'], [x.id]);
      expect(payload['tagNames'], ['终审']);
    });
  }
  test('向非空库导入同名标签重映射任务、实例、筛选与待发', () {
    final a = repo(), b = repo();
    final first = a.saveTag(projectId: 'inbox', name: '校对'),
        second = b.saveTag(projectId: 'inbox', name: '校对');
    final task = a.createTask(
      TaskDraft(
        title: '导入',
        repeatKind: TaskRepeatKind.daily,
        dueDate: day,
        labels: [first.id],
      ),
    );
    a.setOccurrenceOverride(task.id, isoDate(day), {
      'tagIds': [first.id],
    });
    a.saveSavedFilter(
      name: '按校对',
      criteria: TaskFilterCriteria(tagId: first.id),
    );
    BackupService(b).importJson(BackupService(a).exportJson());
    final saved = b.findById(task.id)!;
    expect(b.listTags().single.id, second.id);
    expect(saved.labels, [second.id]);
    expect(RecurrenceProjector.occurrenceAt(saved, day)!.labels, [second.id]);
    expect(b.listSavedFilters().single.criteria.tagId, second.id);
    final payload = jsonDecode(b.pendingMutations().last['payload'] as String);
    expect(payload['tagNames'], ['校对']);
    expect(payload['tagIds'], [second.id]);
    expect(
      b
          .pendingMetadataMutations(entityType: 'filter')
          .single
          .payload
          .toString(),
      isNot(contains(first.id)),
    );
  });
  test('同名墓碑不能默默接收悬空任务', () {
    final a = repo(), b = repo();
    final src = a.saveTag(projectId: 'inbox', name: '校对');
    final dest = b.saveTag(projectId: 'inbox', name: '校对');
    b.deleteTag(dest.id);
    a.createTask(TaskDraft(title: '有冲突', labels: [src.id]));
    expect(
      () => BackupService(b).importJson(BackupService(a).exportJson()),
      throwsA(isA<BackupException>()),
    );
    expect(b.listActive(), isEmpty);
  });
  test('可恢复任务随改名和删除保留正确关联', () {
    final a = repo();
    final tag = a.saveTag(projectId: 'inbox', name: '原名');
    final item = a.createTask(TaskDraft(title: '已回收', labels: [tag.name]));
    a.moveToTrash(item.id);
    a.saveTag(id: tag.id, projectId: 'inbox', name: '新名');
    a.restoreFromTrash(item.id);
    expect(a.findById(item.id)!.labels, [tag.id]);
    a.moveToTrash(item.id);
    a.deleteTag(tag.id);
    a.restoreFromTrash(item.id);
    expect(a.findById(item.id)!.labels, isEmpty);
  });
  test('接收组织事件修复旧名称，后续删除不重复入队', () {
    final a = repo();
    final tag = a.saveTag(projectId: 'inbox', name: '原名');
    final task = a.createTask(
      TaskDraft(
        title: '旧任务',
        labels: [tag.name],
        repeatKind: TaskRepeatKind.daily,
        dueDate: day,
      ),
    );
    a.setOccurrenceOverride(task.id, isoDate(day), {
      'tagNames': [tag.name],
    });
    a.markOrganizerMutationsDone(
      a.pendingOrganizerMutations().map((r) => r['mutation_id'] as String),
    );
    a.markMutationsDone(
      a.pendingMutations().map((r) => r['mutation_id'] as String),
    );
    for (final gone in [false, true]) {
      a.applyRemoteOrganizerEntity({
        'kind': 'tag',
        'id': tag.id,
        'version': gone ? 3 : 2,
        'data': {'projectId': 'inbox', 'name': '新名', 'deleted': gone},
      });
      final row = a.findById(task.id)!;
      expect(row.labels, gone ? isEmpty : [tag.id]);
      expect(
        RecurrenceProjector.occurrenceAt(row, day)!.labels,
        gone ? isEmpty : [tag.id],
      );
      expect(a.pendingMutations(), isEmpty);
    }
  });
  test('尚未收到标签元数据的 UUID 不作为新名字发出', () {
    final a = repo();
    const id = '91e25d4b-c40e-4b84-bab2-08a090654323';
    final item = a.createTask(const TaskDraft(title: '等待元数据', labels: [id]));
    final payload = jsonDecode(a.pendingMutations().last['payload'] as String);
    expect(a.findById(item.id)!.labels, [id]);
    expect(payload['tagNames'], isEmpty);
    expect(payload['tagIds'], [id]);
    expect(payload['tags'], isEmpty);
  });
}

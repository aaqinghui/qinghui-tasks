import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/application/desktop_input.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';
import 'package:qinghui_tasks/domain/models/task.dart';
import 'package:qinghui_tasks/domain/services/task_definition.dart';

void main() {
  test(
    'A17 selected references stay attached through rename and cannot alias a later namesake',
    () {
      final db = QhDatabase.inMemory();
      addTearDown(db.close);
      final repo = TaskRepository(db);
      final tag = repo.saveTag(projectId: 'inbox', name: '原名');
      final second = repo.saveTag(projectId: 'inbox', name: '额外');
      final input = DesktopInput(
        scope: 'one',
        projectId: 'inbox',
        tagId: tag.id,
      );
      final task = input.commit(
        repo,
        TaskDraft(title: '新任务', labels: [second.id, '额外']),
        'one',
      );
      expect(task.labels, [tag.id, second.id]);
      repo.saveTag(id: tag.id, projectId: 'inbox', name: '改名');
      repo.saveTag(projectId: 'inbox', name: '原名');
      expect(
        repo.findById(task.id)!.labels,
        unorderedEquals([tag.id, second.id]),
      );
      repo.deleteTag(tag.id);
      repo.saveTag(projectId: 'inbox', name: '改名');
      expect(repo.findById(task.id)!.labels, [second.id]);
    },
  );
  test(
    'A17 manually selected stale IDs cannot be recreated as names or silently reattached',
    () {
      final db = QhDatabase.inMemory();
      addTearDown(db.close);
      final repo = TaskRepository(db);
      final tag = repo.saveTag(projectId: 'inbox', name: '原名');
      final input = DesktopInput(
        scope: 'one',
        projectId: 'inbox',
        tagId: tag.id,
      );
      final extra = repo.saveTag(projectId: 'inbox', name: '手选');
      final draft = TaskDraft(title: '草稿', labels: ['自输', extra.id]);
      repo.deleteTag(extra.id);
      final replacement = repo.saveTag(projectId: 'inbox', name: '手选');
      final before = repo.deliverableMutations().length;
      expect(
        () => input.commit(repo, draft, 'one'),
        throwsA(isA<TaskValidationException>()),
      );
      expect(repo.listActive(), isEmpty);
      expect(
        repo.listTags().map((t) => t.id),
        unorderedEquals([tag.id, replacement.id]),
      );
      expect(repo.deliverableMutations(), hasLength(before));
    },
  );
  test(
    'widget entry preserves checklist gesture time and command replay records one native occurrence',
    () {
      final db = QhDatabase.inMemory();
      addTearDown(db.close);
      final now = DateTime.utc(2026, 12, 23, 10);
      final at = now.subtract(const Duration(minutes: 3));
      final repo = TaskRepository(db, clock: () => now);
      final input = DesktopInput(scope: 'one', projectId: 'inbox');
      final task = input.commit(
        repo,
        TaskDraft(
          title: '每周',
          dueDate: DateTime(2026, 12, 23),
          repeatKind: TaskRepeatKind.weekly,
          checklistItems: const [
            TaskChecklistItem(id: 'one', title: '校对', completed: true),
          ],
          checkedAt: {'one': at},
        ),
        'one',
      );
      expect(
        repo.activities(taskId: task.id, kinds: {'create'}).single.source,
        'native',
      );
      expect(
        repo
            .activities(taskId: task.id, kinds: {'itemComplete'})
            .single
            .occurred
            .toUtc(),
        at,
      );
      const date = '2026-12-23';
      for (var i = 0; i < 2; i++) {
        expect(
          repo
              .applyNativeCommand(
                commandId: 'once',
                type: 'complete',
                taskId: task.id,
                expectedVersion: task.version,
                issuedAt: now.millisecondsSinceEpoch,
                occurrenceDate: date,
                definitionKey: taskOccurrenceKeyFor(task, date),
              )
              .status,
          'applied',
        );
      }
      final completion = repo
          .activities(taskId: task.id, kinds: {'complete'})
          .single;
      expect(completion.source, 'native');
      expect(repo.findById(task.id)!.completedOccurrences, [date]);
    },
  );

  test(
    'A17 moving a tag and the draft to a different project still requires an explicit selection',
    () {
      final db = QhDatabase.inMemory();
      addTearDown(db.close);
      final repo = TaskRepository(db);
      final other = repo.createProject(name: '另一清单');
      final original = repo.saveTag(projectId: 'inbox', name: '购物');
      final input = DesktopInput(
        scope: 'one',
        projectId: 'inbox',
        tagId: original.id,
      );
      repo.saveTag(id: original.id, projectId: other.id, name: original.name);
      final draft = TaskDraft(title: '番茄', projectId: other.id);
      expect(
        () => input.commit(repo, draft, 'one'),
        throwsA(isA<TaskValidationException>()),
      );
      expect(repo.listActive(), isEmpty);
      input.chooseTag(original.id, other.id);
      final saved = input.commit(repo, draft, 'one');
      expect(saved.labels, [original.id]);
      expect(
        repo
            .listTags(projectId: other.id)
            .singleWhere((tag) => tag.id == saved.labels.single)
            .name,
        '购物',
      );
    },
  );
  test(
    'A17 validates tag identity before creating even a manually entered tag in the same transaction',
    () {
      final db = QhDatabase.inMemory();
      addTearDown(db.close);
      final repo = TaskRepository(db);
      final tag = repo.saveTag(projectId: 'inbox', name: '采购');
      final source = DesktopInput(
        scope: 'one',
        projectId: 'inbox',
        tagId: tag.id,
      );
      const draft = TaskDraft(title: '牛奶', labels: ['手输']);
      repo.deleteTag(tag.id);
      final other = repo.saveTag(projectId: 'inbox', name: '采购');
      final before = db.raw
          .select('SELECT COUNT(*) AS n FROM sync_outbox')
          .single['n'];
      expect(
        () => source.commit(repo, draft, 'one'),
        throwsA(isA<TaskValidationException>()),
      );
      expect(repo.listTags().map((t) => t.id), [other.id]);
      expect(repo.listActive(), isEmpty);
      expect(
        db.raw.select('SELECT COUNT(*) AS n FROM sync_outbox').single['n'],
        before,
      );
      source.tagId = other.id;
      repo.saveTag(id: other.id, projectId: 'inbox', name: '新名');
      expect(
        () => source.commit(repo, draft, 'two'),
        throwsA(isA<TaskValidationException>()),
      );
      final stored = source.commit(repo, draft, 'one');
      final names = {for (final tag in repo.listTags()) tag.id: tag.name};
      expect(stored.labels, contains(other.id));
      expect(
        stored.labels.map((id) => names[id]),
        unorderedEquals(['新名', '手输']),
      );
      expect(repo.listActive(), hasLength(1));
      expect(repo.listTags(), hasLength(2));
    },
  );
  test('A17 invalid title rolls back user tags and keeps the draft', () {
    final db = QhDatabase.inMemory();
    addTearDown(db.close);
    final repo = TaskRepository(db);
    final source = DesktopInput(scope: 'one', projectId: 'inbox');
    expect(
      () => source.commit(
        repo,
        const TaskDraft(title: ' ', labels: ['手输']),
        'one',
      ),
      throwsA(isA<TaskValidationException>()),
    );
    expect(repo.listTags(), isEmpty);
  });
}

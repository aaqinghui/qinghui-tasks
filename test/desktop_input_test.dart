import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/application/desktop_input.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';

void main() {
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
      expect(input.commit(repo, draft, 'one').labels, ['购物']);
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
      expect(stored.labels, containsAll(['新名', '手输']));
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

import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/data/backup/backup_service.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/domain/models/organizer.dart';
import 'package:qinghui_tasks/domain/models/task.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';
import 'package:qinghui_tasks/domain/services/task_filter.dart';

void main() {
  test('manages folders, categories, tags and saved filters locally', () {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);

    final parent = repository.saveProjectFolder(name: '工作区');
    final child = repository.saveProjectFolder(
      name: '年度项目',
      parentId: parent.id,
    );
    expect(repository.listProjectFolders().map((item) => item.id), [
      parent.id,
      child.id,
    ]);
    expect(
      () => repository.saveProjectFolder(
        id: parent.id,
        name: '工作区',
        parentId: child.id,
      ),
      throwsA(isA<TaskValidationException>()),
    );

    final project = repository.createProject(name: '发布计划', folderId: parent.id);
    expect(
      repository
          .listProjects()
          .singleWhere((item) => item.id == project.id)
          .folderId,
      parent.id,
    );
    repository.deleteProjectFolder(parent.id);
    expect(
      repository
          .listProjects()
          .singleWhere((item) => item.id == project.id)
          .folderId,
      isEmpty,
    );

    final category = repository.createCategory(
      name: '阅读',
      color: '#123456',
      icon: '📚',
    );
    final task = repository.createTask(
      TaskDraft(title: '读完一章', categoryId: category.id, projectId: project.id),
    );
    expect(
      () => repository.deleteCategory(category.id),
      throwsA(isA<TaskValidationException>()),
    );
    final moved = repository.saveTask(
      task.copyWith(categoryId: 'life', updatedAt: DateTime.now()),
    );
    expect(moved.categoryId, 'life');
    repository.deleteCategory(category.id);
    expect(
      repository
          .listCategories(includeDeleted: true)
          .singleWhere((item) => item.id == category.id)
          .deleted,
      isTrue,
    );

    final tag = repository.saveTag(
      projectId: project.id,
      name: '发布',
      color: '#E67E22',
    );
    expect(repository.listTags(projectId: project.id).single.name, '发布');
    expect(
      () => repository.saveTag(projectId: project.id, name: '发布'),
      throwsA(isA<TaskValidationException>()),
    );
    repository.deleteTag(tag.id);
    expect(repository.listTags(projectId: project.id), isEmpty);

    final filter = repository.saveSavedFilter(
      name: '高优先级发布',
      criteria: TaskFilterCriteria(
        projectId: project.id,
        categoryId: 'life',
        priority: 'high',
        dateScope: TaskFilterDateScope.next7Days,
        includeCompleted: true,
      ),
    );
    expect(repository.listSavedFilters().single.name, '高优先级发布');
    repository.deleteSavedFilter(filter.id);
    expect(repository.listSavedFilters(), isEmpty);
    expect(
      repository.pendingMetadataMutations().map((row) => row.entityType),
      containsAll(['category', 'filter']),
    );
  });

  test('round-trips metadata through backup and keeps tombstones', () {
    final source = QhDatabase.inMemory();
    final target = QhDatabase.inMemory();
    addTearDown(source.close);
    addTearDown(target.close);
    final sourceRepository = TaskRepository(source);
    final targetRepository = TaskRepository(target);

    final folder = sourceRepository.saveProjectFolder(name: '个人');
    final project = sourceRepository.createProject(
      name: '阅读计划',
      folderId: folder.id,
    );
    sourceRepository.saveTag(projectId: project.id, name: '纸质书');
    sourceRepository.saveSavedFilter(
      name: '未安排',
      criteria: const TaskFilterCriteria(dateScope: TaskFilterDateScope.noDate),
    );
    final removed = sourceRepository.createCategory(name: '临时');
    sourceRepository.deleteCategory(removed.id);

    final backup = BackupService(sourceRepository).exportJson();
    BackupService(targetRepository).importJson(backup);

    expect(targetRepository.listProjectFolders().single.name, '个人');
    expect(
      targetRepository
          .listProjects()
          .singleWhere((item) => item.id == project.id)
          .folderId,
      folder.id,
    );
    expect(targetRepository.listTags().single.name, '纸质书');
    expect(targetRepository.listSavedFilters().single.name, '未安排');
    expect(
      targetRepository
          .listCategories(includeDeleted: true)
          .singleWhere((category) => category.id == removed.id)
          .deleted,
      isTrue,
    );
  });

  test('applies remote metadata without overwriting pending local edits', () {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final localCategory = repository.createCategory(name: '本地分类');
    repository.applyRemoteMetadata({
      'categories': [
        {
          'id': localCategory.id,
          'name': '远端分类',
          'color': '#123456',
          'icon': '🛰',
          'version': 5,
          'updatedAt': DateTime.now().millisecondsSinceEpoch + 1000,
        },
      ],
    });
    expect(
      repository
          .listCategories()
          .singleWhere((item) => item.id == localCategory.id)
          .name,
      '本地分类',
    );

    final mutation = repository
        .pendingMetadataMutations(entityType: 'category')
        .single;
    repository.markMetadataMutationsDone([mutation.mutationId]);
    repository.applyRemoteMetadata({
      'categories': [
        {
          'id': localCategory.id,
          'name': '远端分类',
          'color': '#123456',
          'icon': '🛰',
          'version': 5,
          'updatedAt': DateTime.now().millisecondsSinceEpoch + 1000,
        },
      ],
    });
    expect(
      repository
          .listCategories()
          .singleWhere((item) => item.id == localCategory.id)
          .name,
      '远端分类',
    );
  });

  test('projects saved filter criteria into task occurrences', () {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    repository.createTask(
      TaskDraft(
        title: '每日站会',
        dueDate: DateTime(2026, 12, 1),
        repeatKind: TaskRepeatKind.daily,
        labels: const ['tag-work'],
      ),
    );
    final tasks = repository.listActive();
    final projected = TaskFilterProjector.project(
      tasks,
      const TaskFilterCriteria(
        tagId: 'tag-work',
        dateScope: TaskFilterDateScope.today,
      ),
      today: DateTime(2026, 12, 19),
    );
    expect(projected.single.occurrenceDate, '2026-12-19');
  });
}

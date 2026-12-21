import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/domain/models/task.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';
import 'package:qinghui_tasks/domain/services/local_date.dart';
import 'package:qinghui_tasks/domain/services/manual_sort.dart';
import 'package:qinghui_tasks/domain/services/recurrence.dart';

void main() {
  test('calendar day difference stays civil across DST boundaries', () {
    expect(
      calendarDayDifference(DateTime(2026, 3, 7), DateTime(2026, 3, 9)),
      2,
    );
    expect(
      calendarDayDifference(DateTime(2026, 11, 1), DateTime(2026, 10, 31)),
      -1,
    );
  });

  test('reschedule reads fresh rows, preserves spans and undoes safely', () {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final today = dateOnly(DateTime.now());
    final task = repository.createTask(
      TaskDraft(
        title: '旧标题',
        dueDate: addCalendarDays(today, -2),
        endDate: today,
      ),
    );
    repository.saveTask(task.copyWith(title: '同步后的标题'));

    final result = repository.rescheduleTasksWithUndo([
      (id: task.id, occurrenceDate: null),
    ], today);
    expect(result.changed, 1);
    var stored = repository.findById(task.id)!;
    expect(stored.title, '同步后的标题');
    expect(stored.dueDate, today);
    expect(stored.endDate, addCalendarDays(today, 2));

    repository.undoTaskOrganization(result.undo);
    stored = repository.findById(task.id)!;
    expect(stored.title, '同步后的标题');
    expect(stored.dueDate, addCalendarDays(today, -2));
    expect(stored.endDate, today);
  });

  test(
    'reschedule undo keeps newer non-schedule edits but refuses moved rows',
    () {
      final database = QhDatabase.inMemory();
      addTearDown(database.close);
      final repository = TaskRepository(database);
      final today = dateOnly(DateTime.now());
      final otherProject = repository.createProject(name: '另一份清单');
      final task = repository.createTask(
        TaskDraft(
          title: '原标题',
          dueDate: addCalendarDays(today, -2),
          endDate: today,
        ),
      );

      final first = repository.rescheduleTasksWithUndo([
        (id: task.id, occurrenceDate: null),
      ], today);
      repository.saveTask(
        repository.findById(task.id)!.copyWith(title: '同步后的标题'),
      );
      expect(repository.undoTaskOrganization(first.undo), 1);
      var stored = repository.findById(task.id)!;
      expect(stored.title, '同步后的标题');
      expect(stored.dueDate, addCalendarDays(today, -2));
      expect(stored.endDate, today);

      final second = repository.rescheduleTasksWithUndo([
        (id: task.id, occurrenceDate: null),
      ], today);
      repository.saveTask(
        repository
            .findById(task.id)!
            .copyWith(projectId: otherProject.id, labels: const []),
      );
      expect(repository.undoTaskOrganization(second.undo), 0);
      stored = repository.findById(task.id)!;
      expect(stored.projectId, otherProject.id);
      expect(stored.dueDate, today);
    },
  );

  test(
    'occurrence reschedule updates explicit endDate and restores override',
    () {
      final database = QhDatabase.inMemory();
      addTearDown(database.close);
      final repository = TaskRepository(database);
      final today = dateOnly(DateTime.now());
      final tomorrow = addCalendarDays(today, 1);
      final series = repository.createTask(
        TaskDraft(
          title: '跨日重复',
          dueDate: today,
          endDate: addCalendarDays(today, 2),
          repeatKind: TaskRepeatKind.daily,
          repeatUntil: addCalendarDays(today, 5),
        ),
      );
      repository.setOccurrenceOverride(series.id, isoDate(today), {
        'endDate': isoDate(addCalendarDays(today, 3)),
      });

      final result = repository.rescheduleTasksWithUndo([
        (id: series.id, occurrenceDate: isoDate(today)),
      ], tomorrow);
      var stored = repository.findById(series.id)!;
      var instance =
          (stored.repeatConfig['instances'] as Map)[isoDate(today)] as Map;
      expect(instance['date'], isoDate(tomorrow));
      expect(instance['endDate'], isoDate(addCalendarDays(tomorrow, 3)));
      expect(stored.dueDate, today);

      repository.undoTaskOrganization(result.undo);
      stored = repository.findById(series.id)!;
      instance =
          (stored.repeatConfig['instances'] as Map)[isoDate(today)] as Map;
      expect(instance.containsKey('date'), isFalse);
      expect(instance['endDate'], isoDate(addCalendarDays(today, 3)));
    },
  );

  test('occurrence reschedule keeps an explicitly cleared endDate cleared', () {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final today = dateOnly(DateTime.now());
    final tomorrow = addCalendarDays(today, 1);
    final seriesEnd = addCalendarDays(today, 2);
    final series = repository.createTask(
      TaskDraft(
        title: '跨日重复',
        dueDate: today,
        endDate: seriesEnd,
        repeatKind: TaskRepeatKind.daily,
        repeatUntil: addCalendarDays(today, 5),
      ),
    );
    repository.setOccurrenceOverride(series.id, isoDate(today), {
      'endDate': '',
    });
    expect(
      RecurrenceProjector.occurrenceAt(
        repository.findById(series.id)!,
        today,
      )?.endDate,
      isNull,
    );

    final result = repository.rescheduleTasksWithUndo([
      (id: series.id, occurrenceDate: isoDate(today)),
    ], tomorrow);
    expect(result.changed, 1);
    var stored = repository.findById(series.id)!;
    expect(stored.dueDate, today);
    expect(stored.endDate, seriesEnd);
    var override =
        (stored.repeatConfig['instances'] as Map)[isoDate(today)] as Map;
    expect(override['date'], isoDate(tomorrow));
    expect(override.containsKey('endDate'), isTrue);
    expect(override['endDate'], '');
    var projected = RecurrenceProjector.occurrenceAt(stored, today);
    expect(projected?.dueDate, tomorrow);
    expect(projected?.endDate, isNull);
    final untouched = RecurrenceProjector.occurrenceAt(stored, tomorrow);
    expect(untouched?.dueDate, tomorrow);
    expect(untouched?.endDate, addCalendarDays(today, 3));

    expect(repository.undoTaskOrganization(result.undo), 1);
    stored = repository.findById(series.id)!;
    expect(stored.dueDate, today);
    expect(stored.endDate, seriesEnd);
    override = (stored.repeatConfig['instances'] as Map)[isoDate(today)] as Map;
    expect(override, {'endDate': ''});
    projected = RecurrenceProjector.occurrenceAt(stored, today);
    expect(projected?.dueDate, today);
    expect(projected?.endDate, isNull);
  });

  test(
    'occurrence reschedule keeps synced null endDate clear and undo restores it',
    () {
      final database = QhDatabase.inMemory();
      addTearDown(database.close);
      final repository = TaskRepository(database);
      final today = dateOnly(DateTime.now());
      final tomorrow = addCalendarDays(today, 1);
      final seriesEnd = addCalendarDays(today, 2);
      final series = repository.createTask(
        TaskDraft(
          title: '同步清空结束日期',
          dueDate: today,
          endDate: seriesEnd,
          repeatKind: TaskRepeatKind.daily,
          repeatUntil: addCalendarDays(today, 5),
          repeatConfig: {
            'instances': {
              isoDate(today): {'endDate': null},
            },
          },
        ),
      );
      expect(
        RecurrenceProjector.occurrenceAt(
          repository.findById(series.id)!,
          today,
        )?.endDate,
        isNull,
      );

      final result = repository.rescheduleTasksWithUndo([
        (id: series.id, occurrenceDate: isoDate(today)),
      ], tomorrow);
      expect(result.changed, 1);
      var stored = repository.findById(series.id)!;
      expect(stored.dueDate, today);
      expect(stored.endDate, seriesEnd);
      var override =
          (stored.repeatConfig['instances'] as Map)[isoDate(today)] as Map;
      expect(override['date'], isoDate(tomorrow));
      expect(override.containsKey('endDate'), isTrue);
      expect(override['endDate'], isNull);
      var projected = RecurrenceProjector.occurrenceAt(stored, today);
      expect(projected?.dueDate, tomorrow);
      expect(projected?.endDate, isNull);

      expect(repository.undoTaskOrganization(result.undo), 1);
      stored = repository.findById(series.id)!;
      expect(stored.dueDate, today);
      expect(stored.endDate, seriesEnd);
      override =
          (stored.repeatConfig['instances'] as Map)[isoDate(today)] as Map;
      expect(override, {'endDate': null});
      projected = RecurrenceProjector.occurrenceAt(stored, today);
      expect(projected?.dueDate, today);
      expect(projected?.endDate, isNull);
    },
  );

  test(
    'occurrence reschedule preserves inherited span without touching series',
    () {
      final database = QhDatabase.inMemory();
      addTearDown(database.close);
      final repository = TaskRepository(database);
      final today = dateOnly(DateTime.now());
      final tomorrow = addCalendarDays(today, 1);
      final seriesEnd = addCalendarDays(today, 2);
      final series = repository.createTask(
        TaskDraft(
          title: '继承跨日重复',
          dueDate: today,
          endDate: seriesEnd,
          repeatKind: TaskRepeatKind.daily,
          repeatUntil: addCalendarDays(today, 5),
        ),
      );

      final result = repository.rescheduleTasksWithUndo([
        (id: series.id, occurrenceDate: isoDate(today)),
      ], tomorrow);
      expect(result.changed, 1);
      var stored = repository.findById(series.id)!;
      expect(stored.dueDate, today);
      expect(stored.endDate, seriesEnd);
      var override =
          (stored.repeatConfig['instances'] as Map)[isoDate(today)] as Map;
      expect(override['date'], isoDate(tomorrow));
      expect(override['endDate'], isoDate(addCalendarDays(tomorrow, 2)));
      var projected = RecurrenceProjector.occurrenceAt(stored, today);
      expect(projected?.dueDate, tomorrow);
      expect(projected?.endDate, addCalendarDays(tomorrow, 2));
      final untouched = RecurrenceProjector.occurrenceAt(stored, tomorrow);
      expect(untouched?.dueDate, tomorrow);
      expect(untouched?.endDate, addCalendarDays(today, 3));

      expect(repository.undoTaskOrganization(result.undo), 1);
      stored = repository.findById(series.id)!;
      expect(
        (stored.repeatConfig['instances'] as Map?)?.containsKey(
              isoDate(today),
            ) ??
            false,
        isFalse,
      );
      projected = RecurrenceProjector.occurrenceAt(stored, today);
      expect(projected?.dueDate, today);
      expect(projected?.endDate, seriesEnd);
    },
  );

  test('moving a series sanitizes inherited overrides and filters labels', () {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final today = dateOnly(DateTime.now());
    final source = repository.createProject(name: '来源');
    final target = repository.createProject(name: '目标');
    final sourceTag = repository.saveTag(projectId: source.id, name: '同名标签');
    final targetTag = repository.saveTag(projectId: target.id, name: '同名标签');
    final targetOnlyTag = repository.saveTag(
      projectId: target.id,
      name: '目标标签',
    );
    final deletedTargetTag = repository.saveTag(
      projectId: target.id,
      name: '已删标签',
    );
    repository.deleteTag(deletedTargetTag.id);
    const softDeletedTagId = 'soft-deleted-target';
    repository.saveOrganizerDocument(
      kind: 'tag',
      id: softDeletedTagId,
      data: {
        'projectId': target.id,
        'name': '同步已删',
        'color': '#4D6EF5',
        'deleted': true,
      },
    );
    repository.saveOrganizerDocument(
      kind: 'boardColumns',
      id: target.id,
      data: const {
        'columns': [
          {'id': 'doing', 'name': '进行中', 'sort': 0},
          {'id': 'shared_col', 'name': '共享列', 'sort': 10},
        ],
      },
    );
    final firstDate = isoDate(today);
    final secondDate = isoDate(addCalendarDays(today, 1));
    final thirdDate = isoDate(addCalendarDays(today, 2));
    final task = repository.createTask(
      TaskDraft(
        title: '继承任务',
        projectId: source.id,
        labels: [
          sourceTag.id,
          sourceTag.name,
          targetTag.id,
          targetOnlyTag.id,
          deletedTargetTag.id,
          softDeletedTagId,
        ],
        kanbanColumnId: 'shared_col',
        dueDate: today,
        repeatKind: TaskRepeatKind.daily,
        repeatConfig: {
          'instances': {
            firstDate: {
              'tagIds': [
                sourceTag.id,
                sourceTag.name,
                targetTag.id,
                deletedTargetTag.id,
                softDeletedTagId,
              ],
              'kanbanStatus': 'legacy_custom',
            },
            secondDate: {
              'projectId': target.id,
              'tagIds': [sourceTag.id],
              'kanbanStatus': 'legacy_custom',
            },
            thirdDate: {
              'tagIds': [sourceTag.name, targetTag.id],
              'kanbanStatus': 'shared_col',
            },
          },
        },
      ),
    );
    repository.saveTask(task.copyWith(sortOrder: 2048));

    expect(
      repository.moveTasksToProject([
        (id: task.id, occurrenceDate: null),
      ], target.id),
      1,
    );
    final stored = repository.findById(task.id)!;
    expect(stored.projectId, target.id);
    expect(stored.labels, unorderedEquals([targetTag.id, targetOnlyTag.id]));
    expect(stored.kanbanColumnId, 'shared_col');
    expect(stored.sortOrder, 0);
    final instances = stored.repeatConfig['instances'] as Map;
    final first = instances[firstDate] as Map;
    expect(first['tagIds'], [targetTag.id]);
    expect(first.containsKey('kanbanStatus'), isTrue);
    expect(first['kanbanStatus'], '');
    final second = instances[secondDate] as Map;
    expect(second['projectId'], target.id);
    expect(second['tagIds'], [sourceTag.id]);
    expect(second['kanbanStatus'], 'legacy_custom');
    final third = instances[thirdDate] as Map;
    expect(third['tagIds'], [targetTag.id]);
    expect(third['kanbanStatus'], 'shared_col');
    final firstOccurrence = RecurrenceProjector.occurrenceAt(stored, today)!;
    expect(firstOccurrence.kanbanColumnId, '');
    final thirdOccurrence = RecurrenceProjector.occurrenceAt(
      stored,
      addCalendarDays(today, 2),
    )!;
    expect(thirdOccurrence.labels, [targetTag.id]);
    expect(thirdOccurrence.kanbanColumnId, 'shared_col');
  });

  test('moving one occurrence filters its effective labels', () {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final today = dateOnly(DateTime.now());
    final source = repository.createProject(name: '来源');
    final target = repository.createProject(name: '目标');
    final sourceTag = repository.saveTag(projectId: source.id, name: '共享');
    final targetTag = repository.saveTag(projectId: target.id, name: '共享');
    repository.saveOrganizerDocument(
      kind: 'boardColumns',
      id: target.id,
      data: const {
        'columns': [
          {'id': 'doing', 'name': '进行中', 'sort': 0},
          {'id': 'shared_col', 'name': '共享列', 'sort': 10},
        ],
      },
    );
    final firstDate = isoDate(today);
    final secondDate = isoDate(addCalendarDays(today, 1));
    final thirdDate = isoDate(addCalendarDays(today, 2));
    final task = repository.createTask(
      TaskDraft(
        title: '单次移动',
        projectId: source.id,
        labels: [targetTag.id],
        kanbanColumnId: 'doing',
        dueDate: today,
        repeatKind: TaskRepeatKind.daily,
        repeatUntil: addCalendarDays(today, 4),
        repeatConfig: {
          'instances': {
            firstDate: {
              'tagIds': [sourceTag.id, sourceTag.name],
              'kanbanStatus': 'legacy_custom',
            },
            secondDate: {
              'tagIds': [targetTag.id, sourceTag.name],
              'kanbanStatus': 'shared_col',
            },
            thirdDate: {
              'projectId': target.id,
              'tagIds': [sourceTag.id],
              'kanbanStatus': 'legacy_custom',
            },
          },
        },
      ),
    );

    expect(
      repository.moveTasksToProject([
        (id: task.id, occurrenceDate: firstDate),
      ], target.id),
      1,
    );
    var stored = repository.findById(task.id)!;
    expect(stored.projectId, source.id);
    expect(stored.labels, [targetTag.id]);
    expect(stored.kanbanColumnId, 'doing');
    final firstInstance =
        (stored.repeatConfig['instances'] as Map)[firstDate] as Map;
    expect(firstInstance['projectId'], target.id);
    expect(firstInstance['tagIds'], isEmpty);
    expect(firstInstance['kanbanStatus'], '');
    final firstOccurrence = RecurrenceProjector.occurrenceAt(stored, today)!;
    expect(firstOccurrence.projectId, target.id);
    expect(firstOccurrence.labels, isEmpty);
    expect(firstOccurrence.kanbanColumnId, '');

    expect(
      repository.moveTasksToProject([
        (id: task.id, occurrenceDate: secondDate),
      ], target.id),
      1,
    );
    stored = repository.findById(task.id)!;
    final secondInstance =
        (stored.repeatConfig['instances'] as Map)[secondDate] as Map;
    expect(secondInstance['projectId'], target.id);
    expect(secondInstance['tagIds'], [targetTag.id]);
    expect(secondInstance['kanbanStatus'], 'shared_col');
    final secondOccurrence = RecurrenceProjector.occurrenceAt(
      stored,
      addCalendarDays(today, 1),
    )!;
    expect(secondOccurrence.labels, [targetTag.id]);
    expect(secondOccurrence.kanbanColumnId, 'shared_col');

    expect(
      repository.moveTasksToProject([
        (id: task.id, occurrenceDate: thirdDate),
      ], target.id),
      0,
    );
    stored = repository.findById(task.id)!;
    final thirdInstance =
        (stored.repeatConfig['instances'] as Map)[thirdDate] as Map;
    expect(thirdInstance['projectId'], target.id);
    expect(thirdInstance['tagIds'], [sourceTag.id]);
    expect(thirdInstance['kanbanStatus'], 'legacy_custom');
  });

  test('moving a task keeps only valid target tags and board columns', () {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final today = dateOnly(DateTime.now());
    final source = repository.createProject(name: '来源');
    final target = repository.createProject(name: '目标');
    final defaultTarget = repository.createProject(name: '默认列目标');
    final sourceTag = repository.saveTag(projectId: source.id, name: '同名');
    final targetTag = repository.saveTag(projectId: target.id, name: '同名');
    final targetValidTag = repository.saveTag(
      projectId: target.id,
      name: '目标有效',
    );
    final deletedTargetTag = repository.saveTag(
      projectId: target.id,
      name: '目标已删',
    );
    repository.deleteTag(deletedTargetTag.id);
    repository.saveOrganizerDocument(
      kind: 'boardColumns',
      id: target.id,
      data: const {
        'columns': [
          {'id': 'doing', 'name': '进行中', 'sort': 0},
          {'id': 'shared_col', 'name': '共享列', 'sort': 10},
        ],
      },
    );
    final kept = repository.createTask(
      TaskDraft(
        title: '保留目标标签与列',
        projectId: source.id,
        labels: [
          sourceTag.id,
          sourceTag.name,
          targetTag.id,
          targetValidTag.id,
          deletedTargetTag.id,
        ],
        kanbanColumnId: 'shared_col',
        dueDate: today,
      ),
    );
    repository.saveTask(kept.copyWith(sortOrder: 2048));
    final cleared = repository.createTask(
      TaskDraft(
        title: '清除旧标签与列',
        projectId: source.id,
        labels: [sourceTag.id, sourceTag.name],
        kanbanColumnId: 'short_term',
        dueDate: today,
      ),
    );
    repository.saveTask(cleared.copyWith(sortOrder: 4096));
    final defaultColumnTask = repository.createTask(
      TaskDraft(
        title: '默认列任务',
        projectId: source.id,
        kanbanColumnId: 'short_term',
      ),
    );

    expect(
      repository.moveTasksToProject([
        (id: kept.id, occurrenceDate: null),
        (id: cleared.id, occurrenceDate: null),
      ], target.id),
      2,
    );
    var stored = repository.findById(kept.id)!;
    expect(stored.projectId, target.id);
    expect(stored.labels, unorderedEquals([targetTag.id, targetValidTag.id]));
    expect(stored.kanbanColumnId, 'shared_col');
    expect(stored.sortOrder, 0);
    stored = repository.findById(cleared.id)!;
    expect(stored.projectId, target.id);
    expect(stored.labels, isEmpty);
    expect(stored.kanbanColumnId, isEmpty);
    expect(stored.sortOrder, 0);
    expect(
      repository.moveTasksToProject([
        (id: kept.id, occurrenceDate: null),
      ], target.id),
      0,
    );
    expect(
      repository.moveTasksToProject([
        (id: defaultColumnTask.id, occurrenceDate: null),
      ], defaultTarget.id),
      1,
    );
    stored = repository.findById(defaultColumnTask.id)!;
    expect(stored.projectId, defaultTarget.id);
    expect(stored.kanbanColumnId, 'short_term');
    expect(
      () => repository.moveTasksToProject([
        (id: kept.id, occurrenceDate: null),
      ], 'missing-project'),
      throwsA(isA<TaskValidationException>()),
    );
  });

  test('moving terminal occurrences does not reopen them', () {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final today = dateOnly(DateTime.now());
    final source = repository.createProject(name: '来源');
    final target = repository.createProject(name: '目标');
    repository.saveOrganizerDocument(
      kind: 'boardColumns',
      id: target.id,
      data: const {
        'columns': [
          {'id': 'doing', 'name': '进行中', 'sort': 0},
          {'id': 'shared_col', 'name': '共享列', 'sort': 10},
        ],
      },
    );
    final abandonedDate = isoDate(addCalendarDays(today, 1));
    final completedDate = isoDate(addCalendarDays(today, 2));
    final task = repository.createTask(
      TaskDraft(
        title: '终态循环',
        projectId: source.id,
        dueDate: today,
        repeatKind: TaskRepeatKind.daily,
        repeatUntil: addCalendarDays(today, 4),
      ),
    );
    repository.setOccurrenceOverride(task.id, abandonedDate, {
      'kanbanStatus': 'abandoned',
    });
    repository.setOccurrenceCompleted(task.id, completedDate, true);
    expect(
      RecurrenceProjector.occurrenceAt(
        repository.findById(task.id)!,
        addCalendarDays(today, 1),
      )?.status,
      TaskStatus.cancelled,
    );
    expect(
      RecurrenceProjector.occurrenceAt(
        repository.findById(task.id)!,
        addCalendarDays(today, 2),
      )?.completed,
      isTrue,
    );

    expect(
      repository.moveTasksToProject([
        (id: task.id, occurrenceDate: abandonedDate),
        (id: task.id, occurrenceDate: completedDate),
      ], target.id),
      2,
    );
    final stored = repository.findById(task.id)!;
    final instances = stored.repeatConfig['instances'] as Map;
    final abandoned = instances[abandonedDate] as Map;
    expect(abandoned['projectId'], target.id);
    expect(abandoned['kanbanStatus'], 'abandoned');
    final abandonedOccurrence = RecurrenceProjector.occurrenceAt(
      stored,
      addCalendarDays(today, 1),
    )!;
    expect(abandonedOccurrence.projectId, target.id);
    expect(abandonedOccurrence.status, TaskStatus.cancelled);
    expect(abandonedOccurrence.isOpen, isFalse);
    final completedOccurrence = RecurrenceProjector.occurrenceAt(
      stored,
      addCalendarDays(today, 2),
    )!;
    expect(completedOccurrence.projectId, target.id);
    expect(completedOccurrence.completed, isTrue);
    expect(completedOccurrence.status, TaskStatus.completed);
  });

  test(
    'moving one occurrence preserves an explicit null kanbanStatus clear',
    () {
      final database = QhDatabase.inMemory();
      addTearDown(database.close);
      final repository = TaskRepository(database);
      final today = dateOnly(DateTime.now());
      final source = repository.createProject(name: '来源');
      final target = repository.createProject(name: '目标');
      repository.saveOrganizerDocument(
        kind: 'boardColumns',
        id: target.id,
        data: const {
          'columns': [
            {'id': 'doing', 'name': '进行中', 'sort': 0},
            {'id': 'shared_col', 'name': '共享列', 'sort': 10},
          ],
        },
      );
      final firstDate = isoDate(today);
      final siblingDate = isoDate(addCalendarDays(today, 1));
      final emptyDate = isoDate(addCalendarDays(today, 2));
      final series = repository.createTask(
        TaskDraft(
          title: '空列单次',
          projectId: source.id,
          kanbanColumnId: 'shared_col',
          dueDate: today,
          repeatKind: TaskRepeatKind.daily,
          repeatUntil: addCalendarDays(today, 4),
          repeatConfig: {
            'instances': {
              firstDate: {'kanbanStatus': null},
              siblingDate: {'kanbanStatus': null},
              emptyDate: {'kanbanStatus': ''},
            },
          },
        ),
      );

      expect(
        repository.moveTasksToProject([
          (id: series.id, occurrenceDate: firstDate),
        ], target.id),
        1,
      );
      var stored = repository.findById(series.id)!;
      expect(stored.projectId, source.id);
      expect(stored.kanbanColumnId, 'shared_col');
      var instances = stored.repeatConfig['instances'] as Map;
      final moved = instances[firstDate] as Map;
      expect(moved['projectId'], target.id);
      expect(moved.containsKey('kanbanStatus'), isTrue);
      expect(moved['kanbanStatus'], '');
      final movedOccurrence = RecurrenceProjector.occurrenceAt(stored, today)!;
      expect(movedOccurrence.projectId, target.id);
      expect(movedOccurrence.kanbanColumnId, '');
      expect(instances[siblingDate], {'kanbanStatus': null});
      expect(
        RecurrenceProjector.occurrenceAt(
          stored,
          addCalendarDays(today, 1),
        )?.projectId,
        source.id,
      );

      expect(
        repository.moveTasksToProject([
          (id: series.id, occurrenceDate: emptyDate),
        ], target.id),
        1,
      );
      stored = repository.findById(series.id)!;
      instances = stored.repeatConfig['instances'] as Map;
      final movedEmpty = instances[emptyDate] as Map;
      expect(movedEmpty['projectId'], target.id);
      expect(movedEmpty['kanbanStatus'], '');
      expect(
        RecurrenceProjector.occurrenceAt(
          stored,
          addCalendarDays(today, 2),
        )?.kanbanColumnId,
        '',
      );
      expect(instances[siblingDate], {'kanbanStatus': null});
    },
  );

  test(
    'moving a series preserves explicit null kanbanStatus on inherited instances',
    () {
      final database = QhDatabase.inMemory();
      addTearDown(database.close);
      final repository = TaskRepository(database);
      final today = dateOnly(DateTime.now());
      final source = repository.createProject(name: '来源');
      final target = repository.createProject(name: '目标');
      final other = repository.createProject(name: '其他');
      repository.saveOrganizerDocument(
        kind: 'boardColumns',
        id: target.id,
        data: const {
          'columns': [
            {'id': 'doing', 'name': '进行中', 'sort': 0},
            {'id': 'shared_col', 'name': '共享列', 'sort': 10},
          ],
        },
      );
      final clearedDate = isoDate(addCalendarDays(today, 1));
      final inheritedDate = isoDate(addCalendarDays(today, 2));
      final emptyDate = isoDate(addCalendarDays(today, 3));
      final explicitDate = isoDate(addCalendarDays(today, 4));
      final series = repository.createTask(
        TaskDraft(
          title: '空列系列',
          projectId: source.id,
          kanbanColumnId: 'shared_col',
          dueDate: today,
          repeatKind: TaskRepeatKind.daily,
          repeatUntil: addCalendarDays(today, 5),
          repeatConfig: {
            'instances': {
              clearedDate: {'kanbanStatus': null},
              inheritedDate: {'title': '继承标题'},
              emptyDate: {'kanbanStatus': ''},
              explicitDate: {'projectId': other.id, 'kanbanStatus': null},
            },
          },
        ),
      );

      expect(
        repository.moveTasksToProject([
          (id: series.id, occurrenceDate: null),
        ], target.id),
        1,
      );
      final stored = repository.findById(series.id)!;
      expect(stored.projectId, target.id);
      expect(stored.kanbanColumnId, 'shared_col');
      final instances = stored.repeatConfig['instances'] as Map;
      final cleared = instances[clearedDate] as Map;
      expect(cleared.containsKey('kanbanStatus'), isTrue);
      expect(cleared['kanbanStatus'], '');
      expect(
        RecurrenceProjector.occurrenceAt(
          stored,
          addCalendarDays(today, 1),
        )?.kanbanColumnId,
        '',
      );
      final inherited = instances[inheritedDate] as Map;
      expect(inherited.containsKey('kanbanStatus'), isFalse);
      final inheritedOccurrence = RecurrenceProjector.occurrenceAt(
        stored,
        addCalendarDays(today, 2),
      )!;
      expect(inheritedOccurrence.kanbanColumnId, 'shared_col');
      expect(inheritedOccurrence.title, '继承标题');
      final empty = instances[emptyDate] as Map;
      expect(empty['kanbanStatus'], '');
      expect(
        RecurrenceProjector.occurrenceAt(
          stored,
          addCalendarDays(today, 3),
        )?.kanbanColumnId,
        '',
      );
      expect(instances[explicitDate], {
        'projectId': other.id,
        'kanbanStatus': null,
      });
      final explicitOccurrence = RecurrenceProjector.occurrenceAt(
        stored,
        addCalendarDays(today, 4),
      )!;
      expect(explicitOccurrence.projectId, other.id);
    },
  );

  test(
    'occurrence board column moves atomically and reopens completed series instances',
    () {
      final database = QhDatabase.inMemory();
      addTearDown(database.close);
      final repository = TaskRepository(database);
      final today = dateOnly(DateTime.now());
      final date = isoDate(today);
      final series = repository.createTask(
        TaskDraft(
          title: '看板循环',
          dueDate: today,
          repeatKind: TaskRepeatKind.daily,
          repeatUntil: addCalendarDays(today, 3),
        ),
      );

      final completed = repository.moveOccurrenceToColumn(
        series.id,
        date,
        'completed',
      );
      expect(completed.completedOccurrences, {date});
      expect(completed.occurrenceRevisions[date], 1);
      final completedInstance =
          (completed.repeatConfig['instances'] as Map?)?[date] as Map?;
      expect(completedInstance?.containsKey('completed') ?? false, isFalse);
      expect(
        RecurrenceProjector.projectRange(
          [completed],
          start: today,
          end: today,
        ).single.completed,
        isTrue,
      );

      repository.setCompleted(series.id, true);
      final reopened = repository.moveOccurrenceToColumn(series.id, date, '');
      final reopenedInstance =
          (reopened.repeatConfig['instances'] as Map)[date] as Map;
      expect(reopenedInstance['completed'], isFalse);
      expect(
        RecurrenceProjector.projectRange(
          [reopened],
          start: today,
          end: today,
        ).single.completed,
        isFalse,
      );
    },
  );

  test('sync echoed instance completion can be cleared', () {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final today = dateOnly(DateTime.now());
    final series = repository.createTask(
      TaskDraft(
        title: '同步回显',
        dueDate: today,
        repeatKind: TaskRepeatKind.daily,
      ),
    );
    repository.saveTask(
      series.copyWith(
        repeatConfig: {
          'instances': {
            isoDate(today): {'completed': true},
          },
        },
      ),
    );
    expect(
      RecurrenceProjector.projectRange(
        [repository.findById(series.id)!],
        start: today,
        end: today,
      ).single.completed,
      isTrue,
    );
    final reopened = repository.setOccurrenceCompleted(
      series.id,
      isoDate(today),
      false,
    );
    expect(reopened.completedOccurrences, isEmpty);
    expect(
      RecurrenceProjector.projectRange(
        [reopened],
        start: today,
        end: today,
      ).single.completed,
      isFalse,
    );
  });

  test(
    'trash restore requires a valid destination and batch purge is undoable',
    () {
      final database = QhDatabase.inMemory();
      addTearDown(database.close);
      final repository = TaskRepository(database);
      final project = repository.createProject(name: '将归档');
      final task = repository.createTask(
        TaskDraft(title: '恢复任务', projectId: project.id),
      );
      repository.updateProject(id: project.id, archived: true);
      repository.moveToTrash(task.id);
      expect(
        () => repository.restoreFromTrash(task.id),
        throwsA(isA<TaskValidationException>()),
      );
      final restored = repository.restoreFromTrash(task.id, projectId: 'inbox');
      expect(restored.projectId, 'inbox');
      expect(restored.deletedAt, isNull);

      final first = repository.createTask(const TaskDraft(title: '批量甲'));
      final second = repository.createTask(const TaskDraft(title: '批量乙'));
      repository.moveToTrash(first.id);
      repository.moveToTrash(second.id);
      final purged = repository.purgeTasksFromTrash([first.id, second.id]);
      expect(purged, hasLength(2));
      expect(repository.listTrash(), isEmpty);
      repository.restorePurgedTasks(purged);
      expect(repository.listTrash().map((item) => item.id), {
        first.id,
        second.id,
      });
    },
  );

  test('manual sort isolates parent, pinned and filtered sibling groups', () {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final pinned = repository.createTask(
      const TaskDraft(title: '置顶', pinned: true),
    );
    final parent = repository.createTask(const TaskDraft(title: '父任务'));
    final child = repository.createTask(
      TaskDraft(title: '子任务', parentId: parent.id),
    );
    final sibling = repository.createTask(const TaskDraft(title: '同级任务'));
    final otherChild = repository.createTask(
      TaskDraft(title: '另一个子任务', parentId: parent.id),
    );
    for (final (index, task) in [
      pinned,
      parent,
      child,
      sibling,
      otherChild,
    ].indexed) {
      repository.saveTask(task.copyWith(sortOrder: (index + 1) * 1024));
    }
    final pinnedOrder = repository.findById(pinned.id)!.sortOrder;

    expect(
      () => repository.moveTaskRelative(child.id, sibling.id, before: true),
      throwsA(isA<TaskValidationException>()),
    );
    repository.moveTaskRelative(sibling.id, parent.id, before: true);
    repository.moveTaskRelative(otherChild.id, child.id, before: true);
    expect(repository.findById(pinned.id)!.sortOrder, pinnedOrder);
    expect(
      repository.findById(sibling.id)!.sortOrder,
      lessThan(repository.findById(parent.id)!.sortOrder),
    );
    expect(
      repository.findById(otherChild.id)!.sortOrder,
      lessThan(repository.findById(child.id)!.sortOrder),
    );

    final ordered = tasksInManualOrder(repository.listActive());
    expect(ordered.first.id, pinned.id);
    expect(
      ordered.indexWhere((task) => task.id == parent.id),
      lessThan(ordered.indexWhere((task) => task.id == child.id)),
    );
    expect(
      ordered.indexWhere((task) => task.id == parent.id),
      lessThan(ordered.indexWhere((task) => task.id == otherChild.id)),
    );
  });

  test('manual reorder keeps hidden siblings and ignores no-op moves', () {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final hidden = repository.createTask(const TaskDraft(title: '隐藏'));
    final first = repository.createTask(const TaskDraft(title: '可见甲'));
    final second = repository.createTask(const TaskDraft(title: '可见乙'));
    repository.saveTask(hidden.copyWith(sortOrder: 1024));
    repository.saveTask(first.copyWith(sortOrder: 2048));
    repository.saveTask(second.copyWith(sortOrder: 3072));

    repository.moveTaskRelative(second.id, first.id, before: true);

    final ordered = tasksInManualOrder(
      repository.listActive(),
    ).map((task) => task.id).toList();
    expect(ordered, [hidden.id, second.id, first.id]);
    expect(repository.findById(hidden.id)!.sortOrder, 1024);

    final mutationsBefore = repository.pendingMutations().length;
    final moved = repository.moveTaskRelative(
      first.id,
      second.id,
      before: false,
    );
    expect(moved.sortOrder, repository.findById(first.id)!.sortOrder);
    expect(repository.pendingMutations().length, mutationsBefore);
  });

  test('manual reorder group updates stay in one transaction', () {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final first = repository.createTask(const TaskDraft(title: '甲'));
    final second = repository.createTask(const TaskDraft(title: '乙'));
    final third = repository.createTask(const TaskDraft(title: '丙'));
    repository.saveTask(first.copyWith(sortOrder: 1));
    repository.saveTask(second.copyWith(sortOrder: 2));
    repository.saveTask(third.copyWith(sortOrder: 3));
    database.raw.execute('''
      CREATE TRIGGER fail_sort_outbox BEFORE INSERT ON sync_outbox
      WHEN NEW.entity_id = '${second.id}'
      BEGIN
        SELECT RAISE(ABORT, 'outbox unavailable');
      END
    ''');
    final before = repository.pendingMutations().length;

    expect(
      () => repository.moveTaskRelative(third.id, second.id, before: true),
      throwsA(anything),
    );

    expect(repository.pendingMutations().length, before);
    expect(repository.findById(first.id)!.sortOrder, 1);
    expect(repository.findById(second.id)!.sortOrder, 2);
    expect(repository.findById(third.id)!.sortOrder, 3);
  });

  test('manual reorder treats negative rank as zero boundary', () {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final first = repository.createTask(const TaskDraft(title: '负值'));
    final second = repository.createTask(const TaskDraft(title: '正值'));
    final moved = repository.createTask(const TaskDraft(title: '插入'));
    repository.saveTask(first.copyWith(sortOrder: -50));
    repository.saveTask(second.copyWith(sortOrder: 100));
    repository.saveTask(moved.copyWith(sortOrder: 1000));

    repository.moveTaskRelative(moved.id, second.id, before: true);

    expect(repository.findById(moved.id)!.sortOrder, 50);
  });

  test('completed and parent groups stay isolated during manual reorder', () {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final parent = repository.createTask(const TaskDraft(title: '父'));
    final open = repository.createTask(
      TaskDraft(title: '未完成子', parentId: parent.id),
    );
    final done = repository.createTask(
      TaskDraft(title: '已完成子', parentId: parent.id),
    );
    repository.setCompleted(done.id, true);
    repository.saveTask(parent.copyWith(sortOrder: 1024));
    repository.saveTask(open.copyWith(sortOrder: 2048));
    repository.saveTask(
      repository.findById(done.id)!.copyWith(sortOrder: 1024),
    );

    expect(
      () => repository.moveTaskRelative(open.id, done.id, before: true),
      throwsA(isA<TaskValidationException>()),
    );
    expect(
      () => repository.reorderTasks([parent.id, done.id]),
      throwsA(isA<TaskValidationException>()),
    );

    final ordered = tasksInManualOrder(repository.listActive());
    expect(ordered.last.id, done.id);
    expect(
      ordered.indexWhere((task) => task.id == parent.id),
      lessThan(ordered.indexWhere((task) => task.id == open.id)),
    );
  });

  test('manual order keeps hidden parents above their visible children', () {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final parent = repository.createTask(const TaskDraft(title: '隐藏父'));
    final child = repository.createTask(
      TaskDraft(title: '可见子', parentId: parent.id),
    );
    final root = repository.createTask(const TaskDraft(title: '可见根'));
    repository.saveTask(parent.copyWith(sortOrder: 1024));
    repository.saveTask(root.copyWith(sortOrder: 2048));
    repository.saveTask(child.copyWith(sortOrder: 3072));
    final all = repository.listActive();

    final ordered = tasksInManualOrderForVisible(
      all,
      all.where((task) => task.id != parent.id),
    );

    expect(ordered.map((task) => task.id), [child.id, root.id]);
  });

  test('group reorder preserves hidden prefix siblings', () {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final hidden = repository.createTask(const TaskDraft(title: '隐藏首项'));
    final first = repository.createTask(const TaskDraft(title: '可见甲'));
    final second = repository.createTask(const TaskDraft(title: '可见乙'));
    repository.saveTask(hidden.copyWith(sortOrder: 1024));
    repository.saveTask(first.copyWith(sortOrder: 2048));
    repository.saveTask(second.copyWith(sortOrder: 3072));

    repository.reorderTaskGroup([second.id, first.id]);

    expect(tasksInManualOrder(repository.listActive()).map((task) => task.id), [
      hidden.id,
      second.id,
      first.id,
    ]);
    expect(repository.findById(hidden.id)!.sortOrder, 1024);
  });

  test('manual reorder bypasses a full safe-integer tail with compaction', () {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final first = repository.createTask(
      const TaskDraft(title: '首位'),
      id: 'manual-max-first',
    );
    final last = repository.createTask(
      const TaskDraft(title: '末位'),
      id: 'manual-max-last',
    );
    repository.saveTask(first.copyWith(sortOrder: 1));
    repository.saveTask(last.copyWith(sortOrder: 9007199254740991));

    repository.moveTaskRelative(first.id, last.id, before: false);

    expect(repository.findById(last.id)!.sortOrder, 1024);
    expect(repository.findById(first.id)!.sortOrder, 2048);
  });

  test('manual reorder compacts only changed zero-tail siblings', () {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final ranked = repository.createTask(
      const TaskDraft(title: '有序'),
      id: 'manual-zero-a',
    );
    final moved = repository.createTask(
      const TaskDraft(title: '乙'),
      id: 'manual-zero-b',
    );
    final anchor = repository.createTask(
      const TaskDraft(title: '丙'),
      id: 'manual-zero-c',
    );
    repository.saveTask(ranked.copyWith(sortOrder: 1024));

    repository.moveTaskRelative(moved.id, anchor.id, before: false);

    expect(repository.findById(ranked.id)!.sortOrder, 1024);
    expect(repository.findById(anchor.id)!.sortOrder, 2048);
    expect(repository.findById(moved.id)!.sortOrder, 3072);
  });

  test('manual visible order keeps repeat instances grouped by date', () {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final repeated = repository.createTask(
      const TaskDraft(title: '重复'),
      id: 'manual-repeat',
    );
    final other = repository.createTask(
      const TaskDraft(title: '其他'),
      id: 'manual-other',
    );
    repository.saveTask(repeated.copyWith(sortOrder: 1024));
    repository.saveTask(other.copyWith(sortOrder: 2048));
    final full = repository.listActive();
    final firstOccurrence = repeated.copyWith(occurrenceDate: '2026-12-21');
    final secondOccurrence = repeated.copyWith(occurrenceDate: '2026-12-22');

    final ordered = tasksInManualOrderForVisible(full, [
      secondOccurrence,
      other,
      firstOccurrence,
    ]);

    expect(
      ordered.map((task) => '${task.title}:${task.occurrenceDate ?? ''}'),
      ['重复:2026-12-21', '重复:2026-12-22', '其他:'],
    );
  });

  test('move to project undo restores fields and guards later edits', () {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final source = repository.createProject(name: '来源');
    final target = repository.createProject(name: '目标');
    final other = repository.createProject(name: '其他');
    final sourceTag = repository.saveTag(projectId: source.id, name: '来源标签');
    final targetTag = repository.saveTag(projectId: target.id, name: '目标标签');
    repository.saveOrganizerDocument(
      kind: 'boardColumns',
      id: target.id,
      data: const {
        'columns': [
          {'id': 'doing', 'name': '进行中', 'sort': 0},
        ],
      },
    );
    final today = dateOnly(DateTime.now());
    final task = repository.createTask(
      TaskDraft(
        title: '移动撤销',
        projectId: source.id,
        labels: [sourceTag.id, targetTag.id],
        kanbanColumnId: 'legacy',
        dueDate: today,
      ),
    );
    repository.saveTask(task.copyWith(sortOrder: 2048));

    final moved = repository.moveTasksToProjectWithUndo([
      (id: task.id, occurrenceDate: null),
    ], target.id);
    expect(moved.changed, 1);
    expect(moved.undo, hasLength(1));
    var stored = repository.findById(task.id)!;
    expect(stored.projectId, target.id);
    expect(stored.labels, unorderedEquals([targetTag.id]));
    expect(stored.kanbanColumnId, '');
    expect(stored.sortOrder, 0);

    repository.saveTask(stored.copyWith(title: '移动后改名'));
    expect(repository.undoTaskOrganization(moved.undo), 1);
    stored = repository.findById(task.id)!;
    expect(stored.title, '移动后改名');
    expect(stored.projectId, source.id);
    expect(stored.labels, unorderedEquals([sourceTag.id, targetTag.id]));
    expect(stored.kanbanColumnId, 'legacy');
    expect(stored.sortOrder, 2048);

    final again = repository.moveTasksToProjectWithUndo([
      (id: task.id, occurrenceDate: null),
    ], target.id);
    expect(again.changed, 1);
    repository.saveTask(
      repository.findById(task.id)!.copyWith(projectId: other.id),
    );
    expect(repository.undoTaskOrganization(again.undo), 0);
    expect(repository.findById(task.id)!.projectId, other.id);
  });

  test('occurrence move undo restores the repeat config snapshot', () {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final source = repository.createProject(name: '来源');
    final target = repository.createProject(name: '目标');
    repository.saveOrganizerDocument(
      kind: 'boardColumns',
      id: target.id,
      data: const {
        'columns': [
          {'id': 'doing', 'name': '进行中', 'sort': 0},
        ],
      },
    );
    final today = dateOnly(DateTime.now());
    final date = isoDate(today);
    final secondDate = isoDate(addCalendarDays(today, 1));
    final keptDate = isoDate(addCalendarDays(today, 2));
    final series = repository.createTask(
      TaskDraft(
        title: '单次移动撤销',
        projectId: source.id,
        dueDate: today,
        repeatKind: TaskRepeatKind.daily,
        repeatUntil: addCalendarDays(today, 4),
        repeatConfig: {
          'instances': {
            date: {'kanbanStatus': null},
            secondDate: {'title': '移动标题'},
            keptDate: {'title': '保留标题'},
          },
        },
      ),
    );
    final before = repository.findById(series.id)!;
    final result = repository.moveTasksToProjectWithUndo([
      (id: series.id, occurrenceDate: date),
      (id: series.id, occurrenceDate: secondDate),
    ], target.id);
    expect(result.changed, 2);
    expect(result.undo, hasLength(1));
    var stored = repository.findById(series.id)!;
    final movedInstances = stored.repeatConfig['instances'] as Map;
    expect((movedInstances[date] as Map)['projectId'], target.id);
    expect((movedInstances[secondDate] as Map)['projectId'], target.id);
    expect((movedInstances[keptDate] as Map)['projectId'], isNull);

    repository.saveTask(stored.copyWith(title: '单次改名'));
    expect(repository.undoTaskOrganization(result.undo), 1);
    stored = repository.findById(series.id)!;
    expect(stored.title, '单次改名');
    expect(stored.repeatConfig, equals(before.repeatConfig));
  });

  test('manual reorder undo restores sparse moves and ignores same id', () {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final first = repository.createTask(
      const TaskDraft(title: '首个'),
      id: 'undo-sparse-a',
    );
    final second = repository.createTask(
      const TaskDraft(title: '中间'),
      id: 'undo-sparse-b',
    );
    final third = repository.createTask(
      const TaskDraft(title: '末尾'),
      id: 'undo-sparse-c',
    );
    repository.saveTask(first.copyWith(sortOrder: 1024));
    repository.saveTask(second.copyWith(sortOrder: 2048));
    repository.saveTask(third.copyWith(sortOrder: 3072));

    final same = repository.moveTaskRelativeWithUndo(
      third.id,
      third.id,
      before: true,
    );
    expect(same.undo, isEmpty);
    final sparse = repository.moveTaskRelativeWithUndo(
      third.id,
      second.id,
      before: true,
    );
    expect(sparse.task.sortOrder, 1536);
    expect(sparse.undo, hasLength(1));
    expect(repository.findById(second.id)!.sortOrder, 2048);
    expect(repository.undoTaskOrganization(sparse.undo), 1);
    expect(repository.findById(third.id)!.sortOrder, 3072);
    expect(repository.findById(first.id)!.sortOrder, 1024);
    expect(repository.findById(second.id)!.sortOrder, 2048);
  });

  test('manual reorder compaction undo is atomic on concurrent edits', () {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final first = repository.createTask(
      const TaskDraft(title: '首个'),
      id: 'undo-dense-a',
    );
    final second = repository.createTask(
      const TaskDraft(title: '中间'),
      id: 'undo-dense-b',
    );
    final third = repository.createTask(
      const TaskDraft(title: '末尾'),
      id: 'undo-dense-c',
    );
    repository.saveTask(first.copyWith(sortOrder: 1));
    repository.saveTask(second.copyWith(sortOrder: 2));
    repository.saveTask(third.copyWith(sortOrder: 3));

    final compacted = repository.moveTaskRelativeWithUndo(
      third.id,
      second.id,
      before: true,
    );
    expect(compacted.undo, hasLength(3));
    expect(repository.findById(first.id)!.sortOrder, 1024);
    expect(repository.findById(third.id)!.sortOrder, 2048);
    expect(repository.findById(second.id)!.sortOrder, 3072);
    expect(repository.undoTaskOrganization(compacted.undo), 3);
    expect(repository.findById(first.id)!.sortOrder, 1);
    expect(repository.findById(second.id)!.sortOrder, 2);
    expect(repository.findById(third.id)!.sortOrder, 3);

    final again = repository.moveTaskRelativeWithUndo(
      third.id,
      second.id,
      before: true,
    );
    expect(again.undo, hasLength(3));
    repository.saveTask(
      repository.findById(first.id)!.copyWith(dueDate: DateTime(2026, 12, 21)),
    );
    expect(repository.undoTaskOrganization(again.undo), 0);
    expect(repository.findById(first.id)!.sortOrder, 1024);
    expect(repository.findById(third.id)!.sortOrder, 2048);
    expect(repository.findById(second.id)!.sortOrder, 3072);
  });

  test('batch reschedule undo is atomic when one task changed', () {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final today = dateOnly(DateTime.now());
    final tomorrow = addCalendarDays(today, 1);
    final first = repository.createTask(
      TaskDraft(title: '改期甲', dueDate: today),
    );
    final second = repository.createTask(
      TaskDraft(title: '改期乙', dueDate: today),
    );
    final result = repository.rescheduleTasksWithUndo([
      (id: first.id, occurrenceDate: null),
      (id: second.id, occurrenceDate: null),
    ], tomorrow);
    expect(result.changed, 2);
    expect(result.undo, hasLength(2));
    repository.saveTask(
      repository
          .findById(first.id)!
          .copyWith(dueDate: addCalendarDays(today, 2)),
    );

    expect(repository.undoTaskOrganization(result.undo), 0);
    expect(repository.findById(first.id)!.dueDate, addCalendarDays(today, 2));
    expect(repository.findById(second.id)!.dueDate, tomorrow);
  });

  test(
    'occurrence reschedule undo restores multiple instances in one series',
    () {
      final database = QhDatabase.inMemory();
      addTearDown(database.close);
      final repository = TaskRepository(database);
      final today = dateOnly(DateTime.now());
      final series = repository.createTask(
        TaskDraft(
          title: '多实例改期',
          dueDate: today,
          repeatKind: TaskRepeatKind.daily,
          repeatUntil: addCalendarDays(today, 4),
        ),
      );
      final before = repository.findById(series.id)!;
      final target = addCalendarDays(today, 2);
      final result = repository.rescheduleTasksWithUndo([
        (id: series.id, occurrenceDate: isoDate(today)),
        (id: series.id, occurrenceDate: isoDate(addCalendarDays(today, 1))),
      ], target);
      expect(result.changed, 2);
      expect(result.undo, hasLength(1));
      expect(repository.undoTaskOrganization(result.undo), 1);
      expect(
        repository.findById(series.id)!.repeatConfig,
        equals(before.repeatConfig),
      );
    },
  );

  test('batch organization rejects mixed series and occurrence selections', () {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final today = dateOnly(DateTime.now());
    final target = repository.createProject(name: '目标');
    final series = repository.createTask(
      TaskDraft(
        title: '混合选择',
        dueDate: today,
        repeatKind: TaskRepeatKind.daily,
        repeatUntil: addCalendarDays(today, 4),
      ),
    );
    final before = repository.findById(series.id)!;

    expect(
      () => repository.moveTasksToProjectWithUndo([
        (id: series.id, occurrenceDate: null),
        (id: series.id, occurrenceDate: isoDate(today)),
      ], target.id),
      throwsA(isA<TaskValidationException>()),
    );
    expect(
      () => repository.rescheduleTasksWithUndo([
        (id: series.id, occurrenceDate: null),
        (id: series.id, occurrenceDate: isoDate(today)),
      ], addCalendarDays(today, 1)),
      throwsA(isA<TaskValidationException>()),
    );
    final stored = repository.findById(series.id)!;
    expect(stored.projectId, before.projectId);
    expect(stored.dueDate, before.dueDate);
    expect(stored.repeatConfig, equals(before.repeatConfig));
  });

  test('occurrence completion blocks an old organization undo', () {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final today = dateOnly(DateTime.now());
    final date = isoDate(today);
    final target = repository.createProject(name: '目标');
    final series = repository.createTask(
      TaskDraft(
        title: '完成后撤销',
        dueDate: today,
        repeatKind: TaskRepeatKind.daily,
        repeatUntil: addCalendarDays(today, 4),
      ),
    );
    final result = repository.moveTasksToProjectWithUndo([
      (id: series.id, occurrenceDate: date),
    ], target.id);
    expect(result.changed, 1);
    repository.setOccurrenceCompleted(series.id, date, true);

    expect(repository.undoTaskOrganization(result.undo), 0);
    final stored = repository.findById(series.id)!;
    expect(stored.completedOccurrences, contains(date));
    final occurrence = RecurrenceProjector.occurrenceAt(stored, today)!;
    expect(occurrence.projectId, target.id);
    expect(occurrence.completed, isTrue);
  });

  test('board column sync status reports pending and conflicted edits', () {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final project = repository.createProject(name: '看板项目');
    repository.saveOrganizerDocument(
      kind: 'boardColumns',
      id: project.id,
      data: const {
        'columns': [
          {'id': 'doing', 'name': '进行中', 'sort': 0},
        ],
      },
    );
    final pending = repository.boardColumnsSyncStatus(project.id);
    expect(pending.pending, isTrue);
    expect(pending.conflictId, isNull);

    final mutation = repository.pendingOrganizerMutations().firstWhere(
      (row) =>
          row['kind'] == 'boardColumns' && row['document_id'] == project.id,
    );
    repository.markOrganizerConflict(mutation['mutation_id'] as String, const {
      'columns': [],
    });
    final conflict = repository.boardColumnsSyncStatus(project.id);
    expect(conflict.pending, isTrue);
    expect(conflict.conflictId, isNotNull);
  });
}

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

    repository.undoTaskSchedule(result.undo);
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
      expect(repository.undoTaskSchedule(first.undo), 1);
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
      expect(repository.undoTaskSchedule(second.undo), 0);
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

      repository.undoTaskSchedule(result.undo);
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

    expect(repository.undoTaskSchedule(result.undo), 1);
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

      expect(repository.undoTaskSchedule(result.undo), 1);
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

      expect(repository.undoTaskSchedule(result.undo), 1);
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
    final sourceTag = repository.saveTag(projectId: source.id, name: '旧标签');
    final targetTag = repository.saveTag(projectId: target.id, name: '新标签');
    final firstDate = isoDate(today);
    final secondDate = isoDate(addCalendarDays(today, 1));
    final task = repository.createTask(
      TaskDraft(
        title: '继承任务',
        projectId: source.id,
        labels: [sourceTag.id],
        kanbanColumnId: 'legacy_custom',
        dueDate: today,
        repeatKind: TaskRepeatKind.daily,
        repeatConfig: {
          'instances': {
            firstDate: {
              'tagIds': [sourceTag.id],
              'kanbanStatus': 'legacy_custom',
            },
            secondDate: {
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
        (id: task.id, occurrenceDate: null),
      ], target.id),
      1,
    );
    final stored = repository.findById(task.id)!;
    expect(stored.projectId, target.id);
    expect(stored.labels, isEmpty);
    expect(stored.kanbanColumnId, isEmpty);
    final instances = stored.repeatConfig['instances'] as Map;
    final first = instances[firstDate] as Map;
    expect(first['tagIds'], isEmpty);
    expect(first.containsKey('kanbanStatus'), isFalse);
    final second = instances[secondDate] as Map;
    expect(second['projectId'], target.id);
    expect(second['tagIds'], [sourceTag.id]);
    expect(second['kanbanStatus'], 'legacy_custom');
    expect(targetTag.projectId, target.id);
  });

  test('moving one occurrence filters its effective labels', () {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final today = dateOnly(DateTime.now());
    final source = repository.createProject(name: '来源');
    final target = repository.createProject(name: '目标');
    final sourceTag = repository.saveTag(projectId: source.id, name: '旧标签');
    final targetTag = repository.saveTag(projectId: target.id, name: '新标签');
    final task = repository.createTask(
      TaskDraft(
        title: '单次移动',
        projectId: source.id,
        labels: [sourceTag.id],
        dueDate: today,
        repeatKind: TaskRepeatKind.daily,
        repeatConfig: {
          'instances': {
            isoDate(today): {
              'tagIds': [targetTag.id],
            },
          },
        },
      ),
    );

    expect(
      repository.moveTasksToProject([
        (id: task.id, occurrenceDate: isoDate(today)),
      ], target.id),
      1,
    );
    final instance =
        (repository.findById(task.id)!.repeatConfig['instances']
                as Map)[isoDate(today)]
            as Map;
    expect(instance['projectId'], target.id);
    expect(instance['tagIds'], [targetTag.id]);
  });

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
    repository.reorderTasks([
      pinned.id,
      parent.id,
      child.id,
      sibling.id,
      otherChild.id,
    ]);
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

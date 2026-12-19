import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/domain/models/task.dart';
import 'package:qinghui_tasks/domain/services/task_editor_merge.dart';

Task _task({
  String title = '原标题',
  String note = '',
  String projectId = 'inbox',
  String? parentId,
  TaskStatus status = TaskStatus.open,
  TaskPriority priority = TaskPriority.none,
  bool pinned = false,
  DateTime? dueDate,
  int? dueTimeMinutes,
  DateTime? endDate,
  int? endTimeMinutes,
  DateTime? deadlineDate,
  String kanbanColumnId = '',
  int sortOrder = 0,
  TaskRepeatKind repeatKind = TaskRepeatKind.none,
  int repeatInterval = 1,
  DateTime? repeatUntil,
  Map<String, dynamic> repeatConfig = const {},
  List<String> labels = const [],
  List<TaskChecklistItem> checklistItems = const [],
  List<TaskReminder> reminders = const [],
}) {
  return Task(
    id: 'task-1',
    title: title,
    note: note,
    projectId: projectId,
    parentId: parentId,
    status: status,
    priority: priority,
    pinned: pinned,
    dueDate: dueDate,
    dueTimeMinutes: dueTimeMinutes,
    endDate: endDate,
    endTimeMinutes: endTimeMinutes,
    deadlineDate: deadlineDate,
    kanbanColumnId: kanbanColumnId,
    sortOrder: sortOrder,
    repeatKind: repeatKind,
    repeatInterval: repeatInterval,
    repeatUntil: repeatUntil,
    repeatConfig: repeatConfig,
    labels: labels,
    checklistItems: checklistItems,
    reminders: reminders,
    createdAt: DateTime.utc(2026, 1, 1),
    updatedAt: DateTime.utc(2026, 1, 1),
  );
}

void main() {
  test('merges unrelated fields and compares checklists by value', () {
    final opened = _task(
      note: '旧备注',
      dueDate: DateTime(2026, 12, 19),
      checklistItems: const [
        TaskChecklistItem(id: 'step-1', title: '准备材料', sortOrder: 0),
      ],
      reminders: const [TaskReminder(id: 'reminder-1', minuteOfDay: 9 * 60)],
    );
    final latest = opened.copyWith(
      title: '别处标题',
      checklistItems: const [
        TaskChecklistItem(id: 'step-1', title: '准备材料', sortOrder: 0),
      ],
      reminders: const [TaskReminder(id: 'reminder-1', minuteOfDay: 9 * 60)],
    );
    final draft = opened.copyWith(note: '新备注');

    final merged = mergeTaskEditorChanges(
      opened: opened,
      draft: draft,
      latest: latest,
      repeatEdited: false,
    );

    expect(merged.title, '别处标题');
    expect(merged.note, '新备注');
    expect(merged.checklistItems.single.title, '准备材料');
    expect(merged.reminders.single.minuteOfDay, 9 * 60);
  });

  test('treats schedule fields as one group and reports a real conflict', () {
    final opened = _task(
      dueDate: DateTime(2026, 12, 19),
      dueTimeMinutes: 9 * 60,
    );
    final draft = opened.copyWith(dueDate: DateTime(2026, 12, 20));
    final latest = opened.copyWith(title: '别处标题', dueTimeMinutes: 10 * 60);

    expect(
      () => mergeTaskEditorChanges(
        opened: opened,
        draft: draft,
        latest: latest,
        repeatEdited: false,
      ),
      throwsA(
        isA<TaskEditorMergeConflict>().having(
          (error) => error.message,
          'message',
          contains('日程时间'),
        ),
      ),
    );
  });

  test(
    'project moves reset manual rank and reject cross-project field races',
    () {
      final opened = _task(
        projectId: 'source',
        labels: const ['旧标签'],
        sortOrder: 2048,
        parentId: 'parent-1',
      );
      final moved = opened.copyWith(
        projectId: 'target',
        labels: const [],
        kanbanColumnId: '',
      );
      final latestTitle = opened.copyWith(title: '别处标题');
      final merged = mergeTaskEditorChanges(
        opened: opened,
        draft: moved,
        latest: latestTitle,
        repeatEdited: false,
      );
      expect(merged.title, '别处标题');
      expect(merged.projectId, 'target');
      expect(merged.sortOrder, 0);

      expect(
        () => mergeTaskEditorChanges(
          opened: opened,
          draft: opened.copyWith(labels: const ['新标签']),
          latest: moved,
          repeatEdited: false,
        ),
        throwsA(
          isA<TaskEditorMergeConflict>().having(
            (error) => error.message,
            'message',
            contains('所属清单已变更'),
          ),
        ),
      );
    },
  );

  test(
    'untouched repeat rules preserve the latest multi-date configuration',
    () {
      final opened = _task(
        repeatKind: TaskRepeatKind.yearly,
        repeatConfig: const {
          'enabled': true,
          'type': 'yearly',
          'interval': 1,
          'months': [2, 8],
          'monthDays': [5, 20],
        },
      );
      final latest = opened.copyWith(title: '别处标题');
      final normalizedDraft = opened.copyWith(
        repeatConfig: const {
          'enabled': true,
          'type': 'yearly',
          'interval': 1,
          'months': [1],
          'monthDays': [1],
          'endType': 'never',
        },
      );

      final merged = mergeTaskEditorChanges(
        opened: opened,
        draft: normalizedDraft,
        latest: latest,
        repeatEdited: false,
      );

      expect(merged.repeatConfig['months'], [2, 8]);
      expect(merged.repeatConfig['monthDays'], [5, 20]);
    },
  );

  test('concurrent repeat edits surface a conflict', () {
    final opened = _task(
      repeatKind: TaskRepeatKind.daily,
      repeatConfig: const {'enabled': true, 'type': 'daily', 'interval': 1},
    );
    final draft = opened.copyWith(
      repeatInterval: 2,
      repeatConfig: const {'enabled': true, 'type': 'daily', 'interval': 2},
    );
    final latest = opened.copyWith(
      repeatInterval: 3,
      repeatConfig: const {'enabled': true, 'type': 'daily', 'interval': 3},
    );

    expect(
      () => mergeTaskEditorChanges(
        opened: opened,
        draft: draft,
        latest: latest,
        repeatEdited: true,
      ),
      throwsA(isA<TaskEditorMergeConflict>()),
    );
  });

  test('content equality ignores new object identity and sync metadata', () {
    final opened = _task(
      checklistItems: const [
        TaskChecklistItem(id: 'step-1', title: '准备材料', sortOrder: 0),
      ],
    );
    final latest = opened.copyWith(
      version: 9,
      dirty: false,
      checklistItems: const [
        TaskChecklistItem(id: 'step-1', title: '准备材料', sortOrder: 0),
      ],
    );
    expect(taskEditorContentEquals(opened, latest), isTrue);
    expect(
      taskEditorContentEquals(opened, latest.copyWith(note: '改过')),
      isFalse,
    );
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/domain/models/task.dart';
import 'package:qinghui_tasks/domain/services/list_template.dart';

void main() {
  test('captures parent-first template and instantiates new tasks', () {
    final parent = Task(
      id: 'parent',
      title: '准备出差',
      dueDate: DateTime(2026, 12, 20),
      deadlineDate: DateTime(2026, 12, 22),
      priority: TaskPriority.high,
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );
    final child = Task(
      id: 'child',
      title: '订酒店',
      parentId: 'parent',
      dueDate: DateTime(2026, 12, 21),
      dueTimeMinutes: 9 * 60,
      checklistItems: const [TaskChecklistItem(id: 'step', title: '留发票')],
      reminders: const [TaskReminder(id: 'rem', minuteOfDay: 8 * 60 + 30)],
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );
    final data = ListTemplateService.capture(
      name: '出差模板',
      tasks: [child, parent],
      baseDate: DateTime(2026, 12, 20),
    );
    final items = data['items'] as List;
    expect(items.map((item) => item['key']), ['item-1', 'item-2']);
    expect((items[1] as Map)['parentKey'], 'item-1');
    expect((items[0] as Map)['deadlineOffsetDays'], 2);
    expect((items[1] as Map)['startOffsetDays'], 1);

    var nextId = 0;
    final instantiated = ListTemplateService.instantiate(
      data: data,
      projectId: 'project-new',
      baseDate: DateTime(2027, 1, 10),
      newId: () => 'generated-${nextId++}',
    );
    expect(instantiated, hasLength(2));
    expect(instantiated.first.$2.projectId, 'project-new');
    expect(instantiated.first.$2.dueDate, DateTime(2027, 1, 10));
    expect(instantiated.first.$2.deadlineDate, DateTime(2027, 1, 12));
    expect(instantiated.last.$2.parentId, instantiated.first.$1);
    expect(instantiated.last.$2.dueDate, DateTime(2027, 1, 11));
    expect(instantiated.last.$2.dueTimeMinutes, 9 * 60);
    expect(instantiated.last.$2.reminders.single.minuteOfDay, 8 * 60 + 30);
    expect(instantiated.last.$2.checklistItems.single.title, '留发票');
    expect(instantiated.last.$2.checklistItems.single.completed, isFalse);
    expect(
      {...instantiated.map((item) => item.$1)}.length,
      instantiated.length,
    );
  });

  test('rejects cyclic task graphs', () {
    final first = Task(
      id: 'a',
      title: 'A',
      parentId: 'b',
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );
    final second = Task(
      id: 'b',
      title: 'B',
      parentId: 'a',
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );
    expect(
      () => ListTemplateService.capture(
        name: '循环',
        tasks: [first, second],
        baseDate: DateTime(2026),
      ),
      throwsA(isA<ListTemplateException>()),
    );
  });
}

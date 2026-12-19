import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/domain/models/organizer.dart';
import 'package:qinghui_tasks/domain/models/task.dart';
import 'package:qinghui_tasks/domain/services/board.dart';

void main() {
  test('groups completed, cancelled and custom column tasks', () {
    final configured = [const BoardColumn(id: 'doing', name: '进行中', sort: 10)];
    final completed = Task(
      id: 'done',
      title: '完成',
      status: TaskStatus.completed,
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );
    final cancelled = Task(
      id: 'drop',
      title: '放弃',
      status: TaskStatus.cancelled,
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );
    final doing = Task(
      id: 'doing-task',
      title: '进行中',
      kanbanColumnId: 'doing',
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );
    final unknown = Task(
      id: 'legacy',
      title: '旧列',
      kanbanColumnId: 'legacy-column',
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );

    final groups = buildBoardGroups([
      completed,
      cancelled,
      doing,
      unknown,
    ], configured);
    expect(groups.map((group) => group.column.id), [
      '',
      'doing',
      'completed',
      'abandoned',
      'legacy-column',
    ]);
    expect(groups[1].tasks.single.id, 'doing-task');
    expect(groups[2].tasks.single.id, 'done');
    expect(groups[3].tasks.single.id, 'drop');
    expect(groups[4].sourceOnly, isTrue);
    expect(groups[4].column.name, '自定义列 · legacy-column');
  });
}

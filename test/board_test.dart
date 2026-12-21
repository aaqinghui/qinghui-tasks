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
    expect(groups[4].column.name, 'legacy-column');
  });
  test('unknown built-in column names use readable Android labels', () {
    final doing = Task(
      id: 'doing-task',
      title: '进行中任务',
      kanbanColumnId: 'doing',
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );
    final groups = buildBoardGroups(
      [doing],
      const [BoardColumn(id: 'custom', name: '自定义', sort: 10)],
    );
    final source = groups.firstWhere((group) => group.column.id == 'doing');
    expect(source.sourceOnly, isTrue);
    expect(source.column.name, '进行中');
    expect(
      resolveBoardColumnLabel('doing', const [
        BoardColumn(id: 'doing', name: '开发中', sort: 0),
      ]),
      '开发中',
    );
    expect(
      kanbanStatusLabel('', const [
        BoardColumn(id: 'doing', name: '开发中', sort: 0),
      ]),
      '默认（开发中）',
    );
    expect(kanbanStatusLabel('', const []), '默认（进行中）');
  });
}

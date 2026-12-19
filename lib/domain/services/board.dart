import '../models/organizer.dart';
import '../models/task.dart';

const unassignedBoardColumn = BoardColumn(
  id: '',
  name: '待办',
  sort: -1,
  isFixed: true,
);

class BoardGroup {
  const BoardGroup({
    required this.column,
    required this.tasks,
    this.sourceOnly = false,
  });

  final BoardColumn column;
  final List<Task> tasks;
  final bool sourceOnly;
}

List<BoardColumn> visibleBoardColumns(List<BoardColumn> configured) {
  final actual = [...configured]
    ..sort((left, right) {
      final sort = left.sort.compareTo(right.sort);
      return sort != 0 ? sort : left.id.compareTo(right.id);
    });
  if (!actual.any((column) => column.id == 'completed')) {
    actual.add(
      const BoardColumn(id: 'completed', name: '已完成', sort: 100, isFixed: true),
    );
  }
  if (!actual.any((column) => column.id == 'abandoned')) {
    actual.add(
      const BoardColumn(id: 'abandoned', name: '放弃', sort: 110, isFixed: true),
    );
  }
  return [
    unassignedBoardColumn,
    ...actual.where((column) => column.id.isNotEmpty && column.id != ''),
  ];
}

String taskBoardColumnId(Task task) {
  if (task.completed) return 'completed';
  if (task.status == TaskStatus.cancelled) return 'abandoned';
  final id = task.kanbanColumnId;
  return id == 'completed' || id == 'abandoned' ? '' : id;
}

List<BoardGroup> buildBoardGroups(
  Iterable<Task> tasks,
  List<BoardColumn> configured,
) {
  final columns = visibleBoardColumns(configured);
  final groups = [
    for (final column in columns) BoardGroup(column: column, tasks: <Task>[]),
  ];
  final byId = {for (final group in groups) group.column.id: group};
  for (final task in tasks) {
    if (task.deleted || task.purged) continue;
    final id = taskBoardColumnId(task);
    var group = byId[id];
    if (group == null) {
      final name = switch (id) {
        'doing' => '进行中',
        'short_term' => '短期',
        'long_term' => '长期',
        'completed' => '已完成',
        'abandoned' => '放弃',
        _ => '自定义列 · $id',
      };
      group = BoardGroup(
        column: BoardColumn(
          id: id,
          name: id.isEmpty ? '待办' : name,
          isFixed: false,
        ),
        tasks: <Task>[],
        sourceOnly: true,
      );
      groups.add(group);
      byId[id] = group;
    }
    group.tasks.add(task);
  }
  return groups;
}

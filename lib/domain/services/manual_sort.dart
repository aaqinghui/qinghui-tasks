import '../models/task.dart';

class ManualTaskGroup {
  const ManualTaskGroup({
    required this.projectId,
    required this.parentId,
    required this.pinned,
    required this.completed,
  });

  final String projectId;
  final String? parentId;
  final bool pinned;
  final bool completed;

  @override
  bool operator ==(Object other) {
    return other is ManualTaskGroup &&
        other.projectId == projectId &&
        other.parentId == parentId &&
        other.pinned == pinned &&
        other.completed == completed;
  }

  @override
  int get hashCode => Object.hash(projectId, parentId, pinned, completed);
}

String? _normalizedParentId(Task task) {
  final parent = task.parentId;
  return parent == null || parent.trim().isEmpty ? null : parent;
}

ManualTaskGroup manualTaskGroup(Task task) {
  return ManualTaskGroup(
    projectId: task.projectId,
    parentId: _normalizedParentId(task),
    pinned: task.pinned,
    completed: task.completed,
  );
}

int compareManualSiblings(Task left, Task right) {
  final leftZero = left.sortOrder == 0;
  final rightZero = right.sortOrder == 0;
  if (leftZero != rightZero) return leftZero ? 1 : -1;
  final order = left.sortOrder.compareTo(right.sortOrder);
  if (order != 0) return order;
  return left.id.compareTo(right.id);
}

int _siblingCompare(Task left, Task right) =>
    compareManualSiblings(left, right);

List<Task> tasksInManualOrder(Iterable<Task> input) {
  final tasks = input.toList(growable: false);
  final buckets = <(bool, bool), List<Task>>{};
  for (final task in tasks) {
    (buckets[(task.completed, task.pinned)] ??= []).add(task);
  }
  final result = <Task>[];
  for (final completed in const [false, true]) {
    for (final pinned in const [true, false]) {
      final bucket = [...?buckets[(completed, pinned)]]..sort(_siblingCompare);
      if (bucket.isEmpty) continue;
      final byId = {for (final task in bucket) task.id: task};
      final children = <String?, List<Task>>{};
      for (final task in bucket) {
        final parentId = _normalizedParentId(task);
        final parentKey =
            parentId != null && byId[parentId]?.projectId == task.projectId
            ? parentId
            : null;
        (children[parentKey] ??= []).add(task);
      }
      final visited = <String>{};
      final pending = <Task>[];
      void appendBranch(Task root) {
        pending.add(root);
        while (pending.isNotEmpty) {
          final task = pending.removeLast();
          if (!visited.add(task.id)) continue;
          result.add(task);
          final nested = children[task.id];
          if (nested != null) {
            for (final child in nested.reversed) {
              pending.add(child);
            }
          }
        }
      }

      for (final root in children[null] ?? const <Task>[]) {
        appendBranch(root);
      }
      for (final task in bucket) {
        appendBranch(task);
      }
    }
  }
  return result;
}

/// Orders visible rows using the full project pool so hidden parents still
/// anchor their children, matching Android's filtered manual-order projection.
List<Task> tasksInManualOrderForVisible(
  Iterable<Task> projectTasks,
  Iterable<Task> visibleTasks,
) {
  final visible = visibleTasks.toList(growable: false);
  if (visible.isEmpty) return const [];
  final visibleById = {for (final task in visible) task.id: task};
  final seen = <String>{};
  final result = <Task>[];
  for (final task in tasksInManualOrder(projectTasks)) {
    final match = visibleById[task.id];
    if (match != null && seen.add(match.id)) result.add(match);
  }
  for (final task in visible) {
    if (seen.add(task.id)) result.add(task);
  }
  return result;
}

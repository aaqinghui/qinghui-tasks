import 'package:pinyin/pinyin.dart';

import '../models/task.dart';
import 'local_date.dart';

enum TaskSortMode { date, priority, created, title, manual }

String chineseSortKey(String value) {
  final trimmed = value.trim();
  if (trimmed.isEmpty) return '';
  try {
    return PinyinHelper.getPinyin(
      trimmed,
      separator: '',
      format: PinyinFormat.WITHOUT_TONE,
    ).toLowerCase();
  } on PinyinException {
    final buffer = StringBuffer();
    for (final rune in trimmed.runes) {
      final character = String.fromCharCode(rune);
      if (rune < 0x80) {
        buffer.write(character.toLowerCase());
        continue;
      }
      try {
        buffer.write(
          PinyinHelper.getPinyin(
            character,
            separator: '',
            format: PinyinFormat.WITHOUT_TONE,
          ).toLowerCase(),
        );
      } on PinyinException {
        buffer.write(character.toLowerCase());
      }
    }
    return buffer.toString();
  }
}

int compareTasks(
  Task left,
  Task right, {
  required TaskSortMode mode,
  Map<String, Task> roots = const {},
  String? leftTitleKey,
  String? rightTitleKey,
}) {
  Task rootOf(Task task) {
    final parentId = task.parentId;
    if (parentId == null || parentId.isEmpty) return task;
    return roots[parentId] ?? task;
  }

  if (left.completed != right.completed) return left.completed ? 1 : -1;
  if (left.pinned != right.pinned) return left.pinned ? -1 : 1;
  final leftRoot = rootOf(left);
  final rightRoot = rootOf(right);
  final selected = switch (mode) {
    TaskSortMode.date ||
    TaskSortMode.manual => _compareSchedule(leftRoot, rightRoot),
    TaskSortMode.priority => _thenSchedule(
      rightRoot.priority.index.compareTo(leftRoot.priority.index),
      leftRoot,
      rightRoot,
    ),
    TaskSortMode.created => _thenSchedule(
      rightRoot.createdAt.compareTo(leftRoot.createdAt),
      leftRoot,
      rightRoot,
    ),
    TaskSortMode.title => _thenSchedule(
      (leftTitleKey ?? chineseSortKey(leftRoot.title)).compareTo(
        rightTitleKey ?? chineseSortKey(rightRoot.title),
      ),
      leftRoot,
      rightRoot,
    ),
  };
  if (selected != 0) return selected;
  final id = leftRoot.id.compareTo(rightRoot.id);
  if (id != 0) return id;
  final child = (left.parentId == null || left.parentId!.isEmpty ? 0 : 1)
      .compareTo(right.parentId == null || right.parentId!.isEmpty ? 0 : 1);
  if (child != 0) return child;
  return _compareSchedule(left, right);
}

int _thenSchedule(int primary, Task left, Task right) {
  if (primary != 0) return primary;
  return _compareSchedule(left, right);
}

int _compareSchedule(Task left, Task right) {
  final leftDate = left.dueDate ?? left.endDate;
  final rightDate = right.dueDate ?? right.endDate;
  if (leftDate == null && rightDate == null) return 0;
  if (leftDate == null) return 1;
  if (rightDate == null) return -1;
  final date = dateOnly(leftDate).compareTo(dateOnly(rightDate));
  if (date != 0) return date;
  final leftTime = left.dueTimeMinutes ?? left.endTimeMinutes ?? 1440;
  final rightTime = right.dueTimeMinutes ?? right.endTimeMinutes ?? 1440;
  return leftTime.compareTo(rightTime);
}

List<Task> sortTasks(
  Iterable<Task> input, {
  required TaskSortMode mode,
  Map<String, Task> roots = const {},
}) {
  final tasks = input.toList(growable: true);
  final titleKeys = <String, String>{};
  if (mode == TaskSortMode.title) {
    for (final task in tasks) {
      final parentId = task.parentId;
      final root = parentId != null && parentId.isNotEmpty
          ? roots[parentId] ?? task
          : task;
      titleKeys.putIfAbsent(root.id, () => chineseSortKey(root.title));
    }
  }
  String? keyOf(Task task) {
    if (mode != TaskSortMode.title) return null;
    final parentId = task.parentId;
    final root = parentId != null && parentId.isNotEmpty
        ? roots[parentId] ?? task
        : task;
    return titleKeys[root.id];
  }

  tasks.sort(
    (left, right) => compareTasks(
      left,
      right,
      mode: mode,
      roots: roots,
      leftTitleKey: keyOf(left),
      rightTitleKey: keyOf(right),
    ),
  );
  return tasks;
}

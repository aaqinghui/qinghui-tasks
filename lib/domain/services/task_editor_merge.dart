// Pure field-level three-way merge for the task editor.
// The editor's opened snapshot, current draft and latest database row are
// compared as field groups so concurrent commands are not overwritten.
// Mirrors Android commands/TaskEditorSave.kt without depending on Flutter UI.
import 'dart:convert';

import 'package:collection/collection.dart';

import '../models/task.dart';
import 'local_date.dart';

/// Thrown when both the editor and another writer changed the same field group.
class TaskEditorMergeConflict implements Exception {
  const TaskEditorMergeConflict(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Merges [draft] into [latest] while preserving concurrent changes since [opened].
///
/// When [repeatEdited] is false, the repeat rule is taken from [latest] because
/// the editor only canonicalizes untouched legacy JSON and must not rewrite it.
Task mergeTaskEditorChanges({
  required Task opened,
  required Task draft,
  required Task latest,
  required bool repeatEdited,
  DateTime? now,
}) {
  const equal = DeepCollectionEquality();

  T choose<T>(T original, T edited, T current, String field) {
    if (equal.equals(edited, original)) return current;
    if (equal.equals(current, original) || equal.equals(edited, current)) {
      return edited;
    }
    throw TaskEditorMergeConflict('$field已在别处更新，当前修改尚未保存');
  }

  String? dateText(DateTime? value) => value == null ? null : isoDate(value);

  final openedSchedule = (
    dateText(opened.dueDate),
    opened.dueTimeMinutes,
    dateText(opened.endDate),
    opened.endTimeMinutes,
  );
  final draftSchedule = (
    dateText(draft.dueDate),
    draft.dueTimeMinutes,
    dateText(draft.endDate),
    draft.endTimeMinutes,
  );
  final latestSchedule = (
    dateText(latest.dueDate),
    latest.dueTimeMinutes,
    dateText(latest.endDate),
    latest.endTimeMinutes,
  );
  final schedule = choose(
    openedSchedule,
    draftSchedule,
    latestSchedule,
    '日程时间',
  );

  final projectId = choose(
    opened.projectId,
    draft.projectId,
    latest.projectId,
    '所属清单',
  );
  bool changedProjectFields(Task task) =>
      !equal.equals(task.labels, opened.labels) ||
      task.kanbanColumnId != opened.kanbanColumnId;
  if (draft.projectId != latest.projectId &&
      ((projectId != draft.projectId && changedProjectFields(draft)) ||
          (projectId != latest.projectId && changedProjectFields(latest)))) {
    throw const TaskEditorMergeConflict('所属清单已变更，当前修改尚未保存');
  }

  final labels = choose(opened.labels, draft.labels, latest.labels, '标签');
  final kanbanColumnId = choose(
    opened.kanbanColumnId,
    draft.kanbanColumnId,
    latest.kanbanColumnId,
    '看板状态',
  );
  final checklistChoice = choose(
    _checklistSignature(opened.checklistItems),
    _checklistSignature(draft.checklistItems),
    _checklistSignature(latest.checklistItems),
    '检查项',
  );
  final checklistItems = List<TaskChecklistItem>.of(
    equal.equals(_checklistSignature(draft.checklistItems), checklistChoice)
        ? draft.checklistItems
        : latest.checklistItems,
  );
  final reminderChoice = choose(
    _reminderSignature(opened.reminders),
    _reminderSignature(draft.reminders),
    _reminderSignature(latest.reminders),
    '提醒',
  );
  final reminders = List<TaskReminder>.of(
    equal.equals(_reminderSignature(draft.reminders), reminderChoice)
        ? draft.reminders
        : latest.reminders,
  );

  late final TaskRepeatKind repeatKind;
  late final int repeatInterval;
  late final DateTime? repeatUntil;
  late final Map<String, dynamic> repeatConfig;
  if (!repeatEdited) {
    repeatKind = latest.repeatKind;
    repeatInterval = latest.repeatInterval;
    repeatUntil = latest.repeatUntil;
    repeatConfig = latest.repeatConfig;
  } else {
    final choice = choose(
      _repeatSignature(opened),
      _repeatSignature(draft),
      _repeatSignature(latest),
      '重复规则',
    );
    if (choice == _repeatSignature(draft)) {
      repeatKind = draft.repeatKind;
      repeatInterval = draft.repeatInterval;
      repeatUntil = draft.repeatUntil;
      repeatConfig = draft.repeatConfig;
    } else {
      repeatKind = latest.repeatKind;
      repeatInterval = latest.repeatInterval;
      repeatUntil = latest.repeatUntil;
      repeatConfig = latest.repeatConfig;
    }
  }

  final status = choose(opened.status, draft.status, latest.status, '完成状态');
  final completed = status == TaskStatus.completed;
  final completedAt = completed
      ? (latest.completed
            ? latest.completedAt
            : (now ?? DateTime.now()).toUtc())
      : null;

  return latest.copyWith(
    title: choose(opened.title, draft.title, latest.title, '标题'),
    note: choose(opened.note, draft.note, latest.note, '描述'),
    url: choose(opened.url, draft.url, latest.url, '链接'),
    projectId: projectId,
    categoryId: choose(
      opened.categoryId,
      draft.categoryId,
      latest.categoryId,
      '分类',
    ),
    parentId: choose(opened.parentId, draft.parentId, latest.parentId, '上级任务'),
    priority: choose(opened.priority, draft.priority, latest.priority, '优先级'),
    pinned: choose(opened.pinned, draft.pinned, latest.pinned, '置顶'),
    dueDate: parseIsoDate(schedule.$1),
    dueTimeMinutes: schedule.$2,
    endDate: parseIsoDate(schedule.$3),
    endTimeMinutes: schedule.$4,
    deadlineDate: parseIsoDate(
      choose(
        dateText(opened.deadlineDate),
        dateText(draft.deadlineDate),
        dateText(latest.deadlineDate),
        '截止日期',
      ),
    ),
    timezone: latest.timezone,
    sortOrder: projectId == latest.projectId ? latest.sortOrder : 0,
    kanbanColumnId: kanbanColumnId,
    repeatKind: repeatKind,
    repeatInterval: repeatInterval,
    repeatUntil: repeatUntil,
    repeatConfig: repeatConfig,
    status: status,
    completedAt: completedAt,
    labels: List<String>.of(labels),
    checklistItems: checklistItems,
    scheduleReminderEnabled: choose(
      opened.scheduleReminderEnabled,
      draft.scheduleReminderEnabled,
      latest.scheduleReminderEnabled,
      '排程提醒',
    ),
    reminders: reminders,
  );
}

/// Compares user-visible task content so a no-op editor save creates no write.
bool taskEditorContentEquals(Task left, Task right) {
  return _contentSignature(left) == _contentSignature(right);
}

String _contentSignature(Task task) {
  return _canonicalJson({
    'title': task.title,
    'note': task.note,
    'url': task.url,
    'projectId': task.projectId,
    'categoryId': task.categoryId,
    'parentId': task.parentId,
    'priority': task.priority.wireValue,
    'pinned': task.pinned,
    'dueDate': task.dueDate == null ? null : isoDate(task.dueDate!),
    'dueTimeMinutes': task.dueTimeMinutes,
    'endDate': task.endDate == null ? null : isoDate(task.endDate!),
    'endTimeMinutes': task.endTimeMinutes,
    'deadlineDate': task.deadlineDate == null
        ? null
        : isoDate(task.deadlineDate!),
    'timezone': task.timezone,
    'sortOrder': task.sortOrder,
    'kanbanColumnId': task.kanbanColumnId,
    'repeatKind': task.repeatKind.wireValue,
    'repeatInterval': task.repeatInterval,
    'repeatUntil': task.repeatUntil == null ? null : isoDate(task.repeatUntil!),
    'repeatConfig': task.repeatConfig,
    'status': task.status.wireValue,
    'completedAt': task.completedAt?.toUtc().millisecondsSinceEpoch,
    'labels': task.labels,
    'checklistItems': _checklistSignature(task.checklistItems),
    'scheduleReminderEnabled': task.scheduleReminderEnabled,
    'reminders': _reminderSignature(task.reminders),
  });
}

List<Map<String, Object?>> _checklistSignature(
  Iterable<TaskChecklistItem> items,
) {
  return [
    for (final item in items)
      {
        'id': item.id,
        'title': item.title,
        'completed': item.completed,
        'sortOrder': item.sortOrder,
      },
  ];
}

List<Map<String, Object?>> _reminderSignature(Iterable<TaskReminder> items) {
  return [
    for (final item in items)
      {'minuteOfDay': item.minuteOfDay, 'anchor': item.anchor},
  ];
}

String _repeatSignature(Task task) {
  return _canonicalJson({
    'kind': task.repeatKind.wireValue,
    'interval': task.repeatInterval,
    'until': task.repeatUntil == null ? null : isoDate(task.repeatUntil!),
    'config': task.repeatConfig,
  });
}

String _canonicalJson(Object? value) {
  if (value is Map) {
    final keys = value.keys.map((key) => key.toString()).toList()..sort();
    return '{${keys.map((key) => '${jsonEncode(key)}:${_canonicalJson(value[key])}').join(',')}}';
  }
  if (value is List) {
    return '[${value.map(_canonicalJson).join(',')}]';
  }
  return jsonEncode(value);
}

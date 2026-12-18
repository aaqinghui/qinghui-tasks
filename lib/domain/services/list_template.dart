import '../models/task.dart';
import '../models/task_draft.dart';
import 'local_date.dart';

class ListTemplateException implements Exception {
  const ListTemplateException(this.message);

  final String message;

  @override
  String toString() => message;
}

abstract final class ListTemplateService {
  static DateTime baseDateFor(Iterable<Task> tasks, DateTime fallback) {
    DateTime? earliest;
    for (final task in tasks) {
      final due = task.dueDate == null ? null : dateOnly(task.dueDate!);
      if (due == null) continue;
      if (earliest == null || due.isBefore(earliest)) earliest = due;
    }
    return earliest ?? dateOnly(fallback);
  }

  static Map<String, dynamic> capture({
    required String name,
    required Iterable<Task> tasks,
    required DateTime baseDate,
  }) {
    final normalizedName = name.trim();
    if (normalizedName.isEmpty || normalizedName.length > 120) {
      throw const ListTemplateException('请输入 1 到 120 字的模板名称');
    }
    final active = tasks
        .where((task) => !task.deleted && !task.purged && !task.completed)
        .toList(growable: false);
    if (active.length > 500) {
      throw const ListTemplateException('每个模板最多保存 500 项任务');
    }
    final ordered = _parentOrder(active);
    final base = dateOnly(baseDate);
    final keys = {
      for (var index = 0; index < ordered.length; index++)
        ordered[index].id: 'item-${index + 1}',
    };
    int? offset(DateTime? value) {
      if (value == null) return null;
      return _calendarDayDifference(base, dateOnly(value));
    }

    final items = <Map<String, Object?>>[];
    for (final task in ordered) {
      final item = <String, Object?>{
        'key': keys[task.id]!,
        'title': task.title,
      };
      final parentKey = task.parentId == null ? null : keys[task.parentId];
      if (parentKey != null) item['parentKey'] = parentKey;
      if (task.note.isNotEmpty) item['note'] = task.note;
      if (task.priority != TaskPriority.none) {
        item['priority'] = task.priority.wireValue;
      }
      final startOffset = offset(task.dueDate);
      if (startOffset != null) item['startOffsetDays'] = startOffset;
      final endOffset = offset(task.endDate);
      if (endOffset != null) item['endOffsetDays'] = endOffset;
      final deadlineOffset = offset(task.deadlineDate);
      if (deadlineOffset != null) {
        item['deadlineOffsetDays'] = deadlineOffset;
      }
      if (task.dueTimeMinutes != null) {
        item['time'] = formatWallTime(task.dueTimeMinutes!);
      }
      if (task.endTimeMinutes != null) {
        item['endTime'] = formatWallTime(task.endTimeMinutes!);
      }
      if (task.reminders.isNotEmpty) {
        item['reminderTimes'] = task.reminders
            .map((reminder) => formatWallTime(reminder.minuteOfDay))
            .toList(growable: false);
      }
      if (task.checklistItems.isNotEmpty) {
        item['checklist'] = task.checklistItems
            .map((item) => item.title)
            .toList(growable: false);
      }
      items.add(item);
    }
    return {'name': normalizedName, 'items': items};
  }

  static List<(String, TaskDraft)> instantiate({
    required Map<String, dynamic> data,
    required String projectId,
    required DateTime baseDate,
    required String Function() newId,
  }) {
    final rawItems = data['items'];
    if (rawItems is! List) {
      throw const ListTemplateException('模板缺少任务项');
    }
    if (rawItems.length > 500) {
      throw const ListTemplateException('模板任务项超过上限');
    }
    final base = dateOnly(baseDate);
    final keyToId = <String, String>{};
    final result = <(String, TaskDraft)>[];
    for (final raw in rawItems) {
      if (raw is! Map) throw const ListTemplateException('模板任务项格式错误');
      final item = Map<String, dynamic>.from(raw);
      final key = item['key'] as String? ?? '';
      final title = (item['title'] as String? ?? '').trim();
      if (key.isEmpty || keyToId.containsKey(key) || title.isEmpty) {
        throw const ListTemplateException('模板任务编号或标题无效');
      }
      final parentKey = (item['parentKey'] as String?)?.trim();
      if (parentKey != null &&
          parentKey.isNotEmpty &&
          !keyToId.containsKey(parentKey)) {
        throw const ListTemplateException('模板父任务必须位于子任务之前');
      }
      final id = newId();
      final parentId = parentKey == null || parentKey.isEmpty
          ? null
          : keyToId[parentKey];
      final reminders = <TaskReminder>[];
      final rawReminders = item['reminderTimes'];
      if (rawReminders is List) {
        for (final value in rawReminders.whereType<String>()) {
          final minutes = _parseClock(value);
          if (minutes != null) {
            reminders.add(TaskReminder(id: newId(), minuteOfDay: minutes));
          }
        }
      }
      final checklist = <TaskChecklistItem>[];
      final rawChecklist = item['checklist'];
      if (rawChecklist is List) {
        var order = 0;
        for (final value in rawChecklist.whereType<String>()) {
          final text = value.trim();
          if (text.isEmpty) continue;
          checklist.add(
            TaskChecklistItem(id: newId(), title: text, sortOrder: order++),
          );
        }
      }
      final draft = TaskDraft(
        title: title,
        note: item['note'] as String? ?? '',
        projectId: projectId,
        parentId: parentId,
        priority: TaskPriority.fromWire(item['priority'] as String?),
        dueDate: _offsetDate(base, item['startOffsetDays']),
        dueTimeMinutes: _parseClock(item['time']),
        endDate: _offsetDate(base, item['endOffsetDays']),
        endTimeMinutes: _parseClock(item['endTime']),
        deadlineDate: _offsetDate(base, item['deadlineOffsetDays']),
        reminders: reminders,
        checklistItems: checklist,
      );
      keyToId[key] = id;
      result.add((id, draft));
    }
    return result;
  }

  static List<Task> _parentOrder(List<Task> tasks) {
    final ids = tasks.map((task) => task.id).toSet();
    final children = <String?, List<Task>>{};
    for (final task in tasks) {
      final parent = task.parentId != null && ids.contains(task.parentId)
          ? task.parentId
          : null;
      (children[parent] ??= []).add(task);
    }
    final result = <Task>[];
    final stack = <Task>[...?children[null]?.reversed];
    while (stack.isNotEmpty) {
      final task = stack.removeLast();
      result.add(task);
      final next = children[task.id];
      if (next != null) stack.addAll(next.reversed);
    }
    if (result.length != tasks.length) {
      throw const ListTemplateException('清单任务的父子关系存在循环');
    }
    return result;
  }

  static DateTime? _offsetDate(DateTime base, Object? raw) {
    final value = switch (raw) {
      int value => value,
      num value => value.toInt(),
      _ => null,
    };
    return value == null ? null : addCalendarDays(base, value);
  }

  static int? _parseClock(Object? value) {
    if (value is! String) return null;
    final parts = value.split(':');
    if (parts.length < 2) return null;
    final hour = int.tryParse(parts[0]);
    final minute = int.tryParse(parts[1]);
    if (hour == null ||
        minute == null ||
        hour < 0 ||
        hour > 23 ||
        minute < 0 ||
        minute > 59) {
      return null;
    }
    return hour * 60 + minute;
  }

  static int _calendarDayDifference(DateTime start, DateTime end) {
    return DateTime.utc(
      end.year,
      end.month,
      end.day,
    ).difference(DateTime.utc(start.year, start.month, start.day)).inDays;
  }
}

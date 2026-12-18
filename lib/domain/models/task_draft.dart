import 'task.dart';

class TaskDraft {
  const TaskDraft({
    required this.title,
    this.note = '',
    this.projectId = 'inbox',
    this.categoryId = 'life',
    this.parentId,
    this.priority = TaskPriority.none,
    this.pinned = false,
    this.dueDate,
    this.dueTimeMinutes,
    this.endDate,
    this.endTimeMinutes,
    this.labels = const [],
    this.checklistItems = const [],
    this.reminders = const [],
    this.url = '',
  });

  final String title;
  final String note;
  final String projectId;
  final String categoryId;
  final String? parentId;
  final TaskPriority priority;
  final bool pinned;
  final DateTime? dueDate;
  final int? dueTimeMinutes;
  final DateTime? endDate;
  final int? endTimeMinutes;
  final List<String> labels;
  final List<TaskChecklistItem> checklistItems;
  final List<TaskReminder> reminders;
  final String url;
}

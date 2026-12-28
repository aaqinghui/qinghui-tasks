// Creation-time draft passed from editors and agent tools into TaskRepository.
// Optional fields express "not supplied" so creation keeps domain defaults
// without running a second write transaction.
import 'task.dart';

/// Input fields required to create a task in one repository transaction.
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
    this.deadlineDate,
    this.repeatKind = TaskRepeatKind.none,
    this.repeatInterval = 1,
    this.repeatUntil,
    this.repeatConfig = const {},
    this.kanbanColumnId = '',
    this.labels = const [],
    this.checklistItems = const [],
    this.checkedAt = const {},
    this.scheduleReminderEnabled = true,
    this.reminders = const [],
    this.url = '',
    this.timezone,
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
  final DateTime? deadlineDate;
  final TaskRepeatKind repeatKind;
  final int repeatInterval;
  final DateTime? repeatUntil;
  final Map<String, dynamic> repeatConfig;
  final String kanbanColumnId;
  final List<String> labels;
  final List<TaskChecklistItem> checklistItems;

  /// Unsaved user gestures, discarded on cancel. Only surviving checks commit.
  final Map<String, DateTime> checkedAt;

  /// Whether the schedule adds an implicit alarm in addition to explicit ones.
  final bool scheduleReminderEnabled;
  final List<TaskReminder> reminders;
  final String url;
  final String? timezone;

  /// Copies input after project-scoped tag resolution in the creation transaction.
  TaskDraft withLabels(List<String> resolved) => TaskDraft(
    title: title,
    note: note,
    projectId: projectId,
    categoryId: categoryId,
    parentId: parentId,
    priority: priority,
    pinned: pinned,
    dueDate: dueDate,
    dueTimeMinutes: dueTimeMinutes,
    endDate: endDate,
    endTimeMinutes: endTimeMinutes,
    deadlineDate: deadlineDate,
    repeatKind: repeatKind,
    repeatInterval: repeatInterval,
    repeatUntil: repeatUntil,
    repeatConfig: repeatConfig,
    kanbanColumnId: kanbanColumnId,
    labels: resolved,
    checklistItems: checklistItems,
    checkedAt: checkedAt,
    reminders: reminders,
    url: url,
    timezone: timezone,
  );
}

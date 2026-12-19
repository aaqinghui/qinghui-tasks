// Immutable task aggregate shared by repository, projections and UI.
// Dates are user-local calendar days, clocks are wall-clock minutes, and
// timestamps are UTC instants; repeating occurrences never mutate the series.
import '../services/system_timezone.dart';

const _unset = Object();

enum TaskPriority {
  none('none', '无'),
  low('low', '低'),
  medium('medium', '中'),
  high('high', '高');

  const TaskPriority(this.wireValue, this.label);

  final String wireValue;
  final String label;

  static TaskPriority fromWire(String? value) {
    return values.firstWhere(
      (priority) => priority.wireValue == value,
      orElse: () => TaskPriority.none,
    );
  }
}

enum TaskStatus {
  open('open'),
  completed('completed'),
  cancelled('cancelled');

  const TaskStatus(this.wireValue);

  final String wireValue;

  static TaskStatus fromWire(String? value) {
    return values.firstWhere(
      (status) => status.wireValue == value,
      orElse: () => TaskStatus.open,
    );
  }
}

enum TaskRepeatKind {
  none('none', '不重复'),
  daily('daily', '每天'),
  weekly('weekly', '每周'),
  monthly('monthly', '每月'),
  yearly('yearly', '每年'),
  yearlyLunar('yearly_lunar', '农历每年'),
  custom('custom', '自定义'),
  ebbinghaus('ebbinghaus', '艾宾浩斯');

  const TaskRepeatKind(this.wireValue, this.label);

  final String wireValue;
  final String label;

  static TaskRepeatKind fromWire(String? value) {
    return values.firstWhere(
      (kind) => kind.wireValue == value,
      orElse: () => TaskRepeatKind.none,
    );
  }
}

/// Complete task row or projected repeating occurrence.
class Task {
  Task({
    required this.id,
    required this.title,
    this.note = '',
    this.projectId = 'inbox',
    this.categoryId = 'life',
    this.parentId,
    this.status = TaskStatus.open,
    this.priority = TaskPriority.none,
    this.pinned = false,
    this.dueDate,
    this.dueTimeMinutes,
    this.endDate,
    this.endTimeMinutes,
    this.deadlineDate,
    String? timezone,
    this.sortOrder = 0,
    this.kanbanColumnId = '',
    this.repeatKind = TaskRepeatKind.none,
    this.repeatInterval = 1,
    this.repeatUntil,
    this.repeatConfig = const {},
    this.occurrenceDate,
    this.completedOccurrences = const {},
    this.occurrenceRevisions = const {},
    this.definitionBaseKey,
    required this.createdAt,
    required this.updatedAt,
    this.completedAt,
    this.deletedAt,
    this.purgedAt,
    this.version = 1,
    this.dirty = true,
    this.labels = const [],
    this.checklistItems = const [],
    this.reminders = const [],
    this.url = '',
  }) : timezone = (timezone == null || timezone.trim().isEmpty)
           ? systemTimezoneId()
           : timezone.trim();

  final String id;
  final String title;
  final String note;
  final String projectId;
  final String categoryId;
  final String? parentId;
  final TaskStatus status;
  final TaskPriority priority;
  final bool pinned;

  /// User-local calendar date. It is never converted through UTC.
  final DateTime? dueDate;

  /// Minutes since local midnight for a wall-clock schedule.
  final int? dueTimeMinutes;
  final DateTime? endDate;
  final int? endTimeMinutes;
  final DateTime? deadlineDate;
  final String timezone;
  final int sortOrder;
  final String kanbanColumnId;
  final TaskRepeatKind repeatKind;
  final int repeatInterval;
  final DateTime? repeatUntil;
  final Map<String, dynamic> repeatConfig;

  /// Set only on a projected repeating occurrence; never persisted as the series due date.
  final String? occurrenceDate;
  final Set<String> completedOccurrences;
  final Map<String, int> occurrenceRevisions;
  final String? definitionBaseKey;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? completedAt;
  final DateTime? deletedAt;
  final DateTime? purgedAt;
  final int version;
  final bool dirty;
  final List<String> labels;
  final List<TaskChecklistItem> checklistItems;
  final List<TaskReminder> reminders;
  final String url;

  bool get completed => status == TaskStatus.completed;
  bool get deleted => deletedAt != null;
  bool get purged => purgedAt != null;
  bool get isOpen => status == TaskStatus.open && !deleted && !purged;
  bool get allDay => dueTimeMinutes == null && endTimeMinutes == null;
  bool get repeats => repeatKind != TaskRepeatKind.none;

  Task copyWith({
    String? title,
    String? note,
    String? projectId,
    String? categoryId,
    Object? parentId = _unset,
    TaskStatus? status,
    TaskPriority? priority,
    bool? pinned,
    Object? dueDate = _unset,
    Object? dueTimeMinutes = _unset,
    Object? endDate = _unset,
    Object? endTimeMinutes = _unset,
    Object? deadlineDate = _unset,
    String? timezone,
    int? sortOrder,
    String? kanbanColumnId,
    TaskRepeatKind? repeatKind,
    int? repeatInterval,
    Object? repeatUntil = _unset,
    Map<String, dynamic>? repeatConfig,
    Object? occurrenceDate = _unset,
    Set<String>? completedOccurrences,
    Map<String, int>? occurrenceRevisions,
    Object? definitionBaseKey = _unset,
    Object? completedAt = _unset,
    Object? deletedAt = _unset,
    Object? purgedAt = _unset,
    int? version,
    bool? dirty,
    List<String>? labels,
    List<TaskChecklistItem>? checklistItems,
    List<TaskReminder>? reminders,
    String? url,
    DateTime? updatedAt,
  }) {
    return Task(
      id: id,
      title: title ?? this.title,
      note: note ?? this.note,
      projectId: projectId ?? this.projectId,
      categoryId: categoryId ?? this.categoryId,
      parentId: identical(parentId, _unset)
          ? this.parentId
          : parentId as String?,
      status: status ?? this.status,
      priority: priority ?? this.priority,
      pinned: pinned ?? this.pinned,
      dueDate: identical(dueDate, _unset) ? this.dueDate : dueDate as DateTime?,
      dueTimeMinutes: identical(dueTimeMinutes, _unset)
          ? this.dueTimeMinutes
          : dueTimeMinutes as int?,
      endDate: identical(endDate, _unset) ? this.endDate : endDate as DateTime?,
      endTimeMinutes: identical(endTimeMinutes, _unset)
          ? this.endTimeMinutes
          : endTimeMinutes as int?,
      deadlineDate: identical(deadlineDate, _unset)
          ? this.deadlineDate
          : deadlineDate as DateTime?,
      timezone: timezone ?? this.timezone,
      sortOrder: sortOrder ?? this.sortOrder,
      kanbanColumnId: kanbanColumnId ?? this.kanbanColumnId,
      repeatKind: repeatKind ?? this.repeatKind,
      repeatInterval: repeatInterval ?? this.repeatInterval,
      repeatUntil: identical(repeatUntil, _unset)
          ? this.repeatUntil
          : repeatUntil as DateTime?,
      repeatConfig: repeatConfig ?? this.repeatConfig,
      occurrenceDate: identical(occurrenceDate, _unset)
          ? this.occurrenceDate
          : occurrenceDate as String?,
      completedOccurrences: completedOccurrences ?? this.completedOccurrences,
      occurrenceRevisions: occurrenceRevisions ?? this.occurrenceRevisions,
      definitionBaseKey: identical(definitionBaseKey, _unset)
          ? this.definitionBaseKey
          : definitionBaseKey as String?,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      completedAt: identical(completedAt, _unset)
          ? this.completedAt
          : completedAt as DateTime?,
      deletedAt: identical(deletedAt, _unset)
          ? this.deletedAt
          : deletedAt as DateTime?,
      purgedAt: identical(purgedAt, _unset)
          ? this.purgedAt
          : purgedAt as DateTime?,
      version: version ?? this.version,
      dirty: dirty ?? this.dirty,
      labels: labels ?? this.labels,
      checklistItems: checklistItems ?? this.checklistItems,
      reminders: reminders ?? this.reminders,
      url: url ?? this.url,
    );
  }
}

class TaskChecklistItem {
  const TaskChecklistItem({
    required this.id,
    required this.title,
    this.completed = false,
    this.sortOrder = 0,
  });

  final String id;
  final String title;
  final bool completed;
  final int sortOrder;

  TaskChecklistItem copyWith({String? title, bool? completed, int? sortOrder}) {
    return TaskChecklistItem(
      id: id,
      title: title ?? this.title,
      completed: completed ?? this.completed,
      sortOrder: sortOrder ?? this.sortOrder,
    );
  }
}

class TaskReminder {
  const TaskReminder({
    required this.id,
    required this.minuteOfDay,
    this.anchor = 'scheduled',
  });

  final String id;
  final int minuteOfDay;
  final String anchor;
}

class TaskCategory {
  const TaskCategory({
    required this.id,
    required this.name,
    required this.color,
    required this.icon,
    this.sortOrder = 0,
    this.version = 1,
    this.updatedAt = 0,
    this.deletedAt,
    this.dirty = false,
  });

  final String id;
  final String name;
  final String color;
  final String icon;
  final int sortOrder;
  final int version;
  final int updatedAt;
  final int? deletedAt;
  final bool dirty;

  bool get deleted => deletedAt != null && deletedAt! > 0;

  TaskCategory copyWith({
    String? name,
    String? color,
    String? icon,
    int? sortOrder,
    int? version,
    int? updatedAt,
    Object? deletedAt = _unset,
    bool? dirty,
  }) {
    return TaskCategory(
      id: id,
      name: name ?? this.name,
      color: color ?? this.color,
      icon: icon ?? this.icon,
      sortOrder: sortOrder ?? this.sortOrder,
      version: version ?? this.version,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: identical(deletedAt, _unset)
          ? this.deletedAt
          : deletedAt as int?,
      dirty: dirty ?? this.dirty,
    );
  }
}

class TaskProject {
  const TaskProject({
    required this.id,
    required this.name,
    required this.color,
    this.icon = '',
    this.sortOrder = 0,
    this.archived = false,
    this.folderId = '',
    this.version = 1,
    this.updatedAt = 0,
    this.dirty = false,
    this.folderDirty = false,
  });

  final String id;
  final String name;
  final String color;
  final String icon;
  final int sortOrder;
  final bool archived;
  final String folderId;
  final int version;
  final int updatedAt;
  final bool dirty;
  final bool folderDirty;

  TaskProject copyWith({
    String? name,
    String? color,
    String? icon,
    int? sortOrder,
    bool? archived,
    String? folderId,
    int? version,
    int? updatedAt,
    bool? dirty,
    bool? folderDirty,
  }) {
    return TaskProject(
      id: id,
      name: name ?? this.name,
      color: color ?? this.color,
      icon: icon ?? this.icon,
      sortOrder: sortOrder ?? this.sortOrder,
      archived: archived ?? this.archived,
      folderId: folderId ?? this.folderId,
      version: version ?? this.version,
      updatedAt: updatedAt ?? this.updatedAt,
      dirty: dirty ?? this.dirty,
      folderDirty: folderDirty ?? this.folderDirty,
    );
  }
}

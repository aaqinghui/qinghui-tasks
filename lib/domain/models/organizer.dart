// Organizer metadata models: saved filters, projects, folders and tags.
// Metadata is local-first and syncs separately from task mutations; tombstones
// preserve deletion identity across clients.
class OrganizerDocument {
  const OrganizerDocument({
    required this.kind,
    required this.id,
    required this.data,
    required this.version,
    required this.updatedAt,
    required this.dirty,
    this.deleted = false,
  });

  final String kind;
  final String id;
  final Map<String, dynamic> data;
  final int version;
  final DateTime updatedAt;
  final bool dirty;
  final bool deleted;

  factory OrganizerDocument.fromRow(
    Map<String, Object?> row,
    Map<String, dynamic> data,
  ) {
    return OrganizerDocument(
      kind: row['kind'] as String,
      id: row['id'] as String,
      data: data,
      version: row['version'] as int,
      updatedAt: DateTime.fromMillisecondsSinceEpoch(
        row['updated_at'] as int,
        isUtc: true,
      ),
      dirty: (row['dirty'] as int) == 1,
      deleted: (row['deleted'] as int? ?? 0) == 1,
    );
  }
}

class ProjectFolder {
  const ProjectFolder({
    required this.id,
    required this.name,
    this.parentId = '',
    this.icon = '📂',
    this.sortOrder = 0,
    this.collapsed = false,
    this.version = 1,
    this.updatedAt = 0,
    this.dirty = false,
  });

  final String id;
  final String name;
  final String parentId;
  final String icon;
  final int sortOrder;
  final bool collapsed;
  final int version;
  final int updatedAt;
  final bool dirty;

  ProjectFolder copyWith({
    String? name,
    String? parentId,
    String? icon,
    int? sortOrder,
    bool? collapsed,
    int? version,
    int? updatedAt,
    bool? dirty,
  }) {
    return ProjectFolder(
      id: id,
      name: name ?? this.name,
      parentId: parentId ?? this.parentId,
      icon: icon ?? this.icon,
      sortOrder: sortOrder ?? this.sortOrder,
      collapsed: collapsed ?? this.collapsed,
      version: version ?? this.version,
      updatedAt: updatedAt ?? this.updatedAt,
      dirty: dirty ?? this.dirty,
    );
  }
}

class TaskTag {
  const TaskTag({
    required this.id,
    required this.projectId,
    required this.name,
    this.color = '#4D6EF5',
    this.version = 1,
    this.deleted = false,
  });

  final String id;
  final String projectId;
  final String name;
  final String color;
  final int version;
  final bool deleted;
}

enum TaskFilterDateScope {
  all('all', '全部日期'),
  today('today', '今天'),
  overdue('overdue', '已过期'),
  next7Days('next7Days', '未来 7 天'),
  noDate('noDate', '无日期');

  const TaskFilterDateScope(this.wireValue, this.label);

  final String wireValue;
  final String label;

  static TaskFilterDateScope fromWire(String? value) {
    final normalized = value?.toLowerCase();
    return values.firstWhere(
      (scope) =>
          scope.wireValue.toLowerCase() == normalized ||
          scope.name.toLowerCase() == normalized,
      orElse: () => TaskFilterDateScope.all,
    );
  }
}

/// Filter conditions saved by a filter, task view or agent query.
class TaskFilterCriteria {
  const TaskFilterCriteria({
    this.projectId = all,
    this.categoryId = all,
    this.tagId = all,
    this.priority = all,
    this.dateScope = TaskFilterDateScope.all,
    this.includeCompleted = false,
  });

  static const all = '全部';

  final String projectId;
  final String categoryId;
  final String tagId;
  final String priority;
  final TaskFilterDateScope dateScope;
  final bool includeCompleted;

  factory TaskFilterCriteria.fromJson(Map<String, dynamic> json) {
    String selection(Object? value) {
      if (value is! String) return all;
      final normalized = value.trim();
      return normalized.isEmpty ? all : normalized;
    }

    return TaskFilterCriteria(
      projectId: selection(json['projectId']),
      categoryId: selection(json['categoryId']),
      tagId: selection(json['tagId']),
      priority: selection(json['priority']),
      dateScope: TaskFilterDateScope.fromWire(json['dateScope'] as String?),
      includeCompleted: json['includeCompleted'] == true,
    );
  }

  Map<String, Object?> toJson() => {
    'projectId': projectId,
    'categoryId': categoryId,
    'tagId': tagId,
    'priority': priority,
    'dateScope': dateScope == TaskFilterDateScope.all
        ? 'all'
        : _dateScopeWireValue(dateScope),
    'includeCompleted': includeCompleted,
  };

  static String _dateScopeWireValue(TaskFilterDateScope scope) =>
      switch (scope) {
        TaskFilterDateScope.all => 'all',
        TaskFilterDateScope.today => 'today',
        TaskFilterDateScope.overdue => 'overdue',
        TaskFilterDateScope.next7Days => 'next7Days',
        TaskFilterDateScope.noDate => 'noDate',
      };
}

class SavedTaskFilter {
  const SavedTaskFilter({
    required this.id,
    required this.name,
    required this.criteria,
    required this.updatedAt,
    this.version = 1,
    this.deleted = false,
    this.dirty = false,
  });

  final String id;
  final String name;
  final TaskFilterCriteria criteria;
  final int updatedAt;
  final int version;
  final bool deleted;
  final bool dirty;

  SavedTaskFilter copyWith({
    String? name,
    TaskFilterCriteria? criteria,
    int? updatedAt,
    int? version,
    bool? deleted,
    bool? dirty,
  }) {
    return SavedTaskFilter(
      id: id,
      name: name ?? this.name,
      criteria: criteria ?? this.criteria,
      updatedAt: updatedAt ?? this.updatedAt,
      version: version ?? this.version,
      deleted: deleted ?? this.deleted,
      dirty: dirty ?? this.dirty,
    );
  }
}

class MetadataOutboxRow {
  const MetadataOutboxRow({
    required this.mutationId,
    required this.entityType,
    required this.entityId,
    required this.operation,
    required this.baseVersion,
    required this.payload,
    required this.createdAt,
  });

  final String mutationId;
  final String entityType;
  final String entityId;
  final String operation;
  final int baseVersion;
  final Map<String, dynamic> payload;
  final int createdAt;
}

class DayPlanItem {
  const DayPlanItem({required this.taskId, this.occurrenceDate});

  final String taskId;
  final String? occurrenceDate;

  factory DayPlanItem.fromJson(Map<String, dynamic> json) {
    final occurrence = json['occurrenceDate'];
    return DayPlanItem(
      taskId: json['taskId'] as String? ?? '',
      occurrenceDate: occurrence is String && occurrence.isNotEmpty
          ? occurrence
          : null,
    );
  }

  Map<String, Object?> toJson() => {
    'taskId': taskId,
    if (occurrenceDate != null) 'occurrenceDate': occurrenceDate,
  };

  String get key => '$taskId:${occurrenceDate ?? ''}';

  @override
  bool operator ==(Object other) {
    return other is DayPlanItem &&
        other.taskId == taskId &&
        other.occurrenceDate == occurrenceDate;
  }

  @override
  int get hashCode => Object.hash(taskId, occurrenceDate);
}

class BoardColumn {
  const BoardColumn({
    required this.id,
    required this.name,
    this.color = '#4D6EF5',
    this.icon = '',
    this.sort = 0,
    this.isFixed = false,
  });

  final String id;
  final String name;
  final String color;
  final String icon;
  final int sort;
  final bool isFixed;

  factory BoardColumn.fromJson(Map<String, dynamic> json) {
    return BoardColumn(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? '',
      color: json['color'] as String? ?? '#4D6EF5',
      icon: json['icon'] as String? ?? '',
      sort: json['sort'] as int? ?? 0,
      isFixed: json['isFixed'] == true,
    );
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'color': color,
    'icon': icon,
    'sort': sort,
    'isFixed': isFixed,
  };
}

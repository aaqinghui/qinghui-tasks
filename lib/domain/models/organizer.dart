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

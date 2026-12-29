// Converts trusted Flutter-host tool results into allowlisted assistant cards.
// No model-authored UI data passes through this boundary.
import '../models/agent_card_models.dart';
import '../models/agent_tool_catalog.dart';

const _maxCardTasks = 100;
const _maxCardEvents = 100;
const _maxCardFailures = 50;
const _maxCardFacts = 10;

AgentCardView? buildAgentCardFromToolResult({
  required String name,
  required Map<String, dynamic> arguments,
  required Map<String, Object?> result,
}) {
  switch (name) {
    case 'matrix_rules_preview':
    case 'matrix_analyze':
      if (result['state'] != 'ready') return null;
      final before = result['before'], after = result['after'];
      if (before is! List ||
          after is! List ||
          before.length != 4 ||
          after.length != 4) {
        return null;
      }
      const labels = ['重要且紧急', '重要不紧急', '不重要但紧急', '不重要不紧急'];
      return AgentCardView(
        kind: name == 'matrix_rules_preview'
            ? 'matrix_preview'
            : 'matrix_result',
        title: name == 'matrix_rules_preview' ? '矩阵调整预览' : '矩阵分布',
        subtitle:
            '${result['date']} · 共 ${result['allTotal']} 条，${result['allMoved']} 条换格${result['scope'] == 'current' ? ' · 当前范围 ${result['total']} 条，${result['moved']} 条换格' : ''}',
        facts: [
          for (int i = 0; i < 4; i++)
            AgentCardFact(
              label: labels[i],
              value: name == 'matrix_analyze'
                  ? '${after[i]}'
                  : '${before[i]} → ${after[i]}',
            ),
          if (result['overlaps'] != 0)
            AgentCardFact(label: '命中多条例外', value: '${result['overlaps']}'),
        ],
      );
    case 'matrix_rules_update':
    case 'matrix_rules_restore':
      return result['saved'] == true
          ? AgentCardView(
              kind: 'matrix_result',
              title: '已保存矩阵方案',
              subtitle:
                  result['message'] as String? ?? '${result['moved']} 条任务换格',
            )
          : null;
    case 'current_time':
      return null;
    case 'task_list':
      return _taskListCard(arguments, result);
    case 'task_get':
      return _taskGetCard(result);
    case 'task_create':
    case 'task_update':
    case 'task_complete':
    case 'task_move':
    case 'task_delete':
    case 'task_restore':
    case 'task_purge':
      return _taskWriteCard(name, result);
    case 'task_batch_reschedule':
    case 'task_batch_move':
      return _batchWriteCard(name, result);
    case 'metadata_list':
      return _metadataCard(result);
    case 'project_create':
    case 'project_update':
    case 'category_create':
    case 'category_update':
    case 'category_delete':
    case 'tag_create':
    case 'tag_update':
    case 'tag_delete':
    case 'filter_create':
    case 'filter_update':
    case 'filter_delete':
      return _organizerWriteCard(name, arguments, result);
    default:
      return null;
  }
}

AgentCardView _taskListCard(
  Map<String, dynamic> arguments,
  Map<String, Object?> result,
) {
  final rawTasks = result['tasks'];
  final tasks = <AgentCardTask>[];
  var truncated = result['truncated'] == true;
  if (rawTasks is List) {
    for (final raw in rawTasks.whereType<Map>()) {
      if (tasks.length >= _maxCardTasks) {
        truncated = true;
        break;
      }
      final task = _taskFromMap(raw);
      if (task != null) tasks.add(task);
    }
  }
  final events = <AgentCardExternalEvent>[];
  final rawEvents = result['externalEvents'];
  if (rawEvents is List) {
    for (final raw in rawEvents.whereType<Map>()) {
      if (events.length >= _maxCardEvents) {
        truncated = true;
        break;
      }
      final event = _externalEventFromMap(raw);
      if (event != null) events.add(event);
    }
  }
  final facts = <AgentCardFact>[];
  final external = result['external'];
  if (external is Map) {
    final reason = (external['reason'] as String? ?? '').trim();
    if (reason.isNotEmpty) {
      facts.add(AgentCardFact(label: '外部日程', value: reason));
    }
  }
  final status = arguments['status'] as String? ?? 'all';
  final completedPreset = arguments['completedPreset'] as String? ?? '';
  final completedFrom = arguments['completedFrom'] as String? ?? '';
  final completedTo = arguments['completedTo'] as String? ?? '';
  final title = completedPreset == 'this_week'
      ? '本周已完成任务'
      : completedFrom.isNotEmpty || completedTo.isNotEmpty
      ? '已完成任务'
      : switch (status) {
          'open' => '未完成任务',
          'completed' => '已完成任务',
          'deleted' => '最近删除',
          _ => '任务列表',
        };
  return AgentCardView(
    kind: 'task_collection',
    title: title,
    tasks: tasks,
    externalEvents: events,
    facts: _boundedFacts(facts),
    truncated: truncated,
  );
}

AgentCardView? _taskGetCard(Map<String, Object?> result) {
  final event = result['externalEvent'];
  if (event is Map) {
    final parsed = _externalEventFromMap(event);
    if (parsed == null) return null;
    return AgentCardView(
      kind: 'task_collection',
      title: '外部日程',
      externalEvents: [parsed],
    );
  }
  final raw = result['task'] ?? result;
  final task = raw is Map ? _taskFromMap(raw) : null;
  if (task == null) return null;
  return AgentCardView(
    kind: 'task_result',
    title: task.title.isEmpty ? '任务' : task.title,
    tasks: [task],
  );
}

AgentCardView? _taskWriteCard(String name, Map<String, Object?> result) {
  final raw = result['task'] ?? result;
  final task = raw is Map
      ? _taskFromMap(
          raw,
          forceDeleted:
              result['deleted'] == true ||
              name == 'task_delete' ||
              name == 'task_purge',
        )
      : null;
  if (task == null) return null;
  return AgentCardView(
    kind: 'task_result',
    title: task.title.isEmpty ? AgentToolCatalog.labelOf(name) : task.title,
    tasks: [task],
  );
}

AgentCardView _batchWriteCard(String name, Map<String, Object?> result) {
  final updated = <AgentCardTask>[];
  var truncated = false;
  final rawUpdated = result['updated'];
  if (rawUpdated is List) {
    for (final raw in rawUpdated.whereType<Map>()) {
      if (updated.length >= _maxCardTasks) {
        truncated = true;
        break;
      }
      final task = _taskFromMap(raw);
      if (task != null) updated.add(task);
    }
  }
  final failures = <AgentCardFailure>[];
  final rawFailed = result['failed'];
  if (rawFailed is List) {
    for (final raw in rawFailed.whereType<Map>()) {
      if (failures.length >= _maxCardFailures) {
        truncated = true;
        break;
      }
      final taskId = (raw['taskId'] as String? ?? '').trim();
      final message = (raw['message'] as String? ?? '').trim();
      if (taskId.isEmpty && message.isEmpty) continue;
      final title = updated
          .where((task) => task.taskId == taskId)
          .map((task) => task.title)
          .firstOrNull;
      failures.add(
        AgentCardFailure(
          taskId: taskId,
          title: title ?? (taskId.isEmpty ? '任务' : taskId),
          message: message,
        ),
      );
    }
  }
  return AgentCardView(
    kind: 'batch_result',
    title: AgentToolCatalog.labelOf(name),
    tasks: updated,
    failures: failures,
    facts: [
      AgentCardFact(label: '成功', value: '${updated.length} 项'),
      AgentCardFact(label: '失败', value: '${failures.length} 项'),
    ],
    truncated: truncated,
  );
}

AgentCardView? _metadataCard(Map<String, Object?> result) {
  final raw = result['metadata'];
  if (raw is! Map) return null;
  final facts = <AgentCardFact>[];
  for (final (key, label) in const [
    ('projects', '清单'),
    ('categories', '分类'),
    ('tags', '标签'),
    ('filters', '筛选器'),
  ]) {
    final list = raw[key];
    if (list is List) {
      facts.add(AgentCardFact(label: label, value: '${list.length} 个'));
    }
  }
  if (facts.isEmpty) return null;
  return AgentCardView(
    kind: 'summary',
    title: '组织信息',
    subtitle: '清单、分类、标签与筛选器',
    facts: _boundedFacts(facts),
  );
}

AgentCardView? _organizerWriteCard(
  String name,
  Map<String, dynamic> arguments,
  Map<String, Object?> result,
) {
  final entityKey = switch (name.split('_').first) {
    'project' => 'project',
    'category' => 'category',
    'tag' => 'tag',
    'filter' => 'filter',
    _ => '',
  };
  final raw = entityKey.isEmpty ? null : result[entityKey];
  final entity = raw is Map ? raw : const {};
  final deleted =
      result['deleted'] == true ||
      result['deleted'] == 1 ||
      name.endsWith('_delete');
  final nameValue = (entity['name'] as String? ?? '').trim().isNotEmpty
      ? (entity['name'] as String).trim()
      : (arguments['name'] as String? ?? '').trim();
  if (entity.isEmpty && nameValue.isEmpty && !deleted) return null;
  return AgentCardView(
    kind: 'summary',
    title: AgentToolCatalog.labelOf(name),
    facts: _boundedFacts([
      if (nameValue.isNotEmpty) AgentCardFact(label: '名称', value: nameValue),
      AgentCardFact(label: '状态', value: deleted ? '已删除' : '已保存'),
    ]),
  );
}

AgentCardTask? _taskFromMap(Map raw, {bool forceDeleted = false}) {
  final taskId = (raw['id'] as String? ?? raw['taskId'] as String? ?? '')
      .trim();
  final title = (raw['title'] as String? ?? '').trim();
  if (taskId.isEmpty && title.isEmpty) return null;
  var checklistOpen = 0;
  final checklist = raw['checklistItems'];
  if (checklist is List) {
    checklistOpen = checklist
        .whereType<Map>()
        .where((item) => item['completed'] != true)
        .length;
  }
  return AgentCardTask(
    taskId: taskId,
    title: title,
    dueDate: raw['dueDate'] as String? ?? '',
    dueTime: raw['dueTime'] as String? ?? '',
    endDate: raw['endDate'] as String? ?? '',
    endTime: raw['endTime'] as String? ?? '',
    projectId: raw['projectId'] as String? ?? '',
    categoryId: raw['categoryId'] as String? ?? '',
    completed:
        raw['completed'] == true ||
        (raw['completedOccurrenceDates'] is List &&
            (raw['completedOccurrenceDates'] as List).isNotEmpty),
    completedAt: raw['completedAt'] as String? ?? '',
    completedOccurrenceDates: [
      for (final date in (raw['completedOccurrenceDates'] as List? ?? const []))
        if (date is String && date.trim().isNotEmpty) date.trim(),
    ],
    deleted: forceDeleted || raw['deleted'] == true,
    readOnly: raw['readOnly'] == true,
    sourceName: raw['sourceName'] as String? ?? '',
    tags: [
      for (final value in (raw['tagNames'] as List? ?? const []))
        if (value is String && value.trim().isNotEmpty) value.trim(),
    ],
    checklistOpen: checklistOpen,
  );
}

AgentCardExternalEvent? _externalEventFromMap(Map raw) {
  final eventId = (raw['id'] as String? ?? raw['eventId'] as String? ?? '')
      .trim();
  final title = (raw['title'] as String? ?? '').trim();
  if (eventId.isEmpty && title.isEmpty) return null;
  return AgentCardExternalEvent(
    eventId: eventId,
    title: title,
    startDate: raw['startDate'] as String? ?? '',
    endDate: raw['endDate'] as String? ?? '',
    startTime: raw['startTime'] as String? ?? '',
    endTime: raw['endTime'] as String? ?? '',
    allDay: raw['allDay'] == true,
    calendarName:
        raw['calendarName'] as String? ?? raw['sourceName'] as String? ?? '',
    location: raw['location'] as String? ?? '',
  );
}

List<AgentCardFact> _boundedFacts(List<AgentCardFact> facts) =>
    facts.take(_maxCardFacts).toList(growable: false);

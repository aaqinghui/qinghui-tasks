// Single host-side executor for all 30 agent tools.
// Validates arguments, enforces expected versions and writes through the
// operation ledger plus task outbox in one transaction. External calendar
// reads stay read-only and never enter task tables or sync logs.
import 'dart:convert';
import 'package:uuid/uuid.dart';

import '../data/repositories/external_calendar_repository.dart';
import '../data/repositories/task_repository.dart';
import '../domain/services/task_markdown.dart';
import '../domain/models/agent.dart';
import '../domain/models/organizer.dart';
import '../domain/models/task.dart';
import '../domain/models/task_draft.dart';
import '../domain/services/local_date.dart';
import '../domain/services/generated/qh_control_policy.dart';
import '../domain/services/system_timezone.dart';
import 'agent_repeat_parser.dart';
import 'matrix_agent_tools.dart';

part 'agent_tool_arguments.dart';
part 'agent_tool_organizer_writes.dart';
part 'agent_tool_reads.dart';
part 'agent_tool_result_payloads.dart';
part 'agent_tool_task_writes.dart';

/// Executes read and write agent tools against the local repository.
class AgentToolExecutor {
  AgentToolExecutor({
    required TaskRepository repository,
    required ExternalCalendarRepository externalCalendars,
    DateTime Function()? clock,
    MatrixAgentTools? matrix,
  }) : matrix = matrix ?? MatrixAgentTools(repository, clock ?? DateTime.now),
       _repository = repository,
       _externalCalendars = externalCalendars,
       _clock = clock ?? DateTime.now;

  final MatrixAgentTools matrix;
  final TaskRepository _repository;
  final ExternalCalendarRepository _externalCalendars;
  final DateTime Function() _clock;

  Map<String, Object?> execute({
    required String name,
    required Map<String, dynamic> arguments,
    required String operationId,
  }) {
    if (AgentToolCatalog.find(name) == null) {
      throw AgentToolException('UNKNOWN_TOOL', '不支持的工具：$name');
    }
    if (name.startsWith('matrix_')) return matrix.execute(name, arguments);
    if (AgentToolCatalog.isWrite(name)) {
      return _repository.executeAgentOperation(
        operationId: operationId,
        toolName: name,
        arguments: arguments,
        action: () {
          try {
            return _executeWrite(name, arguments, operationId);
          } on TaskValidationException catch (error) {
            throw AgentToolException('INVALID_ARGUMENT', error.message);
          }
        },
      );
    }
    return _executeRead(name, arguments);
  }

  Map<String, Object?> _executeRead(String name, Map<String, dynamic> args) {
    return switch (name) {
      'current_time' => _currentTime(),
      'metadata_list' => _metadataList(args),
      'task_list' => _taskList(args),
      'task_get' => _taskGet(args),
      _ => throw const AgentToolException('UNKNOWN_TOOL', '不支持的工具'),
    };
  }

  Map<String, Object?> _executeWrite(
    String name,
    Map<String, dynamic> args,
    String operationId,
  ) {
    return switch (name) {
      'task_create' => _taskCreate(args, operationId),
      'task_update' => _taskUpdate(args),
      'task_complete' => _taskComplete(args),
      'task_move' => _taskMove(args),
      'task_delete' => _taskDelete(args),
      'task_restore' => _taskRestore(args),
      'task_purge' => _taskPurge(args),
      'task_batch_reschedule' => _taskBatchReschedule(args),
      'task_batch_move' => _taskBatchMove(args),
      'project_create' => _projectCreate(args, operationId),
      'project_update' => _projectUpdate(args),
      'category_create' => _categoryCreate(args, operationId),
      'category_update' => _categoryUpdate(args),
      'category_delete' => _categoryDelete(args),
      'tag_create' => _tagCreate(args, operationId),
      'tag_update' => _tagUpdate(args),
      'tag_delete' => _tagDelete(args),
      'filter_create' => _filterCreate(args, operationId),
      'filter_update' => _filterUpdate(args),
      'filter_delete' => _filterDelete(args),
      _ => throw const AgentToolException('UNKNOWN_TOOL', '不支持的工具'),
    };
  }
}

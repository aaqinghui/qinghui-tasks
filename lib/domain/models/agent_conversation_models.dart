// Conversation, approval and rendered tool-result message contracts.
import 'dart:convert';

import 'agent_tool_catalog.dart';

class AgentConversation {
  const AgentConversation({
    required this.id,
    required this.title,
    required this.updatedAt,
    this.deleted = false,
    this.snapshotJson = '',
  });

  final String id;
  final String title;
  final int updatedAt;
  final bool deleted;
  final String snapshotJson;
}

class AgentApprovalField {
  const AgentApprovalField({required this.label, required this.value});

  final String label;
  final String value;
}

class AgentApprovalRequest {
  const AgentApprovalRequest({
    required this.operationId,
    required this.name,
    required this.label,
    required this.title,
    required this.summary,
    this.fields = const [],
    this.warning = '',
    this.details = '',
  });

  final String operationId;
  final String name;
  final String label;
  final String title;
  final String summary;
  final List<AgentApprovalField> fields;
  final String warning;
  final String details;

  static AgentApprovalRequest? fromEvent(Map<String, dynamic> event) {
    final operationId = event['operationId'] as String? ?? '';
    if (operationId.isEmpty) return null;
    final name = event['name'] as String? ?? '';
    final fields = <AgentApprovalField>[];
    final rawFields = event['fields'];
    if (rawFields is List) {
      for (final value in rawFields.whereType<Map>()) {
        final label = value['label'] as String? ?? '';
        final content = value['value'] as String? ?? '';
        if (label.isNotEmpty || content.isNotEmpty) {
          fields.add(AgentApprovalField(label: label, value: content));
        }
      }
    }
    final rawDetails = event['details'];
    final arguments = event['arguments'] ?? rawDetails;
    return AgentApprovalRequest(
      operationId: operationId,
      name: name,
      label: event['label'] as String? ?? AgentToolCatalog.labelOf(name),
      title: event['title'] as String? ?? AgentToolCatalog.labelOf(name),
      summary: event['summary'] as String? ?? '',
      fields: fields,
      warning: event['warning'] as String? ?? '',
      details: arguments == null
          ? ''
          : const JsonEncoder.withIndent('  ').convert(arguments),
    );
  }

  String get callId {
    final separator = operationId.indexOf(':');
    return separator >= 0 && separator + 1 < operationId.length
        ? operationId.substring(separator + 1)
        : '';
  }
}

class AgentTaskResultView {
  const AgentTaskResultView({
    required this.taskId,
    required this.title,
    required this.dueDate,
    required this.dueTime,
    required this.projectId,
    required this.completed,
    required this.deleted,
    required this.readOnly,
    required this.sourceName,
  });

  final String taskId;
  final String title;
  final String dueDate;
  final String dueTime;
  final String projectId;
  final bool completed;
  final bool deleted;
  final bool readOnly;
  final String sourceName;

  static AgentTaskResultView? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'] as String? ?? '';
    if (id.isEmpty) return null;
    return AgentTaskResultView(
      taskId: id,
      title: raw['title'] as String? ?? '',
      dueDate: raw['dueDate'] as String? ?? '',
      dueTime: raw['dueTime'] as String? ?? '',
      projectId: raw['projectId'] as String? ?? '',
      completed: raw['completed'] == true,
      deleted: raw['deleted'] == true,
      readOnly: raw['readOnly'] == true,
      sourceName: raw['sourceName'] as String? ?? '',
    );
  }
}

class AgentToolCallView {
  const AgentToolCallView({
    required this.callId,
    required this.name,
    required this.status,
    this.inputSummary = '',
    this.resultSummary = '',
    this.error = '',
    this.taskResult,
  });

  final String callId;
  final String name;
  final String status;
  final String inputSummary;
  final String resultSummary;
  final String error;
  final AgentTaskResultView? taskResult;

  static List<AgentToolCallView> fromList(
    Object? raw, {
    Map<String, AgentTaskResultView> resultsByCallId = const {},
  }) {
    if (raw is! List) return const [];
    return [
      for (final value in raw.whereType<Map>())
        AgentToolCallView(
          callId: value['callId'] as String? ?? '',
          name: value['name'] as String? ?? '',
          status: value['status'] as String? ?? 'unknown',
          inputSummary: value['inputSummary'] as String? ?? '',
          resultSummary: value['resultSummary'] as String? ?? '',
          error: value['error'] as String? ?? '',
          taskResult: resultsByCallId[value['callId'] as String? ?? ''],
        ),
    ].where((call) => call.callId.isNotEmpty && call.name.isNotEmpty).toList();
  }
}

class AgentChatMessage {
  const AgentChatMessage({
    required this.id,
    required this.user,
    required this.text,
    this.thinking = '',
    this.toolCalls = const [],
  });

  final String id;
  final bool user;
  final String text;
  final String thinking;
  final List<AgentToolCallView> toolCalls;

  static List<AgentChatMessage> fromSnapshot(Map<String, dynamic> snapshot) {
    final raw = snapshot['messages'];
    if (raw is! List) return const [];
    final resultsByCallId = _resultsByCallId(snapshot['results']);
    final result = <AgentChatMessage>[];
    for (var index = 0; index < raw.length; index++) {
      final value = raw[index];
      if (value is! Map) continue;
      final role = value['role'] as String? ?? '';
      final id = value['id'] as String? ?? '$index';
      final text = value['text'] as String? ?? '';
      if (role == 'user') {
        if (text.trim().isNotEmpty) {
          result.add(AgentChatMessage(id: id, user: true, text: text));
        }
        continue;
      }
      final thinking = value['thinking'] as String? ?? '';
      final tools = AgentToolCallView.fromList(
        value['toolCalls'],
        resultsByCallId: resultsByCallId,
      );
      if (text.trim().isEmpty && thinking.trim().isEmpty && tools.isEmpty) {
        continue;
      }
      result.add(
        AgentChatMessage(
          id: id,
          user: false,
          text: text,
          thinking: thinking,
          toolCalls: tools,
        ),
      );
    }
    return result;
  }

  static AgentChatMessage? streamingFromSnapshot(
    Map<String, dynamic> snapshot,
  ) {
    final streaming = snapshot['streaming'];
    if (streaming is! Map) return null;
    final value = Map<String, dynamic>.from(streaming);
    final text = value['text'] as String? ?? '';
    final thinking = value['thinking'] as String? ?? '';
    final resultsByCallId = _resultsByCallId(snapshot['results']);
    final tools = AgentToolCallView.fromList(
      value['toolCalls'],
      resultsByCallId: resultsByCallId,
    );
    if (text.trim().isEmpty && thinking.trim().isEmpty && tools.isEmpty) {
      return null;
    }
    return AgentChatMessage(
      id: 'streaming',
      user: false,
      text: text,
      thinking: thinking,
      toolCalls: tools,
    );
  }

  static Map<String, AgentTaskResultView> _resultsByCallId(Object? raw) {
    if (raw is! List) return const {};
    final result = <String, AgentTaskResultView>{};
    for (final value in raw.whereType<Map>()) {
      final callId = value['callId'] as String? ?? '';
      final task = AgentTaskResultView.fromJson(value['task']);
      if (callId.isEmpty || task == null) continue;
      result[callId] = task;
    }
    return result;
  }
}

class AgentMarkdownDocument {
  const AgentMarkdownDocument({
    required this.id,
    required this.blocks,
    this.truncated = false,
  });

  final String id;
  final List<Map<String, dynamic>> blocks;
  final bool truncated;

  static AgentMarkdownDocument? fromJson(
    Object? raw, {
    String fallbackId = '',
  }) {
    if (raw is! Map) return null;
    final id = raw['id'] as String? ?? fallbackId;
    final blocks = parseBlocks(raw['blocks']);
    if (id.isEmpty && blocks.isEmpty) return null;
    return AgentMarkdownDocument(
      id: id,
      blocks: blocks,
      truncated: raw['truncated'] == true,
    );
  }

  static List<Map<String, dynamic>> parseBlocks(Object? raw) {
    if (raw is! List) return const [];
    return [
      for (final block in raw.whereType<Map>())
        Map<String, dynamic>.from(block),
    ];
  }
}

// Conversation, approval and rendered tool-result message contracts.
// Runtime v2 embeds results per call. Older archives only expose the bounded
// results list. Never correlate calls across snapshots or conversations.
import 'dart:convert';

import 'agent_card_models.dart';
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

  static AgentTaskResultView? fromJson(Object? raw, {bool deleted = false}) {
    if (raw is! Map && !deleted) return null;
    final data = raw is Map ? raw : const {};
    final id = data['id'] as String? ?? '';
    if (id.isEmpty && !deleted && (data['title'] as String? ?? '').isEmpty) {
      return null;
    }
    return AgentTaskResultView(
      taskId: id,
      title: data['title'] as String? ?? '',
      dueDate: data['dueDate'] as String? ?? '',
      dueTime: data['dueTime'] as String? ?? '',
      projectId: data['projectId'] as String? ?? '',
      completed: data['completed'] == true,
      deleted: deleted || data['deleted'] == true,
      readOnly: data['readOnly'] == true,
      sourceName: data['sourceName'] as String? ?? '',
    );
  }
}

/// Read-only tool presentation. A result without a task still ends approval.
class AgentToolCallView {
  const AgentToolCallView({
    required this.callId,
    required this.name,
    required this.status,
    this.inputSummary = '',
    this.resultSummary = '',
    this.error = '',
    this.taskResult,
    this.card,
    this.hasResult = false,
    this.restoring = false,
  });

  final String callId;
  final String name;
  final String status;
  final String inputSummary;
  final String resultSummary;
  final String error;
  final AgentTaskResultView? taskResult;
  final AgentCardView? card;
  final bool hasResult;
  final bool restoring;

  String get label => name == 'task_complete'
      ? (restoring ? '恢复任务' : '完成任务')
      : AgentToolCatalog.labelOf(name);

  static List<AgentToolCallView> fromList(
    Object? raw, {
    Map<String, Map> resultsByCallId = const {},
  }) {
    if (raw is! List) return const [];
    final calls = <AgentToolCallView>[];
    for (final value in raw.whereType<Map>()) {
      final id = value['callId'] as String? ?? '';
      final name = value['name'] as String? ?? '';
      if (id.isEmpty || name.isEmpty) continue;
      // Top-level results only retain the last 20 business cards.
      final nested = value['result'];
      final result = nested is Map ? nested : resultsByCallId[id];
      final args = value['arguments'];
      final status = value['status'] as String? ?? 'unknown';
      calls.add(
        AgentToolCallView(
          callId: id,
          name: name,
          status: result?['rejected'] == true || status == 'rejected'
              ? 'rejected'
              : result?['isError'] == true
              ? 'failed'
              : status,
          inputSummary: value['inputSummary'] as String? ?? '',
          resultSummary: value['resultSummary'] as String? ?? '',
          error: value['error'] as String? ?? '',
          hasResult: result != null,
          restoring: args is Map && args['completed'] == false,
          taskResult: AgentTaskResultView.fromJson(
            result?['task'],
            deleted: result?['deleted'] == true,
          ),
          card: AgentCardView.fromJson(value['presentation'] ?? value['card']),
        ),
      );
    }
    return calls;
  }
}

/// One user or assistant message. Missing thinking durations stay absent.
class AgentChatMessage {
  const AgentChatMessage({
    required this.id,
    required this.user,
    required this.text,
    this.thinking = '',
    this.thinkingSeconds,
    this.toolCalls = const [],
  });

  final String id;
  final bool user;
  final String text;
  final String thinking;
  final int? thinkingSeconds;

  static int? _seconds(Map value) {
    final ms = value['thinkingMs'];
    if (ms is num && ms > 0) return ms < 1000 ? 1 : ms ~/ 1000;
    final seconds = value['thinkingSeconds'];
    return seconds is num && seconds >= 1 ? seconds.toInt() : null;
  }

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
          thinkingSeconds: _seconds(value),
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
      thinkingSeconds: _seconds(value),
      toolCalls: tools,
    );
  }

  static Map<String, Map> _resultsByCallId(Object? raw) {
    if (raw is! List) return const {};
    final result = <String, Map>{};
    for (final value in raw.whereType<Map>()) {
      final callId = value['callId'] as String? ?? '';
      if (callId.isNotEmpty) result[callId] = value;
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

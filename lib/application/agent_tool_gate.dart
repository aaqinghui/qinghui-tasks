// Host-side approval gate for agent tools.
// Each write approval is one-shot and bound to the tool name, normalized
// arguments and data-space identity; mismatches fail closed.
import 'dart:convert';

import '../data/repositories/task_repository.dart';
import '../domain/models/agent.dart';

class AgentApprovalScope {
  const AgentApprovalScope({this.dataSpaceKey = '', this.writerGeneration = 0});

  final String dataSpaceKey;
  final int writerGeneration;
}

class _ApprovalBinding {
  const _ApprovalBinding({
    required this.name,
    required this.argumentsDigest,
    required this.scope,
  });

  final String name;
  final String argumentsDigest;
  final AgentApprovalScope scope;
}

String canonicalToolArguments(Object? value) {
  if (value is Map) {
    final keys = value.keys.map((key) => key.toString()).toList()..sort();
    return '{${keys.map((key) => '${jsonEncode(key)}:${canonicalToolArguments(value[key])}').join(',')}}';
  }
  if (value is List) {
    return '[${value.map(canonicalToolArguments).join(',')}]';
  }
  return jsonEncode(value);
}

/// Enforces one-shot approval bindings for write tools.
class AgentToolGate {
  final Map<String, _ApprovalBinding> _approvedOperations = {};

  /// Binds a one-time write approval to its tool, normalized arguments and
  /// write-space identity. An approval without a binding is never granted.
  void approve(
    String operationId, {
    required String name,
    required Map<String, dynamic> arguments,
    AgentApprovalScope scope = const AgentApprovalScope(),
  }) {
    final normalized = operationId.trim();
    if (normalized.isEmpty || name.trim().isEmpty) return;
    _approvedOperations[normalized] = _ApprovalBinding(
      name: name,
      argumentsDigest: canonicalToolArguments(arguments),
      scope: scope,
    );
  }

  void revoke(String operationId) {
    _approvedOperations.remove(operationId.trim());
  }

  void clear() => _approvedOperations.clear();

  Map<String, dynamic> call({
    required Set<String> enabledTools,
    required String name,
    required Map<String, dynamic> arguments,
    required String operationId,
    required Map<String, dynamic> Function() invoke,
    AgentApprovalScope scope = const AgentApprovalScope(),
  }) {
    if (!AgentToolCatalog.permitted(name, enabledTools)) {
      return {'ok': false, 'code': 'TOOL_DISABLED', 'message': '该工具已在助手设置中关闭'};
    }
    if (AgentToolCatalog.isWrite(name)) {
      final approval = _approvedOperations.remove(operationId.trim());
      if (approval == null) {
        return {
          'ok': false,
          'code': 'APPROVAL_REQUIRED',
          'message': '写操作需要用户确认',
        };
      }
      if (approval.name != name ||
          approval.argumentsDigest != canonicalToolArguments(arguments) ||
          approval.scope.dataSpaceKey != scope.dataSpaceKey ||
          approval.scope.writerGeneration != scope.writerGeneration) {
        return {
          'ok': false,
          'code': 'APPROVAL_MISMATCH',
          'message': '审批参数或数据空间已变化，请重新确认',
        };
      }
    }
    try {
      return {'ok': true, 'data': invoke()};
    } on AgentToolException catch (error) {
      return {'ok': false, 'code': error.code, 'message': error.message};
    } on TaskValidationException catch (error) {
      return {
        'ok': false,
        'code': 'INVALID_ARGUMENT',
        'message': error.message,
      };
    } on Exception catch (error) {
      return {
        'ok': false,
        'code': 'TOOL_FAILED',
        'message': error is FormatException ? error.message : '工具执行失败，请稍后重试',
      };
    }
  }
}

import '../data/repositories/task_repository.dart';
import '../domain/models/agent.dart';

class AgentToolGate {
  final Set<String> _approvedOperations = {};

  void approve(String operationId) {
    if (operationId.trim().isNotEmpty) _approvedOperations.add(operationId);
  }

  void revoke(String operationId) {
    _approvedOperations.remove(operationId);
  }

  void clear() => _approvedOperations.clear();

  Map<String, dynamic> call({
    required Set<String> enabledTools,
    required String name,
    required Map<String, dynamic> arguments,
    required String operationId,
    required Map<String, dynamic> Function() invoke,
  }) {
    if (!enabledTools.contains(name)) {
      return {'ok': false, 'code': 'TOOL_DISABLED', 'message': '该工具已在助手设置中关闭'};
    }
    if (AgentToolCatalog.isWrite(name) &&
        !_approvedOperations.remove(operationId)) {
      return {'ok': false, 'code': 'APPROVAL_REQUIRED', 'message': '写操作需要用户确认'};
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

typedef AgentToolInvoker =
    Map<String, dynamic> Function(
      String name,
      Map<String, dynamic> arguments,
      String operationId,
    );
typedef AgentEventCallback = void Function(Map<String, dynamic> event);
typedef AgentRuntimeFactory =
    AgentRuntimeTransport Function({
      required AgentToolInvoker invokeTool,
      required AgentEventCallback onEvent,
      required Future<String?> Function() readApiKey,
    });

abstract class AgentRuntimeTransport {
  Future<void> configure(Map<String, dynamic> config);
  Future<void> sendPrompt(String text, String requestId);
  Future<void> stop();
  Future<void> newConversation();
  Future<void> requestHistory();
  Future<void> requestModels();
  Future<void> openConversation(String id);
  Future<void> renameConversation(String id, String title);
  Future<void> deleteConversation(String id);
  Future<void> approve(String operationId, bool allow);
  Future<void> clearBrowserData();
  void dispose();
}

class UnavailableAgentRuntime implements AgentRuntimeTransport {
  @override
  Future<void> configure(Map<String, dynamic> config) async {}

  @override
  Future<void> sendPrompt(String text, String requestId) async {}

  @override
  Future<void> stop() async {}

  @override
  Future<void> newConversation() async {}

  @override
  Future<void> requestHistory() async {}

  @override
  Future<void> requestModels() async {}

  @override
  Future<void> openConversation(String id) async {}

  @override
  Future<void> renameConversation(String id, String title) async {}

  @override
  Future<void> deleteConversation(String id) async {}

  @override
  Future<void> approve(String operationId, bool allow) async {}

  @override
  Future<void> clearBrowserData() async {}

  @override
  void dispose() {}
}

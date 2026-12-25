import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/app/app_preferences.dart';
import 'package:qinghui_tasks/application/agent_controller.dart';
import 'package:qinghui_tasks/application/agent_runtime_transport.dart';
import 'package:qinghui_tasks/application/task_controller.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/design/material.dart';
import 'package:qinghui_tasks/design/qh_theme.dart';
import 'package:qinghui_tasks/features/assistant/assistant_page.dart';
import 'package:qinghui_tasks/platform/agent_credentials.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _NoticeRuntime implements AgentRuntimeTransport {
  late AgentEventCallback onEvent;
  final List<String> sent = [];
  int newConversationCount = 0;

  @override
  Future<void> sendPrompt(String text, String requestId) async {
    sent.add(text);
  }

  @override
  Future<void> newConversation() async {
    newConversationCount++;
  }

  @override
  Future<void> configure(Map<String, dynamic> config) async {}

  @override
  Future<void> openConversation(String id) async {}

  @override
  Future<void> approve(String operationId, bool allow) async {}

  @override
  Future<void> clearBrowserData() async {}

  @override
  Future<void> deleteConversation(String id) async {}

  @override
  void dispose() {}

  @override
  Future<void> renameConversation(String id, String title) async {}

  @override
  Future<void> requestHistory() async {}

  @override
  Future<void> requestModels() async {}

  @override
  Future<void> stop() async {}
}

void main() {
  testWidgets(
    'archived history stays silent until a send switches the context',
    (tester) async {
      tester.view.physicalSize = const Size(420, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({});
      final preferences = await SharedPreferences.getInstance();
      final database = QhDatabase.inMemory();
      addTearDown(database.close);
      final repository = TaskRepository(database);
      repository.saveAgentConversation(
        id: '1',
        workspaceKey: 'local',
        title: '旧会话',
        snapshotJson: jsonEncode({
          'type': 'agentSnapshot',
          'conversationId': '1',
          'status': 'idle',
          'messages': [
            {'id': 'u1', 'role': 'user', 'text': '旧会话'},
            {'id': 'a1', 'role': 'assistant', 'text': '旧回复'},
          ],
        }),
        updatedAt: 100,
      );
      final runtime = _NoticeRuntime();
      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(preferences),
          qhDatabaseProvider.overrideWithValue(database),
          agentCredentialStoreProvider.overrideWithValue(
            MemoryAgentCredentialStore(),
          ),
          agentRuntimeFactoryProvider.overrideWithValue(({
            required invokeTool,
            required onEvent,
            required readApiKey,
          }) {
            runtime.onEvent = onEvent;
            return runtime;
          }),
        ],
      );
      addTearDown(container.dispose);
      final controller = container.read(agentHostControllerProvider.notifier);
      await controller.saveSettings(
        provider: 'custom',
        api: 'openai-completions',
        baseUrl: 'https://models.example.com/v1',
        model: 'test-model',
        thinkingLevel: 'medium',
        promptTemplate: '',
        apiKey: 'secret',
      );
      await controller.ensureStarted();

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: QhTheme.light(),
            home: const Scaffold(body: AssistantPage()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('旧会话'), findsOneWidget);
      expect(find.text('旧回复'), findsOneWidget);
      expect(find.text('已显示本机保存的会话记录'), findsNothing);
      expect(find.textContaining('当前运行时上下文不可用'), findsNothing);

      runtime.onEvent({
        'type': 'agentSnapshot',
        'conversationId': '1',
        'status': 'idle',
        'messages': const [],
      });
      runtime.onEvent({'type': 'agentReady', 'conversationId': '2'});
      runtime.onEvent({
        'type': 'agentSnapshot',
        'conversationId': '2',
        'status': 'idle',
        'messages': const [],
      });
      await tester.pump();
      expect(find.textContaining('已开启新的上下文'), findsNothing);

      await controller.send('新的问题');
      await tester.pump();

      expect(runtime.sent, ['新的问题']);
      expect(find.text('已开启新的上下文，此前的记录仍保留在本机历史中'), findsOneWidget);
      expect(find.text('旧会话'), findsOneWidget);
      expect(find.text('旧回复'), findsOneWidget);
      expect(find.text('新的问题'), findsOneWidget);

      runtime.onEvent({
        'type': 'agentSnapshot',
        'conversationId': '2',
        'status': 'idle',
        'messages': [
          {'id': 'u2', 'role': 'user', 'text': '新的问题'},
          {'id': 'a2', 'role': 'assistant', 'text': '新的回复'},
        ],
      });
      await tester.pumpAndSettle();

      expect(find.text('已开启新的上下文，此前的记录仍保留在本机历史中'), findsOneWidget);
      expect(find.text('旧会话'), findsOneWidget);
      expect(find.text('新的回复'), findsOneWidget);
    },
  );
}

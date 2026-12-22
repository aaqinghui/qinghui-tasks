import 'package:qinghui_tasks/design/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/app/app_preferences.dart';
import 'package:qinghui_tasks/app/qinghui_app.dart';
import 'package:qinghui_tasks/application/agent_controller.dart';
import 'package:qinghui_tasks/application/agent_runtime_transport.dart';
import 'package:qinghui_tasks/application/task_controller.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';
import 'package:qinghui_tasks/platform/agent_credentials.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _PageFakeRuntime implements AgentRuntimeTransport {
  late AgentEventCallback onEvent;
  late AgentToolInvoker invokeTool;
  late Future<String?> Function() readApiKey;
  Map<String, dynamic> config = const {};
  final sent = <String>[];
  final approvals = <(String, bool)>[];

  @override
  Future<void> configure(Map<String, dynamic> config) async {
    this.config = Map<String, dynamic>.from(config);
  }

  @override
  Future<void> sendPrompt(String text, String requestId) async {
    sent.add(text);
  }

  @override
  Future<void> approve(String operationId, bool allow) async {
    approvals.add((operationId, allow));
  }

  @override
  Future<void> clearBrowserData() async {}

  @override
  Future<void> deleteConversation(String id) async {}

  @override
  void dispose() {}

  @override
  Future<void> newConversation() async {}

  @override
  Future<void> openConversation(String id) async {}

  @override
  Future<void> renameConversation(String id, String title) async {}

  @override
  Future<void> requestHistory() async {}

  @override
  Future<void> requestModels() async {}

  @override
  Future<void> stop() async {}
}

const _legacyProviderPrefs = <String, Object>{
  'agent.provider': 'opencode-go',
  'agent.api': 'openai-completions',
  'agent.base_url': 'https://opencode.ai/inference/go/openai/v1',
  'agent.model': 'deepseek-v4.1-flash',
};

void main() {
  testWidgets(
    'assistant configures a safe runtime, streams and approves writes',
    (tester) async {
      tester.view.physicalSize = const Size(1000, 2000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues(_legacyProviderPrefs);
      final preferences = await SharedPreferences.getInstance();
      final database = QhDatabase.inMemory();
      addTearDown(database.close);
      final credentials = MemoryAgentCredentialStore();
      late _PageFakeRuntime runtime;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(preferences),
            qhDatabaseProvider.overrideWithValue(database),
            agentCredentialStoreProvider.overrideWithValue(credentials),
            agentRuntimeFactoryProvider.overrideWithValue(({
              required invokeTool,
              required onEvent,
              required readApiKey,
            }) {
              runtime = _PageFakeRuntime()
                ..invokeTool = invokeTool
                ..onEvent = onEvent
                ..readApiKey = readApiKey;
              return runtime;
            }),
          ],
          child: const QinghuiApp(),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('助手'));
      await tester.pumpAndSettle();
      expect(find.text('先配置模型 API Key'), findsOneWidget);

      await tester.tap(find.text('去设置'));
      await tester.pumpAndSettle();
      final apiKeyField = find.byWidgetPredicate(
        (widget) =>
            widget is TextField && widget.decoration?.labelText == 'API Key',
      );
      expect(apiKeyField, findsOneWidget);
      await tester.enterText(apiKeyField, 'page-secret-key');
      await tester.tap(find.text('保存'));
      await tester.pumpAndSettle();

      expect(
        await credentials.read('agent.apiKey.opencode-go'),
        'page-secret-key',
      );
      expect(runtime.config['apiKey'], '__QH_HOST_MANAGED__');
      expect(runtime.config.toString(), isNot(contains('page-secret-key')));
      expect(find.text('先配置模型 API Key'), findsNothing);

      await tester.enterText(
        find.byKey(const ValueKey('agent-composer')),
        '帮我列出今天的任务',
      );
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('agent-send-stop')));
      await tester.pump();
      expect(runtime.sent, ['帮我列出今天的任务']);

      runtime.onEvent({
        'type': 'agentSnapshot',
        'conversationId': 'page-conversation',
        'status': 'idle',
        'messages': [
          {'id': 'u1', 'role': 'user', 'text': '帮我列出今天的任务'},
          {
            'id': 'a1',
            'role': 'assistant',
            'thinking': '先查询本地任务',
            'text': '今天有两项待办。',
            'toolCalls': [
              {
                'callId': 'call-1',
                'name': 'task_list',
                'status': 'done',
                'inputSummary': '查询未完成任务',
                'resultSummary': '2 条任务',
              },
            ],
          },
        ],
      });
      runtime.onEvent({
        'type': 'agentApproval',
        'operationId': 'page-conversation:call-2',
        'name': 'task_create',
        'label': '创建任务',
        'title': '创建任务',
        'summary': '交周报 · 2026-12-20 15:00',
        'fields': [
          {'label': '清单', 'value': '工作'},
        ],
      });
      await tester.pumpAndSettle();

      expect(find.text('今天有两项待办。'), findsOneWidget);
      expect(find.text('查询未完成任务 · 2 条任务'), findsOneWidget);
      expect(find.text('确认创建任务'), findsOneWidget);
      expect(find.text('交周报 · 2026-12-20 15:00'), findsWidgets);
      await tester.tap(find.text('允许一次'));
      await tester.pumpAndSettle();
      expect(runtime.approvals.single, ('page-conversation:call-2', true));
      expect(find.text('确认创建任务'), findsNothing);

      runtime.onEvent({
        'type': 'agentApproval',
        'operationId': 'page-conversation:timeout-1',
        'name': 'task_create',
        'label': '创建任务',
        'title': '创建任务',
        'summary': '超时操作',
      });
      await tester.pumpAndSettle();
      expect(find.text('确认创建任务'), findsOneWidget);
      runtime.onEvent({
        'type': 'agentApprovalResolved',
        'operationId': 'page-conversation:timeout-1',
        'approved': false,
        'reason': 'timeout',
      });
      await tester.pumpAndSettle();
      expect(find.text('确认创建任务'), findsNothing);
    },
  );

  testWidgets(
    'renders markdown, opens task result cards and confirms destructive writes',
    (tester) async {
      tester.view.physicalSize = const Size(1000, 2000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues(_legacyProviderPrefs);
      final preferences = await SharedPreferences.getInstance();
      final database = QhDatabase.inMemory();
      addTearDown(database.close);
      final created = TaskRepository(database).createTask(
        TaskDraft(
          title: '交周报',
          dueDate: DateTime(2026, 12, 20),
          dueTimeMinutes: 15 * 60,
        ),
      );
      final credentials = MemoryAgentCredentialStore();
      late _PageFakeRuntime runtime;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(preferences),
            qhDatabaseProvider.overrideWithValue(database),
            agentCredentialStoreProvider.overrideWithValue(credentials),
            agentRuntimeFactoryProvider.overrideWithValue(({
              required invokeTool,
              required onEvent,
              required readApiKey,
            }) {
              runtime = _PageFakeRuntime()
                ..invokeTool = invokeTool
                ..onEvent = onEvent
                ..readApiKey = readApiKey;
              return runtime;
            }),
          ],
          child: const QinghuiApp(),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('助手'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('去设置'));
      await tester.pumpAndSettle();
      final apiKeyField = find.byWidgetPredicate(
        (widget) =>
            widget is TextField && widget.decoration?.labelText == 'API Key',
      );
      await tester.enterText(apiKeyField, 'page-secret-key');
      await tester.tap(find.text('保存'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey('agent-composer')),
        '记一下明天下午三点的周报',
      );
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('agent-send-stop')));
      await tester.pump();

      runtime.onEvent({
        'type': 'agentSnapshot',
        'conversationId': 'page-conversation',
        'status': 'idle',
        'messages': [
          {'id': 'u1', 'role': 'user', 'text': '记一下明天下午三点的周报'},
          {
            'id': 'a1',
            'role': 'assistant',
            'text': '已创建任务。',
            'toolCalls': [
              {
                'callId': 'call-1',
                'name': 'task_create',
                'status': 'done',
                'inputSummary': '交周报 · 2026-12-20 15:00',
                'resultSummary': '已创建「交周报」',
              },
            ],
          },
        ],
        'results': [
          {
            'callId': 'call-1',
            'toolName': 'task_create',
            'isError': false,
            'deleted': false,
            'task': {
              'id': created.id,
              'title': '交周报',
              'dueDate': '2026-12-20',
              'dueTime': '15:00',
              'projectId': 'inbox',
              'completed': false,
              'deleted': false,
              'readOnly': false,
              'sourceName': '',
            },
          },
        ],
      });
      runtime.onEvent({
        'type': 'agentMarkdown',
        'v': 1,
        'conversationId': 'page-conversation',
        'reset': true,
        'messages': [
          {
            'id': 'a1',
            'blocks': [
              {
                'kind': 'heading',
                'level': 2,
                'inlines': [
                  {'kind': 'text', 'text': '今日安排'},
                ],
              },
              {
                'kind': 'paragraph',
                'inlines': [
                  {'kind': 'text', 'text': '字段 '},
                  {
                    'kind': 'strong',
                    'inlines': [
                      {'kind': 'text', 'text': '粗体'},
                    ],
                  },
                ],
              },
              {'kind': 'code', 'lang': 'dart', 'text': 'print(1);'},
            ],
          },
        ],
        'streaming': null,
      });
      await tester.pumpAndSettle();

      expect(find.text('今日安排'), findsOneWidget);
      expect(find.text('字段 粗体'), findsOneWidget);
      expect(find.text('dart'), findsOneWidget);
      expect(find.text('print(1);'), findsOneWidget);
      expect(find.text('交周报'), findsOneWidget);
      expect(find.textContaining('2026-12-20 15:00'), findsWidgets);
      expect(find.textContaining('清单：收集箱'), findsOneWidget);

      await tester.tap(find.text('交周报'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('editor-document')), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      runtime.onEvent({
        'type': 'agentSnapshot',
        'conversationId': 'page-conversation',
        'status': 'idle',
        'messages': [
          {
            'id': 'a2',
            'role': 'assistant',
            'text': '已移到最近删除。',
            'toolCalls': [
              {
                'callId': 'call-delete',
                'name': 'task_delete',
                'status': 'done',
                'inputSummary': '交周报',
                'resultSummary': '已删除',
              },
            ],
          },
        ],
        'results': [
          {
            'callId': 'call-delete',
            'toolName': 'task_delete',
            'isError': false,
            'deleted': true,
            'task': {
              'id': created.id,
              'title': '交周报',
              'dueDate': '',
              'dueTime': '',
              'projectId': 'inbox',
              'completed': false,
              'deleted': true,
              'readOnly': false,
              'sourceName': '',
            },
          },
        ],
      });
      await tester.pumpAndSettle();
      expect(find.text('已移到最近删除'), findsOneWidget);

      runtime.onEvent({
        'type': 'agentApproval',
        'operationId': 'page-conversation:call-delete',
        'name': 'task_delete',
        'label': '删除任务',
        'title': '删除任务',
        'summary': '交周报',
        'warning': '任务将移到最近删除，可在回收站恢复。',
      });
      await tester.pumpAndSettle();
      expect(find.text('确认删除任务'), findsOneWidget);
      await tester.tap(find.text('继续删除'));
      await tester.pumpAndSettle();
      expect(find.text('确认删除？'), findsOneWidget);
      await tester.tap(find.text('确认删除'));
      await tester.pumpAndSettle();
      expect(runtime.approvals.last, ('page-conversation:call-delete', true));

      await tester.enterText(
        find.byKey(const ValueKey('agent-composer')),
        '失败后取回这段输入',
      );
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('agent-send-stop')));
      await tester.pump();
      runtime.onEvent({
        'type': 'agentError',
        'code': 'RUN_FAILED',
        'message': '网络不可用，请检查连接后重试',
      });
      await tester.pumpAndSettle();
      expect(find.text('取回输入'), findsOneWidget);
      await tester.tap(find.text('取回输入'));
      await tester.pump();
      final composer = tester.widget<TextField>(
        find.byKey(const ValueKey('agent-composer')),
      );
      expect(composer.controller?.text, '失败后取回这段输入');
    },
  );
}

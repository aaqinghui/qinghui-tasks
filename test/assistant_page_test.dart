import 'dart:convert';
import 'package:qinghui_tasks/domain/models/main_navigation.dart';

import 'package:qinghui_tasks/design/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/app/app_preferences.dart';
import 'package:qinghui_tasks/features/assistant/assistant_page.dart';
import 'package:qinghui_tasks/app/qinghui_app.dart';
import 'package:qinghui_tasks/application/agent_controller.dart';
import 'package:qinghui_tasks/application/agent_runtime_transport.dart';
import 'package:qinghui_tasks/application/task_controller.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/design/generated/qh_tokens.dart';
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

Future<_PageFakeRuntime> _openAssistant(
  WidgetTester tester,
  QhDatabase database,
) async {
  SharedPreferences.setMockInitialValues(_legacyProviderPrefs);
  final preferences = await SharedPreferences.getInstance();
  final credentials = MemoryAgentCredentialStore();
  await credentials.write('agent.apiKey.opencode-go', 'test-key');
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
  return runtime;
}

void main() {
  for (final type in ['table', 'code']) {
    testWidgets('评审 R2 助手横向内容右拖不抢侧栏 $type', (t) async {
      final db = QhDatabase.inMemory();
      addTearDown(db.close);
      final runtime = await _openAssistant(t, db);
      runtime.onEvent({
        'type': 'agentSnapshot',
        'conversationId': 'page-conversation',
        'status': 'idle',
        'messages': [
          {'id': 'a-wide', 'role': 'assistant', 'text': '横向内容'},
        ],
      });
      final block = type == 'code'
          ? {'kind': 'code', 'lang': 'dart', 'text': 'long line ' * 50}
          : {
              'kind': 'table',
              'align': List.filled(9, 'left'),
              'header': [
                [
                  for (var i = 0; i < 9; i++)
                    [
                      {'kind': 'text', 'text': '长表格中的第$i列内容'},
                    ],
                ],
              ],
              'rows': [],
            };
      runtime.onEvent({
        'type': 'agentMarkdown',
        'v': 1,
        'conversationId': 'page-conversation',
        'reset': true,
        'messages': [
          {
            'id': 'a-wide',
            'blocks': [block],
          },
        ],
        'streaming': null,
      });
      await t.pumpAndSettle();
      final horizontal = find.descendant(
        of: find.byType(AssistantPage),
        matching: find.byWidgetPredicate(
          (w) => w is Scrollable && w.axisDirection == AxisDirection.right,
        ),
      );
      expect(horizontal, findsOneWidget);
      final position = t.state<ScrollableState>(horizontal).position;
      expect(position.maxScrollExtent, greaterThan(150));
      position.jumpTo(150);
      await t.pumpAndSettle();
      final rect = t.getRect(horizontal);
      if (type == 'code') {
        // The middle of code belongs to SelectableText. Movement there must
        // not open the drawer; the gutter is owned by horizontal scrolling.
        await t.dragFrom(
          Offset(rect.left + 95, rect.center.dy),
          const Offset(265, 0),
        );
        await t.pumpAndSettle();
        expect(find.byType(Drawer), findsNothing);
        position.jumpTo(150);
        await t.pumpAndSettle();
      }
      await t.dragFrom(
        Offset(rect.left + 95, type == 'code' ? rect.top + 3 : rect.center.dy),
        const Offset(265, 0),
      );
      await t.pumpAndSettle();
      expect(position.pixels, lessThan(100));
      expect(find.byType(Drawer), findsNothing);
    });
  }
  for (final closing in [false, true]) {
    testWidgets('评审 R2 抽屉拖动或关闭过程中返回不会拒绝审批 closing=$closing', (t) async {
      final db = QhDatabase.inMemory();
      addTearDown(db.close);
      final runtime = await _openAssistant(t, db);
      runtime.onEvent({
        'type': 'agentSnapshot',
        'conversationId': 'page-conversation',
        'messages': <Object>[],
      });
      final g = await t.startGesture(const Offset(100, 240));
      await g.moveBy(const Offset(30, 0));
      await t.pump();
      await g.moveBy(Offset(closing ? 251 : 95, 0));
      await t.pump();
      if (closing) {
        await g.up();
        await t.pumpAndSettle();
        await t.binding.handlePopRoute();
        await t.pump();
        await t.pump(const Duration(milliseconds: 30));
      }
      expect(find.byType(Drawer), findsOneWidget);
      runtime.onEvent({
        'type': 'agentApproval',
        'operationId': 'page-conversation:pending',
        'name': 'task_create',
        'label': '创建任务',
        'title': '创建任务',
        'summary': '待审批',
      });
      await t.pump();
      await t.binding.handlePopRoute();
      if (!closing) await g.cancel();
      await t.pumpAndSettle();
      expect(runtime.approvals, isEmpty);
      expect(find.byType(Drawer), findsNothing);
      expect(find.text('确认创建任务'), findsOneWidget);
    });
  }

  testWidgets('更多不抢助手草稿，编辑区不响应侧滑', (t) async {
    final db = QhDatabase.inMemory();
    addTearDown(db.close);
    final runtime = await _openAssistant(t, db);
    final box = ProviderScope.containerOf(t.element(find.byType(QinghuiApp)));
    box
        .read(appPreferencesProvider.notifier)
        .saveNavigation(NavigationLayout(MainTab.values, BottomMode.more));
    await t.pumpAndSettle();
    final composer = find.byKey(const ValueKey('agent-composer'));
    await t.enterText(composer, '周末草稿');
    await t.pump();
    expect(t.widget<TextField>(composer).controller!.text, '周末草稿');
    await t.dragFrom(
      t.getCenter(composer) - const Offset(80, 0),
      const Offset(220, 0),
    );
    await t.pumpAndSettle();
    expect(find.byType(Drawer), findsNothing);
    await t.dragFrom(const Offset(72, 376), const Offset(230, 0));
    await t.pumpAndSettle();
    expect(find.byType(Drawer), findsNothing);
    t.view.viewInsets = const FakeViewPadding(bottom: 200);
    addTearDown(t.view.resetViewInsets);
    await t.pumpAndSettle();
    expect(t.widget<TextField>(composer).controller!.text, '周末草稿');
    t.view.resetViewInsets();
    FocusManager.instance.primaryFocus?.unfocus();
    await t.pumpAndSettle();
    expect(t.widget<TextField>(composer).focusNode!.hasFocus, isFalse);
    await t.tap(find.text('更多'));
    await t.pumpAndSettle();
    await t.drag(find.text('编辑'), const Offset(0, 125));
    await t.pumpAndSettle();
    expect(find.text('编辑'), findsNothing);
    expect(t.widget<TextField>(composer).controller!.text, '周末草稿');
    await t.tap(find.text('更多'));
    await t.pumpAndSettle();
    runtime.onEvent({
      'type': 'agentSnapshot',
      'conversationId': 'page-conversation',
      'messages': <Object>[],
    });
    runtime.onEvent({
      'type': 'agentApproval',
      'operationId': 'page-conversation:pending',
      'name': 'task_create',
      'label': '创建任务',
      'title': '创建任务',
      'summary': '待审批',
    });
    await t.pumpAndSettle();
    expect(find.text('编辑'), findsOneWidget);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(runtime.approvals, isEmpty);
    expect(find.text('确认创建任务'), findsOneWidget);
  });

  testWidgets('后台助手审批不消费其他页面的返回', (tester) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final runtime = await _openAssistant(tester, database);
    await tester.tap(find.text('矩阵'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('打开清单导航'));
    await tester.pumpAndSettle();
    runtime.onEvent({
      'type': 'agentSnapshot',
      'conversationId': 'page-conversation',
      'messages': <Object>[],
    });
    runtime.onEvent({
      'type': 'agentApproval',
      'operationId': 'page-conversation:pending',
      'name': 'task_create',
      'label': '创建任务',
      'title': '创建任务',
      'summary': '待审批',
    });
    expect(
      ProviderScope.containerOf(
        tester.element(find.byType(QinghuiApp)),
      ).read(agentHostControllerProvider).approval,
      isNotNull,
    );
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(runtime.approvals, isEmpty);
    await tester.tap(find.text('助手'));
    await tester.pumpAndSettle();
    expect(find.text('确认创建任务'), findsOneWidget);
  });
  for (final batch in [false, true]) {
    testWidgets('第六批 助手展开时卡头固定，已保存行单独反馈，取消无反馈 batch=$batch', (t) async {
      t.view.physicalSize = const Size(770, 1750);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final db = QhDatabase.inMemory();
      addTearDown(db.close);
      final repo = TaskRepository(db);
      final item = repo.createTask(const TaskDraft(title: '修改助手任务'));
      final runtime = await _openAssistant(t, db);
      const refName = 'qhc-demo-motion';
      runtime.onEvent({
        'type': 'agentSnapshot',
        'conversationId': 'page-conversation',
        'status': 'idle',
        'messages': [
          {'id': 'u1', 'role': 'user', 'text': '查询任务'},
          {
            'id': 't1',
            'role': 'assistant',
            'text': '',
            'toolCalls': [
              {
                'callId': 'motion',
                'name': batch ? 'task_batch_update' : 'task_list',
                'status': 'done',
                'presentation': {
                  'version': 1,
                  'kind': batch ? 'batch_result' : 'task_collection',
                  'ref': refName,
                  'title': '操作结果',
                  'tasks': [
                    {'taskId': item.id, 'title': '快照标题', 'projectId': 'inbox'},
                    for (var j = 1; j < 9; j++)
                      {
                        'taskId': 'result-$j',
                        'title': '只读样例 $j',
                        'readOnly': true,
                      },
                  ],
                },
              },
            ],
          },
          {
            'id': 'a1',
            'role': 'assistant',
            'text': '整理如下。\n\n[[qh-card:$refName]]',
          },
        ],
      });
      await t.pumpAndSettle();
      final limit = batch ? 5 : 6;
      expect(find.text('只读样例 ${limit - 1}'), findsOneWidget);
      expect(find.text('只读样例 $limit'), findsNothing);
      final header = t.getTopLeft(find.text('操作结果'));
      final more = find.text(batch ? '展开全部结果' : '显示全部 9 项');
      final original = t.getTopLeft(more).dy;
      await t.tap(more);
      await t.pump();
      await t.pump(const Duration(milliseconds: 75));
      final partial = t.getTopLeft(find.text('收起').last).dy;
      expect(t.getTopLeft(find.text('操作结果')), header);
      await t.pumpAndSettle();
      expect(
        partial,
        inExclusiveRange(original, t.getTopLeft(find.text('收起').last).dy),
      );
      expect(find.text('只读样例 8'), findsOneWidget);
      await t.tap(find.text('只读样例 8'));
      await t.pumpAndSettle();
      expect(find.byTooltip('关闭任务详情'), findsNothing);
      final arrival = find.byKey(ValueKey('agent-arrival-${item.id}'));
      await t.tap(find.text('修改助手任务'));
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('关闭任务详情'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 300));
      expect(arrival, findsNothing);
      await t.pumpAndSettle();
      await t.tap(find.text('修改助手任务'));
      await t.pumpAndSettle();
      await t.tap(find.text('修改助手任务').last);
      await t.pumpAndSettle();
      await t.enterText(
        find.byKey(const ValueKey('task-editor-title')),
        '验证修改结果',
      );
      await t.tap(find.byKey(const ValueKey('task-editor-save')));
      await t.pump();
      await t.pump(const Duration(milliseconds: 310));
      await t.pump();
      expect(repo.findById(item.id)!.title, '验证修改结果');
      expect(arrival, findsOneWidget);
      expect(t.widget<Opacity>(arrival).opacity, greaterThan(0));
      await t.pumpAndSettle();
      expect(arrival, findsNothing);
      expect(find.text('验证修改结果'), findsOneWidget);
      await t.tap(find.text('收起').last);
      await t.pumpAndSettle();
      expect(find.text('只读样例 8'), findsNothing);
    });
  }

  testWidgets(
    'W8 opening an empty composer does not start the runtime and a hot draft survives remount',
    (tester) async {
      final db = QhDatabase.inMemory();
      addTearDown(db.close);
      SharedPreferences.setMockInitialValues(_legacyProviderPrefs);
      final preferences = await SharedPreferences.getInstance();
      final credentials = MemoryAgentCredentialStore();
      await credentials.write('agent.apiKey.opencode-go', 'test-key');
      int starts = 0;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(preferences),
            qhDatabaseProvider.overrideWithValue(db),
            desktopAssistantBootProvider.overrideWithValue(true),
            agentCredentialStoreProvider.overrideWithValue(credentials),
            agentRuntimeFactoryProvider.overrideWithValue(({
              required invokeTool,
              required onEvent,
              required readApiKey,
            }) {
              starts++;
              return _PageFakeRuntime()
                ..invokeTool = invokeTool
                ..onEvent = onEvent
                ..readApiKey = readApiKey;
            }),
          ],
          child: const QinghuiApp(),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('助手'));
      await tester.pumpAndSettle();
      expect(starts, 0);
      final composer = find
          .descendant(
            of: find.byType(AssistantPage),
            matching: find.byType(TextField),
          )
          .last;
      await tester.enterText(composer, '尚未发送');
      await tester.pump();
      await tester.tap(find.text('我的'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('助手'));
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(composer).controller!.text, '尚未发送');
      expect(starts, 0);
      expect(TaskRepository(db).listAgentConversations('local'), isEmpty);
    },
  );
  for (final referenced in [true, false]) {
    testWidgets(referenced ? '下一轮流式及完成后仍按原轮次解析卡片' : '未引用的工具卡片不展示，失效引用不露出', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(800, 1800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final db = QhDatabase.inMemory();
      addTearDown(db.close);
      final runtime = await _openAssistant(tester, db);
      final history = <Map<String, Object>>[
        {'id': 'u1', 'role': 'user', 'text': '查询任务'},
        {
          'id': 't1',
          'role': 'assistant',
          'text': '',
          'toolCalls': [
            {
              'callId': 'one',
              'name': 'task_list',
              'status': 'done',
              'presentation': {
                'version': 1,
                'kind': 'task_collection',
                'ref': 'qhc-one',
                'title': '第一轮卡片',
                'tasks': [
                  {'taskId': 'a', 'title': '写论文'},
                ],
              },
            },
          ],
        },
        {
          'id': 'a1',
          'role': 'assistant',
          'text': referenced
              ? '列表如下。\n\n[[qh-card:qhc-one]]\n\n[[qh-card:qhc-one]]'
              : '有一项任务。',
        },
      ];
      Future<void> snapshot({String? live}) async {
        runtime.onEvent({
          'type': 'agentSnapshot',
          'conversationId': 'page-conversation',
          'status': live == null ? 'idle' : 'streaming',
          'messages': [...history],
          'streamingText': live ?? '',
          if (live != null) 'streaming': {'text': live},
        });
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        expect(find.text('第一轮卡片'), referenced ? findsOneWidget : findsNothing);
        expect(find.textContaining('[[qh-card'), findsNothing);
      }

      await snapshot();
      history.add({'id': 'u2', 'role': 'user', 'text': '接着说'});
      await snapshot(live: '收到。[[qh-card:qhc-one]]');
      await snapshot(live: '处理中。[[qh-card:qhc-partial]');
      await snapshot(live: '结束。[[qh-card:<cardRef>]]');
      history.add({
        'id': 'a2',
        'role': 'assistant',
        'text': '好了。[[qh-card:qhc-unknown]]',
      });
      await snapshot();
      history.add({'id': 'u3', 'role': 'user', 'text': '再查询'});
      history.add({
        'id': 't3',
        'role': 'assistant',
        'text': '',
        'toolCalls': [
          {
            'callId': 'two',
            'name': 'task_list',
            'status': 'done',
            'presentation': {
              'version': 1,
              'kind': 'task_collection',
              'ref': 'qhc-two',
              'title': '另一张卡片',
              'tasks': [
                {'taskId': 'b', 'title': '做实验'},
              ],
            },
          },
        ],
      });
      await snapshot(live: '正在整理');
      expect(find.text('另一张卡片'), findsNothing);
      await snapshot(live: '结果如下。\n\n[[qh-card:qhc-two]]');
      expect(find.text('另一张卡片'), findsOneWidget);
      history.add({
        'id': 'a3',
        'role': 'assistant',
        'text': '结果如下。\n\n[[qh-card:qhc-two]]',
      });
      await snapshot();
      expect(find.text('另一张卡片'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await _openAssistant(tester, db);
      expect(find.text('第一轮卡片'), referenced ? findsOneWidget : findsNothing);
      expect(find.text('另一张卡片'), findsOneWidget);
      expect(find.textContaining('[[qh-card'), findsNothing);
    });
  }

  testWidgets('中断后重开历史将未返回的工具显示为未完成，保留已完成结果且不重试写入', (tester) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final snapshot = jsonEncode({
      'type': 'agentSnapshot',
      'conversationId': 'interrupted',
      'status': 'tool',
      'messages': [
        {'id': 'u', 'role': 'user', 'text': '整理我的任务'},
        {
          'id': 'a',
          'role': 'assistant',
          'text': '',
          'toolCalls': [
            {'name': 'task_list', 'callId': 'read', 'status': 'running'},
            {'name': 'task_create', 'callId': 'write', 'status': 'waiting'},
            {
              'name': 'task_get',
              'callId': 'finished',
              'status': 'done',
              'resultSummary': '找到任务',
            },
          ],
        },
      ],
    });
    repository.saveAgentConversation(
      id: 'interrupted',
      workspaceKey: 'local',
      title: '整理我的任务',
      snapshotJson: snapshot,
      updatedAt: 100,
    );
    final runtime = await _openAssistant(tester, database);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(QinghuiApp)),
    );
    final state = container.read(agentHostControllerProvider);
    expect(state.showingArchivedSnapshot, isTrue);
    expect(state.awaiting, isFalse);
    expect(find.text('正在查询任务…'), findsNothing);
    expect(find.text('正在创建任务…'), findsNothing);
    expect(find.text('未完成'), findsNWidgets(2));
    expect(find.text('已完成'), findsOneWidget);
    expect(find.text('允许一次'), findsNothing);
    expect(runtime.sent, isEmpty);
    expect(runtime.approvals, isEmpty);
    expect(repository.listActive(), isEmpty);
    expect(
      repository
          .findAgentConversation('interrupted', workspaceKey: 'local')!
          .snapshotJson,
      snapshot,
    );
    // A subsequent live snapshot is authoritative and can resume the call.
    final live = jsonDecode(snapshot) as Map<String, dynamic>;
    runtime.onEvent(live);
    await tester.pumpAndSettle();
    expect(find.text('正在查询任务…'), findsOneWidget);
    expect(find.text('正在创建任务…'), findsOneWidget);
    expect(find.text('未完成'), findsNothing);
    expect(repository.listActive(), isEmpty);

    runtime.onEvent({
      ...live,
      'messages': [
        ...live['messages'] as List,
        {'id': 'u2', 'role': 'user', 'text': '查看详情'},
        {
          'id': 'a2',
          'role': 'assistant',
          'text': '',
          'toolCalls': [
            {'name': 'task_get', 'callId': 'next', 'status': 'running'},
          ],
        },
      ],
    });
    await tester.pumpAndSettle();
    expect(find.text('正在读取任务…'), findsOneWidget);
    expect(find.text('未完成'), findsNWidgets(2));
    expect(find.text('正在创建任务…'), findsNothing);
    expect(find.text('正在查询任务…'), findsNothing);
    expect(runtime.approvals, isEmpty);
    expect(repository.listActive(), isEmpty);
  });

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
      expect(find.textContaining('思考·'), findsNothing);
      expect(
        tester.getSize(find.byKey(const ValueKey('agent-model-pill'))).height,
        greaterThanOrEqualTo(36),
      );
      expect(
        tester.getSize(find.byKey(const ValueKey('agent-model-pill'))).width,
        lessThanOrEqualTo(260),
      );
      final modelTheme = tester.widget<Theme>(
        find
            .ancestor(of: find.byTooltip('切换模型'), matching: find.byType(Theme))
            .first,
      );
      expect(modelTheme.data.splashFactory, NoSplash.splashFactory);
      final pillRect = tester.getRect(
        find.byKey(const ValueKey('agent-model-pill')),
      );
      await tester.tapAt(Offset(pillRect.right + 20, pillRect.center.dy));
      await tester.pumpAndSettle();
      expect(find.text('模型与连接'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('agent-model-pill')));
      await tester.pumpAndSettle();
      final modelMenu = find
          .ancestor(of: find.text('模型与连接'), matching: find.byType(Material))
          .last;
      expect(
        tester.getTopLeft(modelMenu).dy,
        greaterThanOrEqualTo(pillRect.bottom),
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey('agent-composer')),
        '帮我列出今天的任务',
      );
      await tester.pump();
      expect(
        tester.getSize(find.byKey(const ValueKey('agent-send-visual'))),
        const Size(36, 36),
      );
      expect(
        tester.getSize(find.byKey(const ValueKey('agent-send-stop'))),
        const Size(48, 48),
      );
      await tester.tap(find.byKey(const ValueKey('agent-send-stop')));
      await tester.pump();
      expect(runtime.sent, ['帮我列出今天的任务']);
      expect(find.text('正在思考…'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('agent-typing-indicator')),
        findsOneWidget,
      );
      final firstDot = tester.widget<Transform>(
        find.descendant(
          of: find.byKey(const ValueKey('agent-typing-dot-0')),
          matching: find.byType(Transform),
        ),
      );
      await tester.pump(const Duration(milliseconds: QhMotionMs.typingMs ~/ 3));
      final movedDot = tester.widget<Transform>(
        find.descendant(
          of: find.byKey(const ValueKey('agent-typing-dot-0')),
          matching: find.byType(Transform),
        ),
      );
      expect(
        movedDot.transform.getTranslation().y,
        isNot(firstDot.transform.getTranslation().y),
      );
      tester.binding.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.binding.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await tester.pump();
      expect(find.byKey(const ValueKey('agent-typing-dot-0')), findsNothing);
      expect(find.text('正在思考…'), findsOneWidget);
      tester.binding.platformDispatcher.clearAccessibilityFeaturesTestValue();
      await tester.pump();
      expect(find.byKey(const ValueKey('agent-typing-dot-0')), findsOneWidget);

      void live(String text, {bool tool = false}) {
        runtime.onEvent({
          'type': 'agentSnapshot',
          'conversationId': 'page-conversation',
          'status': tool ? 'tool' : 'streaming',
          'messages': [
            {'id': 'u1', 'role': 'user', 'text': '帮我列出今天的任务'},
            {
              'id': 'a0',
              'role': 'assistant',
              'text': '',
              'toolCalls': [
                {
                  'name': 'task_list',
                  'callId': 'call-1',
                  'status': tool ? 'running' : 'done',
                },
              ],
            },
          ],
          'streamingText': text,
          'streaming': tool ? null : {'text': text},
        });
      }

      live('', tool: true);
      await tester.pump();
      expect(find.text('正在查询任务…'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('agent-typing-indicator')),
        findsNothing,
      );
      runtime.onEvent({
        'type': 'agentSnapshot',
        'conversationId': 'page-conversation',
        'status': 'streaming',
        'messages': [
          {'id': 'u1', 'role': 'user', 'text': '帮我列出今天的任务'},
          {
            'id': 'a0',
            'role': 'assistant',
            'text': '',
            'toolCalls': [
              {
                'name': 'task_list',
                'callId': 'call-1',
                'status': 'done',
                'resultSummary': '2 条任务',
              },
            ],
          },
        ],
      });
      await tester.pump();
      expect(find.text('正在整理结果…'), findsOneWidget);
      live('今天有');
      await tester.pump();
      expect(find.text('今天有'), findsOneWidget);
      live('今天有两项');
      await tester.pump();
      expect(find.text('今天有两项'), findsOneWidget);
      expect(find.text('今天有'), findsNothing);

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
                'callId': 'call-time',
                'name': 'current_time',
                'status': 'done',
                'resultSummary': '2026-12-25 09:30',
              },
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
      await tester.pumpAndSettle();

      expect(find.text('今天有两项待办。'), findsOneWidget);
      expect(find.text('获取当前时间'), findsNothing);
      expect(
        find.byKey(const ValueKey('agent-typing-indicator')),
        findsNothing,
      );
      expect(find.text('查询未完成任务 · 2 条任务'), findsNothing);
      final disclosures = tester.widgetList<ExpansionTile>(
        find.byType(ExpansionTile),
      );
      expect(disclosures, isNotEmpty);
      expect(
        disclosures.every(
          (disclosure) => disclosure.splashColor == Colors.transparent,
        ),
        isTrue,
      );
      final toolDisclosure = tester.widget<ExpansionTile>(
        find.ancestor(
          of: find.text('查询未完成任务'),
          matching: find.byType(ExpansionTile),
        ),
      );
      expect(toolDisclosure.children.single, isA<Padding>());
      expect(toolDisclosure.children.single, isNot(isA<Container>()));
      await tester.tap(find.text('查询未完成任务'));
      await tester.pumpAndSettle();
      expect(find.text('2 条任务'), findsOneWidget);
      await tester.tap(find.text('查询未完成任务'));
      await tester.pumpAndSettle();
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

      runtime.onEvent({
        'type': 'agentSnapshot',
        'conversationId': 'page-conversation',
        'status': 'idle',
        'messages': [
          {'id': 'u2', 'role': 'user', 'text': '列出任务'},
          {
            'id': 'a2',
            'role': 'assistant',
            'text': '已为你整理任务。\n\n[[qh-card:qhc-list]]',
            'toolCalls': [
              {
                'callId': 'call-list',
                'name': 'task_list',
                'status': 'done',
                'result': {'task': null},
                'presentation': {
                  'version': 1,
                  'kind': 'task_collection',
                  'ref': 'qhc-list',
                  'title': '未完成任务',
                  'tasks': [
                    for (var index = 0; index < 15; index++)
                      {
                        'taskId': 'task-$index',
                        'title': '任务 $index',
                        'dueDate': '2099-01-01',
                      },
                  ],
                },
              },
            ],
          },
        ],
      });
      await tester.pumpAndSettle();
      expect(find.text('未完成任务'), findsOneWidget);
      expect(find.text('共 15 项'), findsOneWidget);
      expect(find.text('任务 0'), findsOneWidget);
      expect(find.text('任务 14'), findsNothing);
      expect(find.textContaining('[[qh-card'), findsNothing);
      await tester.tap(find.text('显示全部 15 项'));
      await tester.pumpAndSettle();
      expect(find.text('任务 14'), findsOneWidget);
      expect(find.text('收起'), findsOneWidget);
      await tester.tap(find.text('收起'));
      await tester.pumpAndSettle();
      expect(find.text('任务 14'), findsNothing);
      runtime.onEvent({
        'type': 'agentMarkdown',
        'v': 1,
        'conversationId': 'page-conversation',
        'reset': true,
        'messages': [
          {
            'id': 'a2',
            'blocks': [
              {
                'kind': 'paragraph',
                'inlines': [
                  {'kind': 'text', 'text': '整理如下：'},
                ],
              },
              {
                'kind': 'paragraph',
                'inlines': [
                  {'kind': 'text', 'text': '[[qh-card:qhc-list]]'},
                ],
              },
            ],
          },
        ],
        'streaming': null,
      });
      await tester.pumpAndSettle();
      expect(find.text('整理如下：'), findsOneWidget);
      expect(find.text('未完成任务'), findsOneWidget);
      expect(find.textContaining('[[qh-card'), findsNothing);

      runtime.onEvent({
        'type': 'agentSnapshot',
        'conversationId': 'page-conversation',
        'status': 'idle',
        'messages': [
          {'id': 'u3', 'role': 'user', 'text': '这周完成了哪些任务？'},
          {
            'id': 'a-tool',
            'role': 'assistant',
            'text': '',
            'toolCalls': [
              {
                'callId': 'call-cross',
                'name': 'task_list',
                'status': 'done',
                'result': {'task': null},
                'presentation': {
                  'version': 1,
                  'kind': 'task_collection',
                  'ref': 'qhc-cross',
                  'title': '跨消息卡片',
                  'tasks': [
                    {'taskId': 'task-cross', 'title': '跨消息任务'},
                  ],
                },
              },
            ],
          },
          {
            'id': 'a-final',
            'role': 'assistant',
            'text': '这周没有已完成任务。\n\n[[qh-card:qhc-cross]]',
          },
        ],
      });
      await tester.pumpAndSettle();
      expect(find.textContaining('这周没有已完成任务。'), findsOneWidget);
      expect(find.text('跨消息卡片'), findsOneWidget);
      expect(find.textContaining('[[qh-card'), findsNothing);
    },
  );

  testWidgets('普通对话在最终快照前逐段展示正文', (tester) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final runtime = await _openAssistant(tester, database);
    await tester.enterText(find.byKey(const ValueKey('agent-composer')), '你好');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('agent-send-stop')));
    await tester.pump();
    expect(runtime.sent, ['你好']);
    for (final part in ['早上', '早上好！']) {
      runtime.onEvent({
        'type': 'agentSnapshot',
        'conversationId': 'hello',
        'status': 'streaming',
        'messages': [
          {'id': 'u', 'role': 'user', 'text': '你好'},
        ],
        'streamingText': part,
        'streaming': {'text': part},
      });
      await tester.pump();
      expect(find.text(part), findsOneWidget);
      expect(
        find.byKey(const ValueKey('agent-typing-indicator')),
        findsNothing,
      );
    }
    runtime.onEvent({
      'type': 'agentSnapshot',
      'conversationId': 'hello',
      'status': 'idle',
      'messages': [
        {'id': 'u', 'role': 'user', 'text': '你好'},
        {'id': 'a', 'role': 'assistant', 'text': '早上好！'},
      ],
    });
    await tester.pumpAndSettle();
    expect(find.text('早上好！'), findsOneWidget);
  });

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
            'text': '已创建任务。\n\n[[qh-card:qhc-created]]',
            'toolCalls': [
              {
                'callId': 'call-1',
                'name': 'task_create',
                'presentation': {
                  'version': 1,
                  'kind': 'task_result',
                  'ref': 'qhc-created',
                  'title': '创建任务',
                  'tasks': [
                    {
                      'taskId': created.id,
                      'title': '交周报',
                      'projectId': 'inbox',
                      'dueDate': '2026-12-20',
                      'dueTime': '15:00',
                    },
                  ],
                },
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
              {
                'kind': 'paragraph',
                'inlines': [
                  {'kind': 'text', 'text': '[[qh-card:qhc-created]]'},
                ],
              },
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

      expect(
        find.ancestor(of: find.text('交周报'), matching: find.byType(Card)),
        findsOneWidget,
      ); // Shared surface.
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
      expect(find.text('已移到最近删除。'), findsOneWidget);
      expect(find.text('已移到最近删除'), findsNothing);
      expect(find.text('交周报'), findsNothing);
      runtime.onEvent({
        'type': 'agentSnapshot',
        'conversationId': 'page-conversation',
        'status': 'idle',
        'messages': [
          {
            'id': 'a3',
            'role': 'assistant',
            'text': '[[qh-card:qhc-deleted]]',
            'toolCalls': [
              {
                'callId': 'call-delete',
                'name': 'task_delete',
                'status': 'done',
                'presentation': {
                  'version': 1,
                  'kind': 'task_result',
                  'ref': 'qhc-deleted',
                  'title': '删除任务',
                  'tasks': [
                    {'taskId': created.id, 'title': '交周报', 'deleted': true},
                  ],
                },
              },
            ],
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

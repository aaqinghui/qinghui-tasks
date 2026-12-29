import 'dart:async';

import 'package:qinghui_tasks/design/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:qinghui_tasks/app/app_preferences.dart';
import 'package:qinghui_tasks/app/qinghui_app.dart';
import 'package:qinghui_tasks/application/agent_controller.dart';
import 'package:qinghui_tasks/application/agent_runtime_transport.dart';
import 'package:qinghui_tasks/application/task_controller.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/design/qh_theme.dart';
import 'package:qinghui_tasks/domain/models/agent.dart';
import 'package:qinghui_tasks/features/assistant/assistant_page.dart';
import 'package:qinghui_tasks/features/assistant/assistant_settings_pages.dart';
import 'package:qinghui_tasks/platform/agent_credentials.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _SettingsFakeRuntime implements AgentRuntimeTransport {
  late AgentEventCallback onEvent;
  late AgentToolInvoker invokeTool;
  late Future<String?> Function() readApiKey;
  Map<String, dynamic> config = const {};
  final sent = <String>[];
  final approvals = <(String, bool)>[];
  int requestModelsCount = 0;
  Completer<void>? pendingModels;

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
  Future<void> requestModels() async {
    requestModelsCount++;
    await pendingModels?.future;
  }

  @override
  Future<void> stop() async {}
}

class _RecoveringCredentialStore implements AgentCredentialStore {
  final Map<String, String> values = {};
  bool failReads = true;

  @override
  Future<String?> read(String key) async {
    if (failReads) throw Exception('vault busy');
    return values[key];
  }

  @override
  Future<void> write(String key, String value) async {
    values[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    values.remove(key);
  }
}

const _legacyProviderPrefs = <String, Object>{
  'agent.provider': 'opencode-go',
  'agent.api': 'openai-completions',
  'agent.base_url': 'https://opencode.ai/inference/go/openai/v1',
  'agent.model': 'deepseek-v4.1-flash',
};

Future<void> _pumpFullApp(
  WidgetTester tester, {
  required SharedPreferences preferences,
  required QhDatabase database,
  required AgentCredentialStore credentials,
  required List<_SettingsFakeRuntime> runtimes,
}) async {
  tester.view.physicalSize = const Size(1000, 2000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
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
          final runtime = _SettingsFakeRuntime()
            ..invokeTool = invokeTool
            ..onEvent = onEvent
            ..readApiKey = readApiKey;
          runtimes.add(runtime);
          return runtime;
        }),
      ],
      child: const QinghuiApp(),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('助手'));
  await tester.pumpAndSettle();
}

Finder _textFieldWithLabel(String label) {
  return find.byWidgetPredicate(
    (widget) => widget is TextField && widget.decoration?.labelText == label,
  );
}

Future<void> _openMoreMenuItem(WidgetTester tester, String label) async {
  await tester.tap(find.byTooltip('助手更多操作'));
  await tester.pumpAndSettle();
  await tester.tap(find.text(label));
  await tester.pumpAndSettle();
}

Future<void> _openSettingsAction(WidgetTester tester, String label) async {
  await _openMoreMenuItem(tester, '助手设置');
  await tester.tap(find.text(label));
  await tester.pumpAndSettle();
}

Future<void> _pumpScaledPage(
  WidgetTester tester,
  Widget page, {
  required SharedPreferences preferences,
  required QhDatabase database,
  required AgentCredentialStore credentials,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: [
        sharedPreferencesProvider.overrideWithValue(preferences),
        qhDatabaseProvider.overrideWithValue(database),
        agentCredentialStoreProvider.overrideWithValue(credentials),
        agentRuntimeFactoryProvider.overrideWithValue(({
          required invokeTool,
          required onEvent,
          required readApiKey,
        }) {
          return _SettingsFakeRuntime()
            ..invokeTool = invokeTool
            ..onEvent = onEvent
            ..readApiKey = readApiKey;
        }),
      ],
      child: MaterialApp(
        theme: QhTheme.light(),
        home: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(2)),
            child: page,
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
}

Future<void> _refreshCatalog(WidgetTester tester) async {
  await tester.tap(find.byTooltip('刷新远端模型'));
  await tester.pumpAndSettle();
  await tester.tap(find.widgetWithText(FilledButton, '确认刷新'));
  await tester.pumpAndSettle();
}

Map<String, dynamic> _catalog(List<String> ids) => {
  'type': 'agentModels',
  'v': 1,
  'providers': [
    {
      'id': 'opencode-go',
      'models': [
        for (final id in ids)
          {'id': id, 'name': id, 'api': 'openai-completions'},
      ],
    },
  ],
};

Future<List<_SettingsFakeRuntime>> _openCatalog(
  WidgetTester tester,
  List<String> ids,
) async {
  SharedPreferences.setMockInitialValues(_legacyProviderPrefs);
  final database = QhDatabase.inMemory();
  addTearDown(database.close);
  final runtimes = <_SettingsFakeRuntime>[];
  await _pumpFullApp(
    tester,
    preferences: await SharedPreferences.getInstance(),
    database: database,
    credentials: MemoryAgentCredentialStore(),
    runtimes: runtimes,
  );
  await tester.tap(find.text('去设置'));
  await tester.pumpAndSettle();
  await tester.enterText(_textFieldWithLabel('API Key'), 'catalog-a');
  await tester.tap(find.byTooltip('添加模型'));
  await tester.pumpAndSettle();
  await _refreshCatalog(tester);
  expect(runtimes.last.requestModelsCount, 1);
  runtimes.last.onEvent(_catalog(ids));
  await tester.pumpAndSettle();
  expect(find.byTooltip('添加 ${ids.first}'), findsOneWidget);
  return runtimes;
}

void main() {
  testWidgets('旧连接的模型请求延迟失败不会中断新连接的加载', (tester) async {
    final runtimes = await _openCatalog(tester, ['old-model']);
    final delayed = Completer<void>();
    runtimes.last.pendingModels = delayed;
    await _refreshCatalog(tester);
    await tester.tap(find.byTooltip('关闭'));
    await tester.pumpAndSettle();
    await tester.enterText(
      _textFieldWithLabel('API 地址'),
      'https://replacement.example.com/v1',
    );
    await tester.enterText(_textFieldWithLabel('API Key'), 'replacement');
    await tester.tap(find.byTooltip('添加模型'));
    await tester.pumpAndSettle();
    await _refreshCatalog(tester);
    expect(runtimes.last.requestModelsCount, 1);
    delayed.completeError(StateError('old runtime closed'));
    await tester.pumpAndSettle();
    expect(find.text('正在从远端拉取模型…'), findsOneWidget);
    expect(find.text('无法发起模型列表请求，请重试'), findsNothing);
    runtimes.last.onEvent(_catalog(['new-model']));
    await tester.pumpAndSettle();
    expect(find.byTooltip('添加 new-model'), findsOneWidget);
  });

  for (final changeUrl in [true, false]) {
    testWidgets('更换${changeUrl ? '地址' : '密钥'}后刷新失败不沿用旧模型目录', (tester) async {
      final runtimes = await _openCatalog(tester, ['old-model']);
      final previous = runtimes.last;
      await tester.tap(find.byTooltip('关闭'));
      await tester.pumpAndSettle();
      if (changeUrl) {
        await tester.enterText(
          _textFieldWithLabel('API 地址'),
          'https://second.example.com/v1',
        );
      }
      await tester.enterText(_textFieldWithLabel('API Key'), 'catalog-b');
      await tester.tap(find.byTooltip('添加模型'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('添加 old-model'), findsNothing);
      await _refreshCatalog(tester);
      final current = runtimes.last;
      expect(current, isNot(same(previous)));
      expect(await current.readApiKey(), 'catalog-b');
      expect(current.requestModelsCount, 1);
      current.onEvent({
        'type': 'agentError',
        'code': 'MODELS_FAILED',
        'message': '目录请求失败',
      });
      previous.onEvent(_catalog(['late-model']));
      await tester.pumpAndSettle();
      expect(find.text('目录请求失败'), findsOneWidget);
      expect(find.byTooltip('添加 late-model'), findsNothing);
      expect(find.byTooltip('添加 old-model'), findsNothing);
      await _refreshCatalog(tester);
      current.onEvent(_catalog(['new-model']));
      await tester.pumpAndSettle();
      expect(find.text('目录请求失败'), findsNothing);
      await tester.tap(find.byTooltip('添加 new-model'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, '保存'));
      await tester.pumpAndSettle();
      final state = ProviderScope.containerOf(
        tester.element(find.byType(AssistantPage)),
      ).read(agentHostControllerProvider);
      final models = state.providerProfiles.single.models.map(
        (model) => model.id,
      );
      expect(models, contains('new-model'));
      expect(models, isNot(contains('old-model')));
      expect(models, isNot(contains('late-model')));
    });
  }

  testWidgets('远端模型列表滚动回顶部后保留搜索原文和过滤结果', (tester) async {
    final runtimes = await _openCatalog(tester, [
      'other',
      for (var i = 0; i < 120; i++) 'alpha-$i',
    ]);
    tester.view.physicalSize = const Size(390, 780);
    await tester.pumpAndSettle();
    final search = find.byKey(const ValueKey('remote-model-search'));
    await tester.enterText(search, 'AlPhA');
    await tester.pumpAndSettle();
    expect(find.text('other'), findsNothing);
    expect(find.text('alpha-0'), findsOneWidget);
    final list = find
        .ancestor(of: search, matching: find.byType(ListView))
        .first;
    final scroll = tester.state<ScrollableState>(
      find.descendant(of: list, matching: find.byType(Scrollable)).first,
    );
    await tester.drag(list, const Offset(0, -420));
    await tester.pumpAndSettle();
    scroll.position.jumpTo(scroll.position.maxScrollExtent);
    await tester.pumpAndSettle();
    expect(find.text('alpha-119'), findsOneWidget);
    scroll.position.jumpTo(0);
    await tester.pumpAndSettle();
    expect(find.text('AlPhA'), findsOneWidget);
    expect(find.text('other'), findsNothing);
    expect(find.text('alpha-0'), findsOneWidget);
    await tester.enterText(search, '');
    await tester.pumpAndSettle();
    expect(find.text('other'), findsOneWidget);
    expect(runtimes.last.requestModelsCount, 1);
  });

  testWidgets('manages prompt library and system prompt from assistant pages', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final credentials = MemoryAgentCredentialStore();
    final runtimes = <_SettingsFakeRuntime>[];
    await _pumpFullApp(
      tester,
      preferences: preferences,
      database: database,
      credentials: credentials,
      runtimes: runtimes,
    );

    tester.view.padding = const FakeViewPadding(top: 32);
    addTearDown(tester.view.resetPadding);
    await tester.pumpAndSettle();
    final top = find.byKey(const ValueKey('shell-top-inset'));
    final palette = QhPalette.of(tester.element(find.byType(AssistantPage)));
    expect(tester.widget<ColoredBox>(top).color, palette.canvas);
    expect(
      tester.getTopLeft(find.byTooltip('助手更多操作')).dy,
      greaterThanOrEqualTo(32),
    );
    expect(find.text('今天未完成'), findsOneWidget);
    expect(find.text('规划今天'), findsOneWidget);
    expect(find.text('本周回顾'), findsOneWidget);
    expect(find.text('添加提醒'), findsOneWidget);
    await tester.tap(find.text('今天未完成'));
    await tester.pump();
    var composer = tester.widget<TextField>(
      find.byKey(const ValueKey('agent-composer')),
    );
    expect(composer.controller?.text, '今天还有哪些任务没完成？');

    await tester.tap(find.byTooltip('助手更多操作'));
    await tester.pumpAndSettle();
    final menu = find
        .ancestor(of: find.text('历史记录'), matching: find.byType(Material))
        .last;
    expect(tester.widget<Material>(menu).color, palette.surface);
    expect(
      tester.getTopLeft(menu).dy,
      greaterThan(
        tester
            .getCenter(find.byTooltip('助手更多操作', skipOffstage: false).first)
            .dy,
      ),
    );
    expect(find.text('助手设置'), findsOneWidget);
    expect(find.text('工具管理'), findsNothing);
    expect(find.text('自定义提示词管理'), findsNothing);
    expect(find.text('自定义系统提示词'), findsNothing);
    await tester.tap(find.text('助手设置'));
    await tester.pumpAndSettle();
    expect(find.text('数据与同步'), findsNothing);
    await tester.tap(find.text('自定义提示词'));
    await tester.pumpAndSettle();
    expect(find.text('自定义提示词'), findsOneWidget);

    await tester.tap(find.byTooltip('新建提示词'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<TextField>(find.byKey(const ValueKey('agent-prompt-label')))
          .maxLength,
      200,
    );
    await tester.enterText(
      find.byKey(const ValueKey('agent-prompt-label')),
      '周报助手',
    );
    await tester.enterText(
      find.byKey(const ValueKey('agent-prompt-content')),
      '帮我整理本周周报',
    );
    await tester.tap(find.widgetWithText(TextButton, '保存'));
    await tester.pumpAndSettle();
    expect(find.text('周报助手'), findsOneWidget);
    expect(find.text('帮我整理本周周报'), findsOneWidget);

    await tester.tap(find.text('周报助手'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('agent-prompt-label')),
      '我的周报',
    );
    await tester.enterText(
      find.byKey(const ValueKey('agent-prompt-content')),
      '先列成果，再列风险',
    );
    await tester.tap(find.widgetWithText(TextButton, '保存'));
    await tester.pumpAndSettle();
    expect(find.text('我的周报'), findsOneWidget);
    expect(find.text('先列成果，再列风险'), findsOneWidget);

    await tester.tap(find.byTooltip('提示词 我的周报 的操作'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();
    expect(find.text('删除提示词？'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, '删除'));
    await tester.pumpAndSettle();
    expect(find.text('我的周报'), findsNothing);
    final stored = preferences.getString('agent.prompt_library') ?? '';
    expect(stored, isNot(contains('我的周报')));

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text('系统提示词'));
    await tester.pumpAndSettle();
    expect(find.text('自定义系统提示词'), findsOneWidget);
    expect(find.text('追加在系统规则之后，不能覆盖时间、审批和工具规则。'), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('agent-system-prompt')),
      '先给结论',
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('agent-system-variable-time')));
    await tester.pump();
    var promptField = tester.widget<TextField>(
      find.byKey(const ValueKey('agent-system-prompt')),
    );
    expect(promptField.controller?.text, '先给结论 {{time}}');
    await tester.tap(find.widgetWithText(TextButton, '保存'));
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(AgentSettingsOverviewPage)),
    );
    expect(
      container.read(agentHostControllerProvider).settings.promptTemplate,
      '先给结论 {{time}}',
    );
    expect(preferences.getString('agent.prompt'), '先给结论 {{time}}');

    await tester.tap(find.text('系统提示词'));
    await tester.pumpAndSettle();
    promptField = tester.widget<TextField>(
      find.byKey(const ValueKey('agent-system-prompt')),
    );
    expect(promptField.controller?.text, '先给结论 {{time}}');
    await tester.enterText(
      find.byKey(const ValueKey('agent-system-prompt')),
      '{{bad}}',
    );
    await tester.tap(find.widgetWithText(TextButton, '保存'));
    await tester.pumpAndSettle();
    expect(find.text('未知变量：{{bad}}'), findsOneWidget);
    expect(find.text('自定义系统提示词'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, '取消'));
    await tester.pumpAndSettle();
  });

  testWidgets(
    'assistant settings is an overview and thinking has one write path',
    (tester) async {
      SharedPreferences.setMockInitialValues(_legacyProviderPrefs);
      final preferences = await SharedPreferences.getInstance();
      final database = QhDatabase.inMemory();
      addTearDown(database.close);
      final credentials = MemoryAgentCredentialStore();
      final runtimes = <_SettingsFakeRuntime>[];
      await _pumpFullApp(
        tester,
        preferences: preferences,
        database: database,
        credentials: credentials,
        runtimes: runtimes,
      );

      await tester.tap(find.text('去设置'));
      await tester.pumpAndSettle();
      await tester.enterText(_textFieldWithLabel('API Key'), 'go-key');
      await tester.tap(find.widgetWithText(TextButton, '保存'));
      await tester.pumpAndSettle();

      await _openMoreMenuItem(tester, '助手设置');
      expect(find.textContaining('当前模型'), findsOneWidget);
      expect(find.text('思考强度'), findsOneWidget);
      expect(find.text('模型与连接'), findsWidgets);
      expect(find.text('工具管理'), findsOneWidget);
      expect(find.text('自定义提示词'), findsOneWidget);
      expect(find.text('系统提示词'), findsOneWidget);
      expect(find.text('数据与同步'), findsNothing);

      await tester.tap(find.text('思考强度'));
      await tester.pumpAndSettle();
      for (final label in ['关闭', '最小', '低', '中', '高', '极高', '最大']) {
        expect(find.text(label), findsWidgets);
      }
      await tester.tap(find.text('高').last);
      await tester.pumpAndSettle();
      expect(preferences.getString('agent.thinking'), 'high');

      await tester.tap(find.widgetWithText(ListTile, '模型与连接'));
      await tester.pumpAndSettle();
      expect(find.text('模型与连接'), findsOneWidget);
      expect(find.text('思考程度'), findsNothing);
      expect(find.text('当前连接'), findsNothing);
      expect(find.text('模型提供商'), findsOneWidget);
      expect(find.text('已添加模型'), findsOneWidget);
      expect(find.text('接口与密钥'), findsOneWidget);
      expect(find.text('名称与接口协议'), findsOneWidget);
      expect(find.text('只检查服务器地址和端口是否可达，不验证 API Key 或模型。'), findsOneWidget);
      expect(find.text('测试地址连通性'), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, '保存'));
      await tester.pumpAndSettle();
      expect(preferences.getString('agent.thinking'), 'high');
    },
  );

  testWidgets('model menu opens model connection without an extra overview', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues(_legacyProviderPrefs);
    final preferences = await SharedPreferences.getInstance();
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final credentials = MemoryAgentCredentialStore();
    final runtimes = <_SettingsFakeRuntime>[];
    await _pumpFullApp(
      tester,
      preferences: preferences,
      database: database,
      credentials: credentials,
      runtimes: runtimes,
    );

    await tester.tap(find.byTooltip('切换模型'));
    await tester.pumpAndSettle();
    expect(find.text('助手设置'), findsNothing);
    expect(find.text('模型与连接'), findsOneWidget);
    await tester.tap(find.text('模型与连接'));
    await tester.pumpAndSettle();
    expect(find.text('模型与连接'), findsOneWidget);
  });

  testWidgets('tool management groups all 30 tools and saves as one batch', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues(_legacyProviderPrefs);
    final preferences = await SharedPreferences.getInstance();
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final credentials = MemoryAgentCredentialStore();
    final runtimes = <_SettingsFakeRuntime>[];
    await _pumpFullApp(
      tester,
      preferences: preferences,
      database: database,
      credentials: credentials,
      runtimes: runtimes,
    );

    await _openSettingsAction(tester, '工具管理');
    expect(find.text('写操作每次执行前都会确认'), findsOneWidget);
    expect(find.text('读取工具可直接调用；修改、删除等操作由你确认后才会执行。'), findsOneWidget);
    for (final group in ['查询与读取', '任务操作', '清单与分类', '标签与筛选器', '矩阵规则']) {
      expect(find.text(group), findsOneWidget);
    }
    for (final tool in AgentToolCatalog.tools) {
      expect(find.byKey(ValueKey('agent-tool-${tool.name}')), findsOneWidget);
    }
    expect(find.text('读'), findsNWidgets(8));
    expect(find.text('写'), findsNWidgets(22));
    expect(find.text('读取调用时刻的日期、时间、星期和时区。'), findsNothing);

    final purgeTile = find.byKey(const ValueKey('agent-tool-task_purge'));
    await tester.tap(
      find.descendant(of: purgeTile, matching: find.byType(Switch)),
    );
    await tester.pumpAndSettle();
    expect(find.text('9 项 · 8 项开启'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, '取消'));
    await tester.pumpAndSettle();
    expect(preferences.getStringList('agent.enabled_tools'), isNull);

    await tester.tap(find.text('工具管理'));
    await tester.pumpAndSettle();
    final reopenPurge = find.byKey(const ValueKey('agent-tool-task_purge'));
    await tester.tap(
      find.descendant(of: reopenPurge, matching: find.byType(Switch)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, '保存'));
    await tester.pumpAndSettle();
    final saved = preferences.getStringList('agent.enabled_tools') ?? const [];
    expect(saved, hasLength(29));
    expect(saved, containsAll(['matrix_rules_update', 'matrix_rules_restore']));
    expect(saved, isNot(contains('task_purge')));
  });

  testWidgets('history uses date sections and cards without guessed icons', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues(_legacyProviderPrefs);
    final preferences = await SharedPreferences.getInstance();
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final credentials = MemoryAgentCredentialStore();
    await credentials.write('agent.apiKey.opencode-go', 'go-key');
    final runtimes = <_SettingsFakeRuntime>[];
    await _pumpFullApp(
      tester,
      preferences: preferences,
      database: database,
      credentials: credentials,
      runtimes: runtimes,
    );
    final container = ProviderScope.containerOf(
      tester.element(find.byType(AssistantPage)),
    );
    final repository = container.read(taskRepositoryProvider);
    final workspace = repository.readSyncState().workspaceId;
    final workspaceKey = workspace.isEmpty ? 'local' : workspace;
    final now = DateTime.now();
    final yesterday = DateTime(now.year, now.month, now.day - 1, 21, 16);
    final older = DateTime(now.year, now.month, now.day - 5, 12);
    repository.saveAgentConversation(
      id: 'history-current',
      workspaceKey: workspaceKey,
      title: '整理本周日程与提醒',
      snapshotJson: '{}',
      updatedAt: now.millisecondsSinceEpoch,
    );
    repository.saveAgentConversation(
      id: 'history-yesterday',
      workspaceKey: workspaceKey,
      title: '安排下周健身计划',
      snapshotJson: '{}',
      updatedAt: yesterday.millisecondsSinceEpoch,
    );
    repository.saveAgentConversation(
      id: 'history-older',
      workspaceKey: workspaceKey,
      title: '整理工作标签',
      snapshotJson: '{}',
      updatedAt: older.millisecondsSinceEpoch,
    );
    runtimes.last.onEvent({'type': 'agentHistory'});
    await tester.pumpAndSettle();

    await _openMoreMenuItem(tester, '历史记录');
    expect(find.text('今天'), findsOneWidget);
    expect(find.text('昨天'), findsOneWidget);
    expect(find.text('${older.month} 月 ${older.day} 日'), findsOneWidget);
    expect(find.text('整理本周日程与提醒'), findsOneWidget);
    expect(find.text('安排下周健身计划'), findsOneWidget);
    expect(find.text('整理工作标签'), findsOneWidget);
    expect(find.byType(Card), findsNWidgets(3));
    expect(
      find.descendant(
        of: find.byType(Card),
        matching: find.byIcon(Symbols.chat_bubble_outline_rounded),
      ),
      findsNothing,
    );
    expect(find.byTooltip('搜索'), findsNothing);
  });

  testWidgets('adds provider profiles and switches grouped model menu', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues(_legacyProviderPrefs);
    final preferences = await SharedPreferences.getInstance();
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final credentials = MemoryAgentCredentialStore();
    final runtimes = <_SettingsFakeRuntime>[];
    await _pumpFullApp(
      tester,
      preferences: preferences,
      database: database,
      credentials: credentials,
      runtimes: runtimes,
    );

    await tester.tap(find.text('去设置'));
    await tester.pumpAndSettle();
    await tester.enterText(_textFieldWithLabel('API Key'), 'go-key');
    await tester.tap(find.widgetWithText(TextButton, '保存'));
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(AssistantPage)),
    );
    final initialProfile = container
        .read(agentHostControllerProvider)
        .providerProfiles
        .single;
    expect(await credentials.read('agent.apiKey.opencode-go'), 'go-key');
    expect(await runtimes.last.readApiKey(), 'go-key');

    await tester.tap(find.byTooltip('切换模型'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('模型与连接'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('提供商列表'));
    await tester.pumpAndSettle();
    expect(find.text('提供商'), findsOneWidget);
    expect(find.text('OpenCode Go'), findsOneWidget);
    expect(find.text('当前'), findsOneWidget);

    await tester.tap(find.byTooltip('添加提供商'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('provider-preset-opencode-go')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OpenAI').last);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('provider-name-input')),
      '我的 OpenAI',
    );
    await tester.tap(find.widgetWithText(FilledButton, '添加'));
    await tester.pumpAndSettle();
    expect(find.text('模型与连接'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('agent-provider-advanced')));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<TextField>(find.byKey(const ValueKey('agent-provider-name')))
          .controller
          ?.text,
      '我的 OpenAI',
    );
    expect(
      tester.widget<TextField>(_textFieldWithLabel('API 地址')).controller?.text,
      'https://api.openai.com/v1',
    );

    await tester.tap(find.byTooltip('添加模型'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('手动添加'));
    await tester.pumpAndSettle();
    await tester.enterText(_textFieldWithLabel('模型 ID'), 'gpt-5');
    await tester.enterText(_textFieldWithLabel('显示名称（可选）'), 'GPT-5');
    await tester.tap(find.widgetWithText(FilledButton, '添加'));
    await tester.pumpAndSettle();
    expect(find.text('GPT-5'), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('agent-api-key')),
      'openai-key',
    );
    await tester.tap(find.widgetWithText(TextButton, '保存'));
    await tester.pumpAndSettle();
    final openaiProfile = container
        .read(agentHostControllerProvider)
        .providerProfiles
        .firstWhere((profile) => profile.name == '我的 OpenAI');
    expect(
      await credentials.read('agent.apiKey.profile.${openaiProfile.id}'),
      'openai-key',
    );
    expect(await runtimes.last.readApiKey(), 'openai-key');
    expect(find.text('我的 OpenAI'), findsNothing);
    expect(find.text('gpt-5'), findsOneWidget);

    await tester.tap(find.byTooltip('切换模型'));
    await tester.pumpAndSettle();
    expect(find.text('我的 OpenAI'), findsOneWidget);
    await tester.tap(find.text('模型与连接'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('提供商列表'));
    await tester.pumpAndSettle();
    expect(find.byType(Switch), findsNWidgets(2));
    await tester.tap(find.byType(Switch).at(1));
    await tester.pumpAndSettle();
    expect(
      container.read(agentHostControllerProvider).activeProfileId,
      initialProfile.id,
    );
    expect(
      container
          .read(agentHostControllerProvider)
          .providerProfiles
          .firstWhere((profile) => profile.id == openaiProfile.id)
          .enabled,
      isFalse,
    );
    await tester.tap(find.byType(Switch).at(0));
    await tester.pumpAndSettle();
    expect(find.text('至少保留一个启用的提供商'), findsOneWidget);
    expect(
      container
          .read(agentHostControllerProvider)
          .providerProfiles
          .firstWhere((profile) => profile.id == initialProfile.id)
          .enabled,
      isTrue,
    );
    await tester.tap(find.byType(Switch).at(1));
    await tester.pumpAndSettle();
    expect(
      container
          .read(agentHostControllerProvider)
          .providerProfiles
          .firstWhere((profile) => profile.id == openaiProfile.id)
          .enabled,
      isTrue,
    );
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, '取消'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('切换模型'));
    await tester.pumpAndSettle();
    expect(find.text('OpenCode Go'), findsWidgets);
    expect(find.text('我的 OpenAI'), findsOneWidget);
    expect(find.text('GPT-5'), findsOneWidget);
    await tester.tap(find.text('GPT-5'));
    await tester.pumpAndSettle();
    expect(
      container.read(agentHostControllerProvider).settings.provider,
      'openai',
    );
    expect(container.read(agentHostControllerProvider).settings.model, 'gpt-5');
    expect(await runtimes.last.readApiKey(), 'openai-key');

    await tester.tap(find.byTooltip('切换模型'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('deepseek-v4.1-flash'));
    await tester.pumpAndSettle();
    expect(
      container.read(agentHostControllerProvider).settings.provider,
      'opencode-go',
    );
    expect(await runtimes.last.readApiKey(), 'go-key');
  });

  testWidgets(
    'retries legacy credential migration from the assistant error bar',
    (tester) async {
      SharedPreferences.setMockInitialValues(_legacyProviderPrefs);
      final preferences = await SharedPreferences.getInstance();
      final database = QhDatabase.inMemory();
      addTearDown(database.close);
      final credentials = _RecoveringCredentialStore()
        ..values['agent.apiKey.opencode-go'] = 'legacy-key';
      final runtimes = <_SettingsFakeRuntime>[];
      await _pumpFullApp(
        tester,
        preferences: preferences,
        database: database,
        credentials: credentials,
        runtimes: runtimes,
      );

      expect(find.text('无法读取安全凭据，请重试'), findsOneWidget);
      expect(find.text('重试'), findsOneWidget);
      credentials.failReads = false;
      await tester.tap(find.text('重试'));
      await tester.pumpAndSettle();
      expect(find.text('无法读取安全凭据，请重试'), findsNothing);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(AssistantPage)),
      );
      final state = container.read(agentHostControllerProvider);
      expect(state.settings.hasApiKey, isTrue);
      expect(state.error, isEmpty);
    },
  );

  testWidgets(
    'fresh install adds provider and refreshes remote models before local models',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final preferences = await SharedPreferences.getInstance();
      final database = QhDatabase.inMemory();
      addTearDown(database.close);
      final credentials = MemoryAgentCredentialStore();
      final runtimes = <_SettingsFakeRuntime>[];
      await _pumpFullApp(
        tester,
        preferences: preferences,
        database: database,
        credentials: credentials,
        runtimes: runtimes,
      );

      await tester.tap(find.text('去设置'));
      await tester.pumpAndSettle();
      expect(find.text('还没有提供商'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, '添加提供商'));
      await tester.pumpAndSettle();
      expect(find.text('还没有添加提供商'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, '添加提供商'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, '添加'));
      await tester.pumpAndSettle();
      expect(find.text('模型与连接'), findsOneWidget);
      expect(find.text('还没有模型'), findsOneWidget);

      await tester.enterText(
        find.byKey(const ValueKey('agent-api-key')),
        'remote-key',
      );
      expect(find.byTooltip('刷新远端模型'), findsNothing);
      await tester.tap(find.byTooltip('添加模型'));
      await tester.pumpAndSettle();
      expect(find.text('远端模型'), findsOneWidget);
      expect(runtimes.last.requestModelsCount, 0);
      await tester.tap(find.byTooltip('刷新远端模型'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('取消'),
        ),
      );
      await tester.pumpAndSettle();
      expect(runtimes.last.requestModelsCount, 0);
      expect(await runtimes.last.readApiKey(), isNull);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('远端模型'), findsNothing);
      expect(
        tester
            .widget<TextField>(_textFieldWithLabel('API Key'))
            .controller!
            .text,
        'remote-key',
      );
      await tester.tap(find.byTooltip('添加模型'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('刷新远端模型'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, '确认刷新'));
      await tester.pumpAndSettle();
      final runtime = runtimes.last;
      expect(runtime.requestModelsCount, 1);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(AgentSettingsPage)),
      );
      var state = container.read(agentHostControllerProvider);
      expect(state.settings.hasApiKey, isTrue);
      expect(state.providerProfiles.single.models, isEmpty);

      expect(find.text('正在从远端拉取模型…'), findsOneWidget);
      runtime.onEvent({
        'type': 'agentError',
        'code': 'MODELS_FAILED',
        'message': '模型列表暂不可用',
      });
      await tester.pumpAndSettle();
      expect(find.text('模型列表暂不可用'), findsOneWidget);
      expect(find.text('正在从远端拉取模型…'), findsNothing);
      await tester.tap(find.byTooltip('刷新远端模型'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, '确认刷新'));
      await tester.pumpAndSettle();
      expect(runtime.requestModelsCount, 2);
      runtime.onEvent({
        'type': 'agentModels',
        'v': 1,
        'providers': [
          {
            'id': 'opencode-go',
            'models': [
              {
                'id': 'remote-model',
                'name': 'Remote Model',
                'api': 'openai-completions',
              },
            ],
          },
        ],
      });
      await tester.pumpAndSettle();
      expect(find.text('Remote Model'), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('remote-model-search')),
        'missing',
      );
      await tester.pumpAndSettle();
      expect(find.text('Remote Model'), findsNothing);
      await tester.enterText(
        find.byKey(const ValueKey('remote-model-search')),
        'remote',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('添加 Remote Model'));
      await tester.pumpAndSettle();
      expect(find.text('远端模型'), findsNothing);
      expect(
        tester
            .widget<ListTile>(find.widgetWithText(ListTile, 'Remote Model'))
            .selected,
        isTrue,
      );
      await tester.tap(find.byTooltip('添加模型'));
      await tester.pumpAndSettle();
      expect(find.text('没有可添加的模型'), findsOneWidget);
      expect(find.byTooltip('添加 Remote Model'), findsNothing);
      await tester.tap(find.byTooltip('关闭'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, '保存'));
      await tester.pumpAndSettle();
      state = container.read(agentHostControllerProvider);
      final profile = state.providerProfiles.single;
      expect(profile.models.single.id, 'remote-model');
      expect(profile.selectedModel, 'remote-model');
      expect(state.settings.model, 'remote-model');
    },
  );

  testWidgets('深色大字号下在模型面板搜索、收键盘并取消，保留原模型', (tester) async {
    SharedPreferences.setMockInitialValues(_legacyProviderPrefs);
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final runtimes = <_SettingsFakeRuntime>[];
    tester.binding.platformDispatcher.platformBrightnessTestValue =
        Brightness.dark;
    tester.binding.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(
      tester.binding.platformDispatcher.clearPlatformBrightnessTestValue,
    );
    addTearDown(
      tester.binding.platformDispatcher.clearTextScaleFactorTestValue,
    );
    await _pumpFullApp(
      tester,
      preferences: await SharedPreferences.getInstance(),
      database: database,
      credentials: MemoryAgentCredentialStore(),
      runtimes: runtimes,
    );
    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    await tester.tap(find.text('去设置'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byTooltip('添加模型'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('添加模型'));
    await tester.pumpAndSettle();
    final search = find.byKey(const ValueKey('remote-model-search'));
    expect(Theme.of(tester.element(search)).brightness, Brightness.dark);
    await tester.enterText(search, 'unknown');
    tester.view.viewInsets = const FakeViewPadding(bottom: 320);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();
    await tester.ensureVisible(search);
    await tester.pumpAndSettle();
    expect(tester.getBottomRight(search).dy, lessThanOrEqualTo(844 - 320));
    expect(find.text('没有匹配的模型'), findsOneWidget);
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(search, findsNothing);
    expect(find.text('deepseek-v4.1-flash'), findsOneWidget);
    expect(runtimes.last.requestModelsCount, 0);
  });

  testWidgets('new assistant pages remain usable at 200 percent text scale', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues(_legacyProviderPrefs);
    final preferences = await SharedPreferences.getInstance();
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final credentials = MemoryAgentCredentialStore();

    await _pumpScaledPage(
      tester,
      const AgentSettingsPage(),
      preferences: preferences,
      database: database,
      credentials: credentials,
    );
    await _pumpScaledPage(
      tester,
      const AgentSettingsOverviewPage(),
      preferences: preferences,
      database: database,
      credentials: credentials,
    );
    expect(tester.takeException(), isNull);
    await _pumpScaledPage(
      tester,
      const AgentToolsPage(),
      preferences: preferences,
      database: database,
      credentials: credentials,
    );
    expect(tester.takeException(), isNull);
    await _pumpScaledPage(
      tester,
      const AgentProvidersPage(),
      preferences: preferences,
      database: database,
      credentials: credentials,
    );
    await tester.tap(find.byTooltip('添加提供商'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.byTooltip('关闭'));
    await tester.pumpAndSettle();

    await _pumpScaledPage(
      tester,
      const AgentPromptManagerPage(),
      preferences: preferences,
      database: database,
      credentials: credentials,
    );
    await tester.tap(find.byTooltip('新建提示词'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.widgetWithText(TextButton, '取消'));
    await tester.pumpAndSettle();

    await _pumpScaledPage(
      tester,
      const AgentSystemPromptPage(),
      preferences: preferences,
      database: database,
      credentials: credentials,
    );
    expect(tester.takeException(), isNull);
  });
}

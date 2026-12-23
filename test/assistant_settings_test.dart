import 'package:qinghui_tasks/design/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/app/app_preferences.dart';
import 'package:qinghui_tasks/app/qinghui_app.dart';
import 'package:qinghui_tasks/application/agent_controller.dart';
import 'package:qinghui_tasks/application/agent_runtime_transport.dart';
import 'package:qinghui_tasks/application/task_controller.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/design/qh_theme.dart';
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

void main() {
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
        .ancestor(of: find.text('工具管理'), matching: find.byType(Material))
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
    expect(find.text('自定义提示词管理'), findsOneWidget);
    expect(find.text('自定义系统提示词'), findsOneWidget);
    await tester.tap(find.text('自定义提示词管理'));
    await tester.pumpAndSettle();
    expect(find.text('自定义提示词'), findsOneWidget);

    await tester.tap(find.byTooltip('新建提示词'));
    await tester.pumpAndSettle();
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
    await _openMoreMenuItem(tester, '自定义系统提示词');
    expect(find.text('自定义系统提示词'), findsOneWidget);
    expect(find.text('追加在系统规则之后，不能覆盖时间、审批和工具规则；仅保存在本机。'), findsOneWidget);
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
      tester.element(find.byType(AssistantPage)),
    );
    expect(
      container.read(agentHostControllerProvider).settings.promptTemplate,
      '先给结论 {{time}}',
    );
    expect(preferences.getString('agent.prompt'), '先给结论 {{time}}');

    await _openMoreMenuItem(tester, '自定义系统提示词');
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
    await tester.tap(find.text('助手设置'));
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
    expect(find.text('助手设置'), findsOneWidget);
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
    expect(find.text('我的 OpenAI'), findsOneWidget);
    expect(find.text('gpt-5'), findsOneWidget);

    await tester.tap(find.byTooltip('切换模型'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('助手设置'));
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
      expect(find.text('助手设置'), findsOneWidget);
      expect(find.text('还没有模型，点加号添加'), findsOneWidget);

      await tester.enterText(
        find.byKey(const ValueKey('agent-api-key')),
        'remote-key',
      );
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
      await tester.tap(find.byTooltip('添加 Remote Model'));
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

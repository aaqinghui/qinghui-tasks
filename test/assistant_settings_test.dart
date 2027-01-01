// Assistant settings integration tests exercise the real routes with local
// stores, a simulated runtime and delayed writes. No external model is used.
// Persistence checks reload platform data to avoid trusting optimistic caches.
import 'dart:async';

// Exercise the same platform interface used by the pinned preferences plugin.
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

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
import 'package:qinghui_tasks/data/backup/backup_service.dart';
import 'package:qinghui_tasks/data/sync/s3_codec.dart' show snapshotRows;
import 'package:qinghui_tasks/data/sync/task_sync_payload.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';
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
  bool rejectConfig = false;

  @override
  Future<void> configure(Map<String, dynamic> config) async {
    if (rejectConfig) throw StateError('configure');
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
  Future<bool> Function(String)? probe,
}) async {
  tester.view.physicalSize = const Size(1000, 2000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        if (probe != null) agentAddressProbeProvider.overrideWithValue(probe),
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

// A platform exception can occur before the secure write or after it commits.
class _Vault extends MemoryAgentCredentialStore {
  bool? failAfterWrite;

  @override
  Future<void> write(String key, String value) async {
    final fail = failAfterWrite;
    failAfterWrite = null;
    if (fail == false) throw StateError('vault busy');
    await super.write(key, value);
    if (fail == true) throw StateError('missing acknowledgement');
  }
}

class _DelayedPreferences extends InMemorySharedPreferencesStore {
  _DelayedPreferences(super.data) : super.withData();
  String? fail;
  bool throws = false;
  Completer<void>? pending;
  final writes = <String>[];
  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    writes.add(key);
    await pending?.future;
    if (key == fail) {
      fail = null;
      if (throws) throw StateError('platform write failed');
      return false;
    }
    return super.setValue(valueType, key, value);
  }
}

Future<
  (_DelayedPreferences, SharedPreferences, List<_SettingsFakeRuntime>, _Vault)
>
_fixture(
  WidgetTester tester, {
  Map<String, Object> initial = _legacyProviderPrefs,
  Future<bool> Function(String)? probe,
}) async {
  SharedPreferences.setMockInitialValues(initial);
  final store = _DelayedPreferences(
    await SharedPreferencesStorePlatform.instance.getAll(),
  );
  SharedPreferencesStorePlatform.instance = store;
  final prefs = await SharedPreferences.getInstance();
  final db = QhDatabase.inMemory();
  addTearDown(db.close);
  final runtimes = <_SettingsFakeRuntime>[];
  final credentials = _Vault();
  await _pumpFullApp(
    tester,
    preferences: prefs,
    probe: probe,
    database: db,
    credentials: credentials,
    runtimes: runtimes,
  );
  return (store, prefs, runtimes, credentials);
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('测试地址按请求隔离，A 到 B 再回 A 不接收旧结果或发送密钥', (tester) async {
    final probes = <Completer<bool>>[];
    final urls = <String>[];
    final (store, _, runtimes, _) = await _fixture(
      tester,
      probe: (url) {
        urls.add(url);
        probes.add(Completer<bool>());
        return probes.last.future;
      },
    );
    await _tap(tester, find.text('去设置'));
    store.writes.clear();
    final url = _textFieldWithLabel('API 地址');
    final base = tester.widget<TextField>(url).controller!.text;
    await tester.enterText(_textFieldWithLabel('API Key'), 'local-only-key');
    await _tap(tester, find.text('测试地址'));
    for (final value in ['https://b.example.com/v1', base]) {
      await tester.enterText(url, value);
      await tester.pump();
      await _tap(tester, find.text('测试地址'));
    }
    expect(urls, [base, 'https://b.example.com/v1', base]);
    probes.first.complete(true);
    await tester.pumpAndSettle();
    expect(find.text('正在检查…'), findsOneWidget);
    probes.last.complete(false);
    await tester.pumpAndSettle();
    probes[1].complete(true);
    await tester.pumpAndSettle();
    expect(find.text('无法连接，请检查地址和网络'), findsOneWidget);
    await _tap(tester, find.text('重试'));
    probes.last.complete(true);
    await tester.pumpAndSettle();
    expect(find.text('地址可达，未验证密钥和模型'), findsOneWidget);
    await _tap(tester, find.text('名称与接口协议'));
    await _tap(
      tester,
      find.byKey(const ValueKey('agent-api-openai-completions')),
    );
    await _tap(tester, find.text('OpenAI Responses').last);
    expect(tester.widget<TextField>(url).controller!.text, base);
    expect(find.text('地址可达，未验证密钥和模型'), findsNothing);
    expect(store.writes.where((s) => s.startsWith('flutter.agent.')), isEmpty);
    expect(runtimes.every((r) => r.requestModelsCount == 0), isTrue);
  });

  testWidgets('快捷词慢写时拒绝遮罩、下滑和系统返回，成功只退一层', (tester) async {
    final (store, _, _, _) = await _fixture(tester);
    await _openSettingsAction(tester, '自定义提示词');
    await _tap(tester, find.byTooltip('新建提示词'));
    await tester.enterText(
      find.byKey(const ValueKey('agent-prompt-label')),
      '只写一次',
    );
    await tester.enterText(
      find.byKey(const ValueKey('agent-prompt-content')),
      '简单回答',
    );
    store.pending = Completer<void>();
    store.writes.clear();
    await tester.tap(find.text('保存'));
    await tester.pump();
    await tester.tapAt(const Offset(20, 60));
    await tester.dragFrom(
      tester.getCenter(find.text('新建提示词')),
      const Offset(0, 550),
    );
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('保存中…'), findsOneWidget);
    store.pending!.complete();
    await tester.pumpAndSettle();
    expect(find.text('只写一次'), findsOneWidget);
    expect(find.byType(AgentPromptManagerPage), findsOneWidget);
    expect(
      store.writes.where((k) => k == 'flutter.agent.prompt_library'),
      hasLength(1),
    );
  });

  for (final afterWrite in [false, true]) {
    testWidgets('凭据${afterWrite ? "写后丢回执" : "写前失败"}取消重开仍使用原服务器与密钥', (
      tester,
    ) async {
      final (_, prefs, runtimes, vault) = await _fixture(tester);
      await _tap(tester, find.text('去设置'));
      await tester.enterText(_textFieldWithLabel('API Key'), 'saved-a');
      await _tap(tester, find.text('保存'));
      final id = prefs.getString('agent.active_profile_id');
      final original = prefs.getString('agent.provider_profiles');
      await _tap(tester, find.byTooltip('切换模型'));
      await _tap(tester, find.text('模型与连接'));
      await tester.enterText(
        _textFieldWithLabel('API 地址'),
        'https://new.example.com/v1',
      );
      await tester.enterText(_textFieldWithLabel('API Key'), 'replace-b');
      vault.failAfterWrite = afterWrite;
      await _tap(tester, find.text('保存'));
      expect(find.text('无法写入安全凭据，请重试'), findsOneWidget);
      expect(
        tester
            .widget<TextField>(_textFieldWithLabel('API Key'))
            .controller!
            .text,
        'replace-b',
      );
      await _tap(tester, find.text('取消'));
      expect(runtimes.every((r) => r.requestModelsCount == 0), isTrue);
      await tester.pumpWidget(const SizedBox.shrink());
      await prefs.reload();
      expect(
        prefs.getString('agent.apiKeyEndpoint.profile.$id'),
        'https://opencode.ai',
      );
      expect(prefs.getString('agent.provider_profiles'), original);
      expect(await vault.read('agent.apiKey.profile.$id'), 'saved-a');
      final reopened = <_SettingsFakeRuntime>[];
      final database = QhDatabase.inMemory();
      addTearDown(database.close);
      await _pumpFullApp(
        tester,
        preferences: prefs,
        database: database,
        credentials: vault,
        runtimes: reopened,
      );
      expect(await reopened.last.readApiKey(), 'saved-a');
      expect(find.text('先配置模型 API Key'), findsNothing);
    });
  }

  testWidgets('换址再回可信服务器只沿用原密钥，绝不恢复已丢弃草稿', (tester) async {
    final (_, prefs, runtimes, vault) = await _fixture(tester);
    await _tap(tester, find.text('去设置'));
    final key = _textFieldWithLabel('API Key');
    final url = _textFieldWithLabel('API 地址');
    await tester.enterText(key, 'saved-a');
    await _tap(tester, find.text('保存'));
    await _tap(tester, find.byTooltip('切换模型'));
    await _tap(tester, find.text('模型与连接'));
    await tester.enterText(key, 'discard-me');
    await tester.enterText(url, 'https://new.example.com/v1');
    await tester.pump();
    expect(tester.widget<TextField>(key).controller!.text, isEmpty);
    expect(tester.widget<TextField>(key).decoration!.hintText, '请重新填写 API Key');
    await tester.enterText(url, 'https://opencode.ai/another/path');
    await tester.pump();
    expect(tester.widget<TextField>(key).controller!.text, isEmpty);
    expect(tester.widget<TextField>(key).decoration!.hintText, '已保存，留空不修改');
    await _tap(tester, find.text('保存'));
    expect(find.byType(AssistantPage), findsOneWidget);
    expect(await runtimes.last.readApiKey(), 'saved-a');
    expect(
      await vault.read(
        'agent.apiKey.profile.${prefs.getString('agent.active_profile_id')}',
      ),
      'saved-a',
    );
    expect(
      prefs.getString('agent.base_url'),
      'https://opencode.ai/another/path',
    );
  });

  testWidgets('档案后续写失败回滚，取消不留下新名称', (tester) async {
    final (store, prefs, runtimes, _) = await _fixture(tester);
    await _tap(tester, find.text('去设置'));
    await tester.enterText(_textFieldWithLabel('API Key'), 'first');
    await _tap(tester, find.text('保存'));
    final prior = prefs.getString('agent.provider_profiles');
    await _tap(tester, find.byTooltip('切换模型'));
    await _tap(tester, find.text('模型与连接'));
    await _tap(tester, find.text('名称与接口协议'));
    await tester.enterText(_textFieldWithLabel('显示名称'), '没有提交');
    await tester.enterText(
      _textFieldWithLabel('API 地址'),
      'https://new.example.com/v1',
    );
    await tester.enterText(_textFieldWithLabel('API Key'), 'not-committed');
    store.fail = 'flutter.agent.active_profile_id';
    await _tap(tester, find.text('保存'));
    expect(find.text('保存失败，请重试'), findsOneWidget);
    await prefs.reload();
    expect(prefs.getString('agent.provider_profiles'), prior);
    expect(
      prefs.getString(
        'agent.apiKeyEndpoint.profile.${prefs.getString('agent.active_profile_id')}',
      ),
      'https://opencode.ai',
    );
    await _tap(tester, find.text('取消'));
    expect(await runtimes.last.readApiKey(), 'first');
  });

  testWidgets('窄屏深色大字与减少动态下折叠不留焦点，变量面板能取消', (tester) async {
    SharedPreferences.setMockInitialValues(_legacyProviderPrefs);
    final prefs = await SharedPreferences.getInstance();
    final db = QhDatabase.inMemory();
    addTearDown(db.close);
    tester.view.physicalSize = const Size(320, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          qhDatabaseProvider.overrideWithValue(db),
        ],
        child: MaterialApp(
          theme: QhTheme.dark(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              disableAnimations: true,
              textScaler: const TextScaler.linear(2),
            ),
            child: child!,
          ),
          home: const AgentSettingsPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final toggle = find.byKey(const ValueKey('agent-provider-advanced'));
    final ink = find.descendant(of: toggle, matching: find.byType(InkWell));
    expect(tester.widget<InkWell>(ink).highlightColor, Colors.transparent);
    await tester.tap(toggle);
    await tester.pump();
    final name = find.byKey(const ValueKey('agent-provider-name'));
    expect(name, findsOneWidget);
    await tester.enterText(name, '名字');
    await tester.ensureVisible(toggle);
    await _tap(tester, toggle);
    expect(name, findsNothing);
    expect(tester.testTextInput.isVisible, isFalse);
    Navigator.of(tester.element(toggle)).push<void>(
      MaterialPageRoute(builder: (_) => const AgentSystemPromptPage()),
    );
    await tester.pumpAndSettle();
    final field = find.byKey(const ValueKey('agent-system-prompt'));
    await tester.enterText(field, '保留原文');
    final c = tester.widget<TextField>(field).controller!;
    c.selection = const TextSelection(baseOffset: 0, extentOffset: 2);
    await tester.ensureVisible(find.text('插入变量'));
    await _tap(tester, find.text('插入变量'));
    await _tap(tester, find.byTooltip('关闭'));
    expect(c.text, '保留原文');
    expect(c.selection, const TextSelection(baseOffset: 0, extentOffset: 2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('本机提示词和密钥不进入普通任务同步或备份', (tester) async {
    final (_, prefs, runtimes, _) = await _fixture(tester);
    await _tap(tester, find.text('去设置'));
    await tester.enterText(
      _textFieldWithLabel('API Key'),
      'sentinel-credential',
    );
    await _tap(tester, find.text('保存'));
    final c = ProviderScope.containerOf(
      tester.element(find.byType(AssistantPage)),
    );
    final host = c.read(agentHostControllerProvider.notifier);
    expect(await host.addPrompt('私人示例', 'sentinel-shortcut'), isNull);
    expect(await host.savePromptTemplate('sentinel-template'), isTrue);
    await prefs.reload();
    expect(
      prefs.getString('agent.prompt_library'),
      contains('sentinel-shortcut'),
    );
    expect(prefs.getString('agent.prompt'), 'sentinel-template');
    expect(await runtimes.last.readApiKey(), 'sentinel-credential');
    final repo = c.read(taskRepositoryProvider);
    final task = repo.createTask(const TaskDraft(title: '公开任务'));
    for (final payload in [
      taskSyncPayload(task, tags: const []).toString(),
      snapshotRows(repo).toString(),
      BackupService(repo).exportJson(),
    ]) {
      expect(payload, contains('公开任务'));
      expect(payload, isNot(contains('sentinel-')));
    }
    await tester.pumpAndSettle();
  });

  testWidgets('已配置新会话不显示介绍或空库提示，填词不发送', (tester) async {
    final (_, _, runtimes, _) = await _fixture(tester);
    await _tap(tester, find.text('去设置'));
    await tester.enterText(_textFieldWithLabel('API Key'), 'sample');
    await _tap(tester, find.text('保存'));
    expect(find.text('可以直接创建、整理和查询任务。'), findsNothing);
    final field = find.byKey(const ValueKey('agent-composer'));
    await tester.enterText(field, '草稿  ');
    await _tap(tester, find.text('规划今天'));
    expect(
      tester.widget<TextField>(field).controller!.text,
      '草稿\n帮我规划今天最重要的三件事',
    );
    expect(runtimes.last.sent, isEmpty);
    final c = ProviderScope.containerOf(tester.element(field));
    for (final p in c.read(agentHostControllerProvider).prompts) {
      expect(
        await c.read(agentHostControllerProvider.notifier).deletePrompt(p.id),
        isTrue,
      );
    }
    await tester.pumpAndSettle();
    expect(find.text('还没有自定义提示词'), findsNothing);
    expect(find.text('清辉助手'), findsOneWidget);
  });

  testWidgets('名称与协议折叠中途反向保持标题位置与草稿，空名错误能定位', (tester) async {
    await _fixture(tester);
    await _tap(tester, find.text('去设置'));
    final header = find.byKey(const ValueKey('agent-provider-advanced'));
    final name = find.byKey(const ValueKey('agent-provider-name'));
    final y = tester.getTopLeft(find.text('名称与接口协议')).dy;
    final top = tester.getTopLeft(find.text('接口与密钥')).dy;
    await tester.tap(header);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    expect(find.text('OpenAI Completions'), findsWidgets);
    final mid = tester.getTopLeft(find.text('接口与密钥')).dy;
    expect(mid, greaterThan(top));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('接口与密钥')).dy, greaterThan(mid));
    expect(tester.getTopLeft(find.text('名称与接口协议')).dy, y);
    await tester.enterText(name, '改名');
    await tester.tap(header);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 70));
    await _tap(tester, header);
    expect(tester.widget<TextField>(name).controller!.text, '改名');
    await tester.enterText(name, '');
    await _tap(tester, header);
    await _tap(tester, find.text('保存'));
    expect(find.text('名称不能为空'), findsOneWidget);
    expect(name, findsOneWidget);
  });

  testWidgets('本次输入只属于输入时的服务器，换址后保存和刷新都不发旧密钥', (tester) async {
    final (_, prefs, runtimes, credentials) = await _fixture(tester);
    await _tap(tester, find.text('去设置'));
    final key = _textFieldWithLabel('API Key');
    final url = _textFieldWithLabel('API 地址');
    await tester.enterText(key, 'draft-a');
    await _tap(tester, find.byTooltip('显示 API Key'));
    await tester.enterText(url, 'https://opencode.ai/v2');
    expect(tester.widget<TextField>(key).controller!.text, 'draft-a');
    await tester.enterText(url, 'https://other.example.com/v2');
    await tester.pump();
    expect(tester.widget<TextField>(key).controller!.text, isEmpty);
    expect(tester.widget<TextField>(key).obscureText, isTrue);
    await _tap(tester, find.text('保存'));
    expect(find.textContaining('重新填写 API Key'), findsWidgets);
    await _tap(tester, find.byTooltip('添加模型'));
    await _refreshCatalog(tester);
    expect(runtimes.every((r) => r.requestModelsCount == 0), isTrue);
    final id = prefs.getString('agent.active_profile_id');
    expect(await credentials.read('agent.apiKey.profile.$id'), isNull);
    await _tap(tester, find.byTooltip('关闭'));
    await tester.enterText(key, 'draft-b');
    await _tap(tester, find.text('保存'));
    expect(await runtimes.last.readApiKey(), 'draft-b');
  });

  testWidgets('端点标记拒写时不写凭据、不刷新且保留重试输入', (tester) async {
    final (store, prefs, runtimes, credentials) = await _fixture(tester);
    await _tap(tester, find.text('去设置'));
    final id = prefs.getString('agent.active_profile_id');
    final marker = 'agent.apiKeyEndpoint.profile.$id';
    store.fail = 'flutter.$marker';
    await tester.enterText(_textFieldWithLabel('API Key'), 'draft');
    await _tap(tester, find.byTooltip('添加模型'));
    await _refreshCatalog(tester);
    expect(await credentials.read('agent.apiKey.profile.$id'), isNull);
    expect(runtimes.every((r) => r.requestModelsCount == 0), isTrue);
    expect(prefs.getString(marker), isNull);
    await prefs.reload();
    expect(prefs.getString(marker), isNull);
    await _refreshCatalog(tester);
    expect(await runtimes.last.readApiKey(), 'draft');
    expect(runtimes.last.requestModelsCount, 1);
    runtimes.last.onEvent(_catalog(['after-retry']));
    await tester.pumpAndSettle();
  });

  testWidgets('保存时屏蔽返回和重复写，进入提供商前保护草稿', (tester) async {
    final (store, _, _, _) = await _fixture(tester);
    await _tap(tester, find.text('去设置'));
    await tester.enterText(_textFieldWithLabel('API Key'), 'draft');
    await _tap(tester, find.byTooltip('提供商列表'));
    expect(find.text('继续编辑'), findsOneWidget);
    await _tap(tester, find.text('继续编辑'));
    expect(
      tester.widget<TextField>(_textFieldWithLabel('API Key')).controller!.text,
      'draft',
    );
    store.writes.clear();
    store.pending = Completer<void>();
    await tester.tap(find.text('保存'));
    await tester.tap(find.text('保存'));
    await tester.pump();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('模型与连接'), findsOneWidget);
    store.pending!.complete();
    await tester.pumpAndSettle();
    expect(
      store.writes.where((s) => s.contains('apiKeyEndpoint.profile.')),
      hasLength(1),
    );
    expect(find.byType(AssistantPage), findsOneWidget);
  });

  testWidgets('快捷词保存后续写失败回滚，重试不重复，删除异常保留原项', (tester) async {
    final (store, prefs, _, _) = await _fixture(tester);
    await _openSettingsAction(tester, '自定义提示词');
    final before = prefs.getString('agent.prompt_library');
    await _tap(tester, find.byTooltip('新建提示词'));
    await tester.enterText(
      find.byKey(const ValueKey('agent-prompt-label')),
      '本周计划',
    );
    await tester.enterText(
      find.byKey(const ValueKey('agent-prompt-content')),
      '规划周三',
    );
    store.fail = 'flutter.agent.prompt_library_seeded';
    await _tap(tester, find.text('保存'));
    expect(find.byKey(const ValueKey('agent-prompt-content')), findsOneWidget);
    await prefs.reload();
    expect(prefs.getString('agent.prompt_library'), before);
    await _tap(tester, find.text('保存'));
    expect(find.text('本周计划'), findsOneWidget);
    store.throws = true;
    store.fail = 'flutter.agent.prompt_library';
    await _tap(tester, find.byTooltip('提示词 本周计划 的操作'));
    await _tap(tester, find.text('删除'));
    await _tap(tester, find.widgetWithText(FilledButton, '删除'));
    expect(find.text('本周计划'), findsOneWidget);
    expect(find.textContaining('删除失败'), findsOneWidget);
    await prefs.reload();
    expect(
      AgentPromptRules.decode(
        prefs.getString('agent.prompt_library'),
      ).where((p) => p.label == '本周计划'),
      hasLength(1),
    );
  });

  testWidgets('系统指令写入失败可重试，落盘后应用失败只需重连', (tester) async {
    final (store, prefs, runtimes, _) = await _fixture(tester);
    await _openSettingsAction(tester, '系统提示词');
    final field = find.byKey(const ValueKey('agent-system-prompt'));
    await tester.enterText(field, '保持简练');
    store.fail = 'flutter.agent.prompt';
    await _tap(tester, find.text('保存'));
    expect(field, findsOneWidget);
    expect(prefs.getString('agent.prompt'), isNull);
    await prefs.reload();
    expect(prefs.getString('agent.prompt'), isNull);
    runtimes.last.rejectConfig = true;
    await _tap(tester, find.text('保存'));
    expect(find.textContaining('已保存'), findsWidgets);
    await prefs.reload();
    expect(prefs.getString('agent.prompt'), '保持简练');
    await _tap(tester, find.text('重连'));
    expect(runtimes.last.config['promptTemplate'], contains('保持简练'));
    expect(find.byType(AgentSettingsOverviewPage), findsOneWidget);
  });

  testWidgets('变量替换选区，系统上限不截断表情', (tester) async {
    await _fixture(tester);
    await _openSettingsAction(tester, '系统提示词');
    final field = find.byKey(const ValueKey('agent-system-prompt'));
    final c = tester.widget<TextField>(field).controller!;
    await tester.enterText(field, '看今天安排');
    c.selection = const TextSelection(baseOffset: 1, extentOffset: 3);
    await _tap(tester, find.text('插入变量'));
    await _tap(
      tester,
      find.byKey(const ValueKey('agent-system-variable-date')),
    );
    expect(c.text, '看 {{date}} 安排');
    expect(c.selection.baseOffset, '看 {{date}} '.length);
    final full = '字' * 1999;
    await tester.enterText(field, '$full😀');
    expect(c.text, full);
    c.selection = const TextSelection.collapsed(offset: 1999);
    await _tap(tester, find.text('插入变量'));
    await _tap(
      tester,
      find.byKey(const ValueKey('agent-system-variable-time')),
    );
    expect(c.text, full);
    expect(c.selection.baseOffset, 1999);
    expect(find.textContaining('不能超过'), findsOneWidget);
  });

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
    expect(find.text('系统提示词'), findsNothing);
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
    expect(find.text('系统提示词'), findsOneWidget);
    expect(find.text('追加在系统规则之后，不能覆盖时间、审批和工具规则。'), findsNothing);
    expect(find.text('你的指令会追加在系统规则之后。'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('你的指令会追加在系统规则之后。')).dy,
      greaterThan(
        tester
            .getBottomLeft(find.byKey(const ValueKey('agent-system-prompt')))
            .dy,
      ),
    );
    await tester.enterText(
      find.byKey(const ValueKey('agent-system-prompt')),
      '先给结论',
    );
    await tester.pump();
    expect(
      find.byKey(const ValueKey('agent-system-variable-time')),
      findsNothing,
    );
    await tester.tap(find.text('插入变量'));
    await tester.pumpAndSettle();
    expect(find.text('当前时间'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('agent-system-variable-time')));
    await tester.pumpAndSettle();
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
    expect(find.text('系统提示词'), findsOneWidget);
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
      expect(find.text('只检查服务器地址和端口是否可达，不验证 API Key 或模型。'), findsNothing);
      expect(find.text('清除已保存的 API Key'), findsNothing);
      expect(find.bySemanticsLabel('清除已保存的 API Key'), findsNothing);
      expect(find.text('测试地址'), findsOneWidget);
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
    // Five calendar days ago can be in the previous year in early January.
    final monthDay = '${older.month} 月 ${older.day} 日';
    final olderLabel = older.year == now.year
        ? monthDay
        : '${older.year} 年 $monthDay';
    expect(find.text(olderLabel), findsOneWidget);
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
    await tester.tap(find.byTooltip('提供商列表'));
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
    await tester.tap(find.byTooltip('提供商列表'));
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

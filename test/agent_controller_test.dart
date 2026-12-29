import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/app/app_preferences.dart';
import 'package:qinghui_tasks/application/agent_controller.dart';
import 'package:qinghui_tasks/application/agent_runtime_transport.dart';
import 'package:qinghui_tasks/application/task_controller.dart';
import 'package:qinghui_tasks/application/matrix_controller.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/domain/models/agent.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';
import 'package:qinghui_tasks/platform/agent_credentials.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeTransport implements AgentRuntimeTransport {
  late AgentToolInvoker invokeTool;
  late AgentEventCallback onEvent;
  late Future<String?> Function() readApiKey;
  Map<String, dynamic> config = const {};
  final sent = <(String, String)>[];
  final approvals = <(String, bool)>[];
  final opened = <String>[];
  bool disposed = false;
  int clearBrowserDataCount = 0;
  int newConversationCount = 0;
  int requestModelsCount = 0;
  bool failNextSend = false;

  @override
  Future<void> configure(Map<String, dynamic> config) async {
    this.config = Map<String, dynamic>.from(config);
  }

  @override
  Future<void> sendPrompt(String text, String requestId) async {
    if (failNextSend) {
      failNextSend = false;
      throw Exception('offline');
    }
    sent.add((text, requestId));
  }

  @override
  Future<void> approve(String operationId, bool allow) async {
    approvals.add((operationId, allow));
  }

  @override
  Future<void> openConversation(String id) async {
    opened.add(id);
  }

  @override
  Future<void> clearBrowserData() async {
    clearBrowserDataCount++;
  }

  @override
  Future<void> deleteConversation(String id) async {}

  @override
  void dispose() {
    disposed = true;
  }

  @override
  Future<void> newConversation() async {
    newConversationCount++;
  }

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

class _ThrowingCredentialStore implements AgentCredentialStore {
  @override
  Future<String?> read(String key) async {
    throw Exception('vault locked');
  }

  @override
  Future<void> write(String key, String value) async {
    throw Exception('vault locked');
  }

  @override
  Future<void> delete(String key) async {
    throw Exception('vault locked');
  }
}

class _FlakyCredentialStore implements AgentCredentialStore {
  final Map<String, String> values = {};
  bool failReads = false;
  bool failWrites = false;

  @override
  Future<String?> read(String key) async {
    if (failReads) throw Exception('vault busy');
    return values[key];
  }

  @override
  Future<void> write(String key, String value) async {
    if (failWrites) throw Exception('vault busy');
    values[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    if (failWrites) throw Exception('vault busy');
    values.remove(key);
  }
}

class _ObservingCredentialStore implements AgentCredentialStore {
  _ObservingCredentialStore(this.preferences);

  final SharedPreferences preferences;
  final Map<String, String> values = {};
  String profileId = '';
  String? endpointAtLastWrite;
  int rejectedWrites = 0;

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async {
    endpointAtLastWrite = profileId.isEmpty
        ? null
        : preferences.getString('agent.apiKeyEndpoint.profile.$profileId');
    if (rejectedWrites > 0) {
      rejectedWrites--;
      throw Exception('vault busy');
    }
    values[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    values.remove(key);
  }
}

ProviderContainer _testContainer({
  required SharedPreferences preferences,
  required QhDatabase database,
  required AgentCredentialStore credentials,
  required List<_FakeTransport> transports,
}) {
  final container = ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(preferences),
      qhDatabaseProvider.overrideWithValue(database),
      agentCredentialStoreProvider.overrideWithValue(credentials),
      agentRuntimeFactoryProvider.overrideWithValue(({
        required invokeTool,
        required onEvent,
        required readApiKey,
      }) {
        final transport = _FakeTransport()
          ..invokeTool = invokeTool
          ..onEvent = onEvent
          ..readApiKey = readApiKey;
        transports.add(transport);
        return transport;
      }),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

void main() {
  test('矩阵建议结束后可直接审批卡片，拒绝后不能重用，模型同时申请不重复写', () async {
    SharedPreferences.setMockInitialValues({});
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final transports = <_FakeTransport>[];
    final container = _testContainer(
      preferences: await SharedPreferences.getInstance(),
      database: database,
      credentials: MemoryAgentCredentialStore(),
      transports: transports,
    );
    final provider = agentHostControllerProvider;
    final controller = container.read(provider.notifier);
    await controller.saveSettings(
      provider: 'custom',
      api: 'openai-completions',
      baseUrl: 'https://models.example.com/v1',
      model: 'test-model',
      thinkingLevel: 'medium',
      promptTemplate: '',
      apiKey: 'fixture',
    );
    await controller.ensureStarted();
    final t = transports.single;
    t.onEvent({'type': 'agentReady', 'conversationId': 'mx'});
    final r = container.read(taskRepositoryProvider);
    Map<String, dynamic> preview(String id) => Map<String, dynamic>.from(
      t.invokeTool('matrix_rules_preview', {
        'intent': 'activate',
        'expectedRevision': 0,
        'profileId': 'builtin:deadline@1',
      }, 'mx:$id'),
    );
    final notices = <MatrixSaveNotice>[];
    container.listen(matrixSaveProvider, (_, notice) {
      if (notice != null) notices.add(notice);
    });
    final one = preview('a');
    final ref = one['cardRef'] as String;
    controller.requestMatrixApproval(ref);
    final first = container.read(provider).approval!;
    expect(first.summary, contains('截止优先'));
    await controller.approve(first.operationId, false);
    expect(controller.matrixProposal(ref), isNull);
    expect(r.matrix.read().exists, isFalse);
    final next = preview('b');
    controller.requestMatrixApproval(next['cardRef']);
    final approval = container.read(provider).approval!;
    t.onEvent({
      'type': 'agentApproval',
      'operationId': 'mx:call3',
      'name': 'matrix_rules_update',
      'arguments': {'previewRef': next['previewRef'], 'expectedRevision': 0},
    });
    expect(t.approvals, contains(('mx:call3', false)));
    expect(
      container.read(provider).approval?.operationId,
      approval.operationId,
    );
    await controller.approve(approval.operationId, true);
    await controller.approve(approval.operationId, true);
    expect(r.matrix.read().revision, 1);
    expect(r.matrix.read().rules.activeId, 'builtin:deadline@1');
    expect(database.raw.select('SELECT * FROM agent_operations'), hasLength(1));
    expect(controller.matrixProposal(next['cardRef']), isNull);
    expect(notices.single.message, contains('截止优先'));
    r.matrix.undo(notices.single.revision);
    expect(r.matrix.read().exists, isFalse);
    final request = t.invokeTool('matrix_rules_preview', {
      'expectedRevision': 2,
      'intent': 'activate',
      'profileId': 'builtin:priority@1',
    }, 'mx:preview2');
    final args = {'previewRef': request['previewRef'], 'expectedRevision': 2};
    t.onEvent({
      'type': 'agentApproval',
      'operationId': 'mx:apply2',
      'name': 'matrix_rules_update',
      'arguments': args,
    });
    await controller.approve('mx:apply2', true);
    expect(t.approvals, contains(('mx:apply2', true)));
    t.invokeTool('matrix_rules_update', args, 'mx:apply2');
    t.invokeTool('matrix_rules_update', args, 'mx:retry2');
    expect(notices, hasLength(2));
    expect(notices.last.message, contains('优先级模式'));
    expect(notices.last.space, r.matrix.space);
    r.matrix.undo(notices.last.revision);
    expect(r.matrix.read().rules.activeId, 'builtin:classic@1');
  });
  test(
    'R11 desktop history is local and a late runtime B must never receive text shown for A',
    () async {
      SharedPreferences.setMockInitialValues({
        'agent.provider': 'custom',
        'agent.api': 'openai-completions',
        'agent.base_url': 'https://models.example.com/v1',
        'agent.model': 'test-model',
      });
      final prefs = await SharedPreferences.getInstance();
      final db = QhDatabase.inMemory();
      addTearDown(db.close);
      final repo = TaskRepository(db);
      Map<String, dynamic> snapshot(String id) => {
        'type': 'agentSnapshot',
        'conversationId': id,
        'status': 'idle',
        'messages': [
          {'id': 'm$id', 'role': 'user', 'text': '历史$id'},
        ],
      };
      for (final id in ['B', 'A']) {
        repo.saveAgentConversation(
          id: id,
          workspaceKey: 'local',
          title: '会话$id',
          snapshotJson: jsonEncode(snapshot(id)),
          updatedAt: id == 'A' ? 200 : 100,
        );
      }
      final creds = MemoryAgentCredentialStore();
      await creds.write('agent.apiKey.custom', 'test-key');
      final all = <_FakeTransport>[];
      final container = _testContainer(
        preferences: prefs,
        database: db,
        credentials: creds,
        transports: all,
      );
      final host = container.read(agentHostControllerProvider.notifier);
      await host.browseLocalHistory();
      expect(host.openLocalSnapshot('B'), isTrue);
      expect(host.openLocalSnapshot('A'), isTrue);
      expect(all, isEmpty);
      expect(repo.listAgentConversations('local').map((c) => c.updatedAt), [
        200,
        100,
      ]);
      await host.saveSettings(
        provider: 'custom',
        api: 'openai-completions',
        baseUrl: 'https://models.example.com/v1',
        model: 'test-model',
        thinkingLevel: 'medium',
        promptTemplate: '',
        apiKey: 'test-key',
      );
      expect(
        container.read(agentHostControllerProvider).settings.hasApiKey,
        isTrue,
      );
      final sending = host.sendFromDesktop('只发到 A', 'A', () => true);
      await Future<void>.delayed(Duration.zero);
      final transport = all.single;
      transport.onEvent(snapshot('B'));
      transport.onEvent({'type': 'agentReady', 'conversationId': 'B'});
      await Future<void>.delayed(Duration.zero);
      expect(transport.sent, isEmpty);
      expect(container.read(agentHostControllerProvider).conversationId, 'A');
      expect(transport.opened, ['A']);
      transport.onEvent(snapshot('A'));
      transport.onEvent({'type': 'agentReady', 'conversationId': 'A'});
      await sending;
      expect(transport.sent.map((p) => p.$1), [
        '只发到 A',
      ], reason: container.read(agentHostControllerProvider).error);
      expect(container.read(agentHostControllerProvider).conversationId, 'A');
    },
  );
  test(
    'configures runtime without leaking the key and restores session',
    () async {
      SharedPreferences.setMockInitialValues({});
      final preferences = await SharedPreferences.getInstance();
      final database = QhDatabase.inMemory();
      addTearDown(database.close);
      final credentials = MemoryAgentCredentialStore();
      final transports = <_FakeTransport>[];
      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(preferences),
          qhDatabaseProvider.overrideWithValue(database),
          agentCredentialStoreProvider.overrideWithValue(credentials),
          agentRuntimeFactoryProvider.overrideWithValue(({
            required invokeTool,
            required onEvent,
            required readApiKey,
          }) {
            final transport = _FakeTransport()
              ..invokeTool = invokeTool
              ..onEvent = onEvent
              ..readApiKey = readApiKey;
            transports.add(transport);
            return transport;
          }),
        ],
      );
      addTearDown(container.dispose);
      final provider = agentHostControllerProvider;
      final controller = container.read(provider.notifier);

      await controller.saveSettings(
        provider: 'custom',
        api: 'openai-completions',
        baseUrl: 'https://models.example.com/v1',
        model: 'test-model',
        thinkingLevel: 'high',
        promptTemplate: '保持简洁',
        apiKey: 'super-secret-key',
      );
      expect(container.read(provider).settings.hasApiKey, isTrue);
      expect(await credentials.read('agent.apiKey.custom'), 'super-secret-key');

      await controller.ensureStarted();
      final transport = transports.single;
      expect(transport.config['model'], 'test-model');
      expect(transport.config['apiKey'], '__QH_HOST_MANAGED__');
      expect(transport.config.toString(), isNot(contains('super-secret-key')));
      expect(await transport.readApiKey(), 'super-secret-key');

      await controller.send('列出今天的任务');
      expect(container.read(provider).awaiting, isTrue);
      expect(transport.sent.single.$1, '列出今天的任务');
      expect(transport.sent.single.$2, startsWith('req-'));

      transport.onEvent({
        'type': 'agentSnapshot',
        'conversationId': 'conversation-1',
        'status': 'idle',
        'messages': [
          {'id': 'u1', 'role': 'user', 'text': '列出今天的任务'},
          {'id': 'a1', 'role': 'assistant', 'text': '今天有两项待办。'},
        ],
      });
      expect(container.read(provider).awaiting, isFalse);
      expect(container.read(provider).messages, hasLength(2));
      expect(container.read(provider).conversations.single.title, '列出今天的任务');

      transport.onEvent({
        'type': 'agentApproval',
        'operationId': 'op-1',
        'name': 'task_create',
        'label': '创建任务',
        'title': '创建任务',
        'summary': '明天交周报',
        'fields': [
          {'label': '清单', 'value': '工作'},
        ],
      });
      expect(container.read(provider).approval?.operationId, 'op-1');
      await controller.approve('op-1', true);
      expect(transport.approvals.single, ('op-1', true));
      expect(container.read(provider).approval, isNull);

      transport.onEvent({
        'type': 'agentApproval',
        'operationId': 'op-timeout',
        'name': 'task_delete',
        'label': '删除任务',
        'title': '删除任务',
      });
      transport.onEvent({
        'type': 'agentApprovalResolved',
        'operationId': 'op-timeout',
        'approved': false,
        'reason': 'timeout',
      });
      await controller.approve('op-timeout', true);
      expect(transport.approvals, hasLength(1));

      final reopened = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(preferences),
          qhDatabaseProvider.overrideWithValue(database),
          agentCredentialStoreProvider.overrideWithValue(credentials),
        ],
      );
      addTearDown(reopened.dispose);
      expect(
        reopened.read(agentHostControllerProvider).conversations.single.title,
        '列出今天的任务',
      );
    },
  );

  test(
    'runtime approval changes reconfigure and workspace reset replace transport',
    () async {
      SharedPreferences.setMockInitialValues({});
      final preferences = await SharedPreferences.getInstance();
      final database = QhDatabase.inMemory();
      addTearDown(database.close);
      final credentials = MemoryAgentCredentialStore();
      final transports = <_FakeTransport>[];
      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(preferences),
          qhDatabaseProvider.overrideWithValue(database),
          agentCredentialStoreProvider.overrideWithValue(credentials),
          agentRuntimeFactoryProvider.overrideWithValue(({
            required invokeTool,
            required onEvent,
            required readApiKey,
          }) {
            final transport = _FakeTransport()
              ..invokeTool = invokeTool
              ..onEvent = onEvent
              ..readApiKey = readApiKey;
            transports.add(transport);
            return transport;
          }),
        ],
      );
      addTearDown(container.dispose);
      final controller = container.read(agentHostControllerProvider.notifier);
      await controller.saveSettings(
        provider: 'custom',
        api: 'openai-completions',
        baseUrl: 'https://models.example.com/v1',
        model: 'model-a',
        thinkingLevel: 'medium',
        promptTemplate: '',
        apiKey: 'secret-a',
      );
      await controller.ensureStarted();
      await controller.saveThinking('high');
      expect(transports.first.config['thinkingLevel'], 'high');
      await controller.saveEnabledTools({'current_time'});
      expect(transports.first.config['enabledTools'], ['current_time']);

      final repository = container.read(taskRepositoryProvider);
      repository.configureSync(
        serverUrl: 'https://tasks.example.com',
        workspaceId: 'workspace-a',
      );
      await controller.resetForWorkspace();
      expect(transports.first.disposed, isTrue);
      expect(transports, hasLength(2));
      expect(transports.last.config['model'], 'model-a');
      expect(
        container.read(agentHostControllerProvider).settings.enabledTools,
        isNot(contains('task_create')),
      );
    },
  );

  test(
    'binds provider keys to each transport and isolates workspace storage',
    () async {
      SharedPreferences.setMockInitialValues({});
      final preferences = await SharedPreferences.getInstance();
      final database = QhDatabase.inMemory();
      addTearDown(database.close);
      final credentials = MemoryAgentCredentialStore();
      final transports = <_FakeTransport>[];
      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(preferences),
          qhDatabaseProvider.overrideWithValue(database),
          agentCredentialStoreProvider.overrideWithValue(credentials),
          agentRuntimeFactoryProvider.overrideWithValue(({
            required invokeTool,
            required onEvent,
            required readApiKey,
          }) {
            final transport = _FakeTransport()
              ..invokeTool = invokeTool
              ..onEvent = onEvent
              ..readApiKey = readApiKey;
            transports.add(transport);
            return transport;
          }),
        ],
      );
      addTearDown(container.dispose);
      final controller = container.read(agentHostControllerProvider.notifier);
      await controller.saveSettings(
        provider: 'custom',
        api: 'openai-completions',
        baseUrl: 'https://models.example.com/v1',
        model: 'model-a',
        thinkingLevel: 'medium',
        promptTemplate: '',
        apiKey: 'secret-a',
      );
      await controller.ensureStarted();
      final first = transports.single;
      expect(await first.readApiKey(), 'secret-a');

      await controller.saveSettings(
        provider: 'deepseek',
        api: 'openai-completions',
        baseUrl: 'https://api.deepseek.com',
        model: 'deepseek-chat',
        thinkingLevel: 'medium',
        promptTemplate: '',
        apiKey: 'secret-b',
      );
      expect(transports, hasLength(2));
      expect(first.disposed, isTrue);
      expect(first.clearBrowserDataCount, 0);
      expect(transports.last.clearBrowserDataCount, 0);
      expect(await first.readApiKey(), 'secret-a');
      expect(await transports.last.readApiKey(), 'secret-b');
      expect(transports.last.config.toString(), isNot(contains('secret-b')));

      final repository = container.read(taskRepositoryProvider);
      repository.configureSync(
        serverUrl: 'https://tasks.example.com',
        workspaceId: 'workspace-a',
      );
      await controller.resetForWorkspace();
      expect(transports, hasLength(3));
      expect(transports[1].disposed, isTrue);
      expect(transports[1].clearBrowserDataCount, 1);
      expect(
        transports.last.config['databaseName'],
        isNot(transports[1].config['databaseName']),
      );
    },
  );

  test('turns credential storage failures into visible errors', () async {
    SharedPreferences.setMockInitialValues({
      'agent.provider': 'custom',
      'agent.api': 'openai-completions',
      'agent.base_url': 'https://models.example.com/v1',
      'agent.model': 'test-model',
    });
    final preferences = await SharedPreferences.getInstance();
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(preferences),
        qhDatabaseProvider.overrideWithValue(database),
        agentCredentialStoreProvider.overrideWithValue(
          _ThrowingCredentialStore(),
        ),
      ],
    );
    addTearDown(container.dispose);
    final controller = container.read(agentHostControllerProvider.notifier);
    await Future<void>.delayed(Duration.zero);

    expect(container.read(agentHostControllerProvider).error, '无法读取安全凭据，请重试');
    final saved = await controller.saveSettings(
      provider: 'custom',
      api: 'openai-completions',
      baseUrl: 'https://models.example.com/v1',
      model: 'test-model',
      thinkingLevel: 'medium',
      promptTemplate: '',
      apiKey: 'secret',
    );
    expect(saved, isFalse);
    expect(container.read(agentHostControllerProvider).error, '无法写入安全凭据，请重试');
    expect(await controller.clearApiKey(), isFalse);
    expect(container.read(agentHostControllerProvider).error, '无法清除安全凭据，请重试');
  });

  test('restores archived snapshots when runtime storage is cleared', () async {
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
    repository.saveAgentConversation(
      id: '3',
      workspaceKey: 'local',
      title: '另一会话',
      snapshotJson: jsonEncode({
        'type': 'agentSnapshot',
        'conversationId': '3',
        'status': 'idle',
        'messages': [
          {'id': 'u3', 'role': 'user', 'text': '另一个会话'},
        ],
      }),
      updatedAt: 50,
    );
    final credentials = MemoryAgentCredentialStore();
    await credentials.write('agent.apiKey.custom', 'secret');
    final transports = <_FakeTransport>[];
    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(preferences),
        qhDatabaseProvider.overrideWithValue(database),
        agentCredentialStoreProvider.overrideWithValue(credentials),
        agentRuntimeFactoryProvider.overrideWithValue(({
          required invokeTool,
          required onEvent,
          required readApiKey,
        }) {
          final transport = _FakeTransport()
            ..invokeTool = invokeTool
            ..onEvent = onEvent
            ..readApiKey = readApiKey;
          transports.add(transport);
          return transport;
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
    final transport = transports.single;
    final provider = agentHostControllerProvider;

    expect(container.read(provider).showingArchivedSnapshot, isTrue);
    expect(container.read(provider).conversationId, '1');
    expect(container.read(provider).messages.map((message) => message.text), [
      '旧会话',
      '旧回复',
    ]);
    expect(container.read(provider).contextResetNotice, isFalse);
    expect(container.read(provider).archivedPrefix, isEmpty);

    transport.onEvent({
      'type': 'agentSnapshot',
      'conversationId': '1',
      'status': 'idle',
      'messages': const [],
    });
    expect(transport.newConversationCount, 1);
    expect(container.read(provider).showingArchivedSnapshot, isTrue);
    await controller.send('恢复中发送');
    expect(transport.sent, isEmpty);
    expect(container.read(provider).showingArchivedSnapshot, isTrue);
    expect(container.read(provider).error, '正在恢复助手会话，请稍候再发送');

    transport.onEvent({'type': 'agentReady', 'conversationId': '2'});
    transport.onEvent({
      'type': 'agentSnapshot',
      'conversationId': '2',
      'status': 'idle',
      'messages': const [],
    });
    expect(container.read(provider).showingArchivedSnapshot, isTrue);

    await controller.send('继续旧话题');
    expect(container.read(provider).showingArchivedSnapshot, isFalse);
    expect(container.read(provider).conversationId, '2');
    expect(transport.sent.single.$1, '继续旧话题');
    expect(container.read(provider).contextResetNotice, isTrue);
    expect(
      container.read(provider).archivedPrefix.map((message) => message.text),
      ['旧会话', '旧回复'],
    );
    expect(container.read(provider).messages.single.text, '继续旧话题');

    transport.onEvent({
      'type': 'agentSnapshot',
      'conversationId': '2',
      'status': 'streaming',
      'streamingText': '一半',
      'messages': [
        {'id': 'u2', 'role': 'user', 'text': '继续旧话题'},
      ],
    });
    expect(container.read(provider).awaiting, isTrue);
    expect(container.read(provider).streamingText, '一半');
    await controller.send('不应并发发送');
    expect(transport.sent, hasLength(1));

    transport.onEvent({
      'type': 'agentSnapshot',
      'conversationId': '2',
      'status': 'idle',
      'messages': [
        {'id': 'u2', 'role': 'user', 'text': '继续旧话题'},
        {'id': 'a2', 'role': 'assistant', 'text': '新的回复'},
      ],
    });
    expect(container.read(provider).awaiting, isFalse);
    expect(container.read(provider).messages, hasLength(2));
    expect(container.read(provider).contextResetNotice, isTrue);
    expect(container.read(provider).archivedPrefix, hasLength(2));
    expect(
      repository
          .findAgentConversation('1', workspaceKey: 'local')!
          .snapshotJson,
      contains('旧回复'),
    );

    await controller.openConversation('3');
    transport.onEvent({
      'type': 'agentError',
      'code': 'CONVERSATION_NOT_FOUND',
      'message': '会话不存在',
    });
    expect(container.read(provider).conversationId, '3');
    expect(container.read(provider).showingArchivedSnapshot, isTrue);
    expect(container.read(provider).error, '');
    expect(container.read(provider).messages.single.text, '另一个会话');
    expect(container.read(provider).contextResetNotice, isFalse);
    expect(container.read(provider).archivedPrefix, isEmpty);
    expect(transport.newConversationCount, 2);

    transport.onEvent({'type': 'agentReady', 'conversationId': '4'});
    transport.onEvent({
      'type': 'agentSnapshot',
      'conversationId': '4',
      'status': 'idle',
      'messages': const [],
    });
    await controller.send('缺失会话后继续');
    expect(container.read(provider).conversationId, '4');
    expect(container.read(provider).contextResetNotice, isTrue);
    expect(container.read(provider).archivedPrefix.single.text, '另一个会话');
    expect(container.read(provider).messages.single.text, '缺失会话后继续');
    expect(
      repository
          .findAgentConversation('3', workspaceKey: 'local')!
          .snapshotJson,
      contains('另一个会话'),
    );
  });

  test(
    'failed prompt from an archived snapshot keeps the old transcript',
    () async {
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
      final credentials = MemoryAgentCredentialStore();
      final transports = <_FakeTransport>[];
      final container = _testContainer(
        preferences: preferences,
        database: database,
        credentials: credentials,
        transports: transports,
      );
      final provider = agentHostControllerProvider;
      final controller = container.read(provider.notifier);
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
      final transport = transports.single;
      transport.onEvent({
        'type': 'agentSnapshot',
        'conversationId': '1',
        'status': 'idle',
        'messages': const [],
      });
      transport.onEvent({'type': 'agentReady', 'conversationId': '2'});
      transport.onEvent({
        'type': 'agentSnapshot',
        'conversationId': '2',
        'status': 'idle',
        'messages': const [],
      });
      transport.failNextSend = true;

      await controller.send('发送失败的内容');

      final state = container.read(provider);
      expect(state.showingArchivedSnapshot, isTrue);
      expect(state.conversationId, '1');
      expect(state.messages.map((message) => message.text), ['旧会话', '旧回复']);
      expect(state.archivedPrefix, isEmpty);
      expect(state.contextResetNotice, isFalse);
      expect(state.restorableDraft, '发送失败的内容');
      expect(state.error, '助手连接中断，请重新连接后发送');
      expect(transport.sent, isEmpty);
      expect(
        repository
            .findAgentConversation('1', workspaceKey: 'local')!
            .snapshotJson,
        contains('旧回复'),
      );
    },
  );

  test('restoring the archived context sends without a reset notice', () async {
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
    final transports = <_FakeTransport>[];
    final container = _testContainer(
      preferences: preferences,
      database: database,
      credentials: MemoryAgentCredentialStore(),
      transports: transports,
    );
    final provider = agentHostControllerProvider;
    final controller = container.read(provider.notifier);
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
    final transport = transports.single;
    transport.onEvent({
      'type': 'agentSnapshot',
      'conversationId': '1',
      'status': 'idle',
      'messages': [
        {'id': 'u1', 'role': 'user', 'text': '旧会话'},
        {'id': 'a1', 'role': 'assistant', 'text': '旧回复'},
      ],
    });

    expect(container.read(provider).showingArchivedSnapshot, isFalse);
    expect(container.read(provider).contextResetNotice, isFalse);
    expect(container.read(provider).archivedPrefix, isEmpty);

    await controller.send('继续原上下文');
    expect(transport.sent.single.$1, '继续原上下文');
    expect(container.read(provider).contextResetNotice, isFalse);
    expect(container.read(provider).archivedPrefix, isEmpty);
  });

  test('routes model refresh failures away from chat state', () async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final credentials = MemoryAgentCredentialStore();
    final transports = <_FakeTransport>[];
    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(preferences),
        qhDatabaseProvider.overrideWithValue(database),
        agentCredentialStoreProvider.overrideWithValue(credentials),
        agentRuntimeFactoryProvider.overrideWithValue(({
          required invokeTool,
          required onEvent,
          required readApiKey,
        }) {
          final transport = _FakeTransport()
            ..invokeTool = invokeTool
            ..onEvent = onEvent
            ..readApiKey = readApiKey;
          transports.add(transport);
          return transport;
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
    await controller.requestModels();
    expect(transports.single.requestModelsCount, 1);
    expect(container.read(agentHostControllerProvider).modelsLoading, isTrue);
    transports.single.onEvent({
      'type': 'agentError',
      'code': 'MODELS_FAILED',
      'message': 'API Key 无效',
    });
    expect(container.read(agentHostControllerProvider).modelsLoading, isFalse);
    expect(
      container.read(agentHostControllerProvider).modelsError,
      'API Key 无效',
    );
    expect(container.read(agentHostControllerProvider).error, '');

    await controller.requestModels();
    transports.single.onEvent({
      'type': 'agentModels',
      'v': 1,
      'providers': const [],
      'customModels': const [],
    });
    expect(container.read(agentHostControllerProvider).modelsLoading, isFalse);
    expect(container.read(agentHostControllerProvider).modelsError, '');
    expect(
      container.read(agentHostControllerProvider).models['providers'],
      isEmpty,
    );
  });

  test('scopes operation ledger replays by workspace', () async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final transports = <_FakeTransport>[];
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
          final transport = _FakeTransport()
            ..invokeTool = invokeTool
            ..onEvent = onEvent
            ..readApiKey = readApiKey;
          transports.add(transport);
          return transport;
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
    final repository = container.read(taskRepositoryProvider);
    final first = transports.single.invokeTool('task_create', const {
      'title': '同名任务',
    }, '1:call-1');
    final replay = transports.single.invokeTool('task_create', const {
      'title': '同名任务',
    }, '1:call-1');
    expect((replay['task'] as Map)['id'], (first['task'] as Map)['id']);
    expect(repository.listActive(), hasLength(1));

    repository.configureSync(
      serverUrl: 'https://tasks.example.com',
      workspaceId: 'workspace-a',
    );
    await controller.resetForWorkspace();
    final second = transports.last.invokeTool('task_create', const {
      'title': '同名任务',
    }, '1:call-1');
    expect((second['task'] as Map)['id'], isNot((first['task'] as Map)['id']));
    expect(repository.listActive(), hasLength(2));
  });

  test(
    'suppresses late snapshots for a deleted current conversation',
    () async {
      SharedPreferences.setMockInitialValues({});
      final preferences = await SharedPreferences.getInstance();
      final database = QhDatabase.inMemory();
      addTearDown(database.close);
      final repository = TaskRepository(database);
      final transports = <_FakeTransport>[];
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
            final transport = _FakeTransport()
              ..invokeTool = invokeTool
              ..onEvent = onEvent
              ..readApiKey = readApiKey;
            transports.add(transport);
            return transport;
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
      final transport = transports.single;
      transport.onEvent({
        'type': 'agentSnapshot',
        'conversationId': '7',
        'status': 'idle',
        'messages': [
          {'id': 'u', 'role': 'user', 'text': '待删除会话'},
        ],
      });
      expect(repository.listAgentConversations('local'), hasLength(1));
      await controller.deleteConversation('7');
      expect(
        repository
            .findAgentConversation(
              '7',
              workspaceKey: 'local',
              includeDeleted: true,
            )!
            .deleted,
        isTrue,
      );
      transport.onEvent({
        'type': 'agentSnapshot',
        'conversationId': '7',
        'status': 'idle',
        'messages': [
          {'id': 'u', 'role': 'user', 'text': '迟到的旧快照'},
        ],
      });
      expect(repository.listAgentConversations('local'), isEmpty);
      transport.onEvent({
        'type': 'agentSnapshot',
        'conversationId': '8',
        'status': 'idle',
        'messages': [
          {'id': 'u2', 'role': 'user', 'text': '新会话'},
        ],
      });
      expect(repository.listAgentConversations('local').single.id, '8');
    },
  );

  test('ignores stale run terminal events after stop and resend', () async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final transports = <_FakeTransport>[];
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
          final transport = _FakeTransport()
            ..invokeTool = invokeTool
            ..onEvent = onEvent
            ..readApiKey = readApiKey;
          transports.add(transport);
          return transport;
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
    final transport = transports.single;
    await controller.send('第一轮');
    final firstId = transport.sent.single.$2;
    await controller.stop();
    await controller.send('第二轮');
    final secondId = transport.sent.last.$2;
    expect(secondId, isNot(firstId));
    expect(container.read(agentHostControllerProvider).awaiting, isTrue);

    transport.onEvent({
      'type': 'agentRun',
      'phase': 'stopped',
      'requestId': firstId,
      'conversationId': '',
    });
    expect(container.read(agentHostControllerProvider).awaiting, isTrue);
    expect(container.read(agentHostControllerProvider).status, 'submitted');
    transport.onEvent({
      'type': 'agentRun',
      'phase': 'submitted',
      'requestId': secondId,
      'conversationId': '',
    });
    transport.onEvent({
      'type': 'agentRun',
      'phase': 'settled',
      'requestId': secondId,
      'conversationId': '',
    });
    expect(container.read(agentHostControllerProvider).awaiting, isFalse);
    expect(container.read(agentHostControllerProvider).status, 'idle');
  });

  test('requires a new key when the provider endpoint host changes', () async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final credentials = MemoryAgentCredentialStore();
    final transports = <_FakeTransport>[];
    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(preferences),
        qhDatabaseProvider.overrideWithValue(database),
        agentCredentialStoreProvider.overrideWithValue(credentials),
        agentRuntimeFactoryProvider.overrideWithValue(({
          required invokeTool,
          required onEvent,
          required readApiKey,
        }) {
          final transport = _FakeTransport()
            ..invokeTool = invokeTool
            ..onEvent = onEvent
            ..readApiKey = readApiKey;
          transports.add(transport);
          return transport;
        }),
      ],
    );
    addTearDown(container.dispose);
    final controller = container.read(agentHostControllerProvider.notifier);
    expect(
      await controller.saveSettings(
        provider: 'custom',
        api: 'openai-completions',
        baseUrl: 'https://one.example.com/v1',
        model: 'test-model',
        thinkingLevel: 'medium',
        promptTemplate: '',
        apiKey: 'secret-one',
      ),
      isTrue,
    );
    await controller.ensureStarted();
    expect(
      await controller.saveSettings(
        provider: 'custom',
        api: 'openai-completions',
        baseUrl: 'https://two.example.com/v1',
        model: 'test-model',
        thinkingLevel: 'medium',
        promptTemplate: '',
      ),
      isFalse,
    );
    expect(
      container.read(agentHostControllerProvider).error,
      '模型 API 地址已变更，请重新填写 API Key',
    );
    expect(
      container.read(agentHostControllerProvider).settings.baseUrl,
      'https://one.example.com/v1',
    );
    expect(
      await controller.saveSettings(
        provider: 'custom',
        api: 'openai-completions',
        baseUrl: 'https://two.example.com/v1',
        model: 'test-model',
        thinkingLevel: 'medium',
        promptTemplate: '',
        apiKey: 'secret-two',
      ),
      isTrue,
    );
    expect(await credentials.read('agent.apiKey.custom'), 'secret-two');
  });

  test('keeps a failed prompt available for manual restore', () async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final transports = <_FakeTransport>[];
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
          final transport = _FakeTransport()
            ..invokeTool = invokeTool
            ..onEvent = onEvent
            ..readApiKey = readApiKey;
          transports.add(transport);
          return transport;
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
    await controller.send('一段失败后要取回的输入');
    transports.single.onEvent({
      'type': 'agentError',
      'code': 'RUN_FAILED',
      'message': '网络不可用，请检查连接后重试',
    });
    expect(
      container.read(agentHostControllerProvider).restorableDraft,
      '一段失败后要取回的输入',
    );
    controller.clearRestorableDraft();
    expect(
      container.read(agentHostControllerProvider).restorableDraft,
      isEmpty,
    );
  });

  test('migrates legacy single-provider config and bound key safely', () async {
    SharedPreferences.setMockInitialValues({
      'agent.provider': 'opencode-go',
      'agent.provider_name': '旧 Go',
      'agent.api': 'openai-completions',
      'agent.base_url': 'https://opencode.ai/inference/go/openai/v1',
      'agent.model': 'legacy-model',
      'agent.thinking': 'high',
      'agent.prompt': '先给结论',
      'agent.enabled_tools': ['current_time'],
      'agent.custom_models': jsonEncode([
        {
          'provider': 'opencode-go',
          'api': 'openai-completions',
          'id': 'legacy-model',
          'name': 'Legacy Model',
        },
        {
          'provider': 'opencode-go',
          'api': 'openai-completions',
          'id': 'second-model',
          'name': 'Second',
        },
      ]),
    });
    final preferences = await SharedPreferences.getInstance();
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final credentials = MemoryAgentCredentialStore();
    await credentials.write('agent.apiKey.opencode-go', 'legacy-key');
    final transports = <_FakeTransport>[];
    final container = _testContainer(
      preferences: preferences,
      database: database,
      credentials: credentials,
      transports: transports,
    );
    final provider = agentHostControllerProvider;
    final controller = container.read(provider.notifier);
    await controller.ensureStarted();

    final state = container.read(provider);
    expect(state.providerProfiles, hasLength(1));
    final profile = state.providerProfiles.single;
    expect(profile.preset, 'opencode-go');
    expect(profile.name, '旧 Go');
    expect(profile.api, 'openai-completions');
    expect(profile.baseUrl, 'https://opencode.ai/inference/go/openai/v1');
    expect(profile.selectedModel, 'legacy-model');
    expect(profile.models.map((model) => model.id), [
      'legacy-model',
      'second-model',
    ]);
    expect(profile.enabled, isTrue);
    expect(state.activeProfileId, profile.id);
    expect(state.settings.providerName, '旧 Go');
    expect(state.settings.model, 'legacy-model');
    expect(state.settings.thinkingLevel, 'high');
    expect(state.settings.promptTemplate, '先给结论');
    expect(state.settings.enabledTools, {'current_time'});
    expect(state.settings.hasApiKey, isTrue);
    expect(state.keyProfileIds, {profile.id});
    expect(state.keyProviders, {'opencode-go'});
    expect(await transports.single.readApiKey(), 'legacy-key');
    expect(
      await credentials.read('agent.apiKey.profile.${profile.id}'),
      'legacy-key',
    );
    expect(
      preferences.getString('agent.apiKeyEndpoint.profile.${profile.id}'),
      'https://opencode.ai',
    );

    final reopenedTransports = <_FakeTransport>[];
    final reopened = _testContainer(
      preferences: preferences,
      database: database,
      credentials: credentials,
      transports: reopenedTransports,
    );
    await reopened.read(provider.notifier).ensureStarted();
    final restored = reopened.read(provider);
    expect(restored.providerProfiles.single.id, profile.id);
    expect(restored.activeProfileId, profile.id);
    expect(restored.settings.hasApiKey, isTrue);
    expect(await reopenedTransports.single.readApiKey(), 'legacy-key');
  });

  test('does not bind an unmarked legacy key to a custom endpoint', () async {
    SharedPreferences.setMockInitialValues({
      'agent.provider': 'custom',
      'agent.api': 'openai-completions',
      'agent.base_url': 'https://gateway.example.com/v1',
      'agent.model': 'gateway-model',
    });
    final preferences = await SharedPreferences.getInstance();
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final credentials = MemoryAgentCredentialStore();
    await credentials.write('agent.apiKey.custom', 'legacy-secret');
    final transports = <_FakeTransport>[];
    final container = _testContainer(
      preferences: preferences,
      database: database,
      credentials: credentials,
      transports: transports,
    );
    final provider = agentHostControllerProvider;
    await container.read(provider.notifier).ensureStarted();
    final state = container.read(provider);
    expect(state.settings.hasApiKey, isFalse);
    expect(state.keyProfileIds, isEmpty);
    expect(await transports.single.readApiKey(), isNull);
    expect(
      await credentials.read(
        'agent.apiKey.profile.${state.providerProfiles.single.id}',
      ),
      isNull,
    );
  });

  test(
    'manages profiles, models, keys, enable rules and persistence',
    () async {
      SharedPreferences.setMockInitialValues({});
      final preferences = await SharedPreferences.getInstance();
      final database = QhDatabase.inMemory();
      addTearDown(database.close);
      final credentials = MemoryAgentCredentialStore();
      final transports = <_FakeTransport>[];
      final container = _testContainer(
        preferences: preferences,
        database: database,
        credentials: credentials,
        transports: transports,
      );
      final provider = agentHostControllerProvider;
      final controller = container.read(provider.notifier);
      await controller.ensureStarted();

      expect(container.read(provider).providerProfiles, isEmpty);
      expect(container.read(provider).activeProfileId, isEmpty);
      final initial = await controller.addProviderProfile(
        preset: 'opencode-go',
        api: 'openai-completions',
        name: '我的 Go',
      );
      expect(initial, isNotNull);
      final initialId = initial!.id;
      expect(container.read(provider).activeProfileId, initialId);
      expect(
        await controller.updateProviderProfile(
          profileId: initialId,
          name: '我的 Go',
          api: 'openai-completions',
          baseUrl: 'https://go.example.com/v1',
          model: 'go-1',
          models: const [
            AgentProfileModel(id: 'go-1', name: 'Go One'),
            AgentProfileModel(id: 'go-2', name: 'Go Two'),
          ],
          apiKey: 'go-key',
        ),
        isTrue,
      );
      expect(
        await credentials.read('agent.apiKey.profile.$initialId'),
        'go-key',
      );

      final openai = await controller.addProviderProfile(
        preset: 'openai',
        api: 'openai-responses',
        name: '我的 OpenAI',
      );
      expect(openai, isNotNull);
      expect(container.read(provider).activeProfileId, openai!.id);
      expect(container.read(provider).settings.provider, 'openai');
      expect(container.read(provider).settings.hasApiKey, isFalse);
      expect(container.read(provider).settings.customModels, isEmpty);
      expect(openai.baseUrl, 'https://api.openai.com/v1');

      expect(
        await controller.updateProviderProfile(
          profileId: openai.id,
          name: '我的 OpenAI',
          api: 'openai-responses',
          baseUrl: 'https://api.openai.com/v1',
          model: 'gpt-5',
          models: const [
            AgentProfileModel(id: 'gpt-5', name: 'GPT-5'),
            AgentProfileModel(id: 'gpt-5-mini', name: 'GPT-5 Mini'),
          ],
          apiKey: 'openai-key',
        ),
        isTrue,
      );
      expect(
        await credentials.read('agent.apiKey.profile.${openai.id}'),
        'openai-key',
      );

      expect(
        await controller.selectProfileModel(openai.id, 'gpt-5-mini'),
        isTrue,
      );
      expect(container.read(provider).settings.model, 'gpt-5-mini');
      expect(transports.last.config['model'], 'gpt-5-mini');
      expect(await transports.last.readApiKey(), 'openai-key');
      expect(
        container
            .read(provider)
            .providerProfiles
            .firstWhere((profile) => profile.id == openai.id)
            .selectedModel,
        'gpt-5-mini',
      );
      expect(await controller.selectProfileModel(openai.id, 'gpt-5'), isTrue);
      expect(container.read(provider).settings.model, 'gpt-5');
      expect(
        container
            .read(provider)
            .providerProfiles
            .firstWhere((profile) => profile.id == openai.id)
            .selectedModel,
        'gpt-5',
      );
      expect(
        preferences.getString('agent.provider_profiles'),
        contains('"selectedModel":"gpt-5"'),
      );

      expect(await controller.selectProfileModel(initialId, 'go-2'), isTrue);
      expect(container.read(provider).settings.providerName, '我的 Go');
      expect(container.read(provider).settings.model, 'go-2');
      expect(transports.last.config['providerName'], '我的 Go');
      expect(await transports.last.readApiKey(), 'go-key');
      expect(transports.last.config.toString(), isNot(contains('go-key')));

      final reopenedTransports = <_FakeTransport>[];
      final reopened = _testContainer(
        preferences: preferences,
        database: database,
        credentials: credentials,
        transports: reopenedTransports,
      );
      await reopened.read(provider.notifier).ensureStarted();
      final restored = reopened.read(provider);
      expect(restored.providerProfiles, hasLength(2));
      expect(restored.activeProfileId, initialId);
      expect(restored.settings.providerName, '我的 Go');
      expect(restored.settings.model, 'go-2');
      expect(
        restored.providerProfiles
            .firstWhere((profile) => profile.id == openai.id)
            .selectedModel,
        'gpt-5',
      );
      expect(restored.keyProfileIds, {initialId, openai.id});
      expect(await reopenedTransports.single.readApiKey(), 'go-key');

      expect(await controller.setProviderEnabled(initialId, false), isTrue);
      expect(container.read(provider).activeProfileId, openai.id);
      expect(container.read(provider).settings.providerName, '我的 OpenAI');
      expect(await transports.last.readApiKey(), 'openai-key');

      expect(await controller.setProviderEnabled(openai.id, false), isFalse);
      expect(container.read(provider).error, '至少保留一个启用的提供商');
      expect(container.read(provider).activeProfileId, openai.id);

      expect(await controller.setProviderEnabled(initialId, true), isTrue);
      expect(await controller.setProviderEnabled(openai.id, false), isTrue);
      expect(container.read(provider).activeProfileId, initialId);
      expect(container.read(provider).settings.providerName, '我的 Go');

      final duplicate = await controller.addProviderProfile(
        preset: 'openai',
        api: 'openai-responses',
        name: '我的 OpenAI',
      );
      expect(duplicate?.name, '我的 OpenAI 2');
    },
  );

  test(
    'fails closed on endpoint changes and missing endpoint markers',
    () async {
      SharedPreferences.setMockInitialValues({});
      final preferences = await SharedPreferences.getInstance();
      final database = QhDatabase.inMemory();
      addTearDown(database.close);
      final credentials = MemoryAgentCredentialStore();
      final transports = <_FakeTransport>[];
      final container = _testContainer(
        preferences: preferences,
        database: database,
        credentials: credentials,
        transports: transports,
      );
      final provider = agentHostControllerProvider;
      final controller = container.read(provider.notifier);
      await controller.ensureStarted();
      final profile = await controller.addProviderProfile(
        preset: 'opencode-go',
        api: 'openai-completions',
        name: 'One',
      );
      expect(profile, isNotNull);
      final profileId = profile!.id;

      expect(
        await controller.updateProviderProfile(
          profileId: profileId,
          name: 'One',
          api: 'openai-completions',
          baseUrl: 'https://one.example.com/v1',
          model: 'model-one',
          models: const [AgentProfileModel(id: 'model-one', name: 'Model One')],
          apiKey: 'secret-one',
        ),
        isTrue,
      );
      expect(
        await controller.updateProviderProfile(
          profileId: profileId,
          name: 'One',
          api: 'openai-completions',
          baseUrl: 'https://two.example.com/v1',
          model: 'model-one',
          models: const [AgentProfileModel(id: 'model-one', name: 'Model One')],
        ),
        isFalse,
      );
      expect(container.read(provider).error, '模型 API 地址已变更，请重新填写 API Key');
      expect(
        container.read(provider).settings.baseUrl,
        'https://one.example.com/v1',
      );

      await preferences.remove('agent.apiKeyEndpoint.profile.$profileId');
      expect(
        await controller.updateProviderProfile(
          profileId: profileId,
          name: 'One',
          api: 'openai-completions',
          baseUrl: 'https://three.example.com/v1',
          model: 'model-one',
          models: const [AgentProfileModel(id: 'model-one', name: 'Model One')],
        ),
        isFalse,
      );
      expect(container.read(provider).error, '模型 API 地址已变更，请重新填写 API Key');

      final reopenedTransports = <_FakeTransport>[];
      final reopened = _testContainer(
        preferences: preferences,
        database: database,
        credentials: credentials,
        transports: reopenedTransports,
      );
      await reopened.read(provider.notifier).ensureStarted();
      expect(reopened.read(provider).settings.hasApiKey, isFalse);
      expect(await reopenedTransports.single.readApiKey(), isNull);
    },
  );

  test(
    'persists the prompt library and keeps an emptied library empty',
    () async {
      SharedPreferences.setMockInitialValues({});
      final preferences = await SharedPreferences.getInstance();
      final database = QhDatabase.inMemory();
      addTearDown(database.close);
      final credentials = MemoryAgentCredentialStore();
      final transports = <_FakeTransport>[];
      final container = _testContainer(
        preferences: preferences,
        database: database,
        credentials: credentials,
        transports: transports,
      );
      final provider = agentHostControllerProvider;
      final controller = container.read(provider.notifier);
      await controller.ensureStarted();

      expect(container.read(provider).prompts.map((prompt) => prompt.label), [
        '今天未完成',
        '规划今天',
        '本周回顾',
        '添加提醒',
      ]);
      expect(await controller.addPrompt('   ', '内容'), '标签不能为空');
      expect(
        await controller.addPrompt(List.filled(201, '字').join(), '内容'),
        '标签不能超过 200 个字符',
      );
      expect(await controller.addPrompt('标签', ''), '内容不能为空');
      expect(
        await controller.addPrompt('标签', List.filled(2001, '字').join()),
        '内容不能超过 2000 个字符',
      );
      expect(await controller.addPrompt('  我的提示词  ', '  帮我整理  '), isNull);
      final added = container.read(provider).prompts.last;
      expect(added.label, '我的提示词');
      expect(added.content, '帮我整理');

      expect(
        await controller.updatePrompt(added.id, '  改过的标签  ', '  改过的内容  '),
        isNull,
      );
      expect(container.read(provider).prompts.last.label, '改过的标签');
      expect(await controller.updatePrompt('missing', 'a', 'b'), '提示词不存在');
      final stored =
          jsonDecode(preferences.getString('agent.prompt_library')!) as List;
      expect(stored, hasLength(5));

      for (final prompt in [...container.read(provider).prompts]) {
        expect(await controller.deletePrompt(prompt.id), isTrue);
      }
      expect(container.read(provider).prompts, isEmpty);
      final reopened = _testContainer(
        preferences: preferences,
        database: database,
        credentials: credentials,
        transports: <_FakeTransport>[],
      );
      await reopened.read(provider.notifier).ensureStarted();
      expect(reopened.read(provider).prompts, isEmpty);
    },
  );

  test(
    'migrates untouched legacy prompt seeds but keeps custom prompts',
    () async {
      SharedPreferences.setMockInitialValues({
        'agent.prompt_library_seeded': '1',
        'agent.prompt_library': jsonEncode([
          {
            'id': 'seed-weekly-report',
            'label': '交周报',
            'content': '明天下午三点提醒我交周报',
            'createdAt': 1,
            'updatedAt': 1,
          },
          {
            'id': 'mine',
            'label': '我的',
            'content': '我的内容',
            'createdAt': 2,
            'updatedAt': 2,
          },
        ]),
      });
      final preferences = await SharedPreferences.getInstance();
      final database = QhDatabase.inMemory();
      addTearDown(database.close);
      final container = _testContainer(
        preferences: preferences,
        database: database,
        credentials: MemoryAgentCredentialStore(),
        transports: <_FakeTransport>[],
      );
      await container
          .read(agentHostControllerProvider.notifier)
          .ensureStarted();
      final prompts = container.read(agentHostControllerProvider).prompts;
      expect(prompts.map((prompt) => prompt.label), [
        '今天未完成',
        '规划今天',
        '本周回顾',
        '添加提醒',
        '我的',
      ]);
      expect(
        prompts.any((prompt) => prompt.id == 'seed-weekly-report'),
        isFalse,
      );
    },
  );

  test(
    'validates, persists and applies the system prompt without restart',
    () async {
      SharedPreferences.setMockInitialValues({});
      final preferences = await SharedPreferences.getInstance();
      final database = QhDatabase.inMemory();
      addTearDown(database.close);
      final credentials = MemoryAgentCredentialStore();
      final transports = <_FakeTransport>[];
      final container = _testContainer(
        preferences: preferences,
        database: database,
        credentials: credentials,
        transports: transports,
      );
      final provider = agentHostControllerProvider;
      final controller = container.read(provider.notifier);
      await controller.saveSettings(
        provider: 'custom',
        api: 'openai-completions',
        baseUrl: 'https://models.example.com/v1',
        model: 'model',
        thinkingLevel: 'medium',
        promptTemplate: '',
        apiKey: 'secret',
      );
      await controller.ensureStarted();
      final transport = transports.single;

      expect(await controller.savePromptTemplate('先给结论 {{date}}'), isTrue);
      expect(preferences.getString('agent.prompt'), '先给结论 {{date}}');
      expect(container.read(provider).settings.promptTemplate, '先给结论 {{date}}');
      expect(transports, hasLength(1));
      expect(
        transport.config['promptTemplate'],
        startsWith('先给结论 {{date}}\n\n'),
      );
      expect(transport.config['promptTemplate'], contains('cardRef'));
      expect(transport.config['promptTemplate'], contains('仅在需要展示卡片时'));

      expect(await controller.savePromptTemplate('先写 {{unknown}}'), isFalse);
      expect(container.read(provider).error, '未知变量：{{unknown}}');
      expect(await controller.savePromptTemplate('前缀 {{date'), isFalse);
      expect(container.read(provider).error, '变量缺少结束的 }}');
      expect(
        await controller.savePromptTemplate(List.filled(2001, '字').join()),
        isFalse,
      );
      expect(container.read(provider).error, '提示词不能超过 2000 个字符');
      expect(container.read(provider).settings.promptTemplate, '先给结论 {{date}}');

      final reopenedTransports = <_FakeTransport>[];
      final reopened = _testContainer(
        preferences: preferences,
        database: database,
        credentials: credentials,
        transports: reopenedTransports,
      );
      await reopened.read(provider.notifier).ensureStarted();
      expect(reopened.read(provider).settings.promptTemplate, '先给结论 {{date}}');
      expect(
        reopenedTransports.single.config['promptTemplate'],
        startsWith('先给结论 {{date}}\n\n'),
      );
      expect(
        reopenedTransports.single.config['promptTemplate'],
        contains('[[qh-card:<cardRef>]]'),
      );
    },
  );

  test('keeps deleted conversation tombstones across restart', () async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final credentials = MemoryAgentCredentialStore();
    final transports = <_FakeTransport>[];
    final container = _testContainer(
      preferences: preferences,
      database: database,
      credentials: credentials,
      transports: transports,
    );
    final provider = agentHostControllerProvider;
    final controller = container.read(provider.notifier);
    await controller.saveSettings(
      provider: 'custom',
      api: 'openai-completions',
      baseUrl: 'https://models.example.com/v1',
      model: 'model',
      thinkingLevel: 'medium',
      promptTemplate: '',
      apiKey: 'secret',
    );
    await controller.ensureStarted();
    final transport = transports.single;
    transport.onEvent({
      'type': 'agentSnapshot',
      'conversationId': 'dead',
      'status': 'idle',
      'messages': [
        {'id': 'u1', 'role': 'user', 'text': '待删除会话'},
      ],
    });
    final repository = container.read(taskRepositoryProvider);
    expect(repository.listAgentConversations('local'), hasLength(1));
    await controller.deleteConversation('dead');
    expect(repository.listAgentConversations('local'), isEmpty);
    expect(
      repository
          .findAgentConversation(
            'dead',
            workspaceKey: 'local',
            includeDeleted: true,
          )!
          .deleted,
      isTrue,
    );
    repository.saveAgentConversation(
      id: 'dead',
      workspaceKey: 'local',
      title: '复活',
      snapshotJson: jsonEncode({
        'type': 'agentSnapshot',
        'conversationId': 'dead',
        'status': 'idle',
        'messages': [
          {'id': 'u2', 'role': 'user', 'text': '迟到快照'},
        ],
      }),
      updatedAt: 999,
    );
    expect(
      repository
          .findAgentConversation(
            'dead',
            workspaceKey: 'local',
            includeDeleted: true,
          )!
          .deleted,
      isTrue,
    );

    final resumedTransports = <_FakeTransport>[];
    final resumed = _testContainer(
      preferences: preferences,
      database: database,
      credentials: credentials,
      transports: resumedTransports,
    );
    await resumed.read(provider.notifier).ensureStarted();
    final resumedTransport = resumedTransports.single;
    resumedTransport.onEvent({
      'type': 'agentSnapshot',
      'conversationId': 'dead',
      'status': 'streaming',
      'messages': [
        {'id': 'u3', 'role': 'user', 'text': '迟到快照'},
      ],
    });
    expect(resumed.read(provider).messages, isEmpty);
    expect(resumedTransport.newConversationCount, 1);
    expect(repository.listAgentConversations('local'), isEmpty);
    resumedTransport.onEvent({'type': 'agentReady', 'conversationId': 'fresh'});
    resumedTransport.onEvent({
      'type': 'agentSnapshot',
      'conversationId': 'fresh',
      'status': 'idle',
      'messages': [
        {'id': 'u4', 'role': 'user', 'text': '新会话'},
      ],
    });
    expect(resumed.read(provider).conversationId, 'fresh');
    expect(resumed.read(provider).messages.single.text, '新会话');
    expect(repository.listAgentConversations('local').single.id, 'fresh');
  });

  test('ignores stale approvals after switching conversations', () async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final credentials = MemoryAgentCredentialStore();
    final transports = <_FakeTransport>[];
    final container = _testContainer(
      preferences: preferences,
      database: database,
      credentials: credentials,
      transports: transports,
    );
    final provider = agentHostControllerProvider;
    final controller = container.read(provider.notifier);
    await controller.saveSettings(
      provider: 'custom',
      api: 'openai-completions',
      baseUrl: 'https://models.example.com/v1',
      model: 'model',
      thinkingLevel: 'medium',
      promptTemplate: '',
      apiKey: 'secret',
    );
    await controller.ensureStarted();
    final transport = transports.single;
    await controller.send('问 A');
    transport.onEvent({
      'type': 'agentSnapshot',
      'conversationId': 'A',
      'status': 'streaming',
      'messages': [
        {'id': 'u1', 'role': 'user', 'text': '问 A'},
      ],
    });
    transport.onEvent({
      'type': 'agentApproval',
      'operationId': 'A:call-1',
      'name': 'task_create',
    });
    expect(container.read(provider).approval?.operationId, 'A:call-1');

    await controller.openConversation('B');
    expect(container.read(provider).approval, isNull);
    transport.onEvent({
      'type': 'agentApproval',
      'operationId': 'A:call-2',
      'name': 'task_create',
    });
    expect(container.read(provider).approval, isNull);
    transport.onEvent({'type': 'agentReady', 'conversationId': 'B'});
    transport.onEvent({
      'type': 'agentSnapshot',
      'conversationId': 'B',
      'status': 'idle',
      'messages': const [],
    });
    await controller.send('问 B');
    transport.onEvent({
      'type': 'agentApproval',
      'operationId': 'A:call-3',
      'name': 'task_create',
    });
    expect(container.read(provider).approval, isNull);
    transport.onEvent({
      'type': 'agentApproval',
      'operationId': 'B:call-4',
      'name': 'task_create',
    });
    expect(container.read(provider).approval?.operationId, 'B:call-4');
    await controller.approve('A:call-1', true);
    await controller.approve('B:call-4', true);
    expect(transport.approvals, [('B:call-4', true)]);
  });

  test(
    'blocks sending while an opened conversation is still switching',
    () async {
      SharedPreferences.setMockInitialValues({});
      final preferences = await SharedPreferences.getInstance();
      final database = QhDatabase.inMemory();
      addTearDown(database.close);
      final credentials = MemoryAgentCredentialStore();
      final transports = <_FakeTransport>[];
      final container = _testContainer(
        preferences: preferences,
        database: database,
        credentials: credentials,
        transports: transports,
      );
      final provider = agentHostControllerProvider;
      final controller = container.read(provider.notifier);
      await controller.saveSettings(
        provider: 'custom',
        api: 'openai-completions',
        baseUrl: 'https://models.example.com/v1',
        model: 'model',
        thinkingLevel: 'medium',
        promptTemplate: '',
        apiKey: 'secret',
      );
      await controller.ensureStarted();
      final transport = transports.single;
      await controller.send('旧会话消息');
      transport.onEvent({
        'type': 'agentSnapshot',
        'conversationId': 'A',
        'status': 'idle',
        'messages': [
          {'id': 'u1', 'role': 'user', 'text': '旧会话消息'},
          {'id': 'a1', 'role': 'assistant', 'text': '旧回答'},
        ],
      });
      final repository = container.read(taskRepositoryProvider);
      repository.saveAgentConversation(
        id: 'B',
        workspaceKey: 'local',
        title: 'B 会话',
        snapshotJson: jsonEncode({
          'type': 'agentSnapshot',
          'conversationId': 'B',
          'status': 'idle',
          'messages': [
            {'id': 'ub', 'role': 'user', 'text': 'B 旧消息'},
          ],
        }),
        updatedAt: DateTime.now().millisecondsSinceEpoch,
      );
      await controller.openConversation('B');
      expect(container.read(provider).conversationId, 'B');
      expect(container.read(provider).showingArchivedSnapshot, isTrue);
      await controller.send('切换未完成就发送');
      expect(container.read(provider).error, '正在切换助手会话，请稍候再发送');
      expect(transport.sent.map((item) => item.$1), ['旧会话消息']);

      transport.onEvent({'type': 'agentReady', 'conversationId': 'B'});
      transport.onEvent({
        'type': 'agentSnapshot',
        'conversationId': 'B',
        'status': 'idle',
        'messages': const [],
      });
      expect(transport.newConversationCount, 1);
      await controller.send('恢复中发送');
      expect(container.read(provider).error, '正在恢复助手会话，请稍候再发送');
      transport.onEvent({'type': 'agentReady', 'conversationId': 'C'});
      transport.onEvent({
        'type': 'agentSnapshot',
        'conversationId': 'C',
        'status': 'idle',
        'messages': const [],
      });
      await controller.send('发送到新上下文');
      expect(transport.sent.last.$1, '发送到新上下文');
      expect(container.read(provider).showingArchivedSnapshot, isFalse);
      expect(container.read(provider).conversationId, 'C');
    },
  );

  test('blocks sending while a manual new conversation is switching', () async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final credentials = MemoryAgentCredentialStore();
    final transports = <_FakeTransport>[];
    final container = _testContainer(
      preferences: preferences,
      database: database,
      credentials: credentials,
      transports: transports,
    );
    final provider = agentHostControllerProvider;
    final controller = container.read(provider.notifier);
    await controller.saveSettings(
      provider: 'custom',
      api: 'openai-completions',
      baseUrl: 'https://models.example.com/v1',
      model: 'model',
      thinkingLevel: 'medium',
      promptTemplate: '',
      apiKey: 'secret',
    );
    await controller.ensureStarted();
    final transport = transports.single;
    await controller.send('旧消息');
    transport.onEvent({
      'type': 'agentSnapshot',
      'conversationId': 'A',
      'status': 'idle',
      'messages': [
        {'id': 'u1', 'role': 'user', 'text': '旧消息'},
      ],
    });
    expect(container.read(provider).conversationId, 'A');

    await controller.newConversation();
    await controller.send('太早发送');
    expect(container.read(provider).error, '正在准备新会话，请稍候再发送');
    expect(transport.sent.map((item) => item.$1), ['旧消息']);
    transport.onEvent({
      'type': 'agentSnapshot',
      'conversationId': 'A',
      'status': 'idle',
      'messages': [
        {'id': 'u1', 'role': 'user', 'text': '旧消息'},
      ],
    });
    expect(container.read(provider).conversationId, isEmpty);
    expect(container.read(provider).messages, isEmpty);

    transport.onEvent({'type': 'agentReady', 'conversationId': 'fresh'});
    transport.onEvent({
      'type': 'agentSnapshot',
      'conversationId': 'fresh',
      'status': 'idle',
      'messages': const [],
    });
    await controller.send('新会话第一条');
    expect(transport.sent.last.$1, '新会话第一条');
    expect(container.read(provider).conversationId, 'fresh');

    await controller.newConversation();
    transport.onEvent({
      'type': 'agentSnapshot',
      'conversationId': 'fresh-2',
      'status': 'idle',
      'messages': const [],
    });
    expect(container.read(provider).conversationId, 'fresh-2');
    await controller.send('新会话第二条');
    expect(transport.sent.last.$1, '新会话第二条');
    transport.onEvent({
      'type': 'agentRun',
      'phase': 'settled',
      'requestId': transport.sent.last.$2,
      'conversationId': 'fresh-2',
    });
    transport.onEvent({'type': 'agentConnectivity', 'online': false});
    await controller.send('离线消息');
    expect(container.read(provider).online, isFalse);
    expect(transport.sent.last.$1, '新会话第二条');
    expect(container.read(provider).error, '网络不可用，恢复连接后可继续。');
  });

  test(
    'writes endpoint marker before replacement key and fails closed',
    () async {
      SharedPreferences.setMockInitialValues({});
      final preferences = await SharedPreferences.getInstance();
      final database = QhDatabase.inMemory();
      addTearDown(database.close);
      final store = _ObservingCredentialStore(preferences);
      final transports = <_FakeTransport>[];
      final container = _testContainer(
        preferences: preferences,
        database: database,
        credentials: store,
        transports: transports,
      );
      final provider = agentHostControllerProvider;
      final controller = container.read(provider.notifier);
      await controller.ensureStarted();
      final profile = await controller.addProviderProfile(
        preset: 'opencode-go',
        api: 'openai-completions',
        name: 'One',
      );
      expect(profile, isNotNull);
      store.profileId = profile!.id;
      const models = [AgentProfileModel(id: 'm', name: 'M')];
      expect(
        await controller.updateProviderProfile(
          profileId: profile.id,
          name: 'One',
          api: 'openai-completions',
          baseUrl: 'https://one.example.com/v1',
          model: 'm',
          models: models,
          apiKey: 'key-one',
        ),
        isTrue,
      );
      store.endpointAtLastWrite = null;
      expect(
        await controller.updateProviderProfile(
          profileId: profile.id,
          name: 'One',
          api: 'openai-completions',
          baseUrl: 'https://two.example.com/v1',
          model: 'm',
          models: models,
          apiKey: 'key-two',
        ),
        isTrue,
      );
      expect(store.endpointAtLastWrite, 'https://two.example.com');
      expect(
        preferences.getString('agent.apiKeyEndpoint.profile.${profile.id}'),
        'https://two.example.com',
      );
      expect(store.values['agent.apiKey.profile.${profile.id}'], 'key-two');

      // Both the replacement and its compensating write fail. Neither
      // origin may read an unverified credential, even after reopening.
      store.rejectedWrites = 2;
      expect(
        await controller.updateProviderProfile(
          profileId: profile.id,
          name: 'One',
          api: 'openai-completions',
          baseUrl: 'https://three.example.com/v1',
          model: 'm',
          models: models,
          apiKey: 'key-three',
        ),
        isFalse,
      );
      expect(store.rejectedWrites, 0);
      expect(
        preferences.getString('agent.apiKeyEndpoint.profile.${profile.id}'),
        'https://three.example.com',
      );
      expect(
        container.read(provider).settings.baseUrl,
        'https://two.example.com/v1',
      );
      expect(store.values['agent.apiKey.profile.${profile.id}'], 'key-two');
      expect(
        container.read(provider).keyProfileIds.contains(profile.id),
        isFalse,
      );
      expect(container.read(provider).settings.hasApiKey, isFalse);
      expect(
        await controller.updateProviderProfile(
          profileId: profile.id,
          name: 'One',
          api: 'openai-completions',
          baseUrl: 'https://three.example.com/v1',
          model: 'm',
          models: models,
        ),
        isFalse,
      );
      expect(container.read(provider).error, '请重新填写 API Key');
      expect(store.values['agent.apiKey.profile.${profile.id}'], 'key-two');

      final resumedTransports = <_FakeTransport>[];
      final resumed = _testContainer(
        preferences: preferences,
        database: database,
        credentials: store,
        transports: resumedTransports,
      );
      await resumed.read(provider.notifier).ensureStarted();
      expect(resumed.read(provider).settings.hasApiKey, isFalse);
      expect(await resumedTransports.single.readApiKey(), isNull);
    },
  );

  test(
    'retries legacy key migration after transient storage failure',
    () async {
      SharedPreferences.setMockInitialValues({
        'agent.provider': 'opencode-go',
        'agent.api': 'openai-completions',
        'agent.base_url': 'https://opencode.ai/inference/go/openai/v1',
        'agent.model': 'legacy-model',
      });
      final preferences = await SharedPreferences.getInstance();
      final database = QhDatabase.inMemory();
      addTearDown(database.close);
      final store = _FlakyCredentialStore()
        ..values['agent.apiKey.opencode-go'] = 'legacy-key'
        ..failReads = true;
      final transports = <_FakeTransport>[];
      final container = _testContainer(
        preferences: preferences,
        database: database,
        credentials: store,
        transports: transports,
      );
      final provider = agentHostControllerProvider;
      final controller = container.read(provider.notifier);
      await controller.ensureStarted();
      var state = container.read(provider);
      expect(state.providerProfiles, hasLength(1));
      expect(state.settings.hasApiKey, isFalse);
      expect(state.error, '无法读取安全凭据，请重试');
      final profileId = state.providerProfiles.single.id;
      expect(
        preferences.getString('agent.legacy_key_migration_profile_id'),
        profileId,
      );

      store.failReads = false;
      await controller.retryCredentialSync();
      state = container.read(provider);
      expect(state.settings.hasApiKey, isTrue);
      expect(state.keyProfileIds, {profileId});
      expect(state.error, '');
      expect(await transports.last.readApiKey(), 'legacy-key');
      expect(
        preferences.getString('agent.legacy_key_migration_profile_id'),
        isNull,
      );
    },
  );

  test('retries persisted legacy key migration on next startup', () async {
    SharedPreferences.setMockInitialValues({
      'agent.provider': 'opencode-go',
      'agent.api': 'openai-completions',
      'agent.base_url': 'https://opencode.ai/inference/go/openai/v1',
      'agent.model': 'legacy-model',
    });
    final preferences = await SharedPreferences.getInstance();
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final store = _FlakyCredentialStore()
      ..values['agent.apiKey.opencode-go'] = 'legacy-key'
      ..failReads = true;
    final firstTransports = <_FakeTransport>[];
    final first = _testContainer(
      preferences: preferences,
      database: database,
      credentials: store,
      transports: firstTransports,
    );
    final provider = agentHostControllerProvider;
    await first.read(provider.notifier).ensureStarted();
    expect(first.read(provider).settings.hasApiKey, isFalse);
    expect(
      preferences.getString('agent.legacy_key_migration_profile_id'),
      isNotNull,
    );

    store.failReads = false;
    final resumedTransports = <_FakeTransport>[];
    final resumed = _testContainer(
      preferences: preferences,
      database: database,
      credentials: store,
      transports: resumedTransports,
    );
    await resumed.read(provider.notifier).ensureStarted();
    final state = resumed.read(provider);
    expect(state.settings.hasApiKey, isTrue);
    expect(await resumedTransports.single.readApiKey(), 'legacy-key');
    expect(
      preferences.getString('agent.legacy_key_migration_profile_id'),
      isNull,
    );
  });

  test(
    'host tool cards merge into snapshots and survive conversation reload',
    () async {
      SharedPreferences.setMockInitialValues({});
      final preferences = await SharedPreferences.getInstance();
      final database = QhDatabase.inMemory();
      addTearDown(database.close);
      final credentials = MemoryAgentCredentialStore();
      final transports = <_FakeTransport>[];
      final container = _testContainer(
        preferences: preferences,
        database: database,
        credentials: credentials,
        transports: transports,
      );
      final provider = agentHostControllerProvider;
      final controller = container.read(provider.notifier);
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
      final transport = transports.single;
      final repository = container.read(taskRepositoryProvider);
      repository.createTask(
        const TaskDraft(title: '交周报', projectId: 'inbox'),
        id: 'task-card-1',
      );
      final result = transport.invokeTool('task_list', {
        'status': 'all',
      }, 'conv-cards:call-1');
      expect(result['tasks'], isA<List>());
      expect(result['cardRef'], startsWith('qhc-'));
      repository.createTask(
        const TaskDraft(title: '缓存后的新任务', projectId: 'inbox'),
        id: 'task-card-2',
      );
      final cached = transport.invokeTool('task_list', {
        'status': 'all',
      }, 'conv-cards:call-2');
      expect((cached['tasks'] as List), hasLength(1));
      expect(cached['cardRef'], result['cardRef']);

      Map<String, dynamic> snapshot({String callId = 'call-1'}) => {
        'type': 'agentSnapshot',
        'v': 2,
        'conversationId': 'conv-cards',
        'status': 'idle',
        'messages': [
          {'id': 'u1', 'role': 'user', 'text': '列出任务'},
          {
            'id': 'a1',
            'role': 'assistant',
            'text': '共 1 项',
            'toolCalls': [
              {
                'callId': callId,
                'name': 'task_list',
                'status': 'done',
                'result': {'task': null},
              },
            ],
          },
        ],
        'results': const [],
      };

      transport.onEvent(snapshot());
      await Future<void>.delayed(Duration.zero);
      final state = container.read(provider);
      expect(
        state.messages.last.toolCalls.single.card?.kind,
        'task_collection',
      );
      final workspace = repository.readSyncState().workspaceId;
      final workspaceKey = workspace.isEmpty ? 'local' : workspace;
      final stored = repository.findAgentConversation(
        'conv-cards',
        workspaceKey: workspaceKey,
      );
      expect(stored?.snapshotJson, contains('"presentation"'));
      expect(stored?.snapshotJson, contains('"task_collection"'));
      expect(stored?.snapshotJson, contains('"ref":"qhc-'));

      transport.onEvent(snapshot());
      await Future<void>.delayed(Duration.zero);
      expect(
        container.read(provider).messages.last.toolCalls.single.card?.kind,
        'task_collection',
      );

      final reopenedTransports = <_FakeTransport>[];
      final reopened = _testContainer(
        preferences: preferences,
        database: database,
        credentials: credentials,
        transports: reopenedTransports,
      );
      await reopened.read(provider.notifier).ensureStarted();
      await reopened.read(provider.notifier).openConversation('conv-cards');
      expect(
        reopened.read(provider).messages.last.toolCalls.single.card?.kind,
        'task_collection',
      );

      transport.invokeTool('task_list', {
        'status': 'all',
      }, 'preview:task_list:1:preview-call');
      transport.onEvent(snapshot(callId: 'preview-call'));
      await Future<void>.delayed(Duration.zero);
      expect(
        container.read(provider).messages.last.toolCalls.single.card,
        isNull,
      );
    },
  );
}

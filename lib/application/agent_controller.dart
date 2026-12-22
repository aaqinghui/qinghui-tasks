import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../app/app_preferences.dart';
import '../data/repositories/external_calendar_repository.dart';
import '../data/repositories/task_repository.dart';
import '../domain/models/agent.dart';
import '../platform/agent_credentials.dart';
import '../platform/webview_agent_runtime.dart';
import 'agent_runtime_transport.dart';
import 'agent_tool_executor.dart';
import 'organizer_controller.dart';
import 'task_controller.dart';

final agentCredentialStoreProvider = Provider<AgentCredentialStore>(
  (ref) => Platform.environment.containsKey('FLUTTER_TEST')
      ? MemoryAgentCredentialStore()
      : PlatformAgentCredentialStore(),
);

final agentRuntimeFactoryProvider = Provider<AgentRuntimeFactory>((ref) {
  return ({
    required AgentToolInvoker invokeTool,
    required AgentEventCallback onEvent,
    required Future<String?> Function() readApiKey,
  }) {
    if (Platform.environment.containsKey('FLUTTER_TEST')) {
      return UnavailableAgentRuntime();
    }
    return WebViewAgentRuntime(
      invokeTool: invokeTool,
      onEvent: onEvent,
      readApiKey: readApiKey,
    );
  };
});

class AgentHostState {
  const AgentHostState({
    required this.settings,
    this.started = false,
    this.ready = false,
    this.agentReady = false,
    this.awaiting = false,
    this.conversationId = '',
    this.status = 'idle',
    this.messages = const [],
    this.streamingText = '',
    this.streamingThinking = '',
    this.streamingToolCalls = const [],
    this.streamingMarkdown,
    this.markdown = const {},
    this.conversations = const [],
    this.prompts = const [],
    this.approval,
    this.error = '',
    this.restorableDraft = '',
    this.models = const {},
    this.modelsLoading = false,
    this.modelsError = '',
    this.keyProviders = const {},
    this.keyProfileIds = const {},
    this.providerProfiles = const [],
    this.activeProfileId = '',
    this.showingArchivedSnapshot = false,
    this.online = true,
  });

  final AgentModelSettings settings;
  final bool started;
  final bool ready;
  final bool agentReady;
  final bool awaiting;
  final String conversationId;
  final String status;
  final List<AgentChatMessage> messages;
  final String streamingText;
  final String streamingThinking;
  final List<AgentToolCallView> streamingToolCalls;
  final AgentMarkdownDocument? streamingMarkdown;
  final Map<String, AgentMarkdownDocument> markdown;
  final List<AgentConversation> conversations;
  final List<AgentPromptItem> prompts;
  final AgentApprovalRequest? approval;
  final String error;
  final String restorableDraft;
  final Map<String, dynamic> models;
  final bool modelsLoading;
  final String modelsError;
  final Set<String> keyProviders;
  final Set<String> keyProfileIds;
  final List<AgentProviderProfileConfig> providerProfiles;
  final String activeProfileId;
  final bool showingArchivedSnapshot;
  final bool online;

  AgentHostState copyWith({
    AgentModelSettings? settings,
    bool? started,
    bool? ready,
    bool? agentReady,
    bool? awaiting,
    String? conversationId,
    String? status,
    List<AgentChatMessage>? messages,
    String? streamingText,
    String? streamingThinking,
    List<AgentToolCallView>? streamingToolCalls,
    Object? streamingMarkdown = _unset,
    Map<String, AgentMarkdownDocument>? markdown,
    List<AgentConversation>? conversations,
    List<AgentPromptItem>? prompts,
    Object? approval = _unset,
    String? error,
    String? restorableDraft,
    Map<String, dynamic>? models,
    bool? modelsLoading,
    String? modelsError,
    Set<String>? keyProviders,
    Set<String>? keyProfileIds,
    List<AgentProviderProfileConfig>? providerProfiles,
    String? activeProfileId,
    bool? showingArchivedSnapshot,
    bool? online,
  }) {
    return AgentHostState(
      settings: settings ?? this.settings,
      started: started ?? this.started,
      ready: ready ?? this.ready,
      agentReady: agentReady ?? this.agentReady,
      awaiting: awaiting ?? this.awaiting,
      conversationId: conversationId ?? this.conversationId,
      status: status ?? this.status,
      messages: messages ?? this.messages,
      streamingText: streamingText ?? this.streamingText,
      streamingThinking: streamingThinking ?? this.streamingThinking,
      streamingToolCalls: streamingToolCalls ?? this.streamingToolCalls,
      streamingMarkdown: identical(streamingMarkdown, _unset)
          ? this.streamingMarkdown
          : streamingMarkdown as AgentMarkdownDocument?,
      markdown: markdown ?? this.markdown,
      conversations: conversations ?? this.conversations,
      prompts: prompts ?? this.prompts,
      approval: identical(approval, _unset)
          ? this.approval
          : approval as AgentApprovalRequest?,
      error: error ?? this.error,
      restorableDraft: restorableDraft ?? this.restorableDraft,
      models: models ?? this.models,
      modelsLoading: modelsLoading ?? this.modelsLoading,
      modelsError: modelsError ?? this.modelsError,
      keyProviders: keyProviders ?? this.keyProviders,
      keyProfileIds: keyProfileIds ?? this.keyProfileIds,
      providerProfiles: providerProfiles ?? this.providerProfiles,
      activeProfileId: activeProfileId ?? this.activeProfileId,
      showingArchivedSnapshot:
          showingArchivedSnapshot ?? this.showingArchivedSnapshot,
      online: online ?? this.online,
    );
  }
}

const _unset = Object();
const _thinkingLevels = {
  'off',
  'minimal',
  'low',
  'medium',
  'high',
  'xhigh',
  'max',
};

class AgentHostController extends Notifier<AgentHostState> {
  late TaskRepository _repository;
  late SharedPreferences _preferences;
  late AgentCredentialStore _credentials;
  late AgentToolExecutor _executor;
  AgentRuntimeTransport? _transport;
  Future<void>? _bootstrapFuture;
  Future<void>? _startFuture;
  int _generation = 0;
  int _requestSequence = 0;
  int _promptSequence = 0;
  Timer? _modelsTimeout;
  String _workspaceKey = 'local';
  String _workspaceScope = '';
  String _runtimeConversationId = '';
  String? _openingConversationId;
  String _legacyMigrationProfileId = '';
  String _activeRequestId = '';
  String _lastSentText = '';
  final Set<String> _suppressedConversationIds = {};
  final Set<String> _forkedDeletedConversationIds = {};
  bool _clearStorageBeforeNextStart = false;
  bool _forkedFromArchive = false;
  bool _awaitingFreshConversation = false;
  String _replacedConversationId = '';
  bool _stopRequested = false;

  @override
  AgentHostState build() {
    _repository = ref.watch(taskRepositoryProvider);
    _preferences = ref.watch(sharedPreferencesProvider);
    _credentials = ref.watch(agentCredentialStoreProvider);
    final database = ref.watch(qhDatabaseProvider);
    _executor = AgentToolExecutor(
      repository: _repository,
      externalCalendars: ExternalCalendarRepository(database),
    );
    _workspaceKey = _currentWorkspaceKey();
    _workspaceScope = _hashKey(_workspaceKey);
    ref.onDispose(() {
      _generation++;
      _startFuture = null;
      _modelsTimeout?.cancel();
      _transport?.dispose();
      _transport = null;
    });
    final profiles = _initializeProfiles();
    final active = profiles.isEmpty ? null : _selectActiveProfile(profiles);
    final prompts = _initializePrompts();
    final initial = active == null
        ? _emptySettings()
        : _settingsForProfile(active, hasApiKey: false);
    _bootstrapFuture = Future<void>.microtask(_bootstrap);
    return AgentHostState(
      settings: initial,
      conversations: _repository.listAgentConversations(_workspaceKey),
      prompts: prompts,
      providerProfiles: profiles,
      activeProfileId: active?.id ?? '',
    );
  }

  String _currentWorkspaceKey() {
    final workspace = _repository.readSyncState().workspaceId;
    return workspace.isEmpty ? 'local' : workspace;
  }

  Future<void> _bootstrap() async {
    await _syncKeyAvailability();
    if (!ref.mounted) return;
    final conversations = _repository.listAgentConversations(_workspaceKey);
    final archived = _loadLatestArchivedConversation(conversations);
    state = state.copyWith(
      conversations: conversations,
      providerProfiles: state.providerProfiles,
    );
    if (archived != null && state.messages.isEmpty) {
      _applyArchived(archived);
    }
  }

  Future<void> reconnect() async {
    if (state.awaiting) return;
    state = state.copyWith(error: '');
    if (_transport == null) {
      await ensureStarted();
    } else {
      await _replaceTransport();
    }
  }

  Future<void> retryCredentialSync() async {
    await (_bootstrapFuture ?? Future<void>.value());
    if (!ref.mounted) return;
    await _syncKeyAvailability();
    if (!ref.mounted) return;
    if (_transport != null) await _configureRuntime();
  }

  Future<void> ensureStarted() async {
    final running = _startFuture;
    if (running != null) {
      await running;
      return;
    }
    if (state.started && _transport != null && state.ready) return;
    final future = _startInternal();
    _startFuture = future;
    try {
      await future;
    } finally {
      if (identical(_startFuture, future)) _startFuture = null;
    }
  }

  Future<void> _startInternal() async {
    await (_bootstrapFuture ?? Future<void>.value());
    if (!ref.mounted) return;
    if (_transport == null) {
      _transport = _createTransport();
      if (_clearStorageBeforeNextStart) {
        _clearStorageBeforeNextStart = false;
        try {
          await _transport!.clearBrowserData();
        } catch (_) {
          // A fresh WebView may not have storage yet.
        }
      }
    }
    final keepCredentialError = state.error == '无法读取安全凭据，请重试';
    state = state.copyWith(
      started: true,
      error: keepCredentialError ? state.error : '',
      online: true,
    );
    await _configureRuntime();
  }

  AgentRuntimeTransport _createTransport() {
    final factory = ref.read(agentRuntimeFactoryProvider);
    final generation = ++_generation;
    final profileId = state.activeProfileId;
    final credentialKey = profileId.isEmpty
        ? _legacyCredentialKey(state.settings.provider)
        : _profileCredentialKey(profileId);
    return factory(
      invokeTool: (name, arguments, operationId) {
        if (generation != _generation) {
          throw const AgentToolException('STALE_WORKSPACE', '数据空间已切换');
        }
        return _executor.execute(
          name: name,
          arguments: arguments,
          operationId: _scopedOperationId(operationId),
        );
      },
      onEvent: (event) {
        if (generation == _generation) _handleEvent(event);
      },
      readApiKey: () async {
        if (profileId.isEmpty) return null;
        try {
          if (!state.keyProfileIds.contains(profileId)) return null;
          final profile = _profileById(state.providerProfiles, profileId);
          if (profile == null) return null;
          final currentEndpoint = _endpointOrNull(profile.baseUrl);
          final storedEndpoint = _preferences.getString(
            _profileEndpointKey(profileId),
          );
          if (currentEndpoint == null || storedEndpoint != currentEndpoint) {
            return null;
          }
          return await _credentials.read(credentialKey);
        } catch (_) {
          return null;
        }
      },
    );
  }

  String _profileCredentialKey(String profileId) =>
      'agent.apiKey.profile.$profileId';

  String _profileEndpointKey(String profileId) =>
      'agent.apiKeyEndpoint.profile.$profileId';

  String _legacyCredentialKey(String provider) => 'agent.apiKey.$provider';

  String _legacyEndpointKey(String provider) =>
      'agent.apiKeyEndpoint.$provider';

  String _credentialEndpoint(Uri uri) {
    final scheme = uri.scheme.toLowerCase();
    final host = uri.host.toLowerCase();
    final port = uri.hasPort ? ':${uri.port}' : '';
    return '$scheme://$host$port';
  }

  Future<bool> _configureRuntime() async {
    final transport = _transport;
    if (transport == null) return false;
    final generation = _generation;
    final timezone = DateTime.now().timeZoneName;
    try {
      await transport.configure(
        state.settings.toRuntimeConfig(
          timezone: timezone,
          hasApiKey: state.settings.hasApiKey,
          databaseName: _runtimeDatabaseName(_workspaceKey),
        ),
      );
      if (!ref.mounted || generation != _generation) return false;
      state = state.copyWith(ready: true);
      return true;
    } catch (_) {
      if (!ref.mounted || generation != _generation) return false;
      state = state.copyWith(
        ready: false,
        agentReady: false,
        error: '助手运行时加载失败，请重试',
      );
      return false;
    }
  }

  Future<void> _syncKeyAvailability() async {
    final profiles = state.providerProfiles;
    if (profiles.isEmpty) {
      _legacyMigrationProfileId = '';
      if (!ref.mounted) return;
      final previousCredentialError = state.error == '无法读取安全凭据，请重试';
      state = state.copyWith(
        settings: state.settings.copyWith(hasApiKey: false),
        keyProviders: const {},
        keyProfileIds: const {},
        error: previousCredentialError ? '' : state.error,
      );
      return;
    }
    final available = <String>{};
    var failed = false;
    var legacyResolved = false;
    final migratingId = _legacyMigrationProfileId;
    for (final profile in profiles) {
      try {
        var value = await _credentials.read(_profileCredentialKey(profile.id));
        if ((value == null || value.isEmpty) && profile.id == migratingId) {
          final legacy = await _credentials.read(
            _legacyCredentialKey(profile.preset),
          );
          if (legacy == null || legacy.isEmpty) {
            legacyResolved = true;
          } else {
            final expectedUrl = AgentProviderCatalog.find(
              profile.preset,
            ).baseUrlFor(profile.api);
            final currentEndpoint = _endpointOrNull(profile.baseUrl);
            final expectedEndpoint = _endpointOrNull(expectedUrl);
            final legacyEndpoint = _preferences.getString(
              _legacyEndpointKey(profile.preset),
            );
            final canBindLegacy =
                currentEndpoint != null &&
                ((expectedEndpoint != null &&
                        expectedEndpoint == currentEndpoint) ||
                    (legacyEndpoint != null &&
                        legacyEndpoint == currentEndpoint));
            if (canBindLegacy) {
              try {
                await _preferences.setString(
                  _profileEndpointKey(profile.id),
                  legacyEndpoint ?? currentEndpoint,
                );
                await _credentials.write(
                  _profileCredentialKey(profile.id),
                  legacy,
                );
                value = legacy;
                legacyResolved = true;
              } catch (_) {
                failed = true;
              }
            } else {
              legacyResolved = true;
            }
          }
        } else if (value != null &&
            value.isNotEmpty &&
            profile.id == migratingId) {
          legacyResolved = true;
        }
        if (value != null && value.isNotEmpty) {
          final storedEndpoint = _preferences.getString(
            _profileEndpointKey(profile.id),
          );
          final currentEndpoint = _endpointOrNull(profile.baseUrl);
          if (storedEndpoint != null &&
              currentEndpoint != null &&
              storedEndpoint == currentEndpoint) {
            available.add(profile.id);
          }
        }
      } catch (_) {
        failed = true;
      }
    }
    if (migratingId.isNotEmpty && legacyResolved) {
      await _preferences.remove(_legacyMigrationKey);
      _legacyMigrationProfileId = '';
    }
    if (!ref.mounted) return;
    final activeId = _activeProfileIdFrom(profiles, state.activeProfileId);
    final activeProfile = _profileById(profiles, activeId);
    final hasKey = available.contains(activeId);
    final keys = _keySets(profiles, available);
    if (activeProfile != null && hasKey) {
      await _mirrorLegacyKey(activeProfile);
    }
    if (!ref.mounted) return;
    final previousCredentialError = state.error == '无法读取安全凭据，请重试';
    state = state.copyWith(
      settings: state.settings.copyWith(hasApiKey: hasKey),
      keyProviders: keys.providers,
      keyProfileIds: keys.profiles,
      error: failed
          ? '无法读取安全凭据，请重试'
          : previousCredentialError
          ? ''
          : state.error,
    );
  }

  List<AgentProviderProfileConfig> _initializeProfiles() {
    final raw = _preferences.getString(_profilesKey);
    if (_preferences.containsKey(_profilesKey)) {
      var profiles = _decodeProfiles(raw);
      if (profiles.isEmpty) {
        if ((raw ?? '').trim() == '[]' || !_hasLegacyConfig()) {
          unawaited(_preferences.remove(_legacyMigrationKey));
          return const [];
        }
      } else {
        if (!profiles.any((profile) => profile.enabled)) {
          profiles = [
            profiles.first.copyWith(enabled: true),
            ...profiles.skip(1),
          ];
        }
        var activeId = _preferences.getString(_activeProfileKey) ?? '';
        var active = _profileById(profiles, activeId);
        if (active == null || !active.enabled) {
          active = _selectActiveProfile(profiles, activeId);
        }
        activeId = active.id;
        final migrationMarker =
            _preferences.getString(_legacyMigrationKey) ?? '';
        if (migrationMarker.isNotEmpty) {
          if (_profileById(profiles, migrationMarker) != null) {
            _legacyMigrationProfileId = migrationMarker;
          } else {
            unawaited(_preferences.remove(_legacyMigrationKey));
          }
        }
        if (raw == null ||
            _preferences.getString(_activeProfileKey) != activeId ||
            raw != _encodeProfiles(profiles)) {
          _writeProfilesSync(profiles, activeId, active);
        } else {
          _syncLegacyFromProfileSync(profiles, activeId, active);
        }
        return profiles;
      }
    }

    if (!_hasLegacyConfig()) {
      unawaited(_preferences.setString(_profilesKey, '[]'));
      unawaited(_preferences.setString(_activeProfileKey, ''));
      unawaited(_preferences.remove(_legacyMigrationKey));
      return const [];
    }

    final template = AgentProviderCatalog.find(
      _preferences.getString(_providerKey) ?? 'opencode-go',
    );
    final storedApi = _preferences.getString(_apiKey) ?? template.defaultApi;
    final api = template.apis.contains(storedApi)
        ? storedApi
        : template.defaultApi;
    final storedUrl = (_preferences.getString(_baseUrlKey) ?? '').trim();
    final baseUrl = storedUrl.isEmpty ? template.baseUrlFor(api) : storedUrl;
    final storedModel = _preferences.getString(_modelKey);
    final model = storedModel == null
        ? _defaultModelFor(template.id)
        : storedModel.trim();
    final storedName = (_preferences.getString(_providerNameKey) ?? '').trim();
    final name = storedName.isEmpty ? template.name : _truncate(storedName, 30);
    final models = _modelsFromCustom(
      _readLegacyCustomModels(),
      preset: template.id,
      api: api,
      selectedModel: model,
    );
    final profile = AgentProviderProfileConfig(
      id: _nextProfileId(template.id, const []),
      preset: template.id,
      name: name,
      api: api,
      baseUrl: AgentProviderCatalog.chatBaseUrl(baseUrl, api),
      selectedModel: model,
      models: models,
      enabled: true,
    );
    _legacyMigrationProfileId = profile.id;
    unawaited(_preferences.setString(_legacyMigrationKey, profile.id));
    final next = [profile];
    _writeProfilesSync(next, profile.id, profile);
    return next;
  }

  bool _hasLegacyConfig() {
    return const [
      _providerKey,
      _providerNameKey,
      _apiKey,
      _baseUrlKey,
      _modelKey,
      _customModelsKey,
    ].any(_preferences.containsKey);
  }

  List<AgentProviderProfileConfig> _decodeProfiles(String? raw) {
    if (raw == null || raw.trim().isEmpty) return const [];
    final Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException {
      return const [];
    }
    if (decoded is! List) return const [];
    final result = <AgentProviderProfileConfig>[];
    final seen = <String>{};
    for (final value in decoded) {
      final profile = AgentProviderProfileConfig.fromJson(value);
      if (profile == null || !seen.add(profile.id)) continue;
      final models = _normalizeProfileModels(profile.models);
      var selected = profile.selectedModel.trim();
      if (selected.isNotEmpty &&
          models.every((model) => model.id != selected)) {
        selected = '';
      }
      result.add(
        AgentProviderProfileConfig(
          id: profile.id,
          preset: profile.preset,
          name: profile.name,
          api: profile.api,
          baseUrl: AgentProviderCatalog.chatBaseUrl(
            profile.baseUrl,
            profile.api,
          ),
          selectedModel: selected,
          models: models,
          enabled: profile.enabled,
        ),
      );
      if (result.length >= 100) break;
    }
    return result;
  }

  AgentProviderProfileConfig _selectActiveProfile(
    List<AgentProviderProfileConfig> profiles, [
    String? requestedId,
  ]) {
    if (profiles.isEmpty) {
      throw StateError('助手提供商配置为空');
    }
    final requested = _profileById(profiles, requestedId ?? '');
    if (requested != null && requested.enabled) return requested;
    for (final profile in profiles) {
      if (profile.enabled) return profile;
    }
    return profiles.first;
  }

  String _activeProfileIdFrom(
    List<AgentProviderProfileConfig> profiles,
    String requestedId,
  ) {
    return _selectActiveProfile(profiles, requestedId).id;
  }

  AgentProviderProfileConfig? _profileById(
    List<AgentProviderProfileConfig> profiles,
    String id,
  ) {
    for (final profile in profiles) {
      if (profile.id == id) return profile;
    }
    return null;
  }

  AgentProviderProfileConfig? _activeProfile() {
    final active = _profileById(state.providerProfiles, state.activeProfileId);
    return active ??
        (state.providerProfiles.isEmpty
            ? null
            : _selectActiveProfile(state.providerProfiles));
  }

  List<AgentPromptItem> _initializePrompts() {
    final raw = _preferences.getString(_promptsKey);
    final seeded =
        _preferences.getString(_promptsSeededKey) == _promptsSeededValue;
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    final prompts = AgentPromptRules.prepare(
      raw: raw,
      seeded: seeded,
      now: now,
    );
    final encoded = jsonEncode([for (final prompt in prompts) prompt.toJson()]);
    if (!seeded || encoded != raw) {
      unawaited(_preferences.setString(_promptsKey, encoded));
      unawaited(_preferences.setString(_promptsSeededKey, _promptsSeededValue));
    }
    return prompts;
  }

  AgentModelSettings _settingsForProfile(
    AgentProviderProfileConfig profile, {
    required bool hasApiKey,
  }) {
    final enabledRaw = _preferences.getStringList(_enabledToolsKey);
    final enabled = enabledRaw == null
        ? AgentToolCatalog.names
        : enabledRaw.where(AgentToolCatalog.names.contains).toSet();
    return AgentModelSettings(
      provider: profile.preset,
      providerName: profile.name,
      api: profile.api,
      baseUrl: profile.baseUrl,
      model: profile.selectedModel,
      thinkingLevel: _normalizedThinking(_preferences.getString(_thinkingKey)),
      promptTemplate: _preferences.getString(_promptKey) ?? '',
      enabledTools: enabled,
      customModels: [
        for (final model in profile.models)
          AgentCustomModel(
            provider: profile.preset,
            api: profile.api,
            id: model.id,
            name: model.displayName,
          ),
      ],
      hasApiKey: hasApiKey,
    );
  }

  AgentModelSettings _emptySettings() {
    final enabledRaw = _preferences.getStringList(_enabledToolsKey);
    final enabled = enabledRaw == null
        ? AgentToolCatalog.names
        : enabledRaw.where(AgentToolCatalog.names.contains).toSet();
    return AgentModelSettings(
      providerName: '',
      baseUrl: '',
      model: '',
      thinkingLevel: _normalizedThinking(_preferences.getString(_thinkingKey)),
      promptTemplate: _preferences.getString(_promptKey) ?? '',
      enabledTools: enabled,
      customModels: const [],
      hasApiKey: false,
    );
  }

  String _defaultModelFor(String provider) {
    return provider == 'opencode-go' ? 'deepseek-v4.1-flash' : '';
  }

  String _normalizedThinking(String? value) {
    return value != null && _thinkingLevels.contains(value) ? value : 'medium';
  }

  Future<bool> saveSettings({
    required String provider,
    required String api,
    required String baseUrl,
    required String model,
    required String thinkingLevel,
    required String promptTemplate,
    String apiKey = '',
    List<AgentCustomModel>? customModels,
  }) async {
    await (_bootstrapFuture ?? Future<void>.value());
    if (!ref.mounted) return false;
    final template = AgentProviderCatalog.find(provider);
    if (!template.apis.contains(api)) {
      state = state.copyWith(error: '接口协议不受当前提供商支持');
      return false;
    }
    if (!_thinkingLevels.contains(thinkingLevel)) {
      state = state.copyWith(error: '思考程度参数无效');
      return false;
    }
    final normalizedUrl = AgentProviderCatalog.chatBaseUrl(baseUrl, api);
    final uri = _parseApiUrl(normalizedUrl);
    if (uri == null) {
      state = state.copyWith(error: '模型 API 地址格式不正确');
      return false;
    }
    final normalizedModel = model.trim();
    if (normalizedModel.isEmpty) {
      state = state.copyWith(error: '模型 ID 不能为空');
      return false;
    }
    final promptError = AgentPromptTemplate.validate(promptTemplate);
    if (promptError != null) {
      state = state.copyWith(error: promptError);
      return false;
    }
    final normalizedPrompt = promptTemplate.trim();
    final normalizedCustom = _normalizeCustomModels(
      customModels ?? state.settings.customModels,
    );
    final profiles = state.providerProfiles;
    final previousActiveId = state.activeProfileId;
    AgentProviderProfileConfig? existing;
    for (final candidate in profiles) {
      if (candidate.preset != template.id || !candidate.enabled) continue;
      if (candidate.id == previousActiveId) {
        existing = candidate;
        break;
      }
      existing ??= candidate;
    }
    final targetId = existing?.id ?? _nextProfileId(template.id, profiles);
    final List<AgentProfileModel> targetModels;
    if (customModels != null ||
        existing == null ||
        existing.id == previousActiveId) {
      targetModels = _modelsFromCustom(
        normalizedCustom,
        preset: template.id,
        api: api,
        selectedModel: normalizedModel,
      );
    } else {
      targetModels = _normalizeProfileModels([
        ...existing.models,
        ..._modelsFromCustom(
          normalizedCustom,
          preset: template.id,
          api: api,
          selectedModel: normalizedModel,
        ),
      ]);
    }
    final previous = state.settings;
    final credentialKey = _profileCredentialKey(targetId);
    final trimmedKey = apiKey.trim();
    final trustedKey = state.keyProfileIds.contains(targetId);
    final endpoint = _credentialEndpoint(uri);
    final storedEndpoint = _preferences.getString(
      _profileEndpointKey(targetId),
    );
    if (trimmedKey.isNotEmpty) {
      await _preferences.setString(_profileEndpointKey(targetId), endpoint);
      try {
        await _credentials.write(credentialKey, trimmedKey);
      } catch (_) {
        _invalidateProfileKeyState(targetId);
        if (ref.mounted) {
          state = state.copyWith(error: '无法写入安全凭据，请重试');
        }
        return false;
      }
    }
    final bool hasKey;
    try {
      hasKey = (await _credentials.read(credentialKey))?.isNotEmpty == true;
    } catch (_) {
      if (trimmedKey.isNotEmpty) _invalidateProfileKeyState(targetId);
      if (ref.mounted) {
        state = state.copyWith(error: '无法读取安全凭据，请重试');
      }
      return false;
    }
    if (trimmedKey.isEmpty && hasKey && storedEndpoint != endpoint) {
      if (ref.mounted) {
        state = state.copyWith(error: '模型 API 地址已变更，请重新填写 API Key');
      }
      return false;
    }
    if (trimmedKey.isEmpty && hasKey && !trustedKey) {
      if (ref.mounted) {
        state = state.copyWith(error: '请重新填写 API Key');
      }
      return false;
    }
    final AgentProviderProfileConfig target;
    if (existing == null) {
      target = AgentProviderProfileConfig(
        id: targetId,
        preset: template.id,
        name: template.name,
        api: api,
        baseUrl: normalizedUrl,
        selectedModel: normalizedModel,
        models: targetModels,
        enabled: true,
      );
    } else {
      target = existing.copyWith(
        api: api,
        baseUrl: normalizedUrl,
        selectedModel: normalizedModel,
        models: targetModels,
      );
    }
    final profilesNext = existing == null
        ? [...profiles, target]
        : [
            for (final profile in profiles)
              if (profile.id == target.id) target else profile,
          ];
    await _writeProfilesAsync(profilesNext, target.id, target);
    await _preferences.setString(_thinkingKey, thinkingLevel);
    await _preferences.setString(_promptKey, normalizedPrompt);
    if (hasKey) {
      await _mirrorLegacyKey(target);
    } else {
      await _preferences.remove(_profileEndpointKey(target.id));
    }
    if (!ref.mounted) return false;
    _modelsTimeout?.cancel();
    final keyProfileIds = {...state.keyProfileIds};
    if (hasKey) {
      keyProfileIds.add(target.id);
    } else {
      keyProfileIds.remove(target.id);
    }
    final keys = _keySets(profilesNext, keyProfileIds);
    state = state.copyWith(
      settings: _settingsForProfile(target, hasApiKey: hasKey),
      providerProfiles: profilesNext,
      activeProfileId: target.id,
      keyProfileIds: keys.profiles,
      keyProviders: keys.providers,
      error: '',
      approval: null,
      modelsLoading: false,
      modelsError: '',
    );
    if (_transport != null) {
      final identityChanged =
          previousActiveId != target.id ||
          previous.provider != target.preset ||
          previous.api != target.api ||
          previous.baseUrl != target.baseUrl ||
          trimmedKey.isNotEmpty;
      if (identityChanged) {
        await _replaceTransport();
      } else {
        await _configureRuntime();
      }
    }
    return true;
  }

  Future<AgentProviderProfileConfig?> addProviderProfile({
    required String preset,
    required String api,
    required String name,
  }) async {
    await (_bootstrapFuture ?? Future<void>.value());
    if (!ref.mounted) return null;
    AgentProviderProfile? template;
    for (final provider in AgentProviderCatalog.providers) {
      if (provider.id == preset) {
        template = provider;
        break;
      }
    }
    if (template == null) {
      state = state.copyWith(error: '提供商模板不存在');
      return null;
    }
    if (!template.apis.contains(api)) {
      state = state.copyWith(error: '接口协议不受当前提供商支持');
      return null;
    }
    final trimmedName = name.trim();
    if (trimmedName.isEmpty) {
      state = state.copyWith(error: '名称不能为空');
      return null;
    }
    if (trimmedName.length > 30) {
      state = state.copyWith(error: '名称不能超过 30 个字符');
      return null;
    }
    final uniqueName = _uniqueProfileName(state.providerProfiles, trimmedName);
    final profile = AgentProviderProfileConfig(
      id: _nextProfileId(template.id, state.providerProfiles),
      preset: template.id,
      name: uniqueName,
      api: api,
      baseUrl: template.baseUrlFor(api),
      selectedModel: '',
      models: const [],
      enabled: true,
    );
    final profilesNext = [...state.providerProfiles, profile];
    await _writeProfilesAsync(profilesNext, profile.id, profile);
    if (!ref.mounted) return null;
    final keys = _keySets(profilesNext, state.keyProfileIds);
    state = state.copyWith(
      settings: _settingsForProfile(profile, hasApiKey: false),
      providerProfiles: profilesNext,
      activeProfileId: profile.id,
      keyProviders: keys.providers,
      keyProfileIds: keys.profiles,
      error: '',
      approval: null,
      models: const {},
      modelsLoading: false,
      modelsError: '',
    );
    if (_transport != null) await _replaceTransport();
    return profile;
  }

  Future<bool> updateProviderProfile({
    required String profileId,
    required String name,
    required String api,
    required String baseUrl,
    required String model,
    required List<AgentProfileModel> models,
    String apiKey = '',
    bool allowEmptyModels = false,
  }) async {
    await (_bootstrapFuture ?? Future<void>.value());
    if (!ref.mounted) return false;
    final existing = _profileById(state.providerProfiles, profileId);
    if (existing == null) {
      state = state.copyWith(error: '提供商不存在');
      return false;
    }
    final template = AgentProviderCatalog.find(existing.preset);
    final normalizedName = name.trim();
    if (normalizedName.isEmpty || normalizedName.length > 30) {
      state = state.copyWith(
        error: normalizedName.isEmpty ? '名称不能为空' : '名称不能超过 30 个字符',
      );
      return false;
    }
    if (!template.apis.contains(api)) {
      state = state.copyWith(error: '接口协议不受当前提供商支持');
      return false;
    }
    final normalizedUrl = AgentProviderCatalog.chatBaseUrl(baseUrl, api);
    final uri = _parseApiUrl(normalizedUrl);
    if (uri == null) {
      state = state.copyWith(error: '模型 API 地址格式不正确');
      return false;
    }
    final cleanModels = _normalizeProfileModels(models);
    if (cleanModels.isEmpty && !allowEmptyModels) {
      state = state.copyWith(error: '请先添加至少一个模型');
      return false;
    }
    var selected = '';
    if (cleanModels.isNotEmpty) {
      selected = model.trim();
      if (selected.isEmpty ||
          cleanModels.every((item) => item.id != selected)) {
        selected = cleanModels.first.id;
      }
    }
    final credentialKey = _profileCredentialKey(profileId);
    final trimmedKey = apiKey.trim();
    final trustedKey = state.keyProfileIds.contains(profileId);
    final endpoint = _credentialEndpoint(uri);
    final storedEndpoint = _preferences.getString(
      _profileEndpointKey(profileId),
    );
    if (trimmedKey.isNotEmpty) {
      await _preferences.setString(_profileEndpointKey(profileId), endpoint);
      try {
        await _credentials.write(credentialKey, trimmedKey);
      } catch (_) {
        _invalidateProfileKeyState(profileId);
        if (ref.mounted) {
          state = state.copyWith(error: '无法写入安全凭据，请重试');
        }
        return false;
      }
    }
    final bool hasKey;
    try {
      hasKey = (await _credentials.read(credentialKey))?.isNotEmpty == true;
    } catch (_) {
      if (trimmedKey.isNotEmpty) _invalidateProfileKeyState(profileId);
      if (ref.mounted) {
        state = state.copyWith(error: '无法读取安全凭据，请重试');
      }
      return false;
    }
    if (!hasKey) {
      state = state.copyWith(error: '请填写 API Key');
      return false;
    }
    if (trimmedKey.isEmpty && storedEndpoint != endpoint) {
      state = state.copyWith(error: '模型 API 地址已变更，请重新填写 API Key');
      return false;
    }
    if (trimmedKey.isEmpty && !trustedKey) {
      state = state.copyWith(error: '请重新填写 API Key');
      return false;
    }
    final updated = existing.copyWith(
      name: normalizedName,
      api: api,
      baseUrl: normalizedUrl,
      selectedModel: selected,
      models: cleanModels,
    );
    final profilesNext = [
      for (final profile in state.providerProfiles)
        if (profile.id == profileId) updated else profile,
    ];
    final activeId = state.activeProfileId;
    final activeProfile = activeId == profileId
        ? updated
        : _selectActiveProfile(profilesNext, activeId);
    await _writeProfilesAsync(profilesNext, activeId, activeProfile);
    if (activeId == profileId) await _mirrorLegacyKey(updated);
    if (!ref.mounted) return false;
    final keyProfileIds = {...state.keyProfileIds, profileId};
    final keys = _keySets(profilesNext, keyProfileIds);
    final previous = state.settings;
    if (activeId == profileId) {
      _modelsTimeout?.cancel();
      state = state.copyWith(
        settings: _settingsForProfile(updated, hasApiKey: true),
        providerProfiles: profilesNext,
        keyProviders: keys.providers,
        keyProfileIds: keys.profiles,
        error: '',
        approval: null,
        modelsLoading: false,
        modelsError: '',
      );
      if (_transport != null) {
        final identityChanged =
            previous.provider != updated.preset ||
            previous.api != updated.api ||
            previous.baseUrl != updated.baseUrl ||
            trimmedKey.isNotEmpty;
        if (identityChanged) {
          await _replaceTransport();
        } else {
          await _configureRuntime();
        }
      }
    } else {
      state = state.copyWith(
        providerProfiles: profilesNext,
        keyProviders: keys.providers,
        keyProfileIds: keys.profiles,
        error: '',
      );
    }
    return true;
  }

  Future<bool> selectProviderProfile(String profileId) async {
    await (_bootstrapFuture ?? Future<void>.value());
    if (!ref.mounted) return false;
    final target = _profileById(state.providerProfiles, profileId);
    if (target == null) {
      state = state.copyWith(error: '提供商不存在');
      return false;
    }
    if (!target.enabled) {
      state = state.copyWith(error: '请先启用该提供商');
      return false;
    }
    if (state.activeProfileId == profileId) {
      state = state.copyWith(error: '');
      return true;
    }
    await _writeProfilesAsync(state.providerProfiles, profileId, target);
    if (!ref.mounted) return false;
    final hasKey = state.keyProfileIds.contains(profileId);
    _modelsTimeout?.cancel();
    state = state.copyWith(
      settings: _settingsForProfile(target, hasApiKey: hasKey),
      activeProfileId: profileId,
      error: '',
      approval: null,
      models: const {},
      modelsLoading: false,
      modelsError: '',
    );
    if (hasKey) await _mirrorLegacyKey(target);
    if (_transport != null) await _replaceTransport();
    return true;
  }

  Future<bool> selectProfileModel(String profileId, String modelId) async {
    await (_bootstrapFuture ?? Future<void>.value());
    if (!ref.mounted) return false;
    final target = _profileById(state.providerProfiles, profileId);
    if (target == null) {
      state = state.copyWith(error: '提供商不存在');
      return false;
    }
    if (!target.enabled) {
      state = state.copyWith(error: '该提供商已停用');
      return false;
    }
    final normalized = modelId.trim();
    if (normalized.isEmpty || target.model(normalized) == null) {
      state = state.copyWith(error: '模型不在当前提供商列表中');
      return false;
    }
    final updatedTarget = target.selectedModel == normalized
        ? target
        : target.copyWith(selectedModel: normalized);
    final previousActiveId = state.activeProfileId;
    final profilesNext = [
      for (final profile in state.providerProfiles)
        if (profile.id == profileId) updatedTarget else profile,
    ];
    final hasKey = state.keyProfileIds.contains(profileId);
    if (previousActiveId != profileId) {
      await _writeProfilesAsync(profilesNext, profileId, updatedTarget);
      if (!ref.mounted) return false;
      _modelsTimeout?.cancel();
      state = state.copyWith(
        settings: _settingsForProfile(updatedTarget, hasApiKey: hasKey),
        providerProfiles: profilesNext,
        activeProfileId: profileId,
        error: '',
        approval: null,
        models: const {},
        modelsLoading: false,
        modelsError: '',
      );
      if (hasKey) await _mirrorLegacyKey(updatedTarget);
      if (_transport != null) await _replaceTransport();
    } else {
      await _writeProfilesAsync(profilesNext, profileId, updatedTarget);
      if (!ref.mounted) return false;
      state = state.copyWith(
        settings: state.settings.copyWith(model: normalized),
        providerProfiles: profilesNext,
        error: '',
      );
      if (_transport != null) await _configureRuntime();
    }
    if (!hasKey) {
      if (ref.mounted) {
        state = state.copyWith(error: '「${updatedTarget.name}」还没有填写 API Key');
      }
      return false;
    }
    return true;
  }

  Future<bool> setProviderEnabled(String profileId, bool enabled) async {
    final target = _profileById(state.providerProfiles, profileId);
    if (target == null) {
      state = state.copyWith(error: '提供商不存在');
      return false;
    }
    if (!enabled &&
        target.enabled &&
        state.providerProfiles.where((profile) => profile.enabled).length <=
            1) {
      state = state.copyWith(error: '至少保留一个启用的提供商');
      return false;
    }
    final profilesNext = [
      for (final profile in state.providerProfiles)
        if (profile.id == profileId)
          profile.copyWith(enabled: enabled)
        else
          profile,
    ];
    var nextActiveId = state.activeProfileId;
    if (!enabled && nextActiveId == profileId) {
      nextActiveId = _selectActiveProfile(profilesNext, '').id;
    }
    final currentActive = _profileById(profilesNext, nextActiveId);
    if (currentActive == null || !currentActive.enabled) {
      nextActiveId = _selectActiveProfile(profilesNext, '').id;
    }
    final activeProfile = _selectActiveProfile(profilesNext, nextActiveId);
    await _writeProfilesAsync(profilesNext, activeProfile.id, activeProfile);
    if (!ref.mounted) return false;
    final activeChanged = state.activeProfileId != activeProfile.id;
    state = state.copyWith(
      settings: activeChanged
          ? _settingsForProfile(
              activeProfile,
              hasApiKey: state.keyProfileIds.contains(activeProfile.id),
            )
          : state.settings,
      providerProfiles: profilesNext,
      activeProfileId: activeProfile.id,
      error: '',
      approval: activeChanged ? null : state.approval,
      models: activeChanged ? const {} : state.models,
      modelsLoading: activeChanged ? false : state.modelsLoading,
      modelsError: activeChanged ? '' : state.modelsError,
    );
    if (activeChanged) {
      if (state.keyProfileIds.contains(activeProfile.id)) {
        await _mirrorLegacyKey(activeProfile);
      }
      if (_transport != null) await _replaceTransport();
    }
    return true;
  }

  Future<void> saveThinking(String level) async {
    if (!_thinkingLevels.contains(level)) return;
    await _preferences.setString(_thinkingKey, level);
    if (!ref.mounted) return;
    state = state.copyWith(
      settings: state.settings.copyWith(thinkingLevel: level),
    );
    if (_transport != null) await _configureRuntime();
  }

  Future<void> selectModel(String model) async {
    final normalized = model.trim();
    if (normalized.isEmpty) return;
    final profile = _activeProfile();
    if (profile != null) {
      final models = profile.model(normalized) == null
          ? _normalizeProfileModels([
              ...profile.models,
              AgentProfileModel(id: normalized, name: normalized),
            ])
          : profile.models;
      final updated = profile.copyWith(
        selectedModel: normalized,
        models: models,
      );
      final profilesNext = [
        for (final item in state.providerProfiles)
          if (item.id == updated.id) updated else item,
      ];
      await _writeProfilesAsync(profilesNext, updated.id, updated);
      if (!ref.mounted) return;
      state = state.copyWith(
        settings: state.settings.copyWith(model: normalized),
        providerProfiles: profilesNext,
        error: '',
      );
      if (_transport != null) await _configureRuntime();
      return;
    }
    await _preferences.setString(_modelKey, normalized);
    if (!ref.mounted) return;
    state = state.copyWith(
      settings: state.settings.copyWith(model: normalized),
      error: '',
    );
    if (_transport != null) await _configureRuntime();
  }

  Future<bool> savePromptTemplate(String template) async {
    final validation = AgentPromptTemplate.validate(template);
    if (validation != null) {
      state = state.copyWith(error: validation);
      return false;
    }
    final normalized = template.trim();
    await _preferences.setString(_promptKey, normalized);
    if (!ref.mounted) return false;
    state = state.copyWith(
      settings: state.settings.copyWith(promptTemplate: normalized),
      error: '',
    );
    if (_transport != null) await _configureRuntime();
    return true;
  }

  Future<String?> addPrompt(String label, String content) async {
    final validation = AgentPromptRules.validate(label, content);
    if (validation != null) return validation;
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    final prompt = AgentPromptItem(
      id: _nextPromptId(now),
      label: label.trim(),
      content: content.trim(),
      createdAt: now,
      updatedAt: now,
    );
    await _persistPrompts([...state.prompts, prompt]);
    return null;
  }

  Future<String?> updatePrompt(String id, String label, String content) async {
    final validation = AgentPromptRules.validate(label, content);
    if (validation != null) return validation;
    final index = state.prompts.indexWhere((prompt) => prompt.id == id);
    if (index < 0) return '提示词不存在';
    final previous = state.prompts[index];
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    final updated = previous.copyWith(
      label: label.trim(),
      content: content.trim(),
      updatedAt: now > previous.updatedAt ? now : previous.updatedAt,
    );
    final prompts = [...state.prompts]..[index] = updated;
    await _persistPrompts(prompts);
    return null;
  }

  Future<bool> deletePrompt(String id) async {
    if (state.prompts.every((prompt) => prompt.id != id)) return false;
    await _persistPrompts(
      state.prompts.where((prompt) => prompt.id != id).toList(growable: false),
    );
    return true;
  }

  Future<void> saveEnabledTools(Set<String> tools) async {
    final normalized = AgentToolCatalog.tools
        .map((tool) => tool.name)
        .where(tools.contains)
        .toList(growable: false);
    await _preferences.setStringList(_enabledToolsKey, normalized);
    if (!ref.mounted) return;
    state = state.copyWith(
      settings: state.settings.copyWith(enabledTools: normalized.toSet()),
    );
    if (_transport != null) await _configureRuntime();
  }

  Future<bool> clearApiKey() async {
    await (_bootstrapFuture ?? Future<void>.value());
    if (!ref.mounted) return false;
    final profile = _activeProfile();
    if (profile == null) {
      state = state.copyWith(error: '提供商不存在');
      return false;
    }
    try {
      await _credentials.delete(_profileCredentialKey(profile.id));
      await _credentials.delete(_legacyCredentialKey(profile.preset));
    } catch (_) {
      if (ref.mounted) {
        state = state.copyWith(error: '无法清除安全凭据，请重试');
      }
      return false;
    }
    await _preferences.remove(_profileEndpointKey(profile.id));
    await _preferences.remove(_legacyEndpointKey(profile.preset));
    if (!ref.mounted) return false;
    final keyProfileIds = {...state.keyProfileIds}..remove(profile.id);
    final keys = _keySets(state.providerProfiles, keyProfileIds);
    state = state.copyWith(
      settings: state.settings.copyWith(hasApiKey: false),
      keyProviders: keys.providers,
      keyProfileIds: keys.profiles,
      error: '',
      approval: null,
    );
    if (_transport != null) await _replaceTransport();
    return true;
  }

  Future<void> send(String text) async {
    final content = text.trim();
    if (content.isEmpty || state.awaiting) return;
    final workspace = _workspaceKey;
    await ensureStarted();
    if (!ref.mounted || workspace != _workspaceKey || state.awaiting) return;
    if (!state.online) {
      state = state.copyWith(error: '网络不可用，恢复连接后可继续。');
      return;
    }
    if (!state.settings.hasApiKey) {
      state = state.copyWith(error: '请先在助手设置中配置 API Key');
      return;
    }
    if (state.settings.model.trim().isEmpty) {
      state = state.copyWith(error: '请先在助手设置中配置模型');
      return;
    }
    if (!state.ready) {
      state = state.copyWith(error: '助手运行时尚未就绪，请重试');
      return;
    }
    if (_openingConversationId != null) {
      state = state.copyWith(error: '正在切换助手会话，请稍候再发送');
      return;
    }
    if (state.showingArchivedSnapshot &&
        (_runtimeConversationId.isEmpty ||
            _runtimeConversationId == state.conversationId)) {
      state = state.copyWith(error: '正在恢复助手会话，请稍候再发送');
      return;
    }
    if (_awaitingFreshConversation) {
      state = state.copyWith(error: '正在准备新会话，请稍候再发送');
      return;
    }
    if (state.conversationId.isNotEmpty && !state.agentReady) {
      state = state.copyWith(error: '助手会话尚未就绪，请稍候再发送');
      return;
    }
    final requestId =
        'req-${DateTime.now().microsecondsSinceEpoch}-${++_requestSequence}';
    _activeRequestId = requestId;
    _lastSentText = content;
    final baseMessages = state.showingArchivedSnapshot
        ? const <AgentChatMessage>[]
        : state.messages;
    _stopRequested = false;
    _forkedFromArchive = false;
    state = state.copyWith(
      awaiting: true,
      error: '',
      messages: [
        ...baseMessages,
        AgentChatMessage(id: 'local-$requestId', user: true, text: content),
      ],
      streamingText: '',
      streamingThinking: '',
      streamingToolCalls: const [],
      streamingMarkdown: null,
      status: 'submitted',
      approval: null,
      restorableDraft: '',
      conversationId: state.showingArchivedSnapshot
          ? _runtimeConversationId
          : state.conversationId,
      showingArchivedSnapshot: false,
    );
    final generation = _generation;
    try {
      final transport = _transport;
      if (transport == null) throw StateError('助手未启动');
      await transport.sendPrompt(content, requestId);
    } catch (_) {
      if (!ref.mounted ||
          generation != _generation ||
          _activeRequestId != requestId ||
          !state.awaiting) {
        return;
      }
      _activeRequestId = '';
      _lastSentText = '';
      state = state.copyWith(
        awaiting: false,
        ready: false,
        agentReady: false,
        status: 'failed',
        messages: baseMessages,
        error: '助手连接中断，请重新连接后发送',
        restorableDraft: content,
      );
    }
  }

  Future<void> stop() async {
    _stopRequested = true;
    _lastSentText = '';
    state = state.copyWith(
      awaiting: false,
      status: 'stopped',
      approval: null,
      restorableDraft: '',
    );
    await _transport?.stop();
  }

  Future<void> newConversation() async {
    await ensureStarted();
    final previousConversationId = state.conversationId.isNotEmpty
        ? state.conversationId
        : _runtimeConversationId;
    _activeRequestId = '';
    _lastSentText = '';
    _stopRequested = false;
    _forkedFromArchive = false;
    _awaitingFreshConversation = true;
    _replacedConversationId = previousConversationId;
    _openingConversationId = null;
    _runtimeConversationId = '';
    state = state.copyWith(
      awaiting: false,
      approval: null,
      messages: const [],
      streamingText: '',
      streamingThinking: '',
      streamingToolCalls: const [],
      streamingMarkdown: null,
      markdown: const {},
      status: 'idle',
      conversationId: '',
      showingArchivedSnapshot: false,
      error: '',
      restorableDraft: '',
    );
    try {
      await _transport?.newConversation();
    } catch (_) {
      if (!ref.mounted) return;
      _awaitingFreshConversation = false;
      _replacedConversationId = '';
      state = state.copyWith(error: '无法创建新会话，请重试');
    }
  }

  Future<void> requestHistory() async {
    await ensureStarted();
    await _transport?.requestHistory();
    if (!ref.mounted) return;
    state = state.copyWith(
      conversations: _repository.listAgentConversations(_workspaceKey),
    );
  }

  Future<void> requestModels() async {
    await ensureStarted();
    if (!state.settings.hasApiKey) {
      state = state.copyWith(
        modelsLoading: false,
        modelsError: '请先保存 API Key，再刷新模型列表',
      );
      return;
    }
    _modelsTimeout?.cancel();
    state = state.copyWith(modelsLoading: true, modelsError: '');
    try {
      await _transport?.requestModels();
    } catch (_) {
      if (ref.mounted) {
        state = state.copyWith(
          modelsLoading: false,
          modelsError: '无法发起模型列表请求，请重试',
        );
      }
      return;
    }
    _modelsTimeout = Timer(const Duration(seconds: 20), () {
      if (!ref.mounted || !state.modelsLoading) return;
      state = state.copyWith(
        modelsLoading: false,
        modelsError: '模型列表刷新超时，请检查网络后重试',
      );
    });
  }

  Future<void> openConversation(String id) async {
    if (id.isEmpty) return;
    await ensureStarted();
    if (id == state.conversationId &&
        !state.showingArchivedSnapshot &&
        state.agentReady) {
      return;
    }
    _activeRequestId = '';
    _lastSentText = '';
    _stopRequested = false;
    _forkedFromArchive = false;
    _awaitingFreshConversation = false;
    _replacedConversationId = '';
    _openingConversationId = id;
    _runtimeConversationId = '';
    final archived = _loadStoredConversation(id);
    state = state.copyWith(
      awaiting: false,
      agentReady: false,
      approval: null,
      conversationId: id,
      messages: archived?.messages ?? const [],
      streamingText: '',
      streamingThinking: '',
      streamingToolCalls: const [],
      streamingMarkdown: null,
      markdown: const {},
      status: 'idle',
      showingArchivedSnapshot: archived != null,
      error: '',
      restorableDraft: '',
    );
    await _transport?.openConversation(id);
  }

  Future<void> renameConversation(String id, String title) async {
    await ensureStarted();
    try {
      _repository.renameAgentConversation(
        id: id,
        workspaceKey: _workspaceKey,
        title: title,
      );
    } on TaskValidationException catch (error) {
      if (ref.mounted) {
        state = state.copyWith(error: error.message);
      }
      return;
    }
    await _transport?.renameConversation(id, title);
    if (!ref.mounted) return;
    state = state.copyWith(
      conversations: _repository.listAgentConversations(_workspaceKey),
      error: '',
    );
  }

  Future<void> deleteConversation(String id) async {
    await ensureStarted();
    try {
      _repository.deleteAgentConversation(id: id, workspaceKey: _workspaceKey);
    } on TaskValidationException catch (error) {
      if (ref.mounted) state = state.copyWith(error: error.message);
      return;
    }
    _suppressedConversationIds.add(id);
    final deletingCurrent = id == state.conversationId;
    if (deletingCurrent) {
      _activeRequestId = '';
      _lastSentText = '';
      _stopRequested = false;
      _forkedFromArchive = false;
      _awaitingFreshConversation = true;
      _replacedConversationId = id;
      _openingConversationId = null;
      _runtimeConversationId = '';
    }
    state = state.copyWith(
      conversations: _repository.listAgentConversations(_workspaceKey),
      messages: deletingCurrent ? const [] : state.messages,
      conversationId: deletingCurrent ? '' : state.conversationId,
      streamingText: deletingCurrent ? '' : state.streamingText,
      streamingThinking: deletingCurrent ? '' : state.streamingThinking,
      streamingToolCalls: deletingCurrent ? const [] : state.streamingToolCalls,
      streamingMarkdown: deletingCurrent ? null : state.streamingMarkdown,
      markdown: deletingCurrent ? const {} : state.markdown,
      showingArchivedSnapshot: deletingCurrent
          ? false
          : state.showingArchivedSnapshot,
      approval: deletingCurrent ? null : state.approval,
      error: '',
    );
    await _transport?.deleteConversation(id);
  }

  Future<void> approve(String operationId, bool allow) async {
    if (state.approval?.operationId != operationId) return;
    if (!_approvalMatchesCurrentConversation(operationId)) {
      state = state.copyWith(approval: null);
      return;
    }
    state = state.copyWith(approval: null);
    await _transport?.approve(operationId, allow);
  }

  void clearRestorableDraft() {
    if (!ref.mounted || state.restorableDraft.isEmpty) return;
    state = state.copyWith(restorableDraft: '');
  }

  Future<void> resetForWorkspace() async {
    final next = _currentWorkspaceKey();
    if (next == _workspaceKey) return;
    _workspaceKey = next;
    _workspaceScope = _hashKey(next);
    _modelsTimeout?.cancel();
    final previous = _transport;
    final wasStarted = state.started;
    _transport = null;
    _generation++;
    _activeRequestId = '';
    _suppressedConversationIds.clear();
    _forkedDeletedConversationIds.clear();
    _stopRequested = false;
    _forkedFromArchive = false;
    _awaitingFreshConversation = false;
    _replacedConversationId = '';
    _openingConversationId = null;
    _runtimeConversationId = '';
    if (previous != null) {
      try {
        await previous.clearBrowserData();
      } catch (_) {
        // The next runtime uses a workspace-specific database name regardless.
      } finally {
        previous.dispose();
      }
    } else {
      _clearStorageBeforeNextStart = true;
    }
    if (!ref.mounted) return;
    final conversations = _repository.listAgentConversations(_workspaceKey);
    state = AgentHostState(
      settings: state.settings,
      conversations: conversations,
      prompts: state.prompts,
      keyProviders: state.keyProviders,
      keyProfileIds: state.keyProfileIds,
      providerProfiles: state.providerProfiles,
      activeProfileId: state.activeProfileId,
      online: state.online,
      error: '',
    );
    final archived = _loadLatestArchivedConversation(conversations);
    if (archived != null) _applyArchived(archived);
    if (previous != null && wasStarted) {
      _transport = _createTransport();
      state = state.copyWith(started: true);
      await _configureRuntime();
    }
  }

  Future<void> _replaceTransport({bool clearStorage = false}) async {
    final old = _transport;
    _transport = null;
    _generation++;
    _activeRequestId = '';
    _openingConversationId = null;
    _forkedFromArchive = false;
    _awaitingFreshConversation = false;
    _replacedConversationId = '';
    _forkedDeletedConversationIds.clear();
    if (old != null) {
      try {
        if (clearStorage) await old.clearBrowserData();
      } catch (_) {
        // Disposal below still aborts in-flight requests.
      } finally {
        old.dispose();
      }
    }
    if (!ref.mounted) return;
    if (state.started) {
      _transport = _createTransport();
      state = state.copyWith(
        started: true,
        ready: false,
        agentReady: false,
        awaiting: false,
        approval: null,
        status: 'idle',
        streamingText: '',
        streamingThinking: '',
        streamingToolCalls: const [],
        streamingMarkdown: null,
      );
      await _configureRuntime();
    }
  }

  AgentRuntimeTransport? get transport => _transport;

  void _handleEvent(Map<String, dynamic> event) {
    if (!ref.mounted) return;
    final type = event['type'] as String? ?? '';
    switch (type) {
      case 'ready':
        state = state.copyWith(ready: true);
      case 'agentConnectivity':
        state = state.copyWith(online: event['online'] == true);
      case 'agentTaskChanged':
        ref.read(taskControllerProvider.notifier).refresh();
        ref.read(organizerControllerProvider.notifier).refresh();
      case 'agentReady':
        final conversationId = event['conversationId'] as String? ?? '';
        if (conversationId.isNotEmpty) {
          if (_awaitingFreshConversation) {
            _awaitingFreshConversation = false;
            _replacedConversationId = '';
            _openingConversationId = conversationId;
          }
          _runtimeConversationId = conversationId;
        }
        state = state.copyWith(
          agentReady: true,
          ready: true,
          awaiting: state.awaiting && _activeRequestId.isNotEmpty,
          conversationId:
              state.showingArchivedSnapshot || conversationId.isEmpty
              ? state.conversationId
              : conversationId,
        );
      case 'agentSnapshot':
        _handleSnapshot(event);
      case 'agentRun':
        final requestId = event['requestId'] as String? ?? '';
        final eventConversationId = event['conversationId'] as String? ?? '';
        if (eventConversationId.isNotEmpty &&
            _openingConversationId != null &&
            eventConversationId != _openingConversationId) {
          return;
        }
        if (eventConversationId.isNotEmpty &&
            state.conversationId.isNotEmpty &&
            !state.showingArchivedSnapshot &&
            eventConversationId != state.conversationId) {
          return;
        }
        final phase = event['phase'] as String? ?? '';
        final terminal = const {'settled', 'stopped', 'failed'}.contains(phase);
        if (requestId.isNotEmpty) {
          if (phase == 'submitted') {
            if (_activeRequestId.isEmpty) _activeRequestId = requestId;
            if (requestId != _activeRequestId) return;
          } else if (requestId != _activeRequestId) {
            return;
          }
        }
        if (phase == 'submitted') {
          _stopRequested = false;
        } else if (terminal) {
          if (requestId.isNotEmpty) _activeRequestId = '';
          _stopRequested = false;
        }
        var nextRestorable = state.restorableDraft;
        if (terminal) {
          nextRestorable = phase == 'failed'
              ? (_lastSentText.isNotEmpty
                    ? _lastSentText
                    : state.restorableDraft)
              : '';
          _lastSentText = '';
        }
        state = state.copyWith(
          awaiting: switch (phase) {
            'submitted' => true,
            'settled' || 'stopped' || 'failed' => false,
            _ => state.awaiting,
          },
          status: switch (phase) {
            'submitted' => 'submitted',
            'settled' => 'idle',
            'stopped' => 'stopped',
            'failed' => 'failed',
            _ => state.status,
          },
          approval: terminal ? null : state.approval,
          restorableDraft: nextRestorable,
        );
      case 'agentApproval':
        final approval = AgentApprovalRequest.fromEvent(event);
        if (approval != null &&
            _approvalMatchesCurrentConversation(approval.operationId)) {
          state = state.copyWith(approval: approval);
        }
      case 'agentApprovalResolved':
        final id = event['operationId'] as String? ?? '';
        if (state.approval?.operationId == id) {
          state = state.copyWith(approval: null);
        }
      case 'agentHistory':
        state = state.copyWith(
          conversations: _repository.listAgentConversations(_workspaceKey),
        );
      case 'agentModels':
        _modelsTimeout?.cancel();
        state = state.copyWith(
          models: Map<String, dynamic>.from(event),
          modelsLoading: false,
          modelsError: '',
        );
      case 'agentMarkdown':
        _handleMarkdown(event);
      case 'agentConfigMissing':
        _awaitingFreshConversation = false;
        _replacedConversationId = '';
        state = state.copyWith(
          agentReady: false,
          awaiting: false,
          error: '请先在助手设置中配置模型和 API Key',
        );
      case 'agentError':
        _handleAgentError(event);
      case 'error':
        _awaitingFreshConversation = false;
        _replacedConversationId = '';
        state = state.copyWith(
          ready: false,
          agentReady: false,
          awaiting: false,
          error: event['error'] as String? ?? '助手运行时错误',
        );
    }
  }

  void _handleAgentError(Map<String, dynamic> event) {
    final code = event['code'] as String? ?? '';
    final message = event['message'] as String? ?? '助手暂时不可用';
    if (code == 'MODELS_FAILED') {
      _modelsTimeout?.cancel();
      state = state.copyWith(modelsLoading: false, modelsError: message);
      return;
    }
    if (const {
      'CONVERSATION_OPEN_FAILED',
      'CONVERSATION_NOT_FOUND',
    }.contains(code)) {
      final opening = _openingConversationId;
      _openingConversationId = null;
      if (opening != null) {
        final archived = _loadStoredConversation(opening);
        if (archived != null) {
          state = state.copyWith(
            awaiting: false,
            approval: null,
            error: '',
            status: 'idle',
          );
          _applyArchived(archived);
          return;
        }
      }
    }
    _awaitingFreshConversation = false;
    _replacedConversationId = '';
    _stopRequested = false;
    final failedDraft = _lastSentText;
    _lastSentText = '';
    state = state.copyWith(
      awaiting: false,
      status: 'failed',
      approval: null,
      error: message,
      restorableDraft: failedDraft.isNotEmpty
          ? failedDraft
          : state.restorableDraft,
    );
  }

  void _handleMarkdown(Map<String, dynamic> event) {
    final reset = event['reset'] == true;
    final next = reset
        ? <String, AgentMarkdownDocument>{}
        : Map<String, AgentMarkdownDocument>.from(state.markdown);
    final messages = event['messages'];
    if (messages is List) {
      for (final value in messages.whereType<Map>()) {
        final document = AgentMarkdownDocument.fromJson(value);
        if (document != null && document.id.isNotEmpty) {
          next[document.id] = document;
        }
      }
    }
    final streaming = AgentMarkdownDocument.fromJson(
      event['streaming'],
      fallbackId: 'streaming',
    );
    state = state.copyWith(
      markdown: next,
      streamingMarkdown: streaming,
      agentReady: true,
    );
  }

  void _handleSnapshot(Map<String, dynamic> event) {
    final runtimeConversationId = event['conversationId'] as String? ?? '';
    if (runtimeConversationId.isNotEmpty &&
        _suppressedConversationIds.contains(runtimeConversationId)) {
      state = state.copyWith(ready: true, agentReady: true);
      return;
    }
    if (runtimeConversationId.isNotEmpty) {
      final stored = _repository.findAgentConversation(
        runtimeConversationId,
        workspaceKey: _workspaceKey,
        includeDeleted: true,
      );
      if (stored?.deleted == true) {
        _suppressedConversationIds.add(runtimeConversationId);
        if (_forkedDeletedConversationIds.add(runtimeConversationId)) {
          _awaitingFreshConversation = true;
          _replacedConversationId = runtimeConversationId;
          unawaited(_transport?.newConversation());
          state = state.copyWith(
            ready: true,
            agentReady: true,
            awaiting: false,
            approval: null,
            conversations: _repository.listAgentConversations(_workspaceKey),
          );
        } else {
          state = state.copyWith(
            ready: true,
            agentReady: true,
            conversations: _repository.listAgentConversations(_workspaceKey),
          );
        }
        return;
      }
    }
    if (_awaitingFreshConversation) {
      if (runtimeConversationId.isEmpty ||
          runtimeConversationId == _replacedConversationId) {
        return;
      }
      _awaitingFreshConversation = false;
      _replacedConversationId = '';
      _openingConversationId = null;
    }
    final intendedConversationId =
        _openingConversationId ??
        (state.showingArchivedSnapshot ? '' : state.conversationId);
    if (intendedConversationId.isNotEmpty &&
        runtimeConversationId.isNotEmpty &&
        runtimeConversationId != intendedConversationId) {
      return;
    }
    if (runtimeConversationId.isNotEmpty) {
      _runtimeConversationId = runtimeConversationId;
      if (_openingConversationId == runtimeConversationId) {
        _openingConversationId = null;
      }
    }
    final messages = AgentChatMessage.fromSnapshot(event);
    final streaming = AgentChatMessage.streamingFromSnapshot(event);
    final streamingText = event['streamingText'] as String? ?? '';
    final status = event['status'] as String? ?? 'idle';
    if (status == 'idle') {
      _stopRequested = false;
    }
    final awaiting = status != 'idle' && !_stopRequested;

    if (state.showingArchivedSnapshot) {
      if (messages.isEmpty) {
        if (runtimeConversationId.isNotEmpty &&
            runtimeConversationId == state.conversationId &&
            !_forkedFromArchive) {
          _forkedFromArchive = true;
          unawaited(_transport?.newConversation());
        }
        state = state.copyWith(
          ready: true,
          agentReady: true,
          awaiting: awaiting,
        );
        return;
      }
      _forkedFromArchive = false;
    }

    final conversationChanged =
        runtimeConversationId.isNotEmpty &&
        runtimeConversationId != state.conversationId;
    state = state.copyWith(
      conversationId: runtimeConversationId.isEmpty
          ? state.conversationId
          : runtimeConversationId,
      messages: messages,
      streamingText: streamingText,
      streamingThinking:
          streaming?.thinking ?? event['streamingThinking'] as String? ?? '',
      streamingToolCalls: streaming?.toolCalls ?? const [],
      streamingMarkdown: streaming == null || conversationChanged
          ? null
          : state.streamingMarkdown,
      markdown: conversationChanged ? const {} : state.markdown,
      status: status,
      awaiting: awaiting,
      agentReady: true,
      ready: true,
      showingArchivedSnapshot: false,
      approval: conversationChanged ? null : state.approval,
      error: '',
    );
    if (runtimeConversationId.isEmpty || messages.isEmpty) return;
    try {
      _repository.saveAgentConversation(
        id: runtimeConversationId,
        workspaceKey: _workspaceKey,
        title: _conversationTitle(messages),
        snapshotJson: jsonEncode(event),
        updatedAt: DateTime.now().toUtc().millisecondsSinceEpoch,
      );
      if (!ref.mounted) return;
      state = state.copyWith(
        conversations: _repository.listAgentConversations(_workspaceKey),
      );
    } on Exception {
      // A display snapshot is recoverable; persistence failure must not crash chat.
    }
  }

  _ArchivedConversation? _loadLatestArchivedConversation(
    List<AgentConversation> conversations,
  ) {
    for (final conversation in conversations) {
      final archived = _fromStoredConversation(conversation);
      if (archived != null) return archived;
    }
    return null;
  }

  _ArchivedConversation? _loadStoredConversation(String id) {
    final conversation = _repository.findAgentConversation(
      id,
      workspaceKey: _workspaceKey,
    );
    return conversation == null ? null : _fromStoredConversation(conversation);
  }

  _ArchivedConversation? _fromStoredConversation(
    AgentConversation conversation,
  ) {
    if (conversation.snapshotJson.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(conversation.snapshotJson);
      if (decoded is! Map) return null;
      final messages = AgentChatMessage.fromSnapshot(
        Map<String, dynamic>.from(decoded),
      );
      if (messages.isEmpty) return null;
      return _ArchivedConversation(id: conversation.id, messages: messages);
    } on FormatException {
      return null;
    }
  }

  void _applyArchived(_ArchivedConversation archived) {
    state = state.copyWith(
      conversationId: archived.id,
      messages: archived.messages,
      status: 'idle',
      awaiting: false,
      approval: null,
      streamingText: '',
      streamingThinking: '',
      streamingToolCalls: const [],
      streamingMarkdown: null,
      markdown: const {},
      showingArchivedSnapshot: true,
      error: '',
    );
  }

  String _conversationTitle(List<AgentChatMessage> messages) {
    for (final message in messages) {
      if (message.user && message.text.trim().isNotEmpty) {
        final text = message.text.trim().replaceAll(RegExp(r'\s+'), ' ');
        return text.length <= 24 ? text : text.substring(0, 24);
      }
    }
    return '新会话';
  }

  List<AgentCustomModel> _readLegacyCustomModels() {
    final raw = _preferences.getString(_customModelsKey);
    if (raw == null || raw.trim().isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      final models = <AgentCustomModel>[];
      for (final value in decoded) {
        final model = AgentCustomModel.fromJson(value);
        if (model != null) models.add(model);
      }
      return _normalizeCustomModels(models);
    } on FormatException {
      return const [];
    }
  }

  List<AgentCustomModel> _normalizeCustomModels(List<AgentCustomModel> source) {
    final result = <AgentCustomModel>[];
    final seen = <String>{};
    for (final model in source) {
      final profile = AgentProviderCatalog.providers
          .where((item) => item.id == model.provider)
          .firstOrNull;
      final id = model.id.trim();
      if (profile == null || !profile.apis.contains(model.api) || id.isEmpty) {
        continue;
      }
      final key = '${model.provider}\u0000${model.api}\u0000$id';
      if (!seen.add(key)) continue;
      final name = model.name.trim().isEmpty ? id : model.name.trim();
      result.add(
        AgentCustomModel(
          provider: model.provider,
          api: model.api,
          id: id,
          name: name,
        ),
      );
      if (result.length >= 200) break;
    }
    return result;
  }

  List<AgentProfileModel> _normalizeProfileModels(
    Iterable<AgentProfileModel> source,
  ) {
    final result = <AgentProfileModel>[];
    final seen = <String>{};
    for (final model in source) {
      final id = _truncate(model.id.trim(), 100);
      if (id.isEmpty || !seen.add(id)) continue;
      final name = _truncate(model.name.trim(), 100);
      result.add(AgentProfileModel(id: id, name: name.isEmpty ? id : name));
      if (result.length >= 200) break;
    }
    return result;
  }

  List<AgentProfileModel> _modelsFromCustom(
    List<AgentCustomModel> source, {
    required String preset,
    required String api,
    String selectedModel = '',
  }) {
    final result = <AgentProfileModel>[];
    final seen = <String>{};
    for (final model in source) {
      if (model.provider != preset || model.api != api) continue;
      final id = _truncate(model.id.trim(), 100);
      if (id.isEmpty || !seen.add(id)) continue;
      final name = _truncate(model.name.trim(), 100);
      result.add(AgentProfileModel(id: id, name: name.isEmpty ? id : name));
      if (result.length >= 200) break;
    }
    final selected = _truncate(selectedModel.trim(), 100);
    if (selected.isNotEmpty && seen.add(selected) && result.length < 200) {
      result.add(AgentProfileModel(id: selected, name: selected));
    }
    return result;
  }

  Uri? _parseApiUrl(String raw) {
    final uri = Uri.tryParse(raw.trim());
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) return null;
    final scheme = uri.scheme.toLowerCase();
    if (scheme != 'https' && scheme != 'http') return null;
    return uri;
  }

  String? _endpointOrNull(String raw) {
    final uri = _parseApiUrl(raw);
    return uri == null ? null : _credentialEndpoint(uri);
  }

  String _nextProfileId(
    String preset,
    List<AgentProviderProfileConfig> profiles,
  ) {
    final stamp = DateTime.now().microsecondsSinceEpoch;
    var suffix = 0;
    var candidate = 'profile-$preset-$stamp';
    while (profiles.any((profile) => profile.id == candidate)) {
      suffix++;
      candidate = 'profile-$preset-$stamp-$suffix';
    }
    return candidate;
  }

  String _uniqueProfileName(
    List<AgentProviderProfileConfig> profiles,
    String base,
  ) {
    final wanted = base.trim().isEmpty ? '提供商' : _truncate(base.trim(), 30);
    bool exists(String name) => profiles.any(
      (profile) => profile.name.toLowerCase() == name.toLowerCase(),
    );
    if (!exists(wanted)) return wanted;
    var index = 2;
    while (true) {
      final suffix = ' $index';
      final candidate = '${_truncate(wanted, 30 - suffix.length)}$suffix';
      if (!exists(candidate)) return candidate;
      index++;
    }
  }

  String _truncate(String value, int maxLength) {
    if (maxLength <= 0) return '';
    return value.length <= maxLength ? value : value.substring(0, maxLength);
  }

  String _encodeProfiles(List<AgentProviderProfileConfig> profiles) {
    return jsonEncode([for (final profile in profiles) profile.toJson()]);
  }

  String _encodeLegacyModels(AgentProviderProfileConfig profile) {
    return jsonEncode([
      for (final model in profile.models)
        AgentCustomModel(
          provider: profile.preset,
          api: profile.api,
          id: model.id,
          name: model.displayName,
        ).toJson(),
    ]);
  }

  void _writeProfilesSync(
    List<AgentProviderProfileConfig> profiles,
    String activeId,
    AgentProviderProfileConfig active,
  ) {
    unawaited(_preferences.setString(_profilesKey, _encodeProfiles(profiles)));
    unawaited(_preferences.setString(_activeProfileKey, activeId));
    _writeLegacyProfileSync(active);
  }

  void _syncLegacyFromProfileSync(
    List<AgentProviderProfileConfig> profiles,
    String activeId,
    AgentProviderProfileConfig active,
  ) {
    _writeProfilesSync(profiles, activeId, active);
  }

  void _writeLegacyProfileSync(AgentProviderProfileConfig profile) {
    unawaited(_preferences.setString(_providerKey, profile.preset));
    unawaited(_preferences.setString(_providerNameKey, profile.name));
    unawaited(_preferences.setString(_apiKey, profile.api));
    unawaited(_preferences.setString(_baseUrlKey, profile.baseUrl));
    unawaited(_preferences.setString(_modelKey, profile.selectedModel));
    unawaited(
      _preferences.setString(_customModelsKey, _encodeLegacyModels(profile)),
    );
  }

  Future<void> _writeProfilesAsync(
    List<AgentProviderProfileConfig> profiles,
    String activeId,
    AgentProviderProfileConfig active,
  ) async {
    await _preferences.setString(_profilesKey, _encodeProfiles(profiles));
    await _preferences.setString(_activeProfileKey, activeId);
    await _preferences.setString(_providerKey, active.preset);
    await _preferences.setString(_providerNameKey, active.name);
    await _preferences.setString(_apiKey, active.api);
    await _preferences.setString(_baseUrlKey, active.baseUrl);
    await _preferences.setString(_modelKey, active.selectedModel);
    await _preferences.setString(_customModelsKey, _encodeLegacyModels(active));
  }

  ({Set<String> profiles, Set<String> providers}) _keySets(
    List<AgentProviderProfileConfig> profiles,
    Set<String> keyProfileIds,
  ) {
    final availableProfiles = <String>{};
    final availableProviders = <String>{};
    for (final profile in profiles) {
      if (!keyProfileIds.contains(profile.id)) continue;
      availableProfiles.add(profile.id);
      availableProviders.add(profile.preset);
    }
    return (profiles: availableProfiles, providers: availableProviders);
  }

  void _invalidateProfileKeyState(String profileId) {
    if (!ref.mounted) return;
    final nextIds = {...state.keyProfileIds}..remove(profileId);
    final keys = _keySets(state.providerProfiles, nextIds);
    state = state.copyWith(
      keyProfileIds: keys.profiles,
      keyProviders: keys.providers,
      settings: state.activeProfileId == profileId
          ? state.settings.copyWith(hasApiKey: false)
          : state.settings,
    );
  }

  Future<void> _mirrorLegacyKey(AgentProviderProfileConfig profile) async {
    try {
      final key = await _credentials.read(_profileCredentialKey(profile.id));
      if (key == null || key.isEmpty) return;
      await _credentials.write(_legacyCredentialKey(profile.preset), key);
      final endpoint = _preferences.getString(_profileEndpointKey(profile.id));
      if (endpoint != null) {
        await _preferences.setString(
          _legacyEndpointKey(profile.preset),
          endpoint,
        );
      }
    } catch (_) {
      // The profile-specific entry remains authoritative for runtime reads.
    }
  }

  String _nextPromptId(int now) {
    var candidate = 'prompt-$now-${++_promptSequence}';
    while (state.prompts.any((prompt) => prompt.id == candidate)) {
      candidate = 'prompt-$now-${++_promptSequence}';
    }
    return candidate;
  }

  Future<void> _persistPrompts(List<AgentPromptItem> prompts) async {
    final encoded = jsonEncode([for (final prompt in prompts) prompt.toJson()]);
    await _preferences.setString(_promptsKey, encoded);
    await _preferences.setString(_promptsSeededKey, _promptsSeededValue);
    if (!ref.mounted) return;
    state = state.copyWith(prompts: List.unmodifiable(prompts));
  }

  bool _approvalMatchesCurrentConversation(String operationId) {
    if (operationId.isEmpty || _openingConversationId != null) return false;
    final separator = operationId.lastIndexOf(':');
    if (separator > 0 && separator + 1 < operationId.length) {
      final conversationId = operationId.substring(0, separator);
      final expected = _runtimeConversationId.isNotEmpty
          ? _runtimeConversationId
          : state.conversationId;
      return expected.isNotEmpty && conversationId == expected;
    }
    return _activeRequestId.isNotEmpty || state.awaiting;
  }

  String _runtimeDatabaseName(String workspaceKey) {
    return 'qh-agent-v1-${_hashKey(workspaceKey)}';
  }

  String _scopedOperationId(String operationId) {
    final scoped = '$_workspaceScope:$operationId';
    return scoped.length <= 256
        ? scoped
        : '$_workspaceScope:${_hashKey(operationId)}';
  }

  String _hashKey(String value) {
    var hash = 0xcbf29ce484222325;
    for (final codeUnit in value.codeUnits) {
      hash ^= codeUnit;
      hash = (hash * 0x100000001b3) & 0x7fffffffffffffff;
    }
    return hash.toRadixString(16);
  }
}

class _ArchivedConversation {
  const _ArchivedConversation({required this.id, required this.messages});

  final String id;
  final List<AgentChatMessage> messages;
}

final agentHostControllerProvider =
    NotifierProvider<AgentHostController, AgentHostState>(
      AgentHostController.new,
    );

const _providerKey = 'agent.provider';
const _providerNameKey = 'agent.provider_name';
const _apiKey = 'agent.api';
const _baseUrlKey = 'agent.base_url';
const _modelKey = 'agent.model';
const _thinkingKey = 'agent.thinking';
const _promptKey = 'agent.prompt';
const _enabledToolsKey = 'agent.enabled_tools';
const _customModelsKey = 'agent.custom_models';
const _profilesKey = 'agent.provider_profiles';
const _activeProfileKey = 'agent.active_profile_id';
const _promptsKey = 'agent.prompt_library';
const _promptsSeededKey = 'agent.prompt_library_seeded';
const _promptsSeededValue = '1';
const _legacyMigrationKey = 'agent.legacy_key_migration_profile_id';

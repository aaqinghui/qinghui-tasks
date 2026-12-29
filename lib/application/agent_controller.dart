// Riverpod controller for the embedded Pi agent host.
// Runs the WebView runtime, scopes operations to a workspace, approves writes
// and persists conversations without exposing API keys to page scripts.
// Keep tool execution boundaries aligned with agent_tool_executor.dart.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../app/app_preferences.dart';
import '../data/repositories/external_calendar_repository.dart';
import '../data/repositories/task_repository.dart';
import '../domain/models/agent.dart';
import '../domain/services/agent_card_builder.dart';
import '../domain/services/system_timezone.dart';
import '../platform/agent_credentials.dart';
import '../platform/native_identity.dart';
import '../platform/webview_agent_runtime.dart';
import 'agent_host_state.dart';
import 'agent_runtime_transport.dart';
import 'agent_tool_gate.dart';
import 'matrix_agent_tools.dart';
import 'matrix_controller.dart';
import 'agent_tool_executor.dart';
import 'organizer_controller.dart';
import 'task_controller.dart';

export 'agent_host_state.dart';

part 'agent_host_conversations.dart';
part 'agent_desktop_session.dart';
part 'agent_host_credentials.dart';
part 'agent_host_cards.dart';
part 'agent_host_models.dart';
part 'agent_host_profile_commands.dart';
part 'agent_host_profiles.dart';
part 'agent_host_prompts.dart';
part 'agent_host_preferences.dart';
part 'agent_host_runtime_events.dart';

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
      matrixReceipt: (name, args) => ref
          .read(agentHostControllerProvider.notifier)
          ._executor
          .matrix
          .receipt(name, args),
      readApprovalScope: () {
        final identity = ref.read(nativeIdentityProvider);
        final workspace = ref
            .read(taskRepositoryProvider)
            .readSyncState()
            .workspaceId;
        return AgentApprovalScope(
          dataSpaceKey: workspace.isEmpty ? 'local' : workspace,
          writerGeneration: identity.writerGeneration,
        );
      },
    );
  };
});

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
  // The notifier remains the owner of the Riverpod lifecycle and state.
  AgentHostState get _hostState => state;
  set _hostState(AgentHostState value) => state = value;
  Ref get _hostRef => ref;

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
  String? _desktopPinned;
  Completer<String?>? _desktopReady;
  bool _desktopOpening = false;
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
  final Map<String, AgentCardView> _agentCards = {};
  final Map<String, Map<String, Object?>> _readToolCache = {};
  String _agentCardWorkspaceKey = '';
  String _agentCardConversationId = '';

  @override
  AgentHostState build() {
    _repository = ref.watch(taskRepositoryProvider);
    _preferences = ref.watch(sharedPreferencesProvider);
    _credentials = ref.watch(agentCredentialStoreProvider);
    final database = ref.watch(qhDatabaseProvider);
    _executor = AgentToolExecutor(
      repository: _repository,
      externalCalendars: ExternalCalendarRepository(database),
      matrix: MatrixAgentTools(
        _repository,
        DateTime.now,
        allowed: () => state.settings.enabledTools,
        onCommitted: (version, message) {
          if (ref.mounted) {
            ref
                .read(matrixSaveProvider.notifier)
                .publish(_repository.matrix.space, version, message);
          }
        },
        contextKey: () =>
            '$_workspaceScope:${_runtimeConversationId.isNotEmpty ? _runtimeConversationId : state.conversationId}:${ref.read(nativeIdentityProvider).writerGeneration}',
        origin: () => ref.read(matrixSourceProvider).value,
      ),
    );
    _workspaceKey = _currentWorkspaceKey();
    _workspaceScope = _hashKey(_workspaceKey);
    ref.onDispose(() {
      _generation++;
      _startFuture = null;
      _modelsTimeout?.cancel();
      _agentCards.clear();
      _executor.matrix.clear();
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
    final boundOrigin = _endpointOrNull(state.settings.baseUrl);
    final credentialKey = profileId.isEmpty
        ? _legacyCredentialKey(state.settings.provider)
        : _profileCredentialKey(profileId);
    return factory(
      invokeTool: (name, arguments, operationId) {
        if (generation != _generation) {
          throw const AgentToolException('STALE_WORKSPACE', '数据空间已切换');
        }
        final cacheKey =
            AgentToolCatalog.isWrite(name) || name.startsWith('matrix_')
            ? null
            : '$name:${canonicalToolArguments(arguments)}';
        final cached = cacheKey == null ? null : _readToolCache[cacheKey];
        if (cached != null) return cached;
        final result = _executor.execute(
          name: name,
          arguments: arguments,
          operationId: _scopedOperationId(operationId),
        );
        if (name.startsWith('matrix_') && AgentToolCatalog.isWrite(name)) {
          ref.invalidate(matrixStateProvider);
        }
        final cardRef = _rememberAgentToolCard(
          name: name,
          arguments: arguments,
          result: result,
          operationId: operationId,
        );
        final matrixRef = result['previewRef'] ?? result['inspectionRef'];
        if (cardRef != null &&
            name == 'matrix_rules_preview' &&
            matrixRef is String) {
          _executor.matrix.link(cardRef, matrixRef);
        }
        final response = cardRef == null
            ? result
            : <String, Object?>{...result, 'cardRef': cardRef};
        if (cacheKey != null) _readToolCache[cacheKey] = response;
        return response;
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
          if (currentEndpoint == null ||
              boundOrigin != currentEndpoint ||
              storedEndpoint != currentEndpoint) {
            return null;
          }
          final key = await _credentials.read(credentialKey);
          // The user can replace the endpoint while the vault is unlocked.
          if (!ref.mounted ||
              !state.keyProfileIds.contains(profileId) ||
              boundOrigin !=
                  _preferences.getString(_profileEndpointKey(profileId))) {
            return null;
          }
          return key;
        } catch (_) {
          return null;
        }
      },
    );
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
  }) => _implSaveSettings(
    provider: provider,
    api: api,
    baseUrl: baseUrl,
    model: model,
    thinkingLevel: thinkingLevel,
    promptTemplate: promptTemplate,
    apiKey: apiKey,
    customModels: customModels,
  );

  Future<AgentProviderProfileConfig?> addProviderProfile({
    required String preset,
    required String api,
    required String name,
  }) => _implAddProviderProfile(preset: preset, api: api, name: name);

  Future<bool> updateProviderProfile({
    required String profileId,
    required String name,
    required String api,
    required String baseUrl,
    required String model,
    required List<AgentProfileModel> models,
    String apiKey = '',
    bool allowEmptyModels = false,
  }) => _implUpdateProviderProfile(
    profileId: profileId,
    name: name,
    api: api,
    baseUrl: baseUrl,
    model: model,
    models: models,
    apiKey: apiKey,
    allowEmptyModels: allowEmptyModels,
  );

  Future<bool> selectProviderProfile(String profileId) =>
      _implSelectProviderProfile(profileId);

  Future<bool> selectProfileModel(String profileId, String modelId) =>
      _implSelectProfileModel(profileId, modelId);

  Future<bool> setProviderEnabled(String profileId, bool enabled) =>
      _implSetProviderEnabled(profileId, enabled);

  Future<void> saveThinking(String level) => _implSaveThinking(level);

  Future<void> selectModel(String model) => _implSelectModel(model);

  /// Reports whether local storage or the live runtime needs another attempt.
  Future<AgentPromptSaveResult> applyPromptTemplate(String template) =>
      _implSavePromptTemplate(template);

  Future<bool> savePromptTemplate(String template) async =>
      await applyPromptTemplate(template) == AgentPromptSaveResult.saved;

  Future<String?> addPrompt(String label, String content) =>
      _implAddPrompt(label, content);

  Future<String?> updatePrompt(String id, String label, String content) =>
      _implUpdatePrompt(id, label, content);

  Future<bool> deletePrompt(String id) => _implDeletePrompt(id);

  Future<void> saveEnabledTools(Set<String> tools) =>
      _implSaveEnabledTools(tools);

  Future<bool> clearApiKey() => _implClearApiKey();

  /// Mirrors session gates for the composer. The command still rechecks after
  /// startup because the workspace or active conversation may have changed.
  bool get canSubmitMessage =>
      state.ready &&
      !_awaitingFreshConversation &&
      _openingConversationId == null &&
      (state.conversationId.isEmpty || state.agentReady) &&
      (!state.showingArchivedSnapshot ||
          (_runtimeConversationId.isNotEmpty &&
              _runtimeConversationId != state.conversationId));

  Future<void> send(String text) => _implSend(text);

  /// Read local metadata without opening a WebView or changing the current id.
  Future<void> browseLocalHistory() async {
    await _bootstrapFuture;
    if (ref.mounted) {
      state = state.copyWith(
        conversations: _repository.listAgentConversations(_workspaceKey),
      );
    }
  }

  bool openLocalSnapshot(String id) {
    final stored = _loadStoredConversation(id);
    if (stored == null || state.awaiting) return false;
    _cancelDesktopRestore();
    _executor.matrix.clear();
    _desktopPinned = id;
    _applyArchived(stored);
    return true;
  }

  Future<void> sendFromDesktop(
    String text,
    String id,
    bool Function() stillCurrent,
  ) => _sendBound(text, id, stillCurrent);

  Future<void> stop() => _implStop();

  Future<void> newConversation() {
    _cancelDesktopRestore();
    return _implNewConversation();
  }

  Future<void> requestHistory() => _implRequestHistory();

  Future<void> requestModels() => _implRequestModels();

  Future<void> openConversation(String id) {
    _cancelDesktopRestore();
    return _implOpenConversation(id);
  }

  Future<void> renameConversation(String id, String title) =>
      _implRenameConversation(id, title);

  Future<void> deleteConversation(String id) => _implDeleteConversation(id);

  MatrixProposal? matrixProposal(String cardRef) =>
      state.showingArchivedSnapshot ? null : _executor.matrix.card(cardRef);
  void takeMatrixDraft(String token) => _executor.matrix.discard(token);
  void requestMatrixApproval(String cardRef) {
    final p = matrixProposal(cardRef);
    if (p == null ||
        !p.writable ||
        !AgentToolCatalog.permitted(p.tool, state.settings.enabledTools) ||
        state.awaiting ||
        state.approval != null) {
      return;
    }
    final op = 'card:${p.ref}';
    state = state.copyWith(
      approval: _executor.matrix.approval(op, p.tool, p.args),
    );
  }

  Future<void> approve(String operationId, bool allow) =>
      _implApprove(operationId, allow);

  void clearRestorableDraft() => _implClearRestorableDraft();

  Future<void> resetForWorkspace() async {
    final next = _currentWorkspaceKey();
    if (next == _workspaceKey) return;
    _cancelDesktopRestore();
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
    _clearAgentCards();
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
    _modelsTimeout?.cancel();
    _activeRequestId = '';
    _openingConversationId = null;
    _forkedFromArchive = false;
    _awaitingFreshConversation = false;
    _replacedConversationId = '';
    _forkedDeletedConversationIds.clear();
    _clearAgentCards();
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
        // Remote model IDs are scoped to the transport's endpoint and key.
        // A failed refresh must never make its predecessor's rows selectable.
        models: const {},
        modelsLoading: false,
        modelsError: '',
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

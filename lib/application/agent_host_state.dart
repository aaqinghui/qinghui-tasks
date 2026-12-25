// Immutable host state consumed by assistant pages and settings.
// Session and workspace scoping stay in AgentHostController.
import '../domain/models/agent.dart';

const _unset = Object();

/// Immutable snapshot of the embedded assistant host.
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
    this.archivedPrefix = const [],
    this.contextResetNotice = false,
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
  final List<AgentChatMessage> archivedPrefix;
  final bool contextResetNotice;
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
    List<AgentChatMessage>? archivedPrefix,
    bool? contextResetNotice,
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
      archivedPrefix: archivedPrefix ?? this.archivedPrefix,
      contextResetNotice: contextResetNotice ?? this.contextResetNotice,
      online: online ?? this.online,
    );
  }
}

// HarmonyOS host for the hidden Agent WebView. Owns the native bridge exposed as `QhHost`,
// preloads read-only external-calendar events because tool calls are synchronous, and maps
// runtime events into @Trace state for the agent page. Android counterpart:
// app/src/main/java/com/qinghui/tasks/agent/AgentRuntimeHost.kt; event protocol:
// docs/AGENT_PAGE_OVERHAUL.md sections 12.1-12.8.
import { common } from '@kit.AbilityKit';
import { connection } from '@kit.NetworkKit';
import { util } from '@kit.ArkTS';
import { webview } from '@kit.ArkWeb';
import { AgentApproval, AgentExternalEvent, AgentExternalEventSnapshot } from './AgentToolModels';
import { AgentToolExecutor } from './AgentToolExecutor';
import { executeToolJson } from './AgentToolBridge';
import { TaskRepositoryAgentToolStore } from './TaskRepositoryAgentToolStore';
import { AgentModelConfigStore } from './AgentModelConfigStore';
import { AgentSettingsDraft, AgentToolCatalog } from './AgentSettingsModels';
import { AgentModelEntry, AgentProviderProfile } from './AgentProviderProfiles';
import { AgentPrompt } from './AgentPromptModels';
import { AgentPromptStore } from './AgentPromptStore';
import { AgentHttpBridge } from './AgentHttpBridge';
import { TaskRepository } from '../data/TaskRepository';
import { parseMarkdownEvent } from './AgentMarkdownModels';
import { ExternalCalendarCache } from '../data/ExternalCalendarCache';
import { ExternalCalendarHttpClient, ExternalCalendarSession } from '../data/ExternalCalendarHttp';
import { ExternalEventWindow } from '../data/ExternalCalendarModels';
import { ExternalCalendarEvent } from '../data/ExternalCalendarModels';
import { EXTERNAL_CALENDAR_CACHE_TTL_MS } from '../data/ExternalCalendarLogic';
import { todayIso } from '../data/TaskLogic';
import { addDaysIso } from '../data/RepeatProjection';
import { agentExternalEventFrom } from './ExternalCalendarAgentSnapshot';
import { subscribeExternalCalendarChanged } from '../data/ExternalCalendarChangeBus';

// loadData() is given this fixed origin so localStorage/IndexedDB get a stable security
// origin (a resource/file origin changes per launch and would lose conversation history).
// All runtime pages must be loaded from this origin; do not add another navigation target.
const FIXED_ORIGIN = 'https://qinghui.local/';

class AgentSubmittedInput {
  conversationId: string;
  requestId: string;
  text: string;

  constructor(conversationId: string, requestId: string, text: string) {
    this.conversationId = conversationId;
    this.requestId = requestId;
    this.text = text;
  }
}

@ObservedV2
export class AgentRuntimeHost {
  private static instance: AgentRuntimeHost | undefined = undefined;

  @Trace ready: boolean = false;
  @Trace origin: string = '';
  @Trace indexedDb: boolean = false;
  @Trace error: string = '';
  @Trace lastEvent: string = '';
  @Trace webViewGeneration: number = 0;
  @Trace rendererRestarts: number = 0;
  @Trace snapshotJson: string = '';
  @Trace approvalJson: string = '';
  @Trace modelsJson: string = '';
  @Trace modelsError: string = '';
  @Trace historyJson: string = '';
  @Trace markdownLatestJson: string = '';
  @Trace hasModelConfig: boolean = false;
  @Trace configReady: boolean = false;
  @Trace promptsReady: boolean = false;
  @Trace connecting: boolean = true;
  @Trace online: boolean = true;
  @Trace awaitingReply: boolean = false;
  @Trace composerConversationId: string = '';
  @Trace composerSwitching: boolean = false;
  @Trace recoverableInput: string = '';

  controller: webview.WebviewController = new webview.WebviewController();
  private fixedOriginLoaded: boolean = false;
  private currentConversationId: string = '';
  private requestSequence: number = 0;
  private submittedInput: AgentSubmittedInput | undefined = undefined;
  private inputsToRecover: Map<string, string> = new Map<string, string>();
  private pendingRunError: string = '';
  private toolExecutor: AgentToolExecutor | undefined = undefined;
  private abilityContext: common.UIAbilityContext | undefined = undefined;
  // Read-only external events are preloaded here because QhHost.callTool is synchronous and
  // cannot wait for a cache/network read while the model is mid-turn.
  private externalCalendarSnapshot: AgentExternalEventSnapshot = new AgentExternalEventSnapshot();
  // Generation guards make late cache/network results from an old account or window winless.
  private externalCalendarRefreshing: boolean = false;
  private externalCalendarGeneration: number = 0;
  // One-shot approvals: callTool consumes the operationId so a replay cannot reuse the grant.
  private approvedOperations: Set<string> = new Set<string>();
  private markdownMessages: Map<string, string> = new Map<string, string>();
  private markdownStreaming: string = '';
  private markdownConversationId: string = '';
  private configStore: AgentModelConfigStore = new AgentModelConfigStore();
  private promptStore: AgentPromptStore | undefined = undefined;
  private taskChangedListeners: Array<() => void> = [];
  private httpBridge: AgentHttpBridge = new AgentHttpBridge((event: string) => {
    this.runJs(`window.QhHostHttp && window.QhHostHttp.dispatch(${JSON.stringify(event)})`);
  });

  static shared(): AgentRuntimeHost {
    if (AgentRuntimeHost.instance === undefined) {
      AgentRuntimeHost.instance = new AgentRuntimeHost();
    }
    return AgentRuntimeHost.instance;
  }

  postMessage(message: string): void {
    this.onMessage(message);
  }

  onMessage(message: string): void {
    // Every runtime event is raw JSON. The host keeps both the latest raw payload (for pages
    // that re-render after a rebuild) and derived flags; a malformed event must not crash the
    // bridge, so parsing is wrapped and surfaced as `error`.
    try {
      const parsed = JSON.parse(message) as Record<string, Object>;
      const type = String(parsed.type ?? '');
      if (type === 'agentConnecting') {
        this.connecting = true;
        this.error = '';
        this.lastEvent = 'agent connecting';
      } else if (type === 'agentConnectivity') {
        this.online = Boolean(parsed.online);
        this.lastEvent = 'agent connectivity';
      } else if (type === 'agentConfigMissing') {
        this.connecting = false;
        this.hasModelConfig = false;
        this.awaitingReply = false;
        this.lastEvent = 'agent config missing';
      } else if (type === 'agentReady') {
        this.connecting = false;
        this.hasModelConfig = true;
        this.error = '';
        this.awaitingReply = false;
        const conversationId = String(parsed.conversationId ?? '');
        if (conversationId.length > 0) {
          this.currentConversationId = conversationId;
          this.setComposerConversation(conversationId);
        }
        this.composerSwitching = false;
        this.lastEvent = 'agent ready';
      } else if (type === 'ready') {
        this.ready = true;
        this.origin = String(parsed.origin ?? '');
        this.indexedDb = Boolean(parsed.indexedDb);
        this.lastEvent = 'runtime ready';
      } else if (type === 'error') {
        this.error = String(parsed.error ?? '');
        this.lastEvent = 'runtime error';
      } else if (type === 'agentSnapshot') {
        this.connecting = false;
        this.snapshotJson = message;
        const conversationId = String(parsed.conversationId ?? '');
        if (conversationId.length > 0) {
          this.currentConversationId = conversationId;
          this.setComposerConversation(conversationId);
        }
        const snapshot = JSON.parse(message) as Record<string, Object>;
        const streamingText = String(snapshot.streamingText ?? '');
        const status = String(snapshot.status ?? '');
        if (status === 'idle') {
          // An idle snapshot means no run can still be waiting; drop a stale approval sheet
          // and resolve it as rejected so the runtime promise does not hang until timeout.
          this.rejectPendingApproval();
          this.approvalJson = '';
        }
        if (streamingText.length > 0) {
          this.awaitingReply = false;
        } else if (status === 'streaming' || status === 'tool') {
          this.awaitingReply = true;
        }
        this.lastEvent = 'agent snapshot';
      } else if (type === 'agentRun') {
        const phase = String(parsed.phase ?? '');
        const conversationId = String(parsed.conversationId ?? '');
        if (conversationId.length > 0 && this.currentConversationId.length > 0 &&
          conversationId !== this.currentConversationId) {
          // A run from the conversation we just left must not flip the new page's
          // awaiting/approval state; the runtime aborts it, but the event can arrive first.
          this.lastEvent = 'stale agent run';
        } else if (phase === 'submitted') {
          this.awaitingReply = true;
          this.lastEvent = 'agent run';
        } else if (phase === 'settled' || phase === 'stopped' || phase === 'failed') {
          const input = this.submittedInput;
          if (input !== undefined && input.conversationId === conversationId &&
            input.requestId === String(parsed.requestId ?? '')) {
            if (phase === 'failed') {
              this.keepSubmittedInput();
              this.error = this.pendingRunError || '本轮未完成，可取回原输入。';
            } else {
              this.submittedInput = undefined;
            }
          }
          this.pendingRunError = '';
          this.awaitingReply = false;
          this.rejectPendingApproval();
          this.approvalJson = '';
          this.lastEvent = 'agent run';
        }
      } else if (type === 'agentApproval') {
        this.approvalJson = message;
        this.lastEvent = 'agent approval';
      } else if (type === 'agentApprovalResolved') {
        this.approvalJson = '';
        this.lastEvent = 'agent approval resolved';
      } else if (type === 'agentModels') {
        this.modelsJson = message;
        this.modelsError = '';
        this.lastEvent = 'agent models';
      } else if (type === 'agentTaskChanged') {
        this.taskChangedListeners.forEach((listener: () => void) => listener());
        this.lastEvent = 'agent task changed';
      } else if (type === 'agentMarkdown') {
        const markdownEvent = parseMarkdownEvent(message);
        if (markdownEvent !== undefined) {
          const conversationId = markdownEvent.conversationId ?? '';
          // `reset` or a conversation change invalidates the whole cache; otherwise events
          // carry only changed message ids and the page merges them incrementally.
          if (markdownEvent.reset === true || conversationId !== this.markdownConversationId) {
            this.markdownMessages.clear();
            this.markdownStreaming = '';
            this.markdownConversationId = conversationId;
          }
          const messages = markdownEvent.messages ?? [];
          for (const item of messages) {
            if (item.id !== undefined && item.id.length > 0) {
              this.markdownMessages.set(item.id, JSON.stringify(item));
            }
          }
          const streaming = markdownEvent.streaming;
          this.markdownStreaming = streaming !== undefined && streaming !== null ? JSON.stringify(streaming) : '';
          this.markdownLatestJson = message;
          this.lastEvent = 'agent markdown';
        }
      } else if (type === 'agentHistory') {
        this.historyJson = message;
        this.lastEvent = 'agent history';
      } else if (type === 'agentError') {
        const code = String(parsed.code ?? '');
        const detail = String(parsed.message ?? '助手暂时不可用');
        if (code === 'MODELS_FAILED') {
          this.modelsError = detail;
          this.lastEvent = 'agent models error';
          return;
        }
        if (code === 'RUN_FAILED' || code === 'RUN_UNANSWERED') {
          this.pendingRunError = detail;
          return;
        }
        if (code === 'NEW_CONVERSATION_FAILED' || code === 'CONVERSATION_OPEN_FAILED' ||
          code === 'CONVERSATION_NOT_FOUND' || code === 'START_FAILED') {
          this.currentConversationId = this.composerConversationId;
          this.composerSwitching = false;
        }
        if (code === 'OFFLINE' || code === 'NOT_CONFIGURED') {
          this.keepSubmittedInput();
        }
        this.connecting = false;
        this.awaitingReply = false;
        this.error = detail;
        this.lastEvent = 'agent error';
      } else {
        this.lastEvent = message;
      }
    } catch (error) {
      this.error = String(error);
      this.lastEvent = 'bridge parse error';
    }
  }

  onPageEnd(context: common.UIAbilityContext): void {
    // First page end: initialize stores, then load the real runtime under the fixed origin
    // (the initial about:blank page is discarded). Later page ends are renderer restarts, so
    // bump the generation and restart the runtime command surface.
    if (!this.fixedOriginLoaded) {
      this.fixedOriginLoaded = true;
      this.initializeTools(context)
        .catch((error: Error) => {
          this.error = `工具存储初始化失败：${String(error)}`;
        })
        .then(() => this.loadFixedOrigin(context))
        .catch((error: Error) => {
          this.error = String(error);
          this.lastEvent = 'fixed origin load failed';
        });
      return;
    }
    this.ready = true;
    this.webViewGeneration += 1;
    this.lastEvent = 'page finished';
    this.runJs('window.QhAgent && window.QhAgent.start()');
  }

  private async loadFixedOrigin(context: common.UIAbilityContext): Promise<void> {
    // loadData with baseUrl + historyUrl set to the fixed origin keeps storage stable; loading
    // the rawfile via file:// would give each renderer a different opaque origin.
    const data = await context.resourceManager.getRawFileContent('agent/index.html');
    const html = util.TextDecoder.create('utf-8').decodeToString(data);
    this.controller.loadData(html, 'text/html', 'UTF-8', FIXED_ORIGIN, FIXED_ORIGIN);
  }

  prepareWebViewRebuild(): void {
    // Called before the page is destroyed/recreated; in-flight events are meaningless then.
    this.fixedOriginLoaded = false;
    this.ready = false;
    this.awaitingReply = false;
    this.approvalJson = '';
    this.modelsJson = '';
    this.lastEvent = 'webview rebuilding';
  }

  async initializeTools(context: common.UIAbilityContext): Promise<void> {
    if (this.toolExecutor !== undefined) {
      return;
    }
    await this.configStore.initialize(context);
    this.hasModelConfig = this.configStore.hasConfig();
    this.connecting = this.hasModelConfig;
    this.configReady = true;
    if (this.promptStore === undefined) {
      this.promptStore = new AgentPromptStore();
    }
    await this.promptStore.initialize(context);
    this.promptsReady = true;
    const repository = TaskRepository.shared();
    await repository.initialize(context);
    this.abilityContext = context;
    this.toolExecutor = new AgentToolExecutor(
      new TaskRepositoryAgentToolStore(repository, () => this.externalCalendarSnapshot)
    );
    subscribeExternalCalendarChanged(() => this.refreshExternalCalendar());
    this.refreshExternalCalendar();
  }

  /** Account switch, logout and 401 must drop the previous workspace's cached events. */
  clearExternalCalendarSnapshot(): void {
    // Bumping the generation first invalidates every in-flight refresh; the cleared snapshot
    // then stays authoritative until a new account triggers a new refresh.
    this.externalCalendarGeneration += 1;
    this.externalCalendarRefreshing = false;
    const cleared = new AgentExternalEventSnapshot([], 'not_configured');
    const today = todayIso();
    cleared.from = addDaysIso(today, -30);
    cleared.to = addDaysIso(today, 90);
    cleared.reason = '尚未登录清辉服务器或登录已失效。';
    this.externalCalendarSnapshot = cleared;
  }

  /**
   * The Agent bridge is synchronous, so external events are preloaded into memory. Refresh
   * never blocks the Agent runtime; a failed optional calendar keeps the last snapshot.
   */
  refreshExternalCalendar(): void {
    if (this.abilityContext === undefined || this.externalCalendarRefreshing) {
      return;
    }
    this.externalCalendarRefreshing = true;
    const generation = this.externalCalendarGeneration;
    this.refreshExternalCalendarSnapshot(this.abilityContext, generation)
      .catch((error: Error) => {
        if (generation === this.externalCalendarGeneration) {
          const current = this.externalCalendarSnapshot;
          const failed = new AgentExternalEventSnapshot(current.events, 'error');
          failed.from = current.from;
          failed.to = current.to;
          failed.coverageFrom = current.coverageFrom;
          failed.coverageTo = current.coverageTo;
          failed.fetchedAt = current.fetchedAt;
          failed.reason = '外部日历读取失败，显示上次缓存。';
          this.externalCalendarSnapshot = failed;
        }
        this.lastEvent = `external calendar refresh failed: ${String(error)}`;
      })
      .then(() => {
        this.externalCalendarRefreshing = false;
      });
  }

  private async refreshExternalCalendarSnapshot(
    context: common.UIAbilityContext,
    generation: number
  ): Promise<void> {
    await ExternalCalendarCache.shared().initialize(context);
    const session = await ExternalCalendarSession.load();
    if (generation !== this.externalCalendarGeneration) {
      return;
    }
    const today = todayIso();
    // Cache window is wider than the default tool query (±30/90) so the tool can serve a
    // wider user-specified range from cache; coverage fields tell the store when it cannot.
    const window = new ExternalEventWindow(addDaysIso(today, -366), addDaysIso(today, 366));
    if (!session.authenticated) {
      const missing = new AgentExternalEventSnapshot([], 'not_configured');
      missing.reason = '尚未登录清辉服务器或登录已失效。';
      missing.from = addDaysIso(today, -30);
      missing.to = addDaysIso(today, 90);
      missing.coverageFrom = window.from;
      missing.coverageTo = window.to;
      this.externalCalendarSnapshot = missing;
      return;
    }
    const subscriptions = await ExternalCalendarCache.shared().getSubscriptions(session.workspaceId);
    // The cache is workspace-scoped; a late result after an account switch must be dropped
    // even if the previous workspace id was still readable.
    if (generation !== this.externalCalendarGeneration) {
      return;
    }
    const enabled = subscriptions.filter((subscription) => subscription.enabled);
    if (enabled.length === 0) {
      const missing = new AgentExternalEventSnapshot([], 'not_configured');
      missing.reason = '没有启用的外部日历订阅。';
      missing.from = addDaysIso(today, -30);
      missing.to = addDaysIso(today, 90);
      missing.coverageFrom = window.from;
      missing.coverageTo = window.to;
      this.externalCalendarSnapshot = missing;
      return;
    }
    const cached = await ExternalCalendarCache.shared().getEvents(session.workspaceId, window);
    if (generation !== this.externalCalendarGeneration) {
      return;
    }
    let syncing = true;
    let fetchedAt = '';
    // The snapshot stays "syncing" only until the first enabled subscription has synced; once any
    // subscription has lastSyncedAt the status is no longer syncing.
    for (const subscription of enabled) {
      if (subscription.lastSyncedAt.length > 0) {
        syncing = false;
        if (subscription.lastSyncedAt > fetchedAt) {
          fetchedAt = subscription.lastSyncedAt;
        }
      }
    }
    const snapshot = new AgentExternalEventSnapshot(
      cached.map((event: ExternalCalendarEvent) => agentExternalEventFrom(event)),
      syncing ? 'syncing' : 'ok'
    );
    snapshot.from = addDaysIso(today, -30);
    snapshot.to = addDaysIso(today, 90);
    snapshot.coverageFrom = window.from;
    snapshot.coverageTo = window.to;
    snapshot.fetchedAt = fetchedAt;
    this.externalCalendarSnapshot = snapshot;
    if (await ExternalCalendarCache.shared().hasFreshWindow(
      session.workspaceId, window, EXTERNAL_CALENDAR_CACHE_TTL_MS)) {
      return;
    }
    try {
      const client = new ExternalCalendarHttpClient(session.serverUrl, session.deviceId);
      const remote = await client.listEvents(session.token, window);
      await ExternalCalendarCache.shared().replaceWindowEvents(session.workspaceId, window, remote);
      const refreshed = await ExternalCalendarCache.shared().getEvents(session.workspaceId, window);
      if (generation !== this.externalCalendarGeneration) {
        return;
      }
      const updated = new AgentExternalEventSnapshot(
        refreshed.map((event: ExternalCalendarEvent) => agentExternalEventFrom(event)),
        'ok'
      );
      updated.from = snapshot.from;
      updated.to = snapshot.to;
      updated.coverageFrom = window.from;
      updated.coverageTo = window.to;
      updated.fetchedAt = new Date().toISOString();
      this.externalCalendarSnapshot = updated;
    } catch (_) {
      if (generation !== this.externalCalendarGeneration) {
        return;
      }
      // Optional calendar failure keeps the last cached events but marks them stale, so the
      // model can say "may be incomplete" instead of claiming there are no events.
      const stale = new AgentExternalEventSnapshot(snapshot.events, 'error');
      stale.from = snapshot.from;
      stale.to = snapshot.to;
      stale.coverageFrom = window.from;
      stale.coverageTo = window.to;
      stale.fetchedAt = snapshot.fetchedAt;
      stale.reason = '外部日历刷新失败，显示上次缓存。';
      this.externalCalendarSnapshot = stale;
    }
  }

  markdownSnapshot(): string {
    // Replays the full cached markdown state after the page is rebuilt; reset=true tells the
    // page to replace, not append, its current blocks.
    const all: string[] = [];
    this.markdownMessages.forEach((value: string) => {
      all.push(value);
    });
    return `{"type":"agentMarkdown","conversationId":${JSON.stringify(this.markdownConversationId)},"reset":true,"messages":[${all.join(',')}],"streaming":${this.markdownStreaming.length > 0 ? this.markdownStreaming : 'null'}}`;
  }

  hasConfig(): boolean {
    return this.configStore.hasConfig();
  }

  getConfig(): string {
    return this.configStore.configJson();
  }

  getOnline(): string {
    try {
      return connection.hasDefaultNetSync() ? '1' : '0';
    } catch (_) {
      return '1';
    }
  }

  baseUrl(): string {
    return this.configStore.baseUrl();
  }

  model(): string {
    return this.configStore.model();
  }

  enabledTools(): string[] {
    return this.configStore.enabledTools();
  }

  promptTemplate(): string {
    return this.configStore.promptTemplate();
  }

  settingsDraft(): AgentSettingsDraft {
    return this.configStore.draft();
  }

  profiles(): AgentProviderProfile[] {
    return this.configStore.profiles();
  }

  activeProfileId(): string {
    return this.configStore.activeProfileId();
  }

  activeProfile(): AgentProviderProfile | undefined {
    return this.configStore.activeProfile();
  }

  profile(profileId: string): AgentProviderProfile | undefined {
    return this.configStore.profile(profileId);
  }

  hasKeyForProfile(profileId: string): boolean {
    return this.configStore.hasKeyForProfile(profileId);
  }

  profileKey(profileId: string): string {
    return this.configStore.profileKey(profileId);
  }

  addProvider(preset: string, api: string, name: string): AgentProviderProfile | undefined {
    const profile = this.configStore.addProvider(preset, api, name);
    this.refreshModelConfig();
    return profile;
  }

  async updateProvider(
    profileId: string,
    name: string,
    api: string,
    baseUrl: string,
    model: string,
    models: AgentModelEntry[],
    apiKey: string,
  ): Promise<boolean> {
    const saved = await this.configStore.updateProvider(profileId, name, api, baseUrl, model,
      models, apiKey);
    this.refreshModelConfig();
    return saved;
  }

  setProviderEnabled(profileId: string, enabled: boolean): boolean {
    const changed = this.configStore.setProviderEnabled(profileId, enabled);
    this.refreshModelConfig();
    return changed;
  }

  selectProvider(profileId: string): boolean {
    const changed = this.configStore.selectProvider(profileId);
    this.refreshModelConfig();
    return changed;
  }

  addModelToProvider(profileId: string, modelId: string, name: string): boolean {
    const changed = this.configStore.addModelToProvider(profileId, modelId, name);
    this.refreshModelConfig();
    return changed;
  }

  removeModelFromProvider(profileId: string, modelId: string): boolean {
    const changed = this.configStore.removeModelFromProvider(profileId, modelId);
    this.refreshModelConfig();
    return changed;
  }

  selectModel(profileId: string, modelId: string): boolean {
    const changed = this.configStore.selectModel(profileId, modelId);
    this.refreshModelConfig();
    return changed;
  }

  mergeRemoteModels(profileId: string, models: AgentModelEntry[]): number {
    const added = this.configStore.mergeRemoteModels(profileId, models);
    this.refreshModelConfig();
    return added;
  }

  refreshModelConfig(): void {
    this.hasModelConfig = this.configStore.hasConfig();
  }

  /** Rebuilds the hidden runtime page after a provider, address or key change. */
  async restartRuntime(context?: common.UIAbilityContext): Promise<void> {
    // A restart drops the conversation pointer: the runtime reopens the stored current id and
    // re-announces it via agentReady. Raw snapshot/approval JSON must not survive it.
    this.hasModelConfig = this.configStore.hasConfig();
    this.connecting = true;
    this.currentConversationId = '';
    this.approvalJson = '';
    this.modelsJson = '';
    if (context !== undefined) {
      this.fixedOriginLoaded = true;
      await this.loadFixedOrigin(context);
    } else {
      this.runJs('window.QhAgent && window.QhAgent.start()');
    }
  }

  thinkingLevel(): string {
    return this.configStore.thinkingLevel();
  }

  saveThinkingLevel(level: string): void {
    this.configStore.saveThinkingLevel(level);
  }

  saveTools(enabled: string[]): void {
    this.configStore.saveTools(enabled);
  }

  savePromptTemplate(template: string): void {
    this.configStore.savePromptTemplate(template);
  }

  saveModel(provider: string, api: string, model: string): void {
    this.configStore.saveModel(provider, api, model);
  }

  /**
   * Persists the richer settings form. A provider, protocol, address or key change rebuilds
   * the runtime; a model-only change is picked up by the next message.
   */
  async saveSettingsDraft(
    draft: AgentSettingsDraft,
    apiKey: string,
    context?: common.UIAbilityContext,
  ): Promise<void> {
    const previousProvider = this.configStore.provider();
    const previousApi = this.configStore.api();
    const previousBaseUrl = this.configStore.baseUrl();
    const changedKey = apiKey.trim().length > 0;
    await this.configStore.saveSettings(draft, apiKey);
    this.hasModelConfig = this.configStore.hasConfig();
    this.awaitingReply = false;
    // The key is only present when the user typed a new one; provider/api/address changes
    // alter the provider instance, while model/tools/prompt are re-read on the next send.
    const restart = changedKey || previousProvider !== this.configStore.provider() ||
      previousApi !== this.configStore.api() ||
      previousBaseUrl !== this.configStore.baseUrl();
    if (!restart) {
      this.connecting = false;
      return;
    }
    this.connecting = true;
    this.currentConversationId = '';
    this.approvalJson = '';
    this.modelsJson = '';
    if (context !== undefined) {
      this.fixedOriginLoaded = true;
      await this.loadFixedOrigin(context);
    } else {
      this.runJs('window.QhAgent && window.QhAgent.start()');
    }
  }

  lastModels(): string {
    return this.modelsJson;
  }

  lastApproval(): string {
    return this.approvalJson;
  }

  requestModels(): void {
    this.modelsError = '';
    this.runJs('window.QhAgent && window.QhAgent.models()');
  }

  prompts(): AgentPrompt[] {
    return this.promptStore === undefined || !this.promptsReady ? [] : this.promptStore.list();
  }

  addPrompt(label: string, content: string): boolean {
    return this.promptStore !== undefined && this.promptsReady &&
      this.promptStore.add(label, content) !== undefined;
  }

  updatePrompt(id: string, label: string, content: string): boolean {
    return this.promptStore !== undefined && this.promptsReady &&
      this.promptStore.update(id, label, content);
  }

  deletePrompt(id: string): boolean {
    return this.promptStore !== undefined && this.promptsReady && this.promptStore.delete(id);
  }

  startHttp(requestId: string, method: string, url: string, headersJson: string, body: string | null): void {
    this.httpBridge.start(requestId, method, url, headersJson, body);
  }

  cancelHttp(requestId: string): void {
    this.httpBridge.cancel(requestId);
  }

  async saveConfig(
    baseUrl: string,
    model: string,
    apiKey: string,
    context?: common.UIAbilityContext,
  ): Promise<void> {
    await this.saveSettings(baseUrl, model, apiKey, this.enabledTools(), this.promptTemplate(), context);
  }

  async saveSettings(
    baseUrl: string,
    model: string,
    apiKey: string,
    enabledTools: string[],
    promptTemplate: string,
    context?: common.UIAbilityContext,
  ): Promise<void> {
    const previousBaseUrl = this.configStore.baseUrl();
    const previousModel = this.configStore.model();
    const changedKey = apiKey.trim().length > 0;
    await this.configStore.saveSettings(baseUrl, model, apiKey, enabledTools, promptTemplate);
    this.hasModelConfig = this.configStore.hasConfig();
    this.awaitingReply = false;
    const restart = changedKey || previousBaseUrl !== this.configStore.baseUrl() ||
      previousModel !== this.configStore.model();
    if (!restart) {
      // Tool and prompt changes are read by the runtime on the next send.
      this.connecting = false;
      return;
    }
    this.connecting = true;
    this.currentConversationId = '';
    if (context !== undefined) {
      // Reload the hidden runtime page so a fresh install cannot keep a half-started
      // ArkWeb context that missed the new config.
      this.fixedOriginLoaded = true;
      await this.loadFixedOrigin(context);
    } else {
      this.runJs('window.QhAgent && window.QhAgent.start()');
    }
  }

  subscribeTaskChanged(listener: () => void): void {
    if (this.taskChangedListeners.indexOf(listener) < 0) {
      this.taskChangedListeners.push(listener);
    }
  }

  unsubscribeTaskChanged(listener: () => void): void {
    const index = this.taskChangedListeners.indexOf(listener);
    if (index >= 0) {
      this.taskChangedListeners.splice(index, 1);
    }
  }

  approveOperation(operationId: string): void {
    if (operationId.length > 0) {
      this.approvedOperations.add(operationId);
    }
  }

  clearApproval(operationId: string): void {
    this.approvedOperations.delete(operationId);
  }

  private setComposerConversation(id: string): void {
    if (this.composerConversationId !== id) {
      this.error = '';
      this.composerConversationId = id;
      this.recoverableInput = this.inputsToRecover.get(id) ?? '';
    }
  }

  private keepSubmittedInput(): void {
    const input = this.submittedInput;
    if (input === undefined) { return; }
    this.submittedInput = undefined;
    this.inputsToRecover.set(input.conversationId, input.text);
    if (input.conversationId === this.composerConversationId) { this.recoverableInput = input.text; }
  }

  clearComposerRecovery(): void {
    this.submittedInput = undefined;
    this.inputsToRecover.clear();
    this.recoverableInput = '';
    this.pendingRunError = '';
  }

  takeRecoverableInput(): string {
    if (this.composerSwitching) { return ''; }
    const text = this.recoverableInput;
    this.inputsToRecover.delete(this.composerConversationId);
    this.recoverableInput = '';
    return text;
  }

  send(text: string): boolean {
    const id = this.composerConversationId;
    if (text.trim().length === 0 || !this.ready || this.awaitingReply || this.composerSwitching ||
      id.length === 0 || id !== this.currentConversationId) {
      return false;
    }
    const requestId = `qh-native-${Date.now()}-${++this.requestSequence}`;
    this.submittedInput = new AgentSubmittedInput(id, requestId, text);
    this.inputsToRecover.delete(id);
    this.recoverableInput = '';
    this.awaitingReply = true;
    if (!this.runJs(`window.QhAgent && window.QhAgent.send(${JSON.stringify(text)}, ${JSON.stringify(requestId)})`)) {
      this.submittedInput = undefined;
      this.awaitingReply = false;
      return false;
    }
    return true;
  }

  stopGeneration(): void {
    this.awaitingReply = false;
    this.runJs('window.QhAgent && window.QhAgent.stop()');
  }

  newConversation(): void {
    if (this.composerSwitching || !this.ready) { return; }
    this.composerSwitching = true;
    this.awaitingReply = false;
    this.currentConversationId = '';
    if (!this.runJs('window.QhAgent && window.QhAgent.newConversation()')) {
      this.currentConversationId = this.composerConversationId;
      this.composerSwitching = false;
    }
  }

  requestHistory(): void {
    this.runJs('window.QhAgent && window.QhAgent.history()');
  }

  openConversation(id: string): boolean {
    // A current-history row is a way back to the chat, not a request to abort its active turn.
    if (id.length === 0 || id === this.composerConversationId || this.composerSwitching || !this.ready) {
      return false;
    }
    this.composerSwitching = true;
    this.awaitingReply = false;
    this.currentConversationId = id;
    if (!this.runJs(`window.QhAgent && window.QhAgent.openConversation(${JSON.stringify(id)})`)) {
      this.currentConversationId = this.composerConversationId;
      this.composerSwitching = false;
      return false;
    }
    return true;
  }

  renameConversation(id: string, title: string): void {
    if (id.length === 0 || title.trim().length === 0) {
      return;
    }
    this.runJs(`window.QhAgent && window.QhAgent.renameConversation(${JSON.stringify(id)}, ${JSON.stringify(title.trim())})`);
  }

  deleteConversation(id: string): void {
    if (id.length === 0) {
      return;
    }
    this.runJs(`window.QhAgent && window.QhAgent.deleteConversation(${JSON.stringify(id)})`);
  }

  private rejectPendingApproval(): void {
    // The sheet is dismissed by a state change (idle/failed/switch), not by the user; resolve
    // the runtime promise as rejected so the write never silently executes later.
    if (this.approvalJson.length === 0) {
      return;
    }
    try {
      const event = JSON.parse(this.approvalJson) as Record<string, Object>;
      const operationId = String(event.operationId ?? '');
      if (operationId.length > 0) {
        this.approveInRuntime(operationId, false);
      }
    } catch (_) {
      // A malformed cached event still gets cleared by the caller.
    }
  }

  approveInRuntime(operationId: string, allow: boolean): void {
    this.approvalJson = '';
    this.runJs(`window.QhAgent && window.QhAgent.approve(${JSON.stringify(operationId)}, ${allow})`);
  }

  callTool(name: string, argsJson: string, operationId: string): string {
    // Disabled tools return a stable code instead of executing; the runtime's enabled list
    // may lag a settings change by one message, so this is the authoritative gate.
    if (this.configStore.enabledTools().indexOf(name) < 0) {
      return JSON.stringify({
        ok: false,
        code: 'TOOL_DISABLED',
        message: '该工具已在助手设置中关闭',
        data: null,
        details: null
      });
    }
    if (this.toolExecutor === undefined) {
      return JSON.stringify({
        ok: false,
        code: 'UNAVAILABLE',
        message: '工具执行器尚未初始化',
        data: null,
        details: null
      });
    }
    const write = AgentToolCatalog.isWrite(name);
    // Every call consumes any stored grant (one-shot); a write with no grant executes with
    // AgentApproval.none and is rejected by the executor's approval gate.
    const approved = !write || this.approvedOperations.delete(operationId);
    const approval = approved ? AgentApproval.explicitConfirmed : AgentApproval.none;
    return executeToolJson(this.toolExecutor, name, argsJson, operationId, approval);
  }

  onRenderExited(): void {
    // ArkWeb can kill the renderer while the page is backgrounded. Drop transient UI events
    // and force the next onPageEnd to re-run the first-load path (reload rawfile + start).
    this.ready = false;
    this.awaitingReply = false;
    this.composerSwitching = false;
    this.rendererRestarts += 1;
    this.approvalJson = '';
    this.modelsJson = '';
    this.lastEvent = 'renderer exited';
    this.fixedOriginLoaded = false;
  }

  private runJs(script: string): boolean {
    try {
      this.controller.runJavaScript(script);
      return true;
    } catch (error) {
      this.error = String(error);
      this.lastEvent = 'runJavaScript failed';
      return false;
    }
  }
}

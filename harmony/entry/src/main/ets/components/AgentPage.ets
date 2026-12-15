// Assistant landing page and conversation host. History/providers/prompts/system/tools
// subpages are local overlays, not NavPathStack routes, because Back must close them
// before leaving the assistant section. Approval is brokered by AgentRuntimeHost; the
// sheet only relays allow/reject and a dismissal rejects. Android counterpart:
// AgentPage.kt; shared agent UX: docs/AGENT_PAGE_UX.md.
import { common } from '@kit.AbilityKit';
import { FrameCallback, LengthMetrics, window } from '@kit.ArkUI';
import { pasteboard } from '@kit.BasicServicesKit';
import { QhButton, QhIconButton, QhTextField, QhTextButton } from './QhPrimitives';
import { QhSpinner } from './QhSpinner';
import { QhIcon } from './QhIcon';
import { QhDialogWindow, QhDialogWindowBody } from './QhDialogWindow';
import { QhDialogResult } from './QhDialogLifecycle';
import { QhAgentTypingIndicator } from './QhAgentTypingIndicator';
import { QhContextAction, QhContextMenu } from './QhContextMenu';
import { QhMenu, QhMenuItem } from './QhMenu';
import { AgentModelItemUi, QhAgentModelMenu } from './QhAgentModelMenu';
import {
  AgentChatMessage,
  AgentMessageContent,
  AgentToolCallView,
  AgentToolResultView,
  agentToolLabel
} from './AgentMessageContent';
import { AgentApprovalField, AgentApprovalSheet, AgentApprovalView } from './AgentApprovalSheet';
import { AgentConversationView, AgentHistoryPage } from './AgentHistoryPage';
import { QhAgentThinkingChip } from './QhAgentThinkingChip';
import { AgentAssistantSettingsPage } from './AgentAssistantSettingsPage';
import { AgentProviderSettingsPage } from './AgentProviderSettingsPage';
import { AgentPromptManagerPage } from './AgentPromptPages';
import { AgentSystemPromptPage } from './AgentSystemPromptPage';
import { AgentToolSettingsPage } from './AgentToolSettingsPage';
import { QhBorder, QhControl, QhMotion, QhRadius, QhSpacing, QhType, QhWeights, qhColors } from '../theme/QinghuiTheme';
import { AgentRuntimeHost } from '../agent/AgentRuntimeHost';
import { AgentConversationViewport, AgentReadingAnchor } from '../agent/AgentConversationViewport';
import { MarkdownBlock, markdownPlainText, parseMarkdownEvent } from '../agent/AgentMarkdownModels';
import { AgentPrompt } from '../agent/AgentPromptModels';
import { AgentSettingsDraft, AgentToolCatalog } from '../agent/AgentSettingsModels';
import {
  AgentModelCatalog,
  AgentModelInfo,
  AgentProviderTable,
  AgentThinkingLevels
} from '../agent/AgentModelCatalog';
import { AgentConfigDefaults } from '../agent/AgentModelConfigModels';
import {
  AgentModelEntry,
  AgentProviderProfile
} from '../agent/AgentProviderProfiles';
import { QhAgentPromptChip } from './QhAgentPromptChip';
import { requestQhInputFocus } from './QhFocus';
import { QhInteractionRules } from '../interaction/QhInteractionRules';

const SUB_HISTORY: string = 'history';
const SUB_SETTINGS: string = 'settings';
const SUB_PROVIDERS: string = 'providers';
const SUB_PROMPTS: string = 'prompts';
const SUB_SYSTEM_PROMPT: string = 'systemPrompt';
const SUB_TOOLS: string = 'tools';

interface AgentMessageJson {
  id?: string;
  role?: string;
  text?: string;
  thinking?: string;
  thinkingMs?: number;
  thinkingSeconds?: number;
  toolCalls?: AgentToolCallJson[];
}

interface AgentToolCallJson {
  callId?: string;
  name?: string;
  arguments?: Object;
  status?: string;
  inputSummary?: string;
  resultSummary?: string;
  result?: AgentToolResultJson | null;
  error?: string;
}

interface AgentToolResultJson {
  task?: AgentResultTaskJson | null;
  deleted?: boolean;
  isError?: boolean;
}

interface AgentResultTaskJson {
  id?: string;
  title?: string;
  dueDate?: string;
  dueTime?: string;
  projectId?: string;
  completed?: boolean;
  deleted?: boolean;
  readOnly?: boolean;
}

interface AgentStreamingJson {
  text?: string;
  thinking?: string;
  thinkingMs?: number;
  thinkingSeconds?: number;
  toolCalls?: AgentToolCallJson[];
}

interface AgentSnapshotJson {
  messages?: AgentMessageJson[];
  streaming?: AgentStreamingJson | null;
  streamingText?: string;
  streamingThinking?: string;
  status?: string;
}

interface AgentApprovalFieldJson {
  label?: string;
  value?: string;
}

interface AgentApprovalJson {
  operationId?: string;
  name?: string;
  label?: string;
  title?: string;
  summary?: string;
  fields?: AgentApprovalFieldJson[];
  warning?: string;
  details?: Object | null;
  arguments?: Object;
}

interface AgentHistoryItemJson {
  id?: string;
  title?: string;
  current?: boolean;
  updatedAt?: number;
}

interface AgentHistoryJson {
  conversations?: AgentHistoryItemJson[];
}

class AgentSnapshotView {
  messages: AgentChatMessage[] = [];
  streaming: AgentChatMessage = new AgentChatMessage('', false, '');
  hasStreaming: boolean = false;
  status: string = 'idle';
}

class AgentLayoutFrame extends FrameCallback {
  private readonly run: () => void;

  constructor(run: () => void) {
    super();
    this.run = run;
  }

  onFrame(_time: number): void { this.run(); }
  onIdle(_remaining: number): void {}
}

function defaultAgentSettings(): AgentSettingsDraft {
  return new AgentSettingsDraft(
    AgentConfigDefaults.PROVIDER,
    AgentConfigDefaults.API,
    AgentConfigDefaults.BASE_URL,
    AgentConfigDefaults.MODEL,
    false,
    AgentConfigDefaults.PROVIDER,
    AgentConfigDefaults.THINKING_LEVEL,
    [],
    [],
    '',
  );
}

@ComponentV2
export struct AgentPage {
  @Param dark: boolean = false;
  @Provider('qhAppearancePage') appearancePage: string = 'assistant';
  @Param active: boolean = true;
  @Param backSignal: number = 0;
  @Param keyboardHeightPx: number = 0;
  @Param keyboardMotionActive: boolean = false;
  @Param bottomChromeHeight: number = 0;
  @Param host: AgentRuntimeHost = AgentRuntimeHost.shared();
  @Param workspaceGeneration: number = -1;
  @Param projectNames: Map<string, string> = new Map<string, string>();
  @Event onOpenTask: (id: string) => void = (id: string) => {};
  @Event onPageOpenChange: (open: boolean) => void = (_open: boolean) => {};
  @Event onComposerActiveChange: (active: boolean) => void = (_active: boolean) => {};
  @Local draft: string = '';
  private draftConversationId: string = '';
  private composerDrafts: Map<string, string> = new Map<string, string>();
  @Local snapshotView: AgentSnapshotView = new AgentSnapshotView();
  @Local markdownByMessage: Map<string, MarkdownBlock[]> = new Map<string, MarkdownBlock[]>();
  @Local streamingBlocks: MarkdownBlock[] = [];
  @Local markdownConversationId: string = '';
  @Local markdownVersions: Map<string, number> = new Map<string, number>();
  @Local truncatedMessages: Map<string, boolean> = new Map<string, boolean>();
  @Local streamingTruncated: boolean = false;
  @Local selectionMessageId: string = '';
  @Local contextMessageId: string = '';
  @Local contextMessageUser: boolean = false;
  @Local contextMessageText: string = '';
  @Local contextPlain: string = '';
  @Local followLatest: boolean = true;
  @Local conversationOverflow: boolean = false;
  @Local composerActive: boolean = false;
  @Local backPressed: boolean = false;
  @Local thinkingExpanded: string[] = [];
  @Local toolExpanded: string[] = [];
  @Local subPage: string = '';
  @Local moreOpen: boolean = false;
  @Local historyLoading: boolean = false;
  @Local historyError: string = '';
  @Local conversations: AgentConversationView[] = [];
  @Local promptItems: AgentPrompt[] = [];
  @Local profiles: AgentProviderProfile[] = [];
  @Local activeProfileId: string = '';
  @Local activeProfileHasKey: boolean = false;
  @Local settings: AgentSettingsDraft = defaultAgentSettings();
  @Local enabledTools: string[] = [];
  @Local systemPrompt: string = '';
  @Local catalog: AgentModelCatalog = AgentModelCatalog.parse('');
  @Local catalogLoaded: boolean = false;
  @Local catalogLoading: boolean = false;
  @Local catalogError: string = '';
  @Local approval: AgentApprovalView = AgentApprovalView.empty();
  @Local hasApproval: boolean = false;
  @Local approvalUiError: string = '';
  @Local dialogUiError: string = '';
  @Local deleteApproval: AgentApprovalView = AgentApprovalView.empty();
  @Local hasDeleteApproval: boolean = false;
  @Local topInset: number = 0;
  @Local bottomInset: number = 0;
  private agentScroller: Scroller = new Scroller();
  private approvalWindow: QhDialogWindow = new QhDialogWindow();
  private deleteWindow: QhDialogWindow = new QhDialogWindow();
  private contextWindow: QhDialogWindow = new QhDialogWindow();
  private thinkingWindow: QhDialogWindow = new QhDialogWindow();
  private approvalRejectOnClose: boolean = false;
  private mounted: boolean = false;
  private userScrolling: boolean = false;
  private followFrameQueued: boolean = false;
  private anchorRestoreFrameQueued: boolean = false;
  private listViewportHeight: number = 0;
  private lastVisibleStartIndex: number = -1;
  private readingAnchor: AgentReadingAnchor = new AgentReadingAnchor();
  private hostWindow: window.Window | undefined = undefined;
  private readonly systemInsetsChanged = (_change: window.AvoidAreaOptions): void => {
    if (this.hostWindow !== undefined) {
      this.applyWindowInsets(this.hostWindow);
    }
  };

  aboutToAppear(): void {
    this.mounted = true;
    this.updateWindowInsets();
    this.reloadProfiles();
    this.host.refreshExternalCalendar();
    this.applyMarkdownJson(this.host.markdownSnapshot());
    this.snapshotView = this.parseSnapshot();
    this.loadConversationDraft();
    this.applyModelsJson();
    this.applyHistoryJson();
    if (this.host.approvalJson.length > 0) {
      this.onApprovalChanged();
    }
    this.scheduleFollow();
  }

  aboutToDisappear(): void {
    this.mounted = false;
    this.approvalRejectOnClose = false;
    this.setComposerActive(false);
    this.hostWindow?.off('avoidAreaChange', this.systemInsetsChanged);
    this.hostWindow = undefined;
    const ui = this.getUIContext();
    this.approvalWindow.close(ui);
    this.deleteWindow.close(ui);
    this.contextWindow.close(ui);
    this.thinkingWindow.close(ui);
  }

  private updateWindowInsets(): void {
    const context = this.getUIContext().getHostContext();
    if (context === undefined) {
      return;
    }
    window.getLastWindow(context as common.UIAbilityContext).then((windowClass: window.Window) => {
      if (!this.mounted) {
        return;
      }
      if (this.hostWindow !== windowClass) {
        this.hostWindow?.off('avoidAreaChange', this.systemInsetsChanged);
        this.hostWindow = windowClass;
        windowClass.on('avoidAreaChange', this.systemInsetsChanged);
      }
      this.applyWindowInsets(windowClass);
    }).catch(() => {});
  }

  private applyWindowInsets(windowClass: window.Window): void {
    try {
      const system = windowClass.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM);
      this.topInset = this.getUIContext().px2vp(system.topRect.height);
      const indicator = windowClass.getWindowAvoidArea(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR);
      this.bottomInset = this.getUIContext().px2vp(Math.max(system.bottomRect.height, indicator.bottomRect.height));
    } catch (_) {
      // Keep the last valid insets if the window is mid-transition.
    }
  }

  private hostContext(): common.UIAbilityContext | undefined {
    return this.getUIContext().getHostContext() as common.UIAbilityContext | undefined;
  }

  private clearFocusAndKeyboard(): void {
    this.setComposerActive(false);
    this.getUIContext().getFocusController().clearFocus();
  }

  private setComposerActive(active: boolean): void {
    if (this.composerActive === active) {
      return;
    }
    this.composerActive = active;
    this.onComposerActiveChange(active);
  }

  @Monitor('host.snapshotJson')
  onSnapshotChanged(): void {
    this.snapshotView = this.parseSnapshot();
    if (!this.conversationOverflow) {
      this.scheduleFollow();
    }
  }

  @Monitor('workspaceGeneration')
  onWorkspaceGenerationChanged(): void {
    this.composerDrafts.clear();
    this.host.clearComposerRecovery();
    this.loadConversationDraft();
  }

  @Monitor('host.composerConversationId')
  onComposerConversationChanged(): void {
    this.loadConversationDraft();
  }

  private loadConversationDraft(): void {
    this.draftConversationId = this.host.composerConversationId;
    this.draft = this.composerDrafts.get(this.draftConversationId) ?? '';
  }

  private editConversationDraft(value: string): void {
    const key = this.draftConversationId;
    if (key.length === 0 || key !== this.host.composerConversationId || this.host.composerSwitching) { return; }
    this.draft = value;
    if (value.length === 0) { this.composerDrafts.delete(key); }
    else { this.composerDrafts.set(key, value); }
  }

  @Monitor('host.markdownLatestJson')
  onMarkdownChanged(): void {
    this.applyMarkdownJson(this.host.markdownLatestJson);
    this.snapshotView = this.parseSnapshot();
    if (!this.conversationOverflow) {
      this.scheduleFollow();
    }
  }

  @Monitor('host.approvalJson')
  onApprovalChanged(): void {
    const raw = this.host.approvalJson;
    if (raw.length === 0) {
      this.hasApproval = false;
      this.hasDeleteApproval = false;
      this.approvalUiError = '';
      this.approvalRejectOnClose = false;
      this.deleteWindow.close(this.getUIContext());
      this.approvalWindow.close(this.getUIContext());
      return;
    }
    const parsed = this.parseApproval(raw);
    if (parsed.operationId.length === 0) {
      return;
    }
    const changed = this.hasApproval && this.approval.operationId !== parsed.operationId;
    this.approval = parsed;
    this.hasApproval = true;
    if (changed) {
      this.approvalRejectOnClose = false;
      this.hasDeleteApproval = false;
      this.deleteWindow.close(this.getUIContext());
      this.approvalWindow.close(this.getUIContext());
    }
    this.openApprovalWindow();
  }

  @Monitor('active')
  onActiveChanged(): void {
    if (!this.active) {
      this.userScrolling = false;
      this.setComposerActive(false);
      this.approvalRejectOnClose = false;
      this.hasDeleteApproval = false;
      this.approvalWindow.close(this.getUIContext());
      this.deleteWindow.close(this.getUIContext());
      this.contextWindow.close(this.getUIContext());
      this.thinkingWindow.close(this.getUIContext());
    }
    if (!this.active && this.subPage.length > 0) {
      this.subPage = '';
      this.onPageOpenChange(false);
    }
    this.openApprovalWindow();
    this.scheduleFollow();
  }

  @Monitor('backSignal')
  onBackSignalChanged(): void {
    if (this.subPage === SUB_PROVIDERS) {
      if (this.profiles.length === 0) {
        this.closeSubPage();
      } else {
        this.openSubPage(SUB_SETTINGS);
      }
    } else if (this.subPage.length > 0) {
      this.closeSubPage();
    }
  }

  @Monitor('host.modelsJson')
  onModelsChanged(): void {
    this.applyModelsJson();
  }

  @Monitor('host.historyJson')
  onHistoryChanged(): void {
    this.applyHistoryJson();
  }

  @Monitor('host.configReady', 'host.hasModelConfig')
  onConfigReady(): void {
    this.reloadProfiles();
  }

  @Monitor('host.promptsReady')
  onPromptsReady(): void {
    this.reloadPrompts();
  }

  @Monitor('host.ready', 'host.connecting')
  onRuntimeStateChanged(): void {
    this.reloadProfiles();
  }

  @Monitor('host.modelsError')
  onModelsErrorChanged(): void {
    if (this.host.modelsError.length > 0) {
      this.catalogLoading = false;
      this.catalogError = this.host.modelsError;
    }
  }

  private reloadProfiles(): void {
    this.profiles = this.host.profiles();
    this.activeProfileId = this.host.activeProfileId();
    this.activeProfileHasKey = this.host.hasKeyForProfile(this.activeProfileId);
    this.reloadSettings();
  }

  private reloadSettings(): void {
    this.settings = this.host.settingsDraft();
    this.enabledTools = this.host.enabledTools();
    this.systemPrompt = this.host.promptTemplate();
    this.reloadPrompts();
  }

  private reloadPrompts(): void {
    this.promptItems = this.host.prompts();
  }

  private applyModelsJson(): void {
    if (this.host.modelsJson.length === 0) {
      return;
    }
    const parsed = AgentModelCatalog.parse(this.host.modelsJson);
    if (parsed.providers().length > 0) {
      this.catalog = parsed;
      this.catalogLoaded = true;
      this.catalogError = '';
    } else {
      this.catalogError = '模型列表暂不可用';
    }
    this.catalogLoading = false;
  }

  private applyHistoryJson(): void {
    const raw = this.host.historyJson;
    if (raw.length === 0) {
      return;
    }
    try {
      const parsed = JSON.parse(raw) as AgentHistoryJson;
      const items: AgentConversationView[] = [];
      for (const item of parsed.conversations ?? []) {
        if (item.id === undefined || item.id.length === 0) {
          continue;
        }
        items.push(new AgentConversationView(
          item.id,
          item.title === undefined || item.title.length === 0 ? '新会话' : item.title,
          item.current === true,
          item.updatedAt === undefined ? 0 : item.updatedAt,
        ));
      }
      this.conversations = items;
      this.historyError = '';
    } catch (_) {
      this.historyError = '会话列表加载失败';
    }
    this.historyLoading = false;
  }

  /** Remote models are only requested after the user confirms the refresh action. */
  private requestRemoteModels(): void {
    if (this.catalogLoading) {
      return;
    }
    if (!this.host.ready) {
      this.catalogLoading = false;
      this.catalogError = '助手尚未连接，请稍后再试';
      return;
    }
    this.catalogError = '';
    this.catalog = AgentModelCatalog.parse('');
    this.catalogLoaded = false;
    this.catalogLoading = true;
    this.host.requestModels();
  }

  private applyMarkdownJson(json: string): void {
    const event = parseMarkdownEvent(json);
    if (event === undefined) {
      return;
    }
    const conversationId = event.conversationId ?? '';
    const conversationChanged = conversationId.length > 0 && conversationId !== this.markdownConversationId;
    if (event.reset === true || conversationChanged) {
      this.markdownByMessage = new Map<string, MarkdownBlock[]>();
      this.markdownVersions = new Map<string, number>();
      this.truncatedMessages = new Map<string, boolean>();
    }
    if (conversationChanged) {
      this.selectionMessageId = '';
      this.contextMessageId = '';
      this.thinkingExpanded = [];
      this.toolExpanded = [];
    }
    this.markdownConversationId = conversationId;
    const next = new Map<string, MarkdownBlock[]>(this.markdownByMessage);
    const nextVersions = new Map<string, number>(this.markdownVersions);
    const nextTruncated = new Map<string, boolean>(this.truncatedMessages);
    for (const item of event.messages ?? []) {
      if (item.id !== undefined && item.id.length > 0) {
        next.set(item.id, item.blocks ?? []);
        nextVersions.set(item.id, (nextVersions.get(item.id) ?? 0) + 1);
        if (item.truncated === true) {
          nextTruncated.set(item.id, true);
        } else {
          nextTruncated.delete(item.id);
        }
      }
    }
    this.markdownByMessage = next;
    this.markdownVersions = nextVersions;
    this.truncatedMessages = nextTruncated;
    const streaming = event.streaming;
    this.streamingBlocks = streaming === undefined || streaming === null ? [] : (streaming.blocks ?? []);
    this.streamingTruncated = streaming !== undefined && streaming !== null && streaming.truncated === true;
  }

  private prettyArguments(value: Object | undefined | null): string {
    if (value === undefined || value === null) {
      return '';
    }
    try {
      return JSON.stringify(value, null, 2);
    } catch (_) {
      return '';
    }
  }

  private thinkingSeconds(item: AgentMessageJson | AgentStreamingJson): number {
    const millis = item.thinkingMs === undefined ? 0 : item.thinkingMs;
    if (millis > 0) {
      return Math.max(1, Math.floor(millis / 1000));
    }
    const seconds = item.thinkingSeconds === undefined ? 0 : item.thinkingSeconds;
    return seconds > 0 ? seconds : 0;
  }

  private parseToolCalls(raw: AgentToolCallJson[] | undefined): AgentToolCallView[] {
    const calls: AgentToolCallView[] = [];
    for (const item of raw ?? []) {
      const callId = item.callId === undefined ? '' : item.callId;
      const name = item.name === undefined ? '' : item.name;
      if (callId.length === 0 || name.length === 0) {
        continue;
      }
      const args = item.arguments;
      let completedFalse = false;
      if (args !== undefined) {
        const record = args as Record<string, Object>;
        const completedValue = record['completed'];
        completedFalse = typeof completedValue === 'boolean' && completedValue === false;
      }
      let resultView: AgentToolResultView | undefined = undefined;
      const resultRaw = item.result;
      if (resultRaw !== undefined && resultRaw !== null) {
        const task = resultRaw.task;
        resultView = new AgentToolResultView(
          task === undefined || task === null || task.id === undefined ? '' : task.id,
          task === undefined || task === null || task.title === undefined ? '' : task.title,
          task === undefined || task === null || task.dueDate === undefined ? '' : task.dueDate,
          task === undefined || task === null || task.dueTime === undefined ? '' : task.dueTime,
          task === undefined || task === null || task.projectId === undefined ? '' : task.projectId,
          task === undefined || task === null ? false : task.readOnly === true,
          resultRaw.deleted === true,
          resultRaw.isError === true,
        );
      }
      calls.push(new AgentToolCallView(
        callId,
        name,
        item.status === undefined ? 'unknown' : item.status,
        item.inputSummary === undefined ? '' : item.inputSummary,
        item.resultSummary === undefined ? '' : item.resultSummary,
        item.error === undefined ? '' : item.error,
        this.prettyArguments(args),
        completedFalse,
        resultView,
      ));
    }
    return calls;
  }

  private parseSnapshot(): AgentSnapshotView {
    const view = new AgentSnapshotView();
    const raw = this.host.snapshotJson;
    if (raw.length === 0) {
      return view;
    }
    try {
      const parsed = JSON.parse(raw) as AgentSnapshotJson;
      view.status = parsed.status === undefined ? 'idle' : parsed.status;
      let index = 0;
      for (const item of parsed.messages ?? []) {
        const role = item.role === undefined ? '' : item.role;
        const id = item.id === undefined || item.id.length === 0 ? String(index) : item.id;
        const text = item.text === undefined ? '' : item.text;
        index += 1;
        if (role === 'user') {
          if (text.trim().length > 0) {
            view.messages.push(new AgentChatMessage(id, true, text));
          }
          continue;
        }
        const thinking = item.thinking === undefined ? '' : item.thinking;
        const calls = this.parseToolCalls(item.toolCalls);
        if (text.trim().length === 0 && thinking.trim().length === 0 && calls.length === 0) {
          continue;
        }
        view.messages.push(new AgentChatMessage(
          id, false, text, thinking, this.thinkingSeconds(item), calls));
      }
      const streaming = parsed.streaming;
      if (streaming !== undefined && streaming !== null) {
        const text = streaming.text === undefined ? '' : streaming.text;
        const thinking = streaming.thinking === undefined ? '' : streaming.thinking;
        const calls = this.parseToolCalls(streaming.toolCalls);
        if (text.trim().length > 0 || thinking.trim().length > 0 || calls.length > 0) {
          view.streaming = new AgentChatMessage(
            'streaming', false, text, thinking, this.thinkingSeconds(streaming), calls);
          view.hasStreaming = true;
        }
      } else {
        const text = parsed.streamingText === undefined ? '' : parsed.streamingText;
        const thinking = parsed.streamingThinking === undefined ? '' : parsed.streamingThinking;
        if (text.trim().length > 0 || thinking.trim().length > 0) {
          view.streaming = new AgentChatMessage('streaming', false, text, thinking);
          view.hasStreaming = true;
        }
      }
    } catch (_) {
      view.status = 'idle';
    }
    return view;
  }

  private parseApproval(raw: string): AgentApprovalView {
    if (raw.length === 0) {
      return AgentApprovalView.empty();
    }
    try {
      const parsed = JSON.parse(raw) as AgentApprovalJson;
      const name = parsed.name === undefined ? '' : parsed.name;
      const fields: AgentApprovalField[] = [];
      for (const field of parsed.fields ?? []) {
        const label = field.label === undefined ? '' : field.label;
        const value = field.value === undefined ? '' : field.value;
        if (label.length > 0 || value.length > 0) {
          fields.push(new AgentApprovalField(label, value));
        }
      }
      let details = '';
      if (parsed.details !== undefined && parsed.details !== null) {
        const record = parsed.details as Record<string, Object>;
        const args = record['arguments'];
        details = this.prettyArguments(args === undefined ? parsed.details : args);
      } else {
        details = this.prettyArguments(parsed.arguments);
      }
      const fallbackLabel = agentToolLabel(name);
      const label = parsed.label === undefined || parsed.label.length === 0 ? fallbackLabel : parsed.label;
      const title = parsed.title === undefined || parsed.title.length === 0 ? label : parsed.title;
      return new AgentApprovalView(
        parsed.operationId === undefined ? '' : parsed.operationId,
        name,
        label,
        title,
        parsed.summary === undefined ? '' : parsed.summary,
        fields,
        parsed.warning === undefined ? '' : parsed.warning,
        details,
      );
    } catch (_) {
      return AgentApprovalView.empty();
    }
  }

  private shouldFollow(): boolean {
    return this.mounted && this.active && this.subPage.length === 0 &&
      this.followLatest && !this.keyboardMotionActive && !this.userScrolling && !this.isEmpty();
  }

  @Monitor('keyboardMotionActive')
  onKeyboardMotionActiveChanged(): void {
    if (!this.keyboardMotionActive) {
      this.scheduleFollow();
    }
  }

  // Coalesce explicit tail requests (initial load, overflow transition, send/return)
  // into one frame. IME height changes are anchored by the list layout instead.
  private scheduleFollow(): void {
    if (!this.shouldFollow() || this.followFrameQueued) {
      return;
    }
    this.followFrameQueued = true;
    this.getUIContext().postFrameCallback(new AgentLayoutFrame(() => {
      this.followFrameQueued = false;
      if (this.shouldFollow()) {
        this.agentScroller.scrollEdge(Edge.Bottom);
        if (!this.conversationOverflow && this.currentScrollOffsetVp() > 0.5) {
          this.conversationOverflow = true;
        }
      }
    }));
  }

  private distanceToEnd(): number {
    if (this.agentScroller.isAtEnd()) {
      return 0;
    }
    const lastIndex = this.lastDisplayIndex();
    if (lastIndex < 0) {
      return Number.POSITIVE_INFINITY;
    }
    try {
      const last = this.agentScroller.getItemRect(lastIndex);
      return last.height > 0
        ? Math.max(0, last.y + last.height + QhSpacing.sm - this.listViewportHeight)
        : Number.POSITIVE_INFINITY;
    } catch (_) {
      return Number.POSITIVE_INFINITY;
    }
  }

  private lastDisplayIndex(): number {
    return this.snapshotView.messages.length +
      (this.hasStreaming() ? 1 : 0) + (this.typing() ? 1 : 0) - 1;
  }

  private currentScrollOffsetVp(): number {
    try {
      return Math.max(0, this.agentScroller.currentOffset().yOffset);
    } catch (_) {
      return 0;
    }
  }

  private keyboardViewportInset(): number {
    if (this.keyboardHeightPx <= 0) {
      return 0;
    }
    return AgentConversationViewport.keyboardInset(
      this.getUIContext().px2vp(this.keyboardHeightPx),
      this.bottomInset,
      this.bottomChromeHeight,
    );
  }

  private clearReadingAnchor(): void {
    this.readingAnchor.clear();
  }

  private captureReadingAnchor(startIndex: number): void {
    if (this.followLatest || startIndex < 0) {
      return;
    }
    try {
      const rect = this.agentScroller.getItemRect(startIndex);
      if (rect.height <= 0) {
        return;
      }
      const messageId = startIndex < this.snapshotView.messages.length
        ? this.snapshotView.messages[startIndex].id : '';
      this.readingAnchor.capture(startIndex, messageId, rect.y);
    } catch (_) {
      // A fling can end while the source list is being detached; do not keep a stale anchor.
      this.clearReadingAnchor();
    }
  }

  private restoreReadingAnchor(): void {
    if (!this.mounted || this.followLatest || this.userScrolling || !this.readingAnchor.hasAnchor()) {
      return;
    }
    const ids: string[] = this.snapshotView.messages.map((message: AgentChatMessage) => message.id);
    const index = this.readingAnchor.resolveIndex(ids);
    if (index < 0) {
      this.clearReadingAnchor();
      return;
    }
    try {
      this.agentScroller.scrollToIndex(index, false, ScrollAlign.START, {
        extraOffset: LengthMetrics.vp(this.readingAnchor.extraOffsetVp())
      });
    } catch (_) {
      // Keep the anchor for the next measured frame if layout temporarily rejects scrolling.
    }
  }

  private scheduleReadingAnchorRestore(): void {
    if (this.anchorRestoreFrameQueued) {
      return;
    }
    this.anchorRestoreFrameQueued = true;
    // Turning off bottom-stack anchoring can rebase the list during its next
    // layout. Restore once after that layout; ongoing viewport changes then use
    // the ordinary onAreaChange path.
    this.getUIContext().postFrameCallback(new AgentLayoutFrame(() => {
      this.anchorRestoreFrameQueued = false;
      this.restoreReadingAnchor();
    }));
  }

  private busy(): boolean {
    return this.host.awaitingReply || this.snapshotView.status !== 'idle' ||
      this.snapshotView.hasStreaming;
  }

  private isEmpty(): boolean {
    return this.snapshotView.messages.length === 0 && !this.snapshotView.hasStreaming &&
      !this.host.awaitingReply;
  }

  private typing(): boolean {
    return this.host.awaitingReply && !this.snapshotView.hasStreaming && !this.hasApproval &&
      this.host.error.length === 0;
  }

  private canCompose(): boolean {
    return this.host.hasModelConfig && this.host.online && !this.host.connecting && this.host.ready &&
      !this.host.composerSwitching && this.host.composerConversationId.length > 0 &&
      this.draftConversationId === this.host.composerConversationId;
  }

  private canSend(): boolean {
    return this.canCompose() && !this.busy() && this.draft.trim().length > 0;
  }

  private hasStreaming(): boolean {
    return this.snapshotView.hasStreaming;
  }

  private streamingMessage(): AgentChatMessage {
    return this.snapshotView.streaming;
  }

  private messageBlocks(id: string): MarkdownBlock[] {
    const blocks = this.markdownByMessage.get(id);
    return blocks === undefined ? [] : blocks;
  }

  private activeProfile(): AgentProviderProfile | undefined {
    const stored = this.profiles.find((profile: AgentProviderProfile) =>
      profile.id === this.activeProfileId);
    if (stored !== undefined) {
      return stored;
    }
    const enabled = this.profiles.find((profile: AgentProviderProfile) => profile.enabled);
    return enabled !== undefined ? enabled : this.profiles[0];
  }

  private activeProfileModel(): AgentModelEntry | undefined {
    const profile = this.activeProfile();
    if (profile === undefined) {
      return undefined;
    }
    return profile.models.find((entry: AgentModelEntry) => entry.id === profile.selectedModel);
  }

  private currentRemoteModel(): AgentModelInfo | undefined {
    const profile = this.activeProfile();
    if (profile === undefined) {
      return undefined;
    }
    return this.catalog.find(profile.preset, profile.api, profile.selectedModel);
  }

  private modelDisplayName(): string {
    const profile = this.activeProfile();
    if (profile === undefined || !this.activeProfileHasKey) {
      return '未配置模型';
    }
    const entry = this.activeProfileModel();
    if (entry !== undefined) {
      return entry.displayName();
    }
    return profile.selectedModel.length > 0 ? profile.selectedModel : '未配置模型';
  }

  private providerDisplayName(): string {
    const profile = this.activeProfile();
    return profile === undefined ? '' : profile.name;
  }

  private topModels(): AgentModelItemUi[] {
    const items: AgentModelItemUi[] = [];
    for (const profile of this.profiles) {
      if (!profile.enabled) {
        continue;
      }
      for (const entry of profile.models) {
        items.push(new AgentModelItemUi(
          entry.id,
          entry.displayName(),
          profile.api,
          profile.id,
          profile.name,
        ));
      }
    }
    const active = this.activeProfile();
    if (active !== undefined && active.selectedModel.length > 0 &&
      !items.some((item: AgentModelItemUi) =>
        item.id === active.selectedModel && item.profileId === active.id)) {
      items.push(new AgentModelItemUi(
        active.selectedModel,
        this.modelDisplayName(),
        active.api,
        active.id,
        active.name,
      ));
    }
    return items;
  }

  private thinkingLevels(): string[] {
    const info = this.currentRemoteModel();
    return info === undefined ? [] : info.thinkingLevels;
  }

  private thinkingChoices(): string[] {
    const levels = this.thinkingLevels();
    const choices: string[] = [AgentThinkingLevels.OFF];
    if (levels.length === 0) {
      for (const level of AgentThinkingLevels.all()) {
        if (choices.indexOf(level) < 0) {
          choices.push(level);
        }
      }
      return choices;
    }
    for (const level of levels) {
      if (level !== AgentThinkingLevels.OFF && choices.indexOf(level) < 0) {
        choices.push(level);
      }
    }
    return choices;
  }

  private effectiveThinking(): string {
    return AgentThinkingLevels.clamp(this.settings.thinkingLevel, this.thinkingLevels());
  }

  private thinkingLabel(level: string): string {
    if (level === 'off') { return '关闭'; }
    if (level === 'minimal') { return '最小'; }
    if (level === 'low') { return '低'; }
    if (level === 'medium') { return '中'; }
    if (level === 'high') { return '高'; }
    if (level === 'xhigh') { return '极高'; }
    if (level === 'max') { return '最大'; }
    return level;
  }

  private settingsWith(model: string, thinkingLevel: string): AgentSettingsDraft {
    const current = this.settings;
    return new AgentSettingsDraft(
      current.provider,
      current.api,
      current.baseUrl,
      model,
      current.hasApiKey,
      current.keyProvider,
      thinkingLevel,
      current.customModels,
      current.enabledTools,
      current.promptTemplate,
    );
  }

  private selectModel(item: AgentModelItemUi): void {
    const target = this.profiles.find((profile: AgentProviderProfile) =>
      profile.id === item.profileId);
    if (target === undefined ||
      !target.models.some((entry: AgentModelEntry) => entry.id === item.id)) {
      return;
    }
    const previous = this.activeProfile();
    if (!this.host.selectProvider(target.id) || !this.host.selectModel(target.id, item.id)) {
      this.host.error = '切换模型失败，请重试';
      return;
    }
    this.reloadProfiles();
    this.host.error = '';
    if (!this.activeProfileHasKey) {
      this.host.error = `「${target.name}」还没有填写 API Key`;
      this.openSubPage(SUB_SETTINGS);
      return;
    }
    const restart = previous === undefined || previous.id !== target.id ||
      previous.api !== target.api || previous.baseUrl !== target.baseUrl;
    if (restart) {
      this.host.connecting = true;
      this.host.restartRuntime(this.hostContext()).catch(() => {});
    }
  }

  private activateProfile(profileId: string): boolean {
    const previous = this.activeProfile();
    if (!this.host.selectProvider(profileId)) {
      return false;
    }
    this.reloadProfiles();
    this.catalog = AgentModelCatalog.parse('');
    this.catalogLoaded = false;
    this.catalogError = '';
    this.host.error = '';
    if (previous === undefined || previous.id !== profileId) {
      this.host.connecting = this.host.hasModelConfig;
      this.host.restartRuntime(this.hostContext()).catch(() => {});
    }
    return true;
  }

  private selectThinking(level: string): void {
    try {
      this.host.saveThinkingLevel(level);
      this.settings = this.settingsWith(this.settings.model, level);
    } catch (_) {
      this.host.error = '保存思考程度失败，请重试';
    }
    this.thinkingWindow.close(this.getUIContext());
  }

  private send(): void {
    if (!this.canCompose() || this.busy() || this.draft.trim().length === 0) {
      return;
    }
    const text = this.draft;
    if (!this.host.send(text)) { return; }
    this.host.error = '';
    this.selectionMessageId = '';
    this.followLatest = true;
    this.clearReadingAnchor();
    this.editConversationDraft('');
    this.scheduleFollow();
  }

  private applyPrompt(prompt: AgentPrompt): void {
    if (!this.canCompose()) { return; }
    const content = prompt.content;
    if (this.draft.trim().length === 0) {
      this.editConversationDraft(content);
    } else {
      this.editConversationDraft(`${this.draft.replace(/\s+$/, '')}\n${content}`);
    }
    requestQhInputFocus(this.getUIContext(), 'agent-composer');
  }

  private canRecoverInput(): boolean {
    return !this.host.composerSwitching && this.host.recoverableInput.length > 0 &&
      this.draftConversationId === this.host.composerConversationId && this.draft.trim().length === 0;
  }

  private openLink(url: string): void {
    if (!/^(https?:|mailto:)/i.test(url.trim())) {
      return;
    }
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext | undefined;
    if (context !== undefined) {
      context.openLink(url.trim()).catch(() => {});
    }
  }

  private copyText(text: string): void {
    const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, text);
    pasteboard.getSystemPasteboard().setData(data).catch(() => {});
  }

  private openContextMenu(message: AgentChatMessage): void {
    if (!this.canOpenAuxiliaryDialog()) { return; }
    this.dialogUiError = '';
    this.contextMessageId = message.id;
    this.contextMessageUser = message.user;
    this.contextMessageText = message.text;
    const blocks = this.markdownByMessage.get(message.id);
    this.contextPlain = blocks === undefined || blocks.length === 0
      ? message.text : markdownPlainText(blocks);
    this.contextWindow.show(
      this.getUIContext(),
      this.dark,
      () => { this.contextMenuPanel(); },
      () => {
        this.contextMessageId = '';
        this.openApprovalWindow();
      },
      'bottom',
    ).then((result: QhDialogResult): void => {
      if (result === QhDialogResult.Failed && this.mounted && this.active) {
        this.contextMessageId = '';
        this.dialogUiError = '消息菜单暂时无法打开，请再长按一次。';
      }
    });
  }

  private canOpenAuxiliaryDialog(): boolean {
    return this.mounted && this.active && this.subPage.length === 0 && !this.hasApproval &&
      !this.approvalWindow.isActive() && !this.contextWindow.isActive() &&
      !this.thinkingWindow.isActive() && !this.deleteWindow.isActive();
  }

  private openThinkingWindow(): void {
    if (!this.canOpenAuxiliaryDialog()) { return; }
    this.dialogUiError = '';
    this.thinkingWindow.show(
      this.getUIContext(), this.dark, () => { this.thinkingWindowContent(); },
      () => { this.openApprovalWindow(); },
    ).then((result: QhDialogResult): void => {
      if (result === QhDialogResult.Failed && this.mounted && this.active) {
        this.dialogUiError = '思考设置暂时无法打开，请重试。';
      }
    });
  }

  private contextActions(): QhContextAction[] {
    const actions: QhContextAction[] = [];
    actions.push(new QhContextAction('复制文本', () => { this.copyText(this.contextPlain); }));
    if (!this.contextMessageUser) {
      actions.push(new QhContextAction('复制 Markdown', () => { this.copyText(this.contextMessageText); }));
    }
    actions.push(new QhContextAction('选择文本', () => {
      this.selectionMessageId = this.contextMessageId;
    }));
    return actions;
  }

  private toggleThinking(id: string): void {
    this.thinkingExpanded = this.thinkingExpanded.indexOf(id) >= 0
      ? this.thinkingExpanded.filter((item: string) => item !== id)
      : [...this.thinkingExpanded, id];
  }

  private toggleTool(callId: string): void {
    this.toolExpanded = this.toolExpanded.indexOf(callId) >= 0
      ? this.toolExpanded.filter((item: string) => item !== callId)
      : [...this.toolExpanded, callId];
  }

  private pendingApprovalCallId(): string {
    if (!this.hasApproval) {
      return '';
    }
    const value = this.approval.operationId;
    const index = value.lastIndexOf(':');
    return index >= 0 ? value.substring(index + 1) : '';
  }

  private reopenApproval(): void {
    const raw = this.host.lastApproval();
    if (raw.length === 0) {
      return;
    }
    const parsed = this.parseApproval(raw);
    if (parsed.operationId.length === 0) {
      return;
    }
    this.approval = parsed;
    this.hasApproval = true;
    this.openApprovalWindow();
  }

  // Dismissing the mounted sheet with Back or a scrim tap rejects that operation.
  // A window that failed to mount is not a user decision.
  private openApprovalWindow(): void {
    if (!this.mounted || !this.active || this.subPage.length > 0 || !this.hasApproval ||
      this.hasDeleteApproval || this.approvalWindow.isActive() || this.deleteWindow.isActive()) { return; }
    if (this.contextWindow.isActive() || this.thinkingWindow.isActive()) {
      this.contextWindow.close(this.getUIContext());
      this.thinkingWindow.close(this.getUIContext());
      return;
    }
    const operationId = this.approval.operationId;
    this.approvalUiError = '';
    this.approvalRejectOnClose = true;
    this.approvalWindow.show(
      this.getUIContext(),
      this.dark,
      () => { this.approvalPanel(); },
      () => { this.onApprovalWindowClosed(operationId); },
      'bottom',
    ).then((result: QhDialogResult): void => {
      if (result === QhDialogResult.Failed && this.mounted && this.isCurrentApproval(operationId)) {
        this.approvalRejectOnClose = false;
        this.approvalUiError = '审批面板暂时无法打开。';
      }
    });
  }

  private isCurrentApproval(operationId: string): boolean {
    return this.hasApproval && this.approval.operationId === operationId &&
      this.parseApproval(this.host.lastApproval()).operationId === operationId;
  }

  private onApprovalWindowClosed(operationId: string): void {
    const reject = this.approvalRejectOnClose;
    this.approvalRejectOnClose = false;
    if (reject && this.isCurrentApproval(operationId)) {
      this.hasApproval = false;
      this.host.approveInRuntime(operationId, false);
    } else if (this.hasDeleteApproval && this.deleteApproval.operationId === operationId) {
      this.openDeleteWindow(operationId);
    } else {
      this.openApprovalWindow();
    }
  }

  private openDeleteWindow(operationId: string): void {
    if (!this.active || !this.mounted || !this.isCurrentApproval(operationId)) {
      this.hasDeleteApproval = false;
      return;
    }
    this.deleteWindow.show(
      this.getUIContext(), this.dark, () => { this.deleteWindowContent(); },
      () => {
        this.hasDeleteApproval = false;
        this.openApprovalWindow();
      },
    ).then((result: QhDialogResult): void => {
      if (result === QhDialogResult.Failed && this.mounted && this.isCurrentApproval(operationId)) {
        this.hasDeleteApproval = false;
        this.approvalUiError = '删除确认暂时无法打开。';
      }
    });
  }

  private allowApproval(): void {
    if (!this.isCurrentApproval(this.approval.operationId)) {
      return;
    }
    const current = this.approval;
    if (current.name === 'task_delete' || current.name === 'task_purge' ||
      current.name === 'category_delete' || current.name === 'tag_delete' ||
      current.name === 'filter_delete') {
      this.approvalRejectOnClose = false;
      this.deleteApproval = current;
      this.hasDeleteApproval = true;
      this.approvalWindow.close(this.getUIContext());
      return;
    }
    this.approvalRejectOnClose = false;
    this.hasApproval = false;
    this.approvalWindow.close(this.getUIContext());
    this.host.approveInRuntime(current.operationId, true);
  }

  private rejectApproval(): void {
    if (!this.isCurrentApproval(this.approval.operationId)) {
      return;
    }
    const operationId = this.approval.operationId;
    this.approvalRejectOnClose = false;
    this.hasApproval = false;
    this.approvalUiError = '';
    this.approvalWindow.close(this.getUIContext());
    this.host.approveInRuntime(operationId, false);
  }

  private allowDelete(): void {
    if (!this.hasDeleteApproval || !this.isCurrentApproval(this.deleteApproval.operationId)) {
      return;
    }
    const operationId = this.deleteApproval.operationId;
    this.hasDeleteApproval = false;
    this.hasApproval = false;
    this.deleteWindow.close(this.getUIContext());
    this.host.approveInRuntime(operationId, true);
  }

  private dismissDelete(): void {
    if (!this.hasDeleteApproval) {
      return;
    }
    this.hasDeleteApproval = false;
    this.deleteWindow.close(this.getUIContext());
  }

  // Subpages stay inside this component on purpose: Back closes one first and the
  // assistant remains the active main section, so Index only observes onPageOpenChange
  // to hide the bottom bar while a subpage is open.
  private openSubPage(name: string): void {
    this.clearFocusAndKeyboard();
    if (this.userScrolling) {
      // A fling can still be running when the user opens the menu. Stop at the
      // current viewport before hiding it so returning cannot move to the tail.
      this.userScrolling = false;
      this.followLatest = this.agentScroller.isAtEnd();
      if (this.followLatest) { this.clearReadingAnchor(); }
      else { this.captureReadingAnchor(this.lastVisibleStartIndex); }
      const offset = this.agentScroller.currentOffset();
      this.agentScroller.scrollTo({ xOffset: offset.xOffset, yOffset: offset.yOffset, animation: false });
    }
    this.subPage = name;
    this.onPageOpenChange(true);
    if (name === SUB_HISTORY) {
      this.historyError = '';
      this.historyLoading = this.conversations.length === 0;
      this.host.requestHistory();
    } else if (name === SUB_SETTINGS) {
      this.reloadProfiles();
    } else if (name === SUB_PROMPTS) {
      this.reloadPrompts();
    } else if (name === SUB_SYSTEM_PROMPT) {
      this.systemPrompt = this.host.promptTemplate();
    } else if (name === SUB_TOOLS) {
      this.enabledTools = this.host.enabledTools();
    }
  }

  private closeSubPage(): void {
    this.subPage = '';
    this.onPageOpenChange(false);
    if (this.followLatest && !this.isEmpty() && !this.agentScroller.isAtEnd()) {
      this.scheduleFollow();
    }
    this.openApprovalWindow();
  }

  private async saveProfile(profile: AgentProviderProfile, apiKey: string): Promise<string> {
    const previous = this.activeProfile();
    const saved = await this.host.updateProvider(
      profile.id,
      profile.name,
      profile.api,
      profile.baseUrl,
      profile.selectedModel,
      profile.models,
      apiKey,
    );
    if (!saved) {
      return '保存失败，请检查接口地址、模型和 API Key';
    }
    this.reloadProfiles();
    this.host.error = '';
    const restart = previous === undefined || previous.id !== profile.id ||
      previous.api !== profile.api || previous.baseUrl !== profile.baseUrl ||
      apiKey.trim().length > 0;
    if (restart) {
      this.catalog = AgentModelCatalog.parse('');
      this.catalogLoaded = false;
      this.catalogError = '';
      this.host.connecting = true;
      await this.host.restartRuntime(this.hostContext());
    }
    return '';
  }

  private addProvider(preset: string, api: string, name: string): string {
    const added = this.host.addProvider(preset, api, name);
    if (added === undefined) {
      return '无法添加提供商';
    }
    if (!this.activateProfile(added.id)) {
      return '无法切换到这个提供商';
    }
    this.openSubPage(SUB_SETTINGS);
    return '';
  }

  private toggleProvider(profile: AgentProviderProfile, enabled: boolean): string {
    const wasActive = this.activeProfileId === profile.id;
    if (!this.host.setProviderEnabled(profile.id, enabled)) {
      return '至少保留一个启用的提供商';
    }
    this.reloadProfiles();
    if (wasActive && !enabled) {
      this.host.connecting = this.host.hasModelConfig;
      this.host.restartRuntime(this.hostContext()).catch(() => {});
    }
    return '';
  }

  private remoteModelsFor(profile: AgentProviderProfile): AgentModelInfo[] {
    return this.catalog.models(profile.preset, profile.api);
  }

  private saveSystemPrompt(prompt: string): string {
    try {
      this.host.savePromptTemplate(prompt);
      this.systemPrompt = prompt;
      return '';
    } catch (_) {
      return '保存失败，请稍后重试';
    }
  }

  private toggleToolEnabled(name: string, checked: boolean): void {
    const next = checked
      ? (this.enabledTools.indexOf(name) >= 0 ? this.enabledTools : [...this.enabledTools, name])
      : this.enabledTools.filter((item: string) => item !== name);
    this.enabledTools = next;
    try {
      this.host.saveTools(next);
    } catch (_) {
      this.host.error = '保存失败，请稍后重试';
    }
  }

  private setAllTools(checked: boolean): void {
    this.enabledTools = checked ? AgentToolCatalog.names() : [];
    try {
      this.host.saveTools(this.enabledTools);
    } catch (_) {
      this.host.error = '保存失败，请稍后重试';
    }
  }

  private moreItems(): QhMenuItem[] {
    const items: QhMenuItem[] = [];
    items.push({
      id: 'history',
      label: '历史记录',
      icon: 'list',
      enabled: this.host.hasModelConfig,
      action: () => { this.openSubPage(SUB_HISTORY); }
    });
    items.push({
      id: 'settings',
      label: '助手设置',
      icon: 'settings',
      action: () => { this.openSubPage(SUB_SETTINGS); }
    });
    items.push({
      id: 'prompts',
      label: '自定义提示词管理',
      icon: 'edit',
      action: () => { this.openSubPage(SUB_PROMPTS); }
    });
    items.push({
      id: 'system-prompt',
      label: '自定义系统提示词',
      icon: 'settings_suggest',
      action: () => { this.openSubPage(SUB_SYSTEM_PROMPT); }
    });
    items.push({
      id: 'tools',
      label: '工具管理',
      icon: 'tune',
      action: () => { this.openSubPage(SUB_TOOLS); }
    });
    return items;
  }

  @Builder
  topBar() {
    Row({ space: QhSpacing.xxs }) {
      Row() {
        QhAgentModelMenu({
          dark: this.dark,
          triggerId: 'agent-model',
          modelName: this.modelDisplayName(),
          providerName: this.providerDisplayName(),
          models: this.topModels(),
          selectedModelId: this.settings.model,
          selectedProfileId: this.activeProfileId,
          configured: this.host.hasModelConfig,
          loading: false,
          error: '',
          onOpen: () => {},
          onSelect: (item: AgentModelItemUi) => { this.selectModel(item); },
          onOpenSettings: () => { this.openSubPage(SUB_SETTINGS); }
        })
      }
      .layoutWeight(1)
      QhIconButton({
        icon: 'add',
        label: '新会话',
        dark: this.dark,
        isEnabled: this.host.hasModelConfig && !this.host.connecting && !this.host.composerSwitching,
        onTap: () => {
          this.clearFocusAndKeyboard();
          this.followLatest = true;
          this.host.newConversation();
        }
      })
      QhMenu({
        triggerId: 'agent-more',
        triggerLabel: '更多',
        dark: this.dark,
        items: this.moreItems(),
        open: this.moreOpen,
        onVisibilityChange: (visible: boolean) => { this.moreOpen = visible; }
      })
    }
    .width('100%')
    .constraintSize({ minHeight: 56 })
    .padding({ left: QhSpacing.xs, right: QhSpacing.xxs, top: QhSpacing.xxs, bottom: QhSpacing.xxs })
    .background(qhColors(this.dark).surface, {
      ignoresLayoutSafeAreaEdges: [LayoutSafeAreaEdge.TOP]
    })
    .alignItems(VerticalAlign.Center)
    .onClick(() => { this.clearFocusAndKeyboard(); })
  }

  @Builder
  emptyState() {
    Column({ space: QhSpacing.md }) {
      if (this.host.connecting) {
        QhSpinner({ dark: this.dark })
        Text('正在连接助手')
          .fontSize(QhType.bodyMediumSize)
          .fontColor(qhColors(this.dark).muted)
      } else {
        Stack({ alignContent: Alignment.Center }) {
          QhIcon({ name: 'assistant', color: qhColors(this.dark).primary, iconSize: 30 })
        }
        .width(64)
        .height(64)
        .borderRadius(32)
        .backgroundColor(qhColors(this.dark).primarySoft)
        Text('清辉助手')
          .fontSize(QhType.titleLargeSize)
          .fontWeight(QhWeights.semibold)
          .fontColor(qhColors(this.dark).ink)
        Text(this.host.hasModelConfig
          ? '可以直接创建、整理和查询任务。'
          : '模型尚未配置。填写提供商、接口地址、模型和 API Key 后开始。')
          .fontSize(QhType.bodyMediumSize)
          .lineHeight(QhType.bodyMediumLine)
          .fontColor(qhColors(this.dark).muted)
          .textAlign(TextAlign.Center)
        if (!this.host.hasModelConfig) {
          QhButton({
            label: '配置模型',
            dark: this.dark,
            onTap: () => { this.openSubPage(SUB_SETTINGS); }
          })
        } else if (this.promptItems.length === 0) {
          Text('还没有自定义提示词')
            .fontSize(QhType.bodySmallSize)
            .fontColor(qhColors(this.dark).muted)
        } else {
          Flex({ direction: FlexDirection.Row, wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Center }) {
            ForEach(this.promptItems, (prompt: AgentPrompt) => {
              Row() {
                QhAgentPromptChip({
                  label: prompt.label,
                  dark: this.dark,
                  onTap: () => { this.applyPrompt(prompt); }
                })
              }
              .margin({ right: QhSpacing.xs, bottom: QhSpacing.xs })
            }, (prompt: AgentPrompt) => prompt.id)
          }
          .width('100%')
        }
      }
    }
    .width('100%')
    .padding({ left: QhSpacing.xl, right: QhSpacing.xl })
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  backToLatestButton() {
    Row() {
      QhIcon({ name: 'arrow_down', color: qhColors(this.dark).ink, iconSize: 20 })
    }
    .width(40)
    .height(40)
    .justifyContent(FlexAlign.Center)
    .alignItems(VerticalAlign.Center)
    .backgroundColor(qhColors(this.dark).surface)
    .border({ width: 0.5, color: qhColors(this.dark).line })
    .borderRadius(20)
    .shadow({ radius: 8, color: qhColors(this.dark).shadowMedium, offsetX: 0, offsetY: 2 })
    .margin({ right: QhSpacing.xs, bottom: QhSpacing.sm })
    .scale({ x: this.backPressed ? 0.94 : 1, y: this.backPressed ? 0.94 : 1 })
    .animation({ duration: QhMotion.pressMs })
    .onTouch((event: TouchEvent) => {
      if (event.type === TouchType.Down) {
        this.backPressed = true;
      } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
        this.backPressed = false;
      }
    })
    .onClick(() => {
      this.backPressed = false;
      this.userScrolling = false;
      this.followLatest = true;
      this.clearReadingAnchor();
      this.agentScroller.scrollEdge(Edge.Bottom);
    })
    .accessibilityGroup(true)
    .accessibilityRole(AccessibilityRoleType.BUTTON)
    .accessibilityText('回到最新')
  }

  @Builder
  streamingRow() {
    AgentMessageContent({
      allowMessageActions: false,
      message: this.streamingMessage(),
      markdown: this.streamingBlocks,
      truncated: this.streamingTruncated,
      selectable: false,
      thinkingExpanded: this.thinkingExpanded.indexOf('streaming') >= 0,
      streamingThinking: this.streamingMessage().hasThinking() &&
        this.streamingMessage().text.trim().length === 0,
      expandedTools: this.toolExpanded,
      pendingApprovalCallId: this.pendingApprovalCallId(),
      projectNames: this.projectNames,
      dark: this.dark,
      onToggleThinking: () => { this.toggleThinking('streaming'); },
      onToggleTool: (callId: string) => { this.toggleTool(callId); },
      onReopenApproval: (_callId: string) => { this.reopenApproval(); },
      onTap: () => {},
      onOpenLink: (url: string) => { this.openLink(url); },
      onOpenTask: (taskId: string) => { this.onOpenTask(taskId); }
    })
  }

  @Builder
  messageList() {
    Stack({ alignContent: Alignment.BottomEnd }) {
      List({ space: QhSpacing.sm, scroller: this.agentScroller }) {
        ForEach(this.snapshotView.messages, (message: AgentChatMessage) => {
          ListItem() {
            AgentMessageContent({
              message: message,
              markdown: this.messageBlocks(message.id),
              truncated: this.truncatedMessages.get(message.id) === true,
              selectable: this.selectionMessageId === message.id,
              thinkingExpanded: this.thinkingExpanded.indexOf(message.id) >= 0,
              streamingThinking: false,
              expandedTools: this.toolExpanded,
              pendingApprovalCallId: this.pendingApprovalCallId(),
              projectNames: this.projectNames,
              dark: this.dark,
              onToggleThinking: () => { this.toggleThinking(message.id); },
              onToggleTool: (callId: string) => { this.toggleTool(callId); },
              onReopenApproval: (_callId: string) => { this.reopenApproval(); },
              onLongPress: (target: AgentChatMessage) => { this.openContextMenu(target); },
              onTap: () => {
                this.clearFocusAndKeyboard();
                if (this.selectionMessageId === message.id) {
                  this.selectionMessageId = '';
                }
              },
              onOpenLink: (url: string) => { this.openLink(url); },
              onOpenTask: (taskId: string) => {
                this.clearFocusAndKeyboard();
                this.onOpenTask(taskId);
              }
            })
          }
        }, (message: AgentChatMessage) =>
          `${message.id}:${this.markdownVersions.get(message.id) ?? 0}:${message.toolRenderKey(this.pendingApprovalCallId())}`)
        if (this.hasStreaming()) {
          ListItem() {
            this.streamingRow()
          }
        }
        if (this.typing()) {
          ListItem() {
            Row() {
              QhAgentTypingIndicator({ dark: this.dark })
            }
            .width('86%')
          }
        }
      }
      .width('100%')
      .height('100%')
      // Latest reading uses the platform's bottom stack as the sole geometry
      // owner. History disables it and restores the saved message anchor instead.
      .stackFromEnd(this.followLatest)
      .padding({ left: QhSpacing.md, right: QhSpacing.md, top: QhSpacing.sm, bottom: QhSpacing.sm })
      .scrollBar(BarState.Off)
      .onWillScroll((_offset: number, _state: ScrollState, source: ScrollSource) => {
        // Only user input owns the reading position. ArkUI also reports scroll stops
        // for viewport corrections and calls to Scroller, especially during IME resize.
        if (source === ScrollSource.DRAG || source === ScrollSource.FLING ||
          source === ScrollSource.OTHER_USER_INPUT) {
          this.userScrolling = true;
        }
      })
      .onScrollStop(() => {
        if (!this.userScrolling) {
          if (!this.conversationOverflow && this.followLatest &&
            this.currentScrollOffsetVp() > 0.5) {
            this.conversationOverflow = true;
          }
          return;
        }
        this.userScrolling = false;
        const wasFollowing = this.followLatest;
        this.followLatest = QhInteractionRules.agentFollowLatest(this.followLatest, true, this.distanceToEnd());
        if (this.followLatest) {
          this.clearReadingAnchor();
        } else {
          this.captureReadingAnchor(this.lastVisibleStartIndex);
          if (wasFollowing) {
            this.scheduleReadingAnchorRestore();
          }
        }
        if (!this.agentScroller.isAtEnd()) {
          this.scheduleFollow();
        }
      })
      .onScrollVisibleContentChange((start, end) => {
        this.lastVisibleStartIndex = start.index;
        const overflow = AgentConversationViewport.contentOverflows(
          start.index, end.index, this.lastDisplayIndex(),
          this.currentScrollOffsetVp());
        if (overflow === this.conversationOverflow) {
          return;
        }
        this.conversationOverflow = overflow;
        if (overflow && this.followLatest) {
          this.scheduleFollow();
        }
      })
      .onAreaChange((_oldArea: Area, area: Area) => {
        const height = Number(area.height);
        if (height > 0 && height !== this.listViewportHeight) {
          this.listViewportHeight = height;
          this.restoreReadingAnchor();
        }
      })
      .onClick(() => { this.clearFocusAndKeyboard(); })
      if (!this.followLatest && this.snapshotView.messages.length > 0) {
        this.backToLatestButton()
      }
    }
    .width('100%')
    .layoutWeight(1)
  }

  @Builder
  composer() {
    Column() {
      Column({ space: QhSpacing.xxs }) {
        QhTextField({
          focusId: 'agent-composer',
          value: this.host.composerSwitching ? '' : this.draft,
          placeholder: this.host.hasModelConfig ? '输入任务或问题' : '配置模型后开始',
          dark: this.dark,
          multiline: true,
          autoGrow: true,
          submitOnEnter: true,
          filled: true,
          isEnabled: this.canCompose(),
          stopBackPress: false,
          onFocusEntered: () => {
            this.setComposerActive(true);
          },
          onFocusExited: () => { this.setComposerActive(false); },
          onValueChange: (value: string) => { this.editConversationDraft(value); },
          onSubmit: () => { this.send(); }
        })
        Row({ space: QhSpacing.xs }) {
          QhAgentThinkingChip({
            label: `思考·${this.thinkingLabel(this.effectiveThinking())}`,
            dark: this.dark,
            onTap: () => { this.openThinkingWindow(); }
          })
          Blank()
          if (this.busy()) {
            Row() {
              Text('停止')
                .fontSize('14vp')
                .lineHeight('18vp')
                .fontColor(qhColors(this.dark).ink)
                .maxLines(1)
            }
            .height(36)
            .padding({ left: 12, right: 12 })
            .backgroundColor(qhColors(this.dark).controlSurface)
            .borderRadius(18)
            .onClick(() => { this.host.stopGeneration(); })
            .accessibilityGroup(true)
            .accessibilityRole(AccessibilityRoleType.BUTTON)
            .accessibilityText('停止')
          } else {
            Stack({ alignContent: Alignment.Center }) {
              QhIcon({
                name: 'arrow_up',
                color: this.canSend()
                  ? qhColors(this.dark).surface : qhColors(this.dark).muted,
                iconSize: 20
              })
            }
            .width(40)
            .height(40)
            .borderRadius(20)
            .backgroundColor(this.canSend()
              ? qhColors(this.dark).ink : qhColors(this.dark).controlSurface)
            .onClick(() => {
              if (this.canSend()) {
                this.send();
              }
            })
            .accessibilityGroup(true)
            .accessibilityRole(AccessibilityRoleType.BUTTON)
            .accessibilityText('发送')
          }
        }
        .width('100%')
        .height(40)
        .alignItems(VerticalAlign.Center)
      }
      .width('100%')
      .padding({ left: QhSpacing.xs, right: QhSpacing.xs, top: QhSpacing.xxs, bottom: QhSpacing.xxs })
      .backgroundColor(qhColors(this.dark).surface)
      .border({ width: QhBorder.hairline, color: qhColors(this.dark).line })
      .borderRadius(QhRadius.xl)
    }
    .width('100%')
    .padding({ left: QhSpacing.md, right: QhSpacing.md, top: QhSpacing.xxs,
      bottom: QhSpacing.xxs })
    .backgroundColor(qhColors(this.dark).canvas)
  }

  @Builder
  thinkingPanel() {
    Column({ space: QhSpacing.xs }) {
      Text('思考程度')
        .width('100%')
        .fontSize(QhType.titleLargeSize)
        .fontWeight(QhWeights.semibold)
        .fontColor(qhColors(this.dark).ink)
      ForEach(this.thinkingChoices(), (level: string) => {
        Row() {
          Text(this.thinkingLabel(level))
            .layoutWeight(1)
            .fontSize(QhType.bodyLargeSize)
            .fontColor(qhColors(this.dark).ink)
          if (level === this.effectiveThinking()) {
            QhIcon({ name: 'check', color: qhColors(this.dark).primary, iconSize: 18 })
          }
        }
        .width('100%')
        .constraintSize({ minHeight: QhControl.minTouch })
        .padding({ left: QhSpacing.xs, right: QhSpacing.xs })
        .onClick(() => { this.selectThinking(level); })
        .accessibilityGroup(true)
        .accessibilityRole(AccessibilityRoleType.RADIO)
        .accessibilityText(this.thinkingLabel(level))
        .accessibilitySelected(level === this.effectiveThinking())
      }, (level: string) => level)
      Row() {
        Blank()
        QhTextButton({
          label: '关闭',
          dark: this.dark,
          onTap: () => { this.thinkingWindow.close(this.getUIContext()); }
        })
      }
      .width('100%')
    }
    .width('100%')
    .padding(QhSpacing.lg)
    .backgroundColor(qhColors(this.dark).surface)
    .borderRadius(QhRadius.xl)
  }

  private deleteConfirmTitle(): string {
    if (this.deleteApproval.name === 'task_purge') return '彻底删除任务？';
    if (this.deleteApproval.name === 'category_delete') return '删除分类？';
    if (this.deleteApproval.name === 'tag_delete') return '删除标签？';
    if (this.deleteApproval.name === 'filter_delete') return '删除筛选器？';
    return '删除任务？';
  }

  private deleteConfirmMessage(): string {
    if (this.deleteApproval.name === 'task_purge') return '彻底删除后无法恢复。';
    if (this.deleteApproval.name === 'category_delete') {
      return '仅未使用的分类可以删除；仍有任务使用时会被拒绝，删除后不可恢复。';
    }
    if (this.deleteApproval.name === 'tag_delete') {
      return '任务上的该标签会被移除，删除后不可恢复。';
    }
    if (this.deleteApproval.name === 'filter_delete') {
      return '保存的筛选条件会被移除。';
    }
    return '任务会移到最近删除，可在历史记录中恢复。';
  }

  private deleteConfirmLabel(): string {
    if (this.deleteApproval.name === 'task_purge') return '彻底删除';
    if (this.deleteApproval.name === 'category_delete') return '删除分类';
    if (this.deleteApproval.name === 'tag_delete') return '删除标签';
    if (this.deleteApproval.name === 'filter_delete') return '删除筛选器';
    return '删除';
  }

  @Builder
  deleteConfirmPanel() {
    Column({ space: QhSpacing.md }) {
      Text(this.deleteConfirmTitle())
        .width('100%')
        .fontSize(QhType.titleLargeSize)
        .fontWeight(QhWeights.semibold)
        .fontColor(qhColors(this.dark).ink)
      Text(this.deleteConfirmMessage())
        .width('100%')
        .fontSize(QhType.bodyLargeSize)
        .lineHeight(QhType.bodyLargeLine)
        .fontColor(qhColors(this.dark).mutedStrong)
      Row({ space: QhSpacing.xs }) {
        Blank()
        QhTextButton({
          label: '取消',
          dark: this.dark,
          onTap: () => { this.dismissDelete(); }
        })
        QhTextButton({
          label: this.deleteConfirmLabel(),
          tone: 'danger',
          dark: this.dark,
          onTap: () => { this.allowDelete(); }
        })
      }
      .width('100%')
    }
    .width('100%')
    .padding(QhSpacing.xl)
    .backgroundColor(qhColors(this.dark).surface)
    .borderRadius(QhRadius.xl)
  }

  @Builder
  thinkingWindowContent() {
    QhDialogWindowBody({ themePage: this.appearancePage, content: () => { this.thinkingPanel(); } })
  }

  @Builder
  deleteWindowContent() {
    QhDialogWindowBody({ themePage: this.appearancePage, content: () => { this.deleteConfirmPanel(); } })
  }

  @Builder
  approvalPanel() {
    QhDialogWindowBody({ themePage: this.appearancePage, mode: 'bottom', content: () => { this.approvalPanelContent(); } })
  }

  @Builder
  approvalPanelContent() {
    if (this.hasApproval) {
      AgentApprovalSheet({
        approval: this.approval,
        dark: this.dark,
        bottomInset: this.bottomInset,
        onAllow: () => { this.allowApproval(); },
        onReject: () => { this.rejectApproval(); }
      })
    }
  }

  @Builder
  contextMenuPanel() {
    QhDialogWindowBody({ themePage: this.appearancePage, mode: 'bottom', content: () => { this.contextMenuPanelContent(); } })
  }

  @Builder
  contextMenuPanelContent() {
    QhContextMenu({
      title: this.contextMessageUser ? '你的消息' : '助手回复',
      actions: this.contextActions(),
      dark: this.dark,
      bottomInset: this.bottomInset,
      onAction: (action: QhContextAction) => {
        action.onAction();
        this.contextWindow.close(this.getUIContext());
      }
    })
  }

  @Builder
  historyPageHost() {
    AgentHistoryPage({
      dark: this.dark,
      topInset: this.topInset,
      bottomInset: this.bottomInset,
      conversations: this.conversations,
      loading: this.historyLoading,
      error: this.historyError,
      onBack: () => { this.closeSubPage(); },
      onOpen: (conversation: AgentConversationView) => {
        if (!conversation.current && this.host.openConversation(conversation.id)) {
          this.followLatest = true;
        }
        this.closeSubPage();
      },
      onRename: (id: string, title: string) => {
        this.host.renameConversation(id, title);
      },
      onDelete: (conversation: AgentConversationView) => {
        this.host.deleteConversation(conversation.id);
        if (conversation.current) {
          this.followLatest = true;
          this.closeSubPage();
        }
      },
      onRetry: () => {
        this.historyError = '';
        this.historyLoading = true;
        this.host.requestHistory();
      }
    })
  }

  private settingsProfile(): AgentProviderProfile {
    const profile = this.activeProfile();
    if (profile !== undefined) {
      return profile;
    }
    return new AgentProviderProfile(
      '',
      this.settings.provider,
      AgentProviderTable.providerName(this.settings.provider),
      this.settings.api,
      this.settings.baseUrl,
      true,
      [],
      this.settings.model,
    );
  }

  @Builder
  providerSettingsHost() {
    AgentProviderSettingsPage({
      dark: this.dark,
      topInset: this.topInset,
      bottomInset: this.bottomInset,
      profiles: this.profiles,
      activeProfileId: this.activeProfileId,
      onBack: () => {
        if (this.profiles.length === 0) {
          this.closeSubPage();
        } else {
          this.openSubPage(SUB_SETTINGS);
        }
      },
      onSelect: (profile: AgentProviderProfile) => {
        if (this.activateProfile(profile.id)) {
          this.openSubPage(SUB_SETTINGS);
        }
      },
      onAdd: (preset: string, api: string, name: string) => this.addProvider(preset, api, name),
      onToggle: (profile: AgentProviderProfile, enabled: boolean) =>
        this.toggleProvider(profile, enabled)
    })
  }

  @Builder
  subPageHost() {
    if (this.subPage === SUB_HISTORY) {
      this.historyPageHost()
    } else if (this.subPage === SUB_SETTINGS) {
      if (this.profiles.length === 0) {
        this.providerSettingsHost()
      } else {
      AgentAssistantSettingsPage({
        dark: this.dark,
        topInset: this.topInset,
        bottomInset: this.bottomInset,
        initial: this.settingsProfile(),
        hasApiKey: this.activeProfileHasKey,
        remoteModels: this.remoteModelsFor(this.settingsProfile()),
        loading: this.catalogLoading,
        catalogError: this.catalogError,
        onBack: () => { this.closeSubPage(); },
        onOpenProviders: () => { this.openSubPage(SUB_PROVIDERS); },
        onRefresh: () => { this.requestRemoteModels(); },
        onSave: (profile: AgentProviderProfile, apiKey: string) =>
          this.saveProfile(profile, apiKey)
      })
      }
    } else if (this.subPage === SUB_PROVIDERS) {
      this.providerSettingsHost()
    } else if (this.subPage === SUB_PROMPTS) {
      AgentPromptManagerPage({
        dark: this.dark,
        topInset: this.topInset,
        bottomInset: this.bottomInset,
        prompts: this.promptItems,
        onBack: () => { this.closeSubPage(); },
        onCreate: (label: string, content: string) => {
          const saved = this.host.addPrompt(label, content);
          this.reloadPrompts();
          return saved ? '' : '保存失败，请稍后重试';
        },
        onUpdate: (id: string, label: string, content: string) => {
          const saved = this.host.updatePrompt(id, label, content);
          this.reloadPrompts();
          return saved ? '' : '保存失败，请稍后重试';
        },
        onDelete: (id: string) => {
          this.host.deletePrompt(id);
          this.reloadPrompts();
        }
      })
    } else if (this.subPage === SUB_SYSTEM_PROMPT) {
      AgentSystemPromptPage({
        dark: this.dark,
        topInset: this.topInset,
        bottomInset: this.bottomInset,
        initial: this.systemPrompt,
        onBack: () => { this.closeSubPage(); },
        onSave: (prompt: string) => this.saveSystemPrompt(prompt)
      })
    } else if (this.subPage === SUB_TOOLS) {
      AgentToolSettingsPage({
        dark: this.dark,
        topInset: this.topInset,
        bottomInset: this.bottomInset,
        enabledTools: this.enabledTools,
        onBack: () => { this.closeSubPage(); },
        onToggle: (name: string, checked: boolean) => { this.toggleToolEnabled(name, checked); },
        onSetAll: (checked: boolean) => { this.setAllTools(checked); }
      })
    }
  }

  @Builder
  chatPage() {
    Column() {
      this.topBar()
      if (this.isEmpty()) {
        Column() {
          this.emptyState()
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
        .onClick(() => { this.clearFocusAndKeyboard(); })
      } else {
        this.messageList()
      }
      if (!this.host.online) {
        Text('网络不可用，恢复连接后可继续。')
          .width('100%')
          .padding({ left: QhSpacing.md, right: QhSpacing.md })
          .fontSize(QhType.bodySmallSize)
          .fontColor(qhColors(this.dark).amber)
      }
      if (this.approvalUiError.length > 0 && this.hasApproval) {
        Column() {
          Text(this.approvalUiError).fontSize(QhType.bodySmallSize).fontColor(qhColors(this.dark).ink)
          Row() {
            QhTextButton({ label: '重试', dark: this.dark, onTap: () => { this.openApprovalWindow(); } })
            QhTextButton({ label: '拒绝', dark: this.dark, onTap: () => { this.rejectApproval(); } })
          }
        }
        .width('100%')
        .padding({ left: QhSpacing.md, right: QhSpacing.md })
        .alignItems(HorizontalAlign.Start)
      } else if (this.dialogUiError.length > 0) {
        Text(this.dialogUiError).width('100%')
          .padding({ left: QhSpacing.md, right: QhSpacing.md })
          .fontSize(QhType.bodySmallSize).fontColor(qhColors(this.dark).ink)
      }
      if (this.host.error.length > 0 || this.canRecoverInput()) {
        Row({ space: QhSpacing.xs }) {
          Text(this.host.error || '本轮输入可恢复。')
            .layoutWeight(1)
            .fontSize(QhType.bodySmallSize)
            .fontColor(qhColors(this.dark).highRed)
          if (this.canRecoverInput()) {
            QhTextButton({
              label: '取回输入',
              dark: this.dark,
              onTap: () => {
                const text = this.host.takeRecoverableInput();
                if (text.length > 0) {
                  this.editConversationDraft(text);
                  this.host.error = '';
                }
              }
            })
          }
        }
        .width('100%')
        .padding({ left: QhSpacing.md, right: QhSpacing.md })
      }
      if (this.selectionMessageId.length > 0) {
        Text('长按文字选择，点按气泡退出选择')
          .width('100%')
          .padding({ left: QhSpacing.md, right: QhSpacing.md })
          .fontSize(QhType.bodySmallSize)
          .fontColor(qhColors(this.dark).muted)
      }
      if (this.host.connecting && !this.isEmpty()) {
        Row({ space: QhSpacing.xs }) {
          QhSpinner({ dark: this.dark, diameter: 18, strokeWidth: 2 })
          Text('正在连接助手')
            .fontSize(QhType.bodySmallSize)
            .fontColor(qhColors(this.dark).muted)
        }
        .width('100%')
        .padding({ left: QhSpacing.md, right: QhSpacing.md })
        .alignItems(VerticalAlign.Center)
      }
      this.composer()
    }
    .width('100%')
    .height('100%')
    .padding({ bottom: this.subPage.length === 0 ? this.keyboardViewportInset() : 0 })
    .backgroundColor(qhColors(this.dark).canvas)
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      // Visibility.None keeps the original list attached while skipping its layout and hit tests.
      Column() { this.chatPage() }
        .width('100%')
        .height('100%')
        .visibility(this.subPage.length === 0 ? Visibility.Visible : Visibility.None)
        .accessibilityLevel(this.subPage.length === 0 ? 'auto' : 'no-hide-descendants')
      if (this.subPage.length > 0) {
        this.subPageHost()
      }
    }
    .width('100%')
    .height('100%')
  }
}

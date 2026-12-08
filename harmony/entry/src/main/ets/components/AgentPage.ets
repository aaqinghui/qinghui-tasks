import { common } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import { pasteboard } from '@kit.BasicServicesKit';
import { QhButton, QhChip, QhIconButton, QhSwitch, QhTextButton, QhTextField } from './QhPrimitives';
import { QhSpinner } from './QhSpinner';
import { QhTopBar } from './QhNavigation';
import { QhIcon } from './QhIcon';
import { QhConfirmDialog } from './QhFeedback';
import { QhContentDialog } from './QhContentDialog';
import { QhDialogWindow } from './QhDialogWindow';
import { QhAgentTypingIndicator } from './QhAgentTypingIndicator';
import { QhContextAction, QhContextMenu } from './QhContextMenu';
import { QhRadius, QhSpacing, QhType, QhWeights, qhColors } from '../theme/QinghuiTheme';
import { AgentRuntimeHost } from '../agent/AgentRuntimeHost';
import { QhMarkdownMessage } from './QhMarkdown';
import { AgentPromptTemplate, AgentPromptVariable, AgentToolCatalog, AgentToolInfo } from '../agent/AgentSettingsModels';
import { MarkdownBlock, markdownPlainText, parseMarkdownEvent } from '../agent/AgentMarkdownModels';

interface AgentMessageJson {
  id?: string;
  role?: string;
  text?: string;
}

interface AgentToolJson {
  callId?: string;
  name?: string;
  status?: string;
}

interface AgentResultTaskJson {
  id?: string;
  title?: string;
  dueDate?: string;
  dueTime?: string;
  projectId?: string;
  completed?: boolean;
  deleted?: boolean;
}

interface AgentResultJson {
  callId?: string;
  toolName?: string;
  isError?: boolean;
  deleted?: boolean;
  task?: AgentResultTaskJson | null;
}

interface AgentSnapshotJson {
  messages?: AgentMessageJson[];
  streamingText?: string;
  tools?: AgentToolJson[];
  results?: AgentResultJson[];
  status?: string;
}

interface AgentApprovalJson {
  operationId?: string;
  name?: string;
  arguments?: Object;
}

interface AgentConversationJson {
  id?: string;
  title?: string;
  current?: boolean;
}

interface AgentHistoryJson {
  conversations?: AgentConversationJson[];
}

class AgentChatMessage {
  id: string;
  user: boolean;
  text: string;
  blocks: MarkdownBlock[];
  markdownRevision: number;
  truncated: boolean;

  constructor(
    id: string,
    user: boolean,
    text: string,
    blocks: MarkdownBlock[] = [],
    markdownRevision: number = 0,
    truncated: boolean = false,
  ) {
    this.id = id;
    this.user = user;
    this.text = text;
    this.blocks = blocks;
    this.markdownRevision = markdownRevision;
    this.truncated = truncated;
  }
}

class AgentToolView {
  callId: string;
  name: string;
  status: string;

  constructor(callId: string, name: string, status: string) {
    this.callId = callId;
    this.name = name;
    this.status = status;
  }
}

class AgentSnapshotView {
  messages: AgentChatMessage[] = [];
  streamingText: string = '';
  tools: AgentToolView[] = [];
  results: AgentResultView[] = [];
  status: string = 'idle';
}

class AgentResultView {
  callId: string;
  toolName: string;
  taskId: string;
  title: string;
  dueDate: string;
  dueTime: string;
  projectId: string;
  deleted: boolean;
  failed: boolean;

  constructor(callId: string, toolName: string, taskId: string, title: string, dueDate: string, dueTime: string,
    projectId: string, deleted: boolean, failed: boolean) {
    this.callId = callId;
    this.toolName = toolName;
    this.taskId = taskId;
    this.title = title;
    this.dueDate = dueDate;
    this.dueTime = dueTime;
    this.projectId = projectId;
    this.deleted = deleted;
    this.failed = failed;
  }
}

class AgentConversationView {
  id: string;
  title: string;
  current: boolean;

  constructor(id: string, title: string, current: boolean) {
    this.id = id;
    this.title = title;
    this.current = current;
  }
}

@ComponentV2
export struct AgentPage {
  @Param dark: boolean = false;
  @Param page: string = '';
  @Param host: AgentRuntimeHost = AgentRuntimeHost.shared();
  @Param projectNames: Map<string, string> = new Map<string, string>();
  @Event onOpenTask: (id: string) => void = (id: string) => {};
  @Local draft: string = '';
  @Local historyOpen: boolean = false;
  @Local renameId: string = '';
  @Local renameTitle: string = '';
  @Local deleteId: string = '';
  @Local baseUrl: string = '';
  private agentScroller: Scroller = new Scroller();
  private settingsWindow: QhDialogWindow = new QhDialogWindow();
  private contextWindow: QhDialogWindow = new QhDialogWindow();
  @Local model: string = '';
  @Local apiKey: string = '';
  @Local settingsHasKey: boolean = false;
  @Local settingsEnabledTools: string[] = [];
  @Local settingsPrompt: string = '';
  @Local settingsError: string = '';
  @Local contextMessageId: string = '';
  @Local contextMessageUser: boolean = false;
  @Local contextMessageText: string = '';
  @Local contextPlain: string = '';
  @Local selectionMessageId: string = '';
  @Local topInset: number = 0;
  @Local bottomInset: number = 0;
  @Local markdownByMessage: Map<string, MarkdownBlock[]> = new Map<string, MarkdownBlock[]>();
  @Local streamingBlocks: MarkdownBlock[] = [];
  @Local markdownConversationId: string = '';
  @Local markdownVersions: Map<string, number> = new Map<string, number>();
  @Local truncatedMessages: Map<string, boolean> = new Map<string, boolean>();
  @Local streamingTruncated: boolean = false;
  @Local lastMessageCount: number = 0;
  @Local hadStreaming: boolean = false;

  aboutToAppear(): void {
    this.baseUrl = this.host.baseUrl();
    this.model = this.host.model();
    this.applyMarkdownJson(this.host.markdownSnapshot());
    this.updateWindowInsets();
  }

  private updateWindowInsets(): void {
    const context = this.getUIContext().getHostContext();
    if (context === undefined) {
      return;
    }
    window.getLastWindow(context as common.UIAbilityContext).then((windowClass: window.Window) => {
      const system = windowClass.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM);
      this.topInset = this.getUIContext().px2vp(system.topRect.height);
      this.bottomInset = this.getUIContext().px2vp(system.bottomRect.height);
    }).catch(() => {});
  }

  @Monitor('host.markdownLatestJson')
  onMarkdownChanged(): void {
    this.applyMarkdownJson(this.host.markdownLatestJson);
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
    }
    this.markdownConversationId = conversationId;
    const next = new Map<string, MarkdownBlock[]>(this.markdownByMessage);
    const nextVersions = new Map<string, number>(this.markdownVersions);
    const nextTruncated = new Map<string, boolean>(this.truncatedMessages);
    const messages = event.messages ?? [];
    for (const item of messages) {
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

  private openLink(url: string): void {
    if (!/^(https?:|mailto:)/i.test(url.trim())) {
      return;
    }
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext | undefined;
    if (context !== undefined) {
      context.openLink(url.trim()).catch(() => {});
    }
  }

  @Monitor('host.snapshotJson')
  onSnapshotChanged(): void {
    const view = this.snapshot();
    const streamingNow = view.streamingText.length > 0;
    if (view.messages.length > this.lastMessageCount || (streamingNow && !this.hadStreaming)) {
      setTimeout(() => {
        this.agentScroller.scrollEdge(Edge.Bottom);
      }, 30);
    }
    this.lastMessageCount = view.messages.length;
    this.hadStreaming = streamingNow;
  }

  @Monitor('host.awaitingReply')
  onAwaitingChanged(): void {
    if (this.host.awaitingReply) {
      setTimeout(() => {
        this.agentScroller.scrollEdge(Edge.Bottom);
      }, 30);
    }
  }

  private suggestions(): string[] {
    return [
      '明天下午三点提醒我交周报',
      '这周还有哪些没完成的任务',
      '把「整理书桌」移到生活清单'
    ];
  }

  private reloadSettings(): void {
    this.baseUrl = this.host.baseUrl();
    this.model = this.host.model();
    this.apiKey = '';
    this.settingsHasKey = this.host.hasModelConfig;
    this.settingsEnabledTools = this.host.enabledTools();
    this.settingsPrompt = this.host.promptTemplate();
    this.settingsError = '';
  }

  private openSettings(): void {
    this.reloadSettings();
    this.settingsWindow.show(
      this.getUIContext(),
      this.dark,
      () => { this.settingsPanel() },
      () => {},
      'fullScreen',
    );
  }

  private toggleTool(name: string): void {
    if (this.settingsEnabledTools.indexOf(name) >= 0) {
      this.settingsEnabledTools = this.settingsEnabledTools.filter((item: string) => item !== name);
    } else {
      this.settingsEnabledTools = [...this.settingsEnabledTools, name];
    }
  }

  private appendPromptVariable(name: string): void {
    const macro = `{{${name}}}`;
    if (this.settingsPrompt.length + macro.length > AgentPromptTemplate.MAX_LENGTH) {
      return;
    }
    this.settingsPrompt = this.settingsPrompt.length === 0
      ? macro : `${this.settingsPrompt} ${macro}`;
  }

  private saveSettings(): void {
    if (this.baseUrl.trim().length === 0 || this.model.trim().length === 0) {
      this.settingsError = '接口地址和模型不能为空';
      return;
    }
    if (!this.settingsHasKey && this.apiKey.trim().length === 0) {
      this.settingsError = '请填写 API Key';
      return;
    }
    const templateError = AgentPromptTemplate.validate(this.settingsPrompt);
    if (templateError.length > 0) {
      this.settingsError = templateError;
      return;
    }
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext | undefined;
    this.host.saveSettings(
      this.baseUrl,
      this.model,
      this.apiKey,
      this.settingsEnabledTools,
      this.settingsPrompt,
      context,
    ).then(() => {
      this.settingsError = '';
      this.apiKey = '';
      this.settingsWindow.close(this.getUIContext());
    }).catch((error: Error) => {
      this.settingsError = error.message;
    });
  }

  private openContextMenu(message: AgentChatMessage): void {
    this.contextMessageId = message.id;
    this.contextMessageUser = message.user;
    this.contextMessageText = message.text;
    const blocks = this.markdownByMessage.get(message.id);
    this.contextPlain = blocks === undefined || blocks.length === 0
      ? message.text : markdownPlainText(blocks);
    this.contextWindow.show(
      this.getUIContext(),
      this.dark,
      () => { this.contextMenuPanel() },
      () => { this.contextMessageId = ''; },
      'bottom',
    );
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

  private copyText(text: string): void {
    const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, text);
    pasteboard.getSystemPasteboard().setData(data).catch(() => {});
  }

  private snapshot(): AgentSnapshotView {
    const view = new AgentSnapshotView();
    if (this.host.snapshotJson.length === 0) {
      return view;
    }
    try {
      const parsed = JSON.parse(this.host.snapshotJson) as AgentSnapshotJson;
      if (parsed.streamingText !== undefined) {
        view.streamingText = parsed.streamingText;
      }
      if (parsed.status !== undefined) {
        view.status = parsed.status;
      }
      if (parsed.messages !== undefined) {
        parsed.messages.forEach((item: AgentMessageJson) => {
          const text = item.text === undefined ? '' : item.text;
          if (text.length > 0) {
            const messageId = item.id === undefined ? String(view.messages.length) : item.id;
            view.messages.push(new AgentChatMessage(
              messageId,
              item.role === 'user',
              text,
              item.role === 'user' ? [] : (this.markdownByMessage.get(messageId) ?? []),
              item.role === 'user' ? 0 : (this.markdownVersions.get(messageId) ?? 0),
              item.role === 'user' ? false : (this.truncatedMessages.get(messageId) ?? false)
            ));
          }
        });
      }
      if (parsed.tools !== undefined) {
        parsed.tools.forEach((item: AgentToolJson) => {
          view.tools.push(new AgentToolView(
            item.callId === undefined ? '' : item.callId,
            item.name === undefined ? '' : item.name,
            item.status === undefined ? '' : item.status
          ));
        });
      }
      if (parsed.results !== undefined) {
        parsed.results.forEach((item: AgentResultJson) => {
          const task = item.task;
          view.results.push(new AgentResultView(
            item.callId === undefined ? '' : item.callId,
            item.toolName === undefined ? '' : item.toolName,
            task === undefined || task === null || task.id === undefined ? '' : task.id,
            task === undefined || task === null || task.title === undefined ? '' : task.title,
            task === undefined || task === null || task.dueDate === undefined ? '' : task.dueDate,
            task === undefined || task === null || task.dueTime === undefined ? '' : task.dueTime,
            task === undefined || task === null || task.projectId === undefined ? '' : task.projectId,
            item.deleted === true,
            item.isError === true
          ));
        });
      }
    } catch (_) {
      view.status = 'idle';
    }
    return view;
  }

  private approval(): AgentApprovalJson | undefined {
    if (this.host.approvalJson.length === 0) {
      return undefined;
    }
    try {
      return JSON.parse(this.host.approvalJson) as AgentApprovalJson;
    } catch (_) {
      return undefined;
    }
  }

  private history(): AgentConversationView[] {
    const items: AgentConversationView[] = [];
    if (this.host.historyJson.length === 0) {
      return items;
    }
    try {
      const parsed = JSON.parse(this.host.historyJson) as AgentHistoryJson;
      if (parsed.conversations !== undefined) {
        parsed.conversations.forEach((item: AgentConversationJson) => {
          if (item.id !== undefined) {
            items.push(new AgentConversationView(
              item.id,
              item.title === undefined ? '新会话' : item.title,
              item.current === true
            ));
          }
        });
      }
    } catch (_) {
      return [];
    }
    return items;
  }

  private toolLabel(status: string): string {
    if (status === 'pending') { return '等待执行'; }
    if (status === 'running') { return '执行中'; }
    if (status === 'done') { return '已完成'; }
    return status;
  }

  private busy(view: AgentSnapshotView): boolean {
    return this.host.awaitingReply || view.status !== 'idle' || view.streamingText.length > 0;
  }

  private canCompose(): boolean {
    return this.host.hasModelConfig && this.host.online && !this.host.connecting && this.host.ready;
  }

  private hasActiveTool(): boolean {
    return this.snapshot().tools.some((tool: AgentToolView) =>
      tool.status === 'running' || tool.status === 'pending');
  }

  private projectLabel(projectId: string): string {
    const name = this.projectNames.get(projectId);
    return name === undefined || name.length === 0 ? projectId : name;
  }

  private lastUserText(): string {
    const messages = this.snapshot().messages;
    for (let index = messages.length - 1; index >= 0; index -= 1) {
      if (messages[index].user) {
        return messages[index].text;
      }
    }
    return '';
  }

  @Builder
  topActions() {
    Row({ space: QhSpacing.xxs }) {
      QhIconButton({
        icon: 'add',
        label: '新会话',
        dark: this.dark,
        iconColor: qhColors(this.dark).ink,
        isEnabled: this.host.hasModelConfig && !this.host.connecting,
        onTap: () => { this.host.newConversation(); }
      })
      QhIconButton({
        icon: 'list',
        label: '历史',
        dark: this.dark,
        iconColor: qhColors(this.dark).ink,
        isEnabled: this.host.hasModelConfig && !this.host.connecting,
        onTap: () => {
          this.host.requestHistory();
          this.historyOpen = true;
        }
      })
      QhIconButton({
        icon: 'settings',
        label: '设置',
        dark: this.dark,
        iconColor: qhColors(this.dark).ink,
        onTap: () => { this.openSettings(); }
      })
    }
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
      Column({ space: QhSpacing.md }) {
        Stack() {
          QhIcon({ name: 'assistant', iconSize: 30, color: qhColors(this.dark).primary })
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
          : '模型尚未配置。填写接口地址、模型和 API Key 后开始。')
          .fontSize(QhType.bodyMediumSize)
          .fontColor(qhColors(this.dark).muted)
          .textAlign(TextAlign.Center)
      }
      .width('100%')
      .alignItems(HorizontalAlign.Center)

      if (!this.host.hasModelConfig) {
        QhButton({
          label: '配置模型',
          dark: this.dark,
          onTap: () => { this.openSettings(); }
        })
      } else {
        Column({ space: QhSpacing.xs }) {
          ForEach(this.suggestions(), (suggestion: string) => {
            QhChip({
              label: suggestion,
              selected: false,
              dark: this.dark,
              wide: true,
              onTap: () => { this.draft = suggestion; }
            })
          }, (suggestion: string) => suggestion)
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
      }
      }
    }
    .width('100%')
  }

  @Builder
  messageRow(message: AgentChatMessage, selectable: boolean = false, allowMenu: boolean = true) {
    Row() {
      Column() {
        if (!message.user && message.blocks.length > 0) {
          Column() {
            QhMarkdownMessage({
              blocks: message.blocks,
              fallback: message.text,
              truncated: message.truncated,
              selectable: selectable,
              dark: this.dark,
              onOpenLink: (url: string) => { this.openLink(url); }
            })
          }
          .width('100%')
          .height('auto')
          .padding(QhSpacing.sm)
          .backgroundColor(qhColors(this.dark).surface)
          .borderRadius(QhRadius.input)
        } else {
          Text(message.text)
            .width('100%')
            .padding(QhSpacing.sm)
            .copyOption(selectable ? CopyOptions.LocalDevice : CopyOptions.None)
            .fontSize(QhType.bodyLargeSize)
            .lineHeight(QhType.bodyLargeLine)
            .fontColor(qhColors(this.dark).ink)
            .backgroundColor(message.user ? qhColors(this.dark).primarySoft : qhColors(this.dark).surface)
            .borderRadius(QhRadius.input)
        }
      }
      .width('86%')
      .alignItems(message.user ? HorizontalAlign.End : HorizontalAlign.Start)
      .gesture(LongPressGesture({ repeat: false }).onAction(() => {
        if (allowMenu && this.selectionMessageId !== message.id) {
          this.openContextMenu(message);
        }
      }))
      .onClick(() => {
        if (this.selectionMessageId === message.id) {
          this.selectionMessageId = '';
        }
      })
    }
    .width('100%')
    .justifyContent(message.user ? FlexAlign.End : FlexAlign.Start)
  }

  @Builder
  toolRow(tool: AgentToolView) {
    Row({ space: QhSpacing.xs }) {
      Text(tool.name)
        .fontSize(QhType.labelLargeSize)
        .fontWeight(QhWeights.medium)
        .fontColor(qhColors(this.dark).ink)
      Text(this.toolLabel(tool.status))
        .fontSize(QhType.bodySmallSize)
        .fontColor(qhColors(this.dark).muted)
    }
    .width('100%')
    .padding(QhSpacing.sm)
    .backgroundColor(qhColors(this.dark).controlSurface)
    .borderRadius(QhRadius.md)
    .accessibilityGroup(true)
    .accessibilityText(`工具 ${tool.name}，${this.toolLabel(tool.status)}`)
  }

  @Builder
  renameBody() {
    Column() {
      QhTextField({
        value: this.renameTitle,
        label: '会话名称',
        dark: this.dark,
        labelInside: true,
        filled: true,
        multiline: false,
        onValueChange: (value: string) => { this.renameTitle = value; }
      })
    }
    .width('100%')
  }

  @Builder
  settingsSectionTitle(title: string) {
    Text(title)
      .width('100%')
      .padding({ left: 4, top: QhSpacing.sm, bottom: 4 })
      .fontSize(QhType.labelLargeSize)
      .fontWeight(QhWeights.semibold)
      .fontColor(qhColors(this.dark).mutedStrong)
  }

  @Builder
  contextMenuPanel() {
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
  settingsPanel() {
    Column() {
      Row({ space: QhSpacing.xs }) {
        QhTextButton({
          label: '取消',
          dark: this.dark,
          onTap: () => { this.settingsWindow.close(this.getUIContext()); }
        })
        Text('助手设置')
          .layoutWeight(1)
          .textAlign(TextAlign.Center)
          .fontSize(QhType.titleLargeSize)
          .fontWeight(QhWeights.semibold)
          .fontColor(qhColors(this.dark).ink)
        QhTextButton({
          label: '保存',
          dark: this.dark,
          onTap: () => { this.saveSettings(); }
        })
      }
      .width('100%')
      .constraintSize({ minHeight: 56 })
      .padding({ top: this.topInset, left: QhSpacing.xs, right: QhSpacing.xs })
      .backgroundColor(qhColors(this.dark).surface)

      Scroll() {
        Column({ space: QhSpacing.xs }) {
          this.settingsSectionTitle('模型')
          Column({ space: QhSpacing.xs }) {
            QhTextField({
              value: this.baseUrl,
              label: '接口地址',
              dark: this.dark,
              labelInside: true,
              filled: true,
              multiline: false,
              onValueChange: (value: string) => { this.baseUrl = value; }
            })
            QhTextField({
              value: this.model,
              label: '模型',
              dark: this.dark,
              labelInside: true,
              filled: true,
              multiline: false,
              onValueChange: (value: string) => { this.model = value; }
            })
            QhTextField({
              value: this.apiKey,
              label: 'API Key',
              placeholder: this.settingsHasKey ? '留空表示不修改' : '必填',
              dark: this.dark,
              labelInside: true,
              filled: true,
              multiline: false,
              inputType: InputType.Password,
              onValueChange: (value: string) => { this.apiKey = value; }
            })
          }
          .width('100%')
          .padding(QhSpacing.sm)
          .backgroundColor(qhColors(this.dark).surface)
          .borderRadius(QhRadius.lg)

          this.settingsSectionTitle('工具')
          Column({ space: 2 }) {
            Column({ space: QhSpacing.xxs }) {
              Text(`已开启 ${this.settingsEnabledTools.length}/${AgentToolCatalog.tools().length}`)
                .width('100%')
                .fontSize(QhType.bodyMediumSize)
                .fontColor(qhColors(this.dark).mutedStrong)
              Row({ space: QhSpacing.xs }) {
                Blank()
                QhTextButton({
                  label: '全部开启',
                  dark: this.dark,
                  onTap: () => { this.settingsEnabledTools = AgentToolCatalog.names(); }
                })
                QhTextButton({
                  label: '全部关闭',
                  dark: this.dark,
                  onTap: () => { this.settingsEnabledTools = []; }
                })
              }
              .width('100%')
            }
            .width('100%')
            .padding({ left: 14, right: 8, top: 4, bottom: 4 })
            ForEach(AgentToolCatalog.tools(), (tool: AgentToolInfo) => {
              Row({ space: QhSpacing.xs }) {
                Column({ space: 2 }) {
                  Text(tool.label)
                    .width('100%')
                    .fontSize(QhType.titleSmallSize)
                    .fontWeight(QhWeights.medium)
                    .fontColor(qhColors(this.dark).ink)
                  Text(tool.description)
                    .width('100%')
                    .fontSize(QhType.bodySmallSize)
                    .fontColor(qhColors(this.dark).mutedStrong)
                }
                .layoutWeight(1)
                .alignItems(HorizontalAlign.Start)
                QhSwitch({
                  checked: this.settingsEnabledTools.indexOf(tool.name) >= 0,
                  dark: this.dark,
                  onCheckedChange: (value: boolean) => { this.toggleTool(tool.name); }
                })
              }
              .width('100%')
              .constraintSize({ minHeight: 56 })
              .padding({ left: 14, right: 14, top: 8, bottom: 8 })
              .onClick(() => { this.toggleTool(tool.name); })
            }, (tool: AgentToolInfo) => tool.name)
          }
          .width('100%')
          .padding({ top: QhSpacing.xs, bottom: QhSpacing.xs })
          .backgroundColor(qhColors(this.dark).surface)
          .borderRadius(QhRadius.lg)

          this.settingsSectionTitle('自定义指令')
          Column({ space: QhSpacing.xs }) {
            Text('追加在系统规则之后，不能覆盖时间、审批和工具规则；仅保存在本机。')
              .width('100%')
              .fontSize(QhType.bodySmallSize)
              .fontColor(qhColors(this.dark).mutedStrong)
            QhTextField({
              value: this.settingsPrompt,
              label: '指令',
              placeholder: '例如：回答先给结论，再给必要步骤。',
              dark: this.dark,
              multiline: true,
              autoGrow: true,
              maxLength: AgentPromptTemplate.MAX_LENGTH,
              filled: true,
              onValueChange: (value: string) => { this.settingsPrompt = value; }
            })
            Flex({ wrap: FlexWrap.Wrap }) {
              ForEach(AgentPromptTemplate.variables(), (variable: AgentPromptVariable) => {
                Row() {
                  QhChip({
                    label: `{{${variable.name}}}`,
                    selected: false,
                    dark: this.dark,
                    onTap: () => { this.appendPromptVariable(variable.name); }
                  })
                }
                .margin({ right: QhSpacing.xs, bottom: QhSpacing.xs })
              }, (variable: AgentPromptVariable) => variable.name)
            }
            .width('100%')
            ForEach(AgentPromptTemplate.variables(), (variable: AgentPromptVariable) => {
              Text(`{{${variable.name}}}：${variable.description}`)
                .width('100%')
                .fontSize(QhType.labelMediumSize)
                .fontColor(qhColors(this.dark).muted)
            }, (variable: AgentPromptVariable) => `desc-${variable.name}`)
            Text(`${this.settingsPrompt.length}/${AgentPromptTemplate.MAX_LENGTH}`)
              .width('100%')
              .textAlign(TextAlign.End)
              .fontSize(QhType.labelMediumSize)
              .fontColor(qhColors(this.dark).muted)
          }
          .width('100%')
          .padding(QhSpacing.sm)
          .backgroundColor(qhColors(this.dark).surface)
          .borderRadius(QhRadius.lg)

          if (this.settingsError.length > 0) {
            Text(this.settingsError)
              .width('100%')
              .fontSize(QhType.bodyMediumSize)
              .fontColor(qhColors(this.dark).highRed)
          }
          Row().height(QhSpacing.xl)
        }
        .width('100%')
        .padding({ left: QhSpacing.md, right: QhSpacing.md, top: QhSpacing.xs, bottom: QhSpacing.lg + this.bottomInset })
        .alignItems(HorizontalAlign.Start)
      }
      .layoutWeight(1)
      .width('100%')
      .align(Alignment.TopStart)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(qhColors(this.dark).canvas)
  }

  @Builder
  composer(view: AgentSnapshotView) {
    Row({ space: QhSpacing.xs }) {
      QhTextField({
        value: this.draft,
        placeholder: this.host.hasModelConfig ? '输入任务或问题' : '配置模型后开始',
        dark: this.dark,
        multiline: true,
        autoGrow: true,
        submitOnEnter: true,
        filled: true,
        isEnabled: this.canCompose(),
        onValueChange: (value: string) => { this.draft = value; },
        onSubmit: () => {
          if (this.canCompose() && !this.busy(view) && this.draft.trim().length > 0) {
            this.host.error = '';
            this.selectionMessageId = '';
            this.host.send(this.draft);
            this.draft = '';
          }
        }
      })
        .layoutWeight(1)
      if (this.busy(view)) {
        QhButton({
          label: '停止',
          tone: 'secondary',
          dark: this.dark,
          onTap: () => { this.host.stopGeneration(); }
        })
      } else {
        QhButton({
          label: '发送',
          dark: this.dark,
          isEnabled: this.canCompose() && this.draft.trim().length > 0,
          onTap: () => {
            this.host.error = '';
            this.selectionMessageId = '';
            this.host.send(this.draft);
            this.draft = '';
          }
        })
      }
    }
    .width('100%')
    .padding({ left: QhSpacing.md, right: QhSpacing.md, top: QhSpacing.sm, bottom: QhSpacing.sm })
    .alignItems(VerticalAlign.Bottom)
  }

  private isEmpty(): boolean {
    const view = this.snapshot();
    return !this.host.awaitingReply && view.messages.length === 0 && view.streamingText.length === 0;
  }

  private currentStatus(): string {
    return this.snapshot().status;
  }

  private currentStreaming(): string {
    return this.snapshot().streamingText;
  }

  private approvalOperationId(): string {
    const value = this.approval();
    return value === undefined || value.operationId === undefined ? '' : value.operationId;
  }

  private approvalTitle(): string {
    const value = this.approval();
    return value === undefined || value.name === undefined ? '' : value.name;
  }

  private approvalBody(): string {
    const value = this.approval();
    if (value === undefined) {
      return '';
    }
    return `${value.name === undefined ? '' : value.name}\n\n${JSON.stringify(value.arguments, null, 2)}`;
  }

  @Builder
  resultCard(result: AgentResultView) {
    Column({ space: QhSpacing.xxs }) {
      Text(result.deleted ? '任务已移到最近删除' : (result.title.length > 0 ? result.title : '任务已更新'))
        .width('100%')
        .fontSize(QhType.titleSmallSize)
        .fontWeight(QhWeights.medium)
        .fontColor(result.failed ? qhColors(this.dark).highRed : qhColors(this.dark).ink)
      if (`${result.dueDate} ${result.dueTime}`.trim().length > 0) {
        Text(`${result.dueDate} ${result.dueTime}`.trim())
          .width('100%')
          .fontSize(QhType.bodySmallSize)
          .fontColor(qhColors(this.dark).mutedStrong)
      }
      if (result.projectId.length > 0) {
        Text(`清单：${this.projectLabel(result.projectId)}`)
          .width('100%')
          .fontSize(QhType.bodySmallSize)
          .fontColor(qhColors(this.dark).muted)
      }
    }
    .width('100%')
    .padding(QhSpacing.sm)
    .backgroundColor(qhColors(this.dark).controlSurface)
    .borderRadius(QhRadius.md)
    .onClick(() => {
      if (result.taskId.length > 0 && !result.deleted) {
        this.onOpenTask(result.taskId);
      }
    })
    .accessibilityGroup(result.taskId.length > 0 && !result.deleted)
    .accessibilityText(result.taskId.length > 0 && !result.deleted
      ? `打开任务 ${result.title.length > 0 ? result.title : '任务已更新'}`
      : result.deleted ? '任务已移到最近删除' : '')
  }

  @Builder
  messageList() {
    List({ space: QhSpacing.sm, scroller: this.agentScroller }) {
      ForEach(this.snapshot().messages, (message: AgentChatMessage) => {
        ListItem() {
          this.messageRow(message, this.selectionMessageId === message.id)
        }
      }, (message: AgentChatMessage) => `${message.id}:${message.markdownRevision}`)
      if (this.currentStreaming().length > 0) {
        ListItem() {
          this.messageRow(new AgentChatMessage('streaming', false, this.currentStreaming(), this.streamingBlocks,
            0, this.streamingTruncated), false, false)
        }
      }
      ForEach(this.snapshot().tools, (tool: AgentToolView) => {
        ListItem() {
          this.toolRow(tool)
        }
      }, (tool: AgentToolView) => tool.callId)
      ForEach(this.snapshot().results, (result: AgentResultView) => {
        ListItem() {
          this.resultCard(result)
        }
      }, (result: AgentResultView) => `result-${result.callId}`)
      if (this.host.awaitingReply && this.currentStreaming().length === 0 &&
        !this.hasActiveTool() && this.host.error.length === 0) {
        ListItem() {
          Row() {
            QhAgentTypingIndicator({ dark: this.dark })
          }
          .width('86%')
        }
      }
    }
    .layoutWeight(1)
    .width('100%')
    .padding({ left: QhSpacing.md, right: QhSpacing.md, top: QhSpacing.sm, bottom: QhSpacing.sm })
  }

  @Builder
  historyBody() {
    Column({ space: QhSpacing.xs }) {
      if (this.history().length === 0) {
        Text('暂无会话')
          .width('100%')
          .fontSize(QhType.bodyMediumSize)
          .fontColor(qhColors(this.dark).muted)
      } else {
        List({ space: QhSpacing.xs }) {
          ForEach(this.history(), (conversation: AgentConversationView) => {
            ListItem() {
              Row({ space: QhSpacing.xs }) {
                Text(conversation.title)
                  .layoutWeight(1)
                  .fontSize(QhType.bodyLargeSize)
                  .fontColor(qhColors(this.dark).ink)
                if (conversation.current) {
                  Text('当前')
                    .fontSize(QhType.bodySmallSize)
                    .fontColor(qhColors(this.dark).primary)
                }
                QhTextButton({
                  label: '改名',
                  dark: this.dark,
                  onTap: () => {
                    this.renameId = conversation.id;
                    this.renameTitle = conversation.title;
                  }
                })
                QhTextButton({
                  label: '删除',
                  dark: this.dark,
                  onTap: () => { this.deleteId = conversation.id; }
                })
              }
              .width('100%')
              .constraintSize({ minHeight: 48 })
              .onClick(() => {
                this.host.openConversation(conversation.id);
                this.historyOpen = false;
              })
              .accessibilityText(`打开会话 ${conversation.title}`)
            }
          }, (conversation: AgentConversationView) => conversation.id)
        }
        .width('100%')
        .constraintSize({ maxHeight: 360 })
      }
    }
    .width('100%')
  }

  build() {
    Stack() {
      Column() {
        QhTopBar({
          page: this.page,
          title: '助手',
          dark: this.dark,
          showBrand: false,
          showSearch: false,
          showMore: false,
          showDivider: false,
          boldTitle: true,
          trailingAction: () => { this.topActions(); }
        })
        if (this.isEmpty()) {
          Column() {
            this.emptyState()
          }
          .layoutWeight(1)
          .width('100%')
          .padding({ left: QhSpacing.xl, right: QhSpacing.xl })
          .justifyContent(FlexAlign.Center)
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
        if (this.host.error.length > 0) {
          Row({ space: QhSpacing.xs }) {
            Text(this.host.error)
              .layoutWeight(1)
              .fontSize(QhType.bodySmallSize)
              .fontColor(qhColors(this.dark).highRed)
            QhTextButton({
              label: '重试',
              dark: this.dark,
              isEnabled: this.host.hasModelConfig && this.lastUserText().length > 0,
              onTap: () => {
                const text = this.lastUserText();
                if (text.length > 0) {
                  this.host.error = '';
                  this.host.send(text);
                }
              }
            })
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
        this.composer(this.snapshot())
      }
      .width('100%')
      .height('100%')

      if (this.historyOpen) {
        QhContentDialog({
          title: '会话历史',
          dark: this.dark,
          primaryLabel: '关闭',
          onPrimary: () => { this.historyOpen = false; },
          onDismiss: () => { this.historyOpen = false; },
          body: () => { this.historyBody() }
        })
      }

      if (this.renameId.length > 0) {
        QhContentDialog({
          title: '重命名会话',
          dark: this.dark,
          primaryLabel: '保存',
          secondaryLabel: '取消',
          primaryEnabled: this.renameTitle.trim().length > 0,
          onPrimary: () => {
            this.host.renameConversation(this.renameId, this.renameTitle);
            this.renameId = '';
            this.renameTitle = '';
          },
          onSecondary: () => { this.renameId = ''; },
          onDismiss: () => { this.renameId = ''; },
          body: () => { this.renameBody() }
        })
      }

      if (this.deleteId.length > 0) {
        QhConfirmDialog({
          title: '删除会话？',
          body: '删除后从历史中移除，当前会话会切换到新会话。',
          confirmLabel: '删除',
          dark: this.dark,
          onConfirm: () => {
            this.host.deleteConversation(this.deleteId);
            this.deleteId = '';
          },
          onDismiss: () => { this.deleteId = ''; }
        })
      }

      if (this.approvalOperationId().length > 0) {
        QhConfirmDialog({
          title: '允许执行工具？',
          body: this.approvalBody(),
          confirmLabel: '允许一次',
          confirmTone: 'primary',
          dark: this.dark,
          onConfirm: () => {
            this.host.approveInRuntime(this.approvalOperationId(), true);
          },
          onDismiss: () => {
            this.host.approveInRuntime(this.approvalOperationId(), false);
          }
        })
      }
    }
    .width('100%')
    .height('100%')
  }
}

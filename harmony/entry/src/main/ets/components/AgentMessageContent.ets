// Render model and view for one agent message: body markdown, thinking, tool calls and
// approval state. Tool call status comes from the runtime; only a call whose id matches
// the pending approval is tappable to reopen its sheet. Unknown tool ids stay visible as
// their raw name. Android mirror: AgentMessageContent.kt + AgentMessageModels.kt.
import { AgentToolCatalog, AgentToolInfo } from '../agent/AgentSettingsModels';
import { QhInteractionRules } from '../interaction/QhInteractionRules';
import { MarkdownBlock } from '../agent/AgentMarkdownModels';
import { QhProgressMotion } from './QhProgressMotion';
import { QhMotion, QhOpacity, QhBorder, QhRadius, QhSpacing, QhType, QhWeights, qhColors } from '../theme/QinghuiTheme';
import { QhIcon } from './QhIcon';
import { QhMarkdownMessage } from './QhMarkdown';
import { QhSpinner } from './QhSpinner';

/** Human label for an internal tool name; unknown tools keep their id. */
export function agentToolLabel(name: string): string {
  const tool = AgentToolCatalog.tools().find((item: AgentToolInfo) => item.name === name);
  return tool === undefined ? name : tool.label;
}

export class AgentToolResultView {
  taskId: string;
  title: string;
  dueDate: string;
  dueTime: string;
  projectId: string;
  readOnly: boolean;
  deleted: boolean;
  failed: boolean;

  constructor(
    taskId: string,
    title: string,
    dueDate: string,
    dueTime: string,
    projectId: string,
    readOnly: boolean,
    deleted: boolean,
    failed: boolean,
  ) {
    this.taskId = taskId;
    this.title = title;
    this.dueDate = dueDate;
    this.dueTime = dueTime;
    this.projectId = projectId;
    this.readOnly = readOnly;
    this.deleted = deleted;
    this.failed = failed;
  }
}

export class AgentToolCallView {
  callId: string;
  name: string;
  status: string;
  inputSummary: string;
  resultSummary: string;
  error: string;
  argumentsJson: string;
  completedFalse: boolean;
  result: AgentToolResultView | undefined;

  constructor(
    callId: string,
    name: string,
    status: string,
    inputSummary: string,
    resultSummary: string,
    error: string,
    argumentsJson: string,
    completedFalse: boolean,
    result: AgentToolResultView | undefined,
  ) {
    this.callId = callId;
    this.name = name;
    this.status = status;
    this.inputSummary = inputSummary;
    this.resultSummary = resultSummary;
    this.error = error;
    this.argumentsJson = argumentsJson;
    this.completedFalse = completedFalse;
    this.result = result;
  }

  isWrite(): boolean {
    return AgentToolCatalog.isWrite(this.name);
  }

  label(): string {
    if (this.name === 'task_complete') {
      return this.completedFalse ? '恢复任务' : '完成任务';
    }
    return agentToolLabel(this.name);
  }

  completed(): boolean {
    return this.status === 'done' && (this.result === undefined || !this.result.failed);
  }

  failed(): boolean {
    return this.status === 'failed' || (this.result !== undefined && this.result.failed);
  }

  awaitsApproval(pendingId: string): boolean {
    return QhInteractionRules.agentAwaitsApproval(this.status, this.isWrite(),
      pendingId.length > 0 && this.callId === pendingId && this.result === undefined);
  }

  statusLabel(): string {
    if (this.status === 'pending') { return '执行中'; }
    if (this.status === 'cancelled' || this.status === 'canceled') { return '已取消'; }
    if (this.status === 'running' || this.status === 'sleeping' || this.status === 'waiting') { return '执行中'; }
    if (this.status === 'done' && this.result !== undefined && this.result.failed) { return '失败'; }
    if (this.status === 'done') { return '已完成'; }
    if (this.status === 'failed') { return '失败'; }
    if (this.status === 'rejected') { return '已拒绝'; }
    if (this.status === 'unknown') { return '未完成'; }
    return this.status;
  }

  accessibleLabel(): string {
    let value = this.label();
    if (this.inputSummary.length > 0) { value = `${value}，${this.inputSummary}`; }
    value = `${value}，${this.statusLabel()}`;
    if (this.resultSummary.length > 0 && this.completed()) { value = `${value}，${this.resultSummary}`; }
    return value;
  }
}

export class AgentChatMessage {
  id: string;
  user: boolean;
  text: string;
  thinking: string;
  thinkingSeconds: number;
  toolCalls: AgentToolCallView[];

  // ArkUI retains the whole ListItem for a stable ForEach key. A tool-only
  // snapshot can change without any Markdown delta, including after approval.
  toolRenderKey(pendingId: string): string {
    return this.toolCalls.map((call: AgentToolCallView) =>
      JSON.stringify([call.callId, call.status, call.awaitsApproval(pendingId) ? 'approval' : '',
        call.inputSummary, call.resultSummary, call.error, call.result?.taskId ?? ''])).join('|');
  }

  constructor(
    id: string,
    user: boolean,
    text: string,
    thinking: string = '',
    thinkingSeconds: number = 0,
    toolCalls: AgentToolCallView[] = [],
  ) {
    this.id = id;
    this.user = user;
    this.text = text;
    this.thinking = thinking;
    this.thinkingSeconds = thinkingSeconds;
    this.toolCalls = toolCalls;
  }

  hasThinking(): boolean {
    return this.thinking.trim().length > 0;
  }

  hasBody(): boolean {
    return this.text.trim().length > 0 || this.hasThinking() || this.toolCalls.length > 0;
  }
}

@ComponentV2
export struct AgentMessageContent {
  @Param message: AgentChatMessage = new AgentChatMessage('', false, '');
  @Param markdown: MarkdownBlock[] = [];
  @Param truncated: boolean = false;
  @Param selectable: boolean = false;
  @Param thinkingExpanded: boolean = false;
  @Param streamingThinking: boolean = false;
  @Param expandedTools: string[] = [];
  @Param allowMessageActions: boolean = true;
  @Param pendingApprovalCallId: string = '';
  @Param projectNames: Map<string, string> = new Map<string, string>();
  @Param dark: boolean = false;
  @Event onToggleThinking: () => void = () => {};
  @Event onToggleTool: (callId: string) => void = (_callId: string) => {};
  @Event onReopenApproval: (callId: string) => void = (_callId: string) => {};
  @Event onLongPress: (message: AgentChatMessage) => void = (_message: AgentChatMessage) => {};
  @Event onTap: () => void = () => {};
  @Event onOpenLink: (url: string) => void = (_url: string) => {};
  @Event onOpenTask: (taskId: string) => void = (_taskId: string) => {};

  @Local pulse: number = 1;
  private feedback: QhProgressMotion = new QhProgressMotion();

  aboutToDisappear(): void {
    this.feedback.cancel();
    this.pulse = 1;
  }

  @Builder
  longPressFeedback() {
    Row().width('100%').height('100%').backgroundColor(qhColors(this.dark).ink)
      .scale({ x: this.pulse, y: 1 })
      .opacity(QhOpacity.pressed * (1 - this.pulse))
      .hitTestBehavior(HitTestMode.None).accessibilityLevel('no')
  }

  @Builder
  plainBody(text: string) {
    Text(text)
      .copyOption(this.selectable ? CopyOptions.LocalDevice : CopyOptions.None)
      .fontSize(QhType.bodyLargeSize)
      .lineHeight(QhType.bodyLargeLine)
      .fontColor(qhColors(this.dark).ink)
  }

  @Builder
  messageBody() {
    Column({ space: QhSpacing.xs }) {
      if (!this.message.user && this.message.hasThinking()) {
        AgentThinkingRow({
          thinking: this.message.thinking,
          seconds: this.message.thinkingSeconds,
          streaming: this.streamingThinking,
          expanded: this.thinkingExpanded,
          dark: this.dark,
          onToggle: () => { this.onToggleThinking(); }
        })
      }
      if (this.message.text.trim().length > 0) {
        if (!this.message.user && this.markdown.length > 0) {
          QhMarkdownMessage({
            blocks: this.markdown,
            fallback: this.message.text,
            truncated: this.truncated,
            selectable: this.selectable,
            dark: this.dark,
            onOpenLink: (url: string) => { this.onOpenLink(url); }
          })
        } else {
          this.plainBody(this.message.text)
        }
      }
      if (this.message.toolCalls.length > 0) {
        Column({ space: QhSpacing.xxs }) {
          ForEach(this.message.toolCalls, (call: AgentToolCallView) => {
            AgentToolCallRow({
              call: call,
              expanded: this.expandedTools.indexOf(call.callId) >= 0,
              approvalPending: call.awaitsApproval(this.pendingApprovalCallId),
              projectNames: this.projectNames,
              dark: this.dark,
              onToggle: () => {
                if (call.awaitsApproval(this.pendingApprovalCallId)) {
                  if (call.isWrite()) this.onReopenApproval(call.callId);
                } else {
                  this.onToggleTool(call.callId);
                }
              },
              onOpenTask: (taskId: string) => { this.onOpenTask(taskId); }
            })
          }, (call: AgentToolCallView) => `${call.callId}:${call.status}`)
        }
        .width('100%')
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .overlay(this.longPressFeedback, { align: Alignment.Center })
    .gesture(LongPressGesture({ repeat: false }).onAction(() => {
      if (!this.selectable && this.allowMessageActions) {
        this.feedback.settle(this.getUIContext(), 0, 1, QhMotion.standardMs, 'linear',
          (progress: number) => { this.pulse = progress; });
        this.onLongPress(this.message);
      }
    }))
    .onClick(() => { this.onTap(); })
  }

  build() {
    if (this.message.user) {
      Row() {
        Column({ space: QhSpacing.xs }) {
          this.plainBody(this.message.text)
        }
        .constraintSize({ maxWidth: '86%' })
        .padding({ left: QhSpacing.sm, right: QhSpacing.sm, top: QhSpacing.xs, bottom: QhSpacing.xs })
        .backgroundColor(qhColors(this.dark).primarySoft)
        .borderRadius(QhRadius.input)
        .alignItems(HorizontalAlign.Start)
        .gesture(LongPressGesture({ repeat: false }).onAction(() => {
          if (!this.selectable) {
            this.onLongPress(this.message);
          }
        }))
        .onClick(() => { this.onTap(); })
      }
      .width('100%')
      .justifyContent(FlexAlign.End)
    } else {
      Column() {
        this.messageBody()
      }
      .width('100%')
    }
  }
}

@ComponentV2
struct AgentThinkingRow {
  @Param thinking: string = '';
  @Param seconds: number = 0;
  @Param streaming: boolean = false;
  @Param expanded: boolean = false;
  @Param dark: boolean = false;
  @Event onToggle: () => void = () => {};

  private label(): string {
    if (this.streaming) { return '正在思考…'; }
    if (this.seconds > 0) { return `已思考 ${this.seconds} 秒`; }
    return '思考过程';
  }

  private accessibilityLabel(): string {
    if (this.streaming) { return '助手正在思考'; }
    return this.expanded ? '思考过程，已展开' : '思考过程，已折叠';
  }

  build() {
    Column({ space: QhSpacing.xxs }) {
      Row({ space: QhSpacing.xxs }) {
        if (this.streaming) {
          QhSpinner({ dark: this.dark, diameter: 15, strokeWidth: 2 })
        } else {
          QhIcon({ name: 'assistant', color: qhColors(this.dark).mutedStrong, iconSize: 15 })
        }
        Text(this.label())
          .layoutWeight(1)
          .fontSize(QhType.labelMediumSize)
          .lineHeight(QhType.labelMediumLine)
          .fontColor(qhColors(this.dark).mutedStrong)
          .maxLines(1)
        QhIcon({
          name: this.expanded ? 'chevron_up' : 'chevron_down',
          color: qhColors(this.dark).muted,
          iconSize: 18
        })
      }
      .width('100%')
      .constraintSize({ minHeight: 32 })
      .alignItems(VerticalAlign.Center)
      .onClick(() => { this.onToggle(); })
      .accessibilityGroup(true)
      .accessibilityRole(AccessibilityRoleType.BUTTON)
      .accessibilityText(this.accessibilityLabel())
      if (this.expanded && this.thinking.trim().length > 0) {
        Column() {
          Text(this.thinking)
            .width('100%')
            .fontSize(QhType.bodyMediumSize)
            .lineHeight(QhType.bodyMediumLine)
            .fontColor(qhColors(this.dark).mutedStrong)
            .copyOption(CopyOptions.LocalDevice)
        }
        .width('100%')
        .padding({ left: QhSpacing.sm, right: QhSpacing.sm, top: QhSpacing.xs, bottom: QhSpacing.xs })
        .backgroundColor(qhColors(this.dark).controlSurface)
        .border({
          width: { left: 2 },
          color: qhColors(this.dark).line
        })
        .borderRadius(QhRadius.md)
      }
    }
    .width('100%')
  }
}

@ComponentV2
struct AgentToolCallRow {
  @Param call: AgentToolCallView = new AgentToolCallView('', '', '', '', '', '', '', false, undefined);
  @Param expanded: boolean = false;
  @Param approvalPending: boolean = false;
  @Param projectNames: Map<string, string> = new Map<string, string>();
  @Param dark: boolean = false;
  @Event onToggle: () => void = () => {};
  @Event onOpenTask: (taskId: string) => void = (_taskId: string) => {};

  private statusColor(): string {
    if (this.approvalPending) { return qhColors(this.dark).amber; }
    if (this.call.failed()) { return qhColors(this.dark).highRed; }
    if (this.call.status === 'pending' || this.call.status === 'running' || this.call.status === 'sleeping' ||
      this.call.status === 'waiting') {
      return qhColors(this.dark).primary;
    }
    return qhColors(this.dark).muted;
  }

  private busy(): boolean {
    return this.call.status === 'pending' || this.call.status === 'running' || this.call.status === 'sleeping' ||
      this.call.status === 'waiting';
  }

  private projectLabel(projectId: string): string {
    const name = this.projectNames.get(projectId);
    return name === undefined || name.length === 0 ? projectId : name;
  }

  private resultOrEmpty(): AgentToolResultView {
    return this.call.result === undefined
      ? new AgentToolResultView('', '', '', '', '', false, false, false)
      : this.call.result;
  }

  private hasResultCard(): boolean {
    if (this.call.result === undefined || this.call.result.readOnly) {
      return false;
    }
    return this.call.result.taskId.length > 0 || this.call.result.title.length > 0 ||
      this.call.result.deleted;
  }

  @Builder
  resultCard(result: AgentToolResultView) {
    Column({ space: 2 }) {
      Text(result.deleted ? '任务已移到最近删除' : (result.title.length > 0 ? result.title : '任务已更新'))
        .width('100%')
        .fontSize(QhType.titleSmallSize)
        .fontWeight(QhWeights.medium)
        .fontColor(result.failed ? qhColors(this.dark).highRed : qhColors(this.dark).ink)
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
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
    .backgroundColor(qhColors(this.dark).surface)
    .border({
      width: QhBorder.hairline,
      color: qhColors(this.dark).line
    })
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

  build() {
    Column({ space: QhSpacing.xxs }) {
      Row({ space: QhSpacing.xs }) {
        if (this.approvalPending) {
          QhIcon({ name: 'time', color: qhColors(this.dark).amber, iconSize: 18 })
        } else if (this.busy()) {
          QhSpinner({ dark: this.dark, diameter: 18, strokeWidth: 2 })
        } else if (this.call.completed()) {
          QhIcon({ name: 'completed', color: qhColors(this.dark).green, iconSize: 18 })
        } else if (this.call.failed()) {
          QhIcon({ name: 'close', color: qhColors(this.dark).highRed, iconSize: 18 })
        } else {
          QhIcon({ name: 'remove', color: qhColors(this.dark).muted, iconSize: 18 })
        }
        Text(this.call.label())
          .fontSize(QhType.labelLargeSize)
          .lineHeight(QhType.labelLargeLine)
          .fontWeight(QhWeights.medium)
          .fontColor(qhColors(this.dark).ink)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        if (this.call.inputSummary.length > 0) {
          Text(this.call.inputSummary)
            .layoutWeight(1)
            .fontSize(QhType.bodySmallSize)
            .fontColor(qhColors(this.dark).mutedStrong)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        } else {
          Blank()
        }
        Text(this.approvalPending ? '等待确认' : this.call.statusLabel())
          .fontSize(QhType.bodySmallSize)
          .fontColor(this.statusColor())
          .maxLines(1)
        QhIcon({
          name: this.expanded ? 'chevron_up' : 'chevron_down',
          color: qhColors(this.dark).muted,
          iconSize: 18
        })
      }
      .width('100%')
      .constraintSize({ minHeight: 40 })
      .alignItems(VerticalAlign.Center)
      .onClick(() => { this.onToggle(); })
      .accessibilityGroup(true)
      .accessibilityRole(AccessibilityRoleType.BUTTON)
      .accessibilityText(this.approvalPending ? this.call.label() + '，等待确认' : this.call.accessibleLabel())
      if (this.expanded) {
        Column({ space: QhSpacing.xxs }) {
          if (this.call.inputSummary.length > 0) {
            Text(this.call.inputSummary)
              .width('100%')
              .fontSize(QhType.bodySmallSize)
              .fontColor(qhColors(this.dark).mutedStrong)
          }
          if (this.call.resultSummary.length > 0 &&
            (this.call.completed() || this.call.status === 'failed')) {
            Text(this.call.resultSummary)
              .width('100%')
              .fontSize(QhType.bodySmallSize)
              .fontColor(this.call.failed()
                ? qhColors(this.dark).highRed : qhColors(this.dark).muted)
          }
          if (this.call.error.length > 0) {
            Text(this.call.error)
              .width('100%')
              .fontSize(QhType.bodySmallSize)
              .fontColor(qhColors(this.dark).highRed)
          }
          if (this.call.argumentsJson.length > 0) {
            Text('原始参数')
              .width('100%')
              .fontSize(QhType.labelMediumSize)
              .fontColor(qhColors(this.dark).muted)
            Text(this.call.argumentsJson)
              .width('100%')
              .fontSize(QhType.bodySmallSize)
              .fontColor(qhColors(this.dark).mutedStrong)
              .copyOption(CopyOptions.LocalDevice)
          }
        }
        .width('100%')
        .padding(QhSpacing.sm)
        .backgroundColor(qhColors(this.dark).controlSurface)
        .borderRadius(QhRadius.md)
      }
      if (this.hasResultCard()) {
        this.resultCard(this.resultOrEmpty())
      }
    }
    .width('100%')
  }
}

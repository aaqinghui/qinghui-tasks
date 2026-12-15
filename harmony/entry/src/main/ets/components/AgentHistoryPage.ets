import { AgentTimeFormat } from '../agent/AgentTimeFormat';
import { QhRadius, QhSpacing, QhType, QhWeights, qhColors } from '../theme/QinghuiTheme';
import { QhAssistantPage } from './QhAssistantPage';
import { QhDialogWindow, QhDialogWindowBody } from './QhDialogWindow';
import { QhDialogResult } from './QhDialogLifecycle';
import { QhMenu, QhMenuItem } from './QhMenu';
import { QhTopBar } from './QhNavigation';
import { QhSpinner } from './QhSpinner';
import { QhTextField, QhTextButton } from './QhPrimitives';

export class AgentConversationView {
  id: string;
  title: string;
  current: boolean;
  updatedAt: number;

  constructor(id: string, title: string, current: boolean, updatedAt: number = 0) {
    this.id = id;
    this.title = title;
    this.current = current;
    this.updatedAt = updatedAt;
  }
}

const DIALOG_RENAME: string = 'rename';
const DIALOG_DELETE: string = 'delete';

/** Full-screen conversation history page hosted by the assistant page window. */
@ComponentV2
export struct AgentHistoryPage {
  @Param dark: boolean = false;
  @Param topInset: number = 0;
  @Param bottomInset: number = 0;
  @Param conversations: AgentConversationView[] = [];
  @Param loading: boolean = false;
  @Param error: string = '';
  @Event onBack: () => void = () => {};
  @Event onOpen: (conversation: AgentConversationView) => void = (_conversation: AgentConversationView) => {};
  @Event onRename: (id: string, title: string) => void = (_id: string, _title: string) => {};
  @Event onDelete: (conversation: AgentConversationView) => void = (_conversation: AgentConversationView) => {};
  @Event onRetry: () => void = () => {};
  @Local dialog: string = '';
  @Local renameId: string = '';
  @Local renameTitle: string = '';
  @Local deleteId: string = '';
  private dialogWindow: QhDialogWindow = new QhDialogWindow();

  aboutToDisappear(): void {
    this.dialogWindow.close(this.getUIContext());
  }

  private openRename(id: string): void {
    if (this.dialogWindow.isActive()) { return; }
    const target = this.conversations.find((item: AgentConversationView) => item.id === id);
    this.renameId = id;
    this.renameTitle = target === undefined ? '' : target.title;
    this.dialog = DIALOG_RENAME;
    this.showDialog();
  }

  private openDelete(id: string): void {
    if (this.dialogWindow.isActive()) { return; }
    this.deleteId = id;
    this.dialog = DIALOG_DELETE;
    this.showDialog();
  }

  private showDialog(): void {
    this.dialogWindow.show(
      this.getUIContext(),
      this.dark,
      () => { this.dialogPanel(); },
      () => {
        this.dialog = '';
        this.renameId = '';
        this.deleteId = '';
      },
      'dialog',
    ).then((result: QhDialogResult): void => {
      if (result === QhDialogResult.Failed) {
        this.dialog = '';
        this.getUIContext().getPromptAction().showToast({ message: '窗口暂时无法打开，请重试。' });
      }
    });
  }

  private closeDialog(): void {
    this.dialogWindow.close(this.getUIContext());
  }

  private confirmRename(): void {
    const id = this.renameId;
    const title = this.renameTitle.trim();
    if (id.length === 0 || title.length === 0) {
      return;
    }
    this.renameId = '';
    this.closeDialog();
    this.onRename(id, title);
  }

  private confirmDelete(): void {
    const target = this.conversations.find((item: AgentConversationView) => item.id === this.deleteId);
    this.deleteId = '';
    this.closeDialog();
    if (target !== undefined) {
      this.onDelete(target);
    }
  }

  private renameItems(id: string): QhMenuItem[] {
    return [
      {
        id: 'rename',
        label: '重命名',
        icon: 'edit',
        action: () => { this.openRename(id); }
      },
      {
        id: 'delete',
        label: '删除',
        icon: 'delete',
        action: () => { this.openDelete(id); }
      },
    ];
  }

  @Builder
  header() {
    Column() {
      QhTopBar({
        title: '会话历史',
        dark: this.dark,
        showBack: true,
        showBrand: false,
        showSearch: false,
        showMore: false,
        boldTitle: true,
        showDivider: false,
        onBack: () => { this.onBack(); }
      })
    }
    .width('100%')
    .backgroundColor(qhColors(this.dark).surface)
  }

  @Builder
  conversationRow(conversation: AgentConversationView) {
    Row() {
      Column({ space: 2 }) {
        Row({ space: QhSpacing.xs }) {
          Text(conversation.title)
            .fontSize(QhType.titleSmallSize)
            .lineHeight(QhType.titleSmallLine)
            .fontWeight(QhWeights.medium)
            .fontColor(qhColors(this.dark).ink)
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          if (conversation.current) {
            Text('当前')
              .fontSize(QhType.labelMediumSize)
              .fontColor(qhColors(this.dark).primary)
          }
        }
        .width('100%')
        Text(AgentTimeFormat.relative(conversation.updatedAt))
          .width('100%')
          .fontSize(QhType.bodySmallSize)
          .fontColor(qhColors(this.dark).muted)
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      QhMenu({
        triggerId: `agent-history-${conversation.id}`,
        triggerLabel: `会话 ${conversation.title} 的操作`,
        dark: this.dark,
        items: this.renameItems(conversation.id)
      })
    }
    .width('100%')
    .constraintSize({ minHeight: 64 })
    .padding({ left: QhSpacing.md, top: QhSpacing.sm, bottom: QhSpacing.sm })
    .backgroundColor(qhColors(this.dark).surface)
    .borderRadius(QhRadius.md)
    .onClick(() => { this.onOpen(conversation); })
    .accessibilityGroup(true)
    .accessibilityRole(AccessibilityRoleType.BUTTON)
    .accessibilityText(`打开会话 ${conversation.title}，${AgentTimeFormat.relative(conversation.updatedAt)}`)
  }

  @Builder
  dialogPanel() {
    QhDialogWindowBody({ themePage: 'assistant', content: () => { this.dialogContent(); } })
  }

  @Builder
  dialogContent() {
    if (this.dialog === DIALOG_RENAME) {
      Column({ space: QhSpacing.md }) {
        Text('重命名会话')
          .width('100%')
          .fontSize(QhType.titleLargeSize)
          .fontWeight(QhWeights.semibold)
          .fontColor(qhColors(this.dark).ink)
        QhTextField({
          value: this.renameTitle,
          label: '会话名称',
          dark: this.dark,
          labelInside: true,
          filled: true,
          multiline: false,
          maxLength: 40,
          onValueChange: (value: string) => { this.renameTitle = value; }
        })
        Row({ space: QhSpacing.xs }) {
          Blank()
          QhTextButton({
            label: '取消',
            dark: this.dark,
            onTap: () => { this.closeDialog(); }
          })
          QhTextButton({
            label: '保存',
            dark: this.dark,
            isEnabled: this.renameTitle.trim().length > 0,
            onTap: () => { this.confirmRename(); }
          })
        }
        .width('100%')
      }
      .width('100%')
      .padding(QhSpacing.lg)
      .backgroundColor(qhColors(this.dark).surface)
      .borderRadius(QhRadius.xl)
    } else if (this.dialog === DIALOG_DELETE) {
      Column({ space: QhSpacing.md }) {
        Text('删除会话？')
          .width('100%')
          .fontSize(QhType.titleLargeSize)
          .fontWeight(QhWeights.semibold)
          .fontColor(qhColors(this.dark).ink)
        Text('删除后从历史中移除，当前会话会切换到新会话。')
          .width('100%')
          .fontSize(QhType.bodyLargeSize)
          .lineHeight(QhType.bodyLargeLine)
          .fontColor(qhColors(this.dark).mutedStrong)
        Row({ space: QhSpacing.xs }) {
          Blank()
          QhTextButton({
            label: '取消',
            dark: this.dark,
            onTap: () => { this.closeDialog(); }
          })
          QhTextButton({
            label: '删除',
            tone: 'danger',
            dark: this.dark,
            onTap: () => { this.confirmDelete(); }
          })
        }
        .width('100%')
      }
      .width('100%')
      .padding(QhSpacing.xl)
      .backgroundColor(qhColors(this.dark).surface)
      .borderRadius(QhRadius.xl)
    }
  }

  build() {
    QhAssistantPage({ dark: this.dark }) {
      Column() {
      this.header()
      if (this.loading && this.conversations.length === 0) {
        Column({ space: QhSpacing.sm }) {
          QhSpinner({ dark: this.dark })
          Text('正在加载会话')
            .fontSize(QhType.bodyMediumSize)
            .fontColor(qhColors(this.dark).muted)
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else if (this.error.length > 0 && this.conversations.length === 0) {
        Column({ space: QhSpacing.sm }) {
          Text(this.error)
            .fontSize(QhType.bodyMediumSize)
            .fontColor(qhColors(this.dark).highRed)
          QhTextButton({
            label: '重试',
            dark: this.dark,
            onTap: () => { this.onRetry(); }
          })
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else if (this.conversations.length === 0) {
        Column() {
          Text('暂无会话')
            .fontSize(QhType.bodyMediumSize)
            .fontColor(qhColors(this.dark).muted)
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else {
        List({ space: QhSpacing.xs }) {
          ForEach(this.conversations, (conversation: AgentConversationView) => {
            ListItem() {
              this.conversationRow(conversation)
            }
          }, (conversation: AgentConversationView) => `${conversation.id}:${conversation.title}:${conversation.current}`)
        }
        .width('100%')
        .layoutWeight(1)
        .padding({ left: QhSpacing.md, right: QhSpacing.md, top: QhSpacing.sm,
          bottom: QhSpacing.sm + this.bottomInset })
        .scrollBar(BarState.Off)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(qhColors(this.dark).canvas)
    }
  }
}

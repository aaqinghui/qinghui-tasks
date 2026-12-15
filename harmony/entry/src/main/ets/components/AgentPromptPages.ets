import { AgentPrompt } from '../agent/AgentPromptModels';
import { QhRadius, QhSpacing, QhType, QhWeights, qhColors } from '../theme/QinghuiTheme';
import { QhAssistantPage } from './QhAssistantPage';
import { QhDialogWindow, QhDialogWindowBody } from './QhDialogWindow';
import { QhDialogResult } from './QhDialogLifecycle';
import { QhMenu, QhMenuItem } from './QhMenu';
import { QhTopBar } from './QhNavigation';
import { QhButton, QhTextField, QhTextButton } from './QhPrimitives';

const DIALOG_EDITOR: string = 'editor';
const DIALOG_DELETE: string = 'delete';

/** Prompt library management page plus the centered create/edit form. */
@ComponentV2
export struct AgentPromptManagerPage {
  @Param dark: boolean = false;
  @Param topInset: number = 0;
  @Param bottomInset: number = 0;
  @Param prompts: AgentPrompt[] = [];
  @Event onBack: () => void = () => {};
  @Event onCreate: (label: string, content: string) => string =
    (_label: string, _content: string) => '';
  @Event onUpdate: (id: string, label: string, content: string) => string =
    (_id: string, _label: string, _content: string) => '';
  @Event onDelete: (id: string) => void = (_id: string) => {};
  @Local dialog: string = '';
  @Local editorId: string = '';
  @Local editorLabel: string = '';
  @Local editorContent: string = '';
  @Local editorError: string = '';
  @Local deleteId: string = '';
  private dialogWindow: QhDialogWindow = new QhDialogWindow();

  aboutToDisappear(): void {
    this.dialogWindow.close(this.getUIContext());
  }

  private openEditor(prompt: AgentPrompt | undefined): void {
    if (this.dialogWindow.isActive()) { return; }
    this.editorId = prompt === undefined ? '' : prompt.id;
    this.editorLabel = prompt === undefined ? '' : prompt.label;
    this.editorContent = prompt === undefined ? '' : prompt.content;
    this.editorError = '';
    this.dialog = DIALOG_EDITOR;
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
        this.editorId = '';
        this.deleteId = '';
        this.editorError = '';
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

  private saveEditor(): void {
    if (this.editorLabel.trim().length === 0) {
      this.editorError = '标签不能为空';
      return;
    }
    if (this.editorLabel.trim().length > 20) {
      this.editorError = '标签不能超过 20 个字符';
      return;
    }
    if (this.editorContent.trim().length === 0) {
      this.editorError = '内容不能为空';
      return;
    }
    if (this.editorContent.trim().length > 2000) {
      this.editorError = '内容不能超过 2000 个字符';
      return;
    }
    const message = this.editorId.length === 0
      ? this.onCreate(this.editorLabel.trim(), this.editorContent.trim())
      : this.onUpdate(this.editorId, this.editorLabel.trim(), this.editorContent.trim());
    if (message.length > 0) {
      this.editorError = message;
    } else {
      this.closeDialog();
    }
  }

  private confirmDelete(): void {
    const id = this.deleteId;
    this.closeDialog();
    if (id.length > 0) {
      this.onDelete(id);
    }
  }

  private rowItems(prompt: AgentPrompt): QhMenuItem[] {
    return [
      {
        id: 'edit',
        label: '编辑',
        icon: 'edit',
        action: () => { this.openEditor(prompt); }
      },
      {
        id: 'delete',
        label: '删除',
        icon: 'delete',
        action: () => { this.openDelete(prompt.id); }
      },
    ];
  }

  @Builder
  header() {
    Column() {
      QhTopBar({
        title: '自定义提示词',
        dark: this.dark,
        showBack: true,
        showBrand: false,
        showSearch: false,
        showMore: false,
        showAdd: true,
        boldTitle: true,
        showDivider: false,
        onBack: () => { this.onBack(); },
        onAdd: () => { this.openEditor(undefined); }
      })
    }
    .width('100%')
    .backgroundColor(qhColors(this.dark).surface)
  }

  @Builder
  promptRow(prompt: AgentPrompt) {
    Row() {
      Column({ space: 2 }) {
        Text(prompt.label)
          .width('100%')
          .fontSize(QhType.titleSmallSize)
          .lineHeight(QhType.titleSmallLine)
          .fontWeight(QhWeights.medium)
          .fontColor(qhColors(this.dark).ink)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(prompt.content)
          .width('100%')
          .fontSize(QhType.bodySmallSize)
          .fontColor(qhColors(this.dark).muted)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      QhMenu({
        triggerId: `agent-prompt-${prompt.id}`,
        triggerLabel: `提示词 ${prompt.label} 的操作`,
        dark: this.dark,
        items: this.rowItems(prompt)
      })
    }
    .width('100%')
    .constraintSize({ minHeight: 64 })
    .padding({ left: QhSpacing.md, top: QhSpacing.sm, bottom: QhSpacing.sm })
    .backgroundColor(qhColors(this.dark).surface)
    .borderRadius(QhRadius.md)
    .onClick(() => { this.openEditor(prompt); })
    .accessibilityGroup(true)
    .accessibilityRole(AccessibilityRoleType.BUTTON)
    .accessibilityText(`编辑提示词 ${prompt.label}`)
  }

  @Builder
  editorForm() {
    Column({ space: QhSpacing.md }) {
      Text(this.editorId.length === 0 ? '新建提示词' : '编辑提示词')
        .width('100%')
        .fontSize(QhType.titleLargeSize)
        .fontWeight(QhWeights.semibold)
        .fontColor(qhColors(this.dark).ink)
      Scroll() {
        Column({ space: QhSpacing.sm }) {
          QhTextField({
            value: this.editorLabel,
            label: '标签',
            placeholder: '请输入提示词标签',
            dark: this.dark,
            labelInside: true,
            filled: true,
            multiline: false,
            maxLength: 20,
            onValueChange: (value: string) => {
              this.editorLabel = value;
              this.editorError = '';
            }
          })
          QhTextField({
            value: this.editorContent,
            label: '内容',
            placeholder: '请输入提示词内容',
            dark: this.dark,
            labelInside: true,
            filled: true,
            multiline: true,
            autoGrow: true,
            maxLength: 2000,
            onValueChange: (value: string) => {
              this.editorContent = value;
              this.editorError = '';
            }
          })
          Text(`${this.editorContent.length}/2000`)
            .width('100%')
            .textAlign(TextAlign.End)
            .fontSize(QhType.labelMediumSize)
            .fontColor(qhColors(this.dark).muted)
          if (this.editorError.length > 0) {
            Text(this.editorError)
              .width('100%')
              .fontSize(QhType.bodySmallSize)
              .fontColor(qhColors(this.dark).highRed)
          }
        }
        .width('100%')
      }
      .width('100%')
      .constraintSize({ maxHeight: 460 })
      .align(Alignment.TopStart)
      .scrollBar(BarState.Off)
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
          onTap: () => { this.saveEditor(); }
        })
      }
      .width('100%')
    }
    .width('100%')
    .padding(QhSpacing.lg)
    .backgroundColor(qhColors(this.dark).surface)
    .borderRadius(QhRadius.xl)
  }

  @Builder
  deletePanel() {
    Column({ space: QhSpacing.md }) {
      Text('删除提示词？')
        .width('100%')
        .fontSize(QhType.titleLargeSize)
        .fontWeight(QhWeights.semibold)
        .fontColor(qhColors(this.dark).ink)
      Text('删除后不会再显示在助手空态。')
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

  @Builder
  dialogPanel() {
    QhDialogWindowBody({ themePage: 'assistant', content: () => { this.dialogContent(); } })
  }

  @Builder
  dialogContent() {
    if (this.dialog === DIALOG_EDITOR) {
      this.editorForm()
    } else if (this.dialog === DIALOG_DELETE) {
      this.deletePanel()
    }
  }

  build() {
    QhAssistantPage({ dark: this.dark }) {
      Column() {
      this.header()
      if (this.prompts.length === 0) {
        Column({ space: QhSpacing.sm }) {
          Text('暂无提示词')
            .fontSize(QhType.bodyMediumSize)
            .fontColor(qhColors(this.dark).muted)
          QhButton({
            label: '新建提示词',
            dark: this.dark,
            onTap: () => { this.openEditor(undefined); }
          })
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else {
        List({ space: QhSpacing.xs }) {
          ForEach(this.prompts, (prompt: AgentPrompt) => {
            ListItem() {
              this.promptRow(prompt)
            }
          }, (prompt: AgentPrompt) => `${prompt.id}:${prompt.updatedAt}`)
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

import { ChildNavigation } from './QhChildNavigation';
import { qhAppearance, qhRole, qhRoleColors } from '../theme/AppearanceTheme';
import { QhControl, QhRadius, QhSpacing, QhType, QhWeights, qhColors } from '../theme/QinghuiTheme';
import { GalleryDialog, GalleryFields } from '../data/GalleryData';
import { QhButton, QhIconButton, QhTextButton, QhTextField } from './QhPrimitives';

@ComponentV2
export struct QhDialog {
  @Consumer('qhChildNavigation') childNavigation: ChildNavigation = new ChildNavigation();
  private closeLayer: () => void = () => { this.onCancel(); };
  aboutToDisappear(): void { this.childNavigation.removeLayer(this.closeLayer); }
  aboutToAppear(): void { this.childNavigation.addLayer(this.closeLayer); }

  @Consumer('qhAppearancePage') appearancePage: string = '';
  @Param page: string = '';
  @Param dark: boolean = false;
  @Param title: string = GalleryDialog.title;
  @Param body: string = GalleryDialog.body;
  @Param confirmLabel: string = GalleryDialog.confirm;
  @Param cancelLabel: string = GalleryDialog.cancel;
  @Param notice: boolean = false;
  @Param confirmTone: string = 'danger';
  @Event onCancel: () => void = () => {};
  @Event onConfirm: () => void = () => {};

  private scope(): string {
    return this.page === '' ? this.appearancePage : this.page;
  }

  private stackActions(): boolean {
    return qhAppearance(this.scope()).layout('dialog') === 'stack';
  }

  @Builder
  dialogAction(confirm: boolean) {
    Column() {
      QhButton({ label: confirm ? this.confirmLabel : this.cancelLabel, dark: this.dark, page: this.scope(),
        tone: confirm ? this.confirmTone : 'secondary', stretch: true,
        onTap: () => { if (confirm) { this.onConfirm(); } else { this.onCancel(); } } })
    }
    .width(this.stackActions() ? '100%' : undefined)
    .layoutWeight(this.stackActions() ? 0 : 1)
  }

  build() {
    Column({ space: qhRole(this.scope(), 'dialog').gap + qhRole(this.scope(), 'dialog').gap }) {
      Column({ space: QhSpacing.xs }) {
        Text(this.title)
          .width('100%')
          .fontSize(QhType.headlineSize)
          .fontWeight(QhWeights.bold)
          .fontColor(qhRole(this.scope(), 'dialog').accent === '' ? qhColors(this.dark).ink
            : qhRoleColors(this.dark, this.scope(), 'dialog').primary)
        Text(this.body)
          .width('100%')
          .fontSize(QhType.bodyLargeSize)
          .fontColor(qhColors(this.dark).mutedStrong)
          .lineHeight(QhType.bodyLargeLine)
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      if (this.notice) {
        Row() {
          Blank()
          QhTextButton({ label: this.confirmLabel, dark: this.dark, onTap: this.onConfirm })
        }.width('100%')
      } else if (this.stackActions()) {
        Column({ space: qhRole(this.scope(), 'dialog').gap }) {
          this.dialogAction(true)
          this.dialogAction(false)
        }
        .width('100%')
      } else {
        Row({ space: qhRole(this.scope(), 'dialog').gap }) {
          this.dialogAction(false)
          this.dialogAction(true)
        }
        .width('100%')
      }
    }
    .width(this.notice ? '100%' : '86%')
    .constraintSize({ maxWidth: 340 })
    .padding(QhSpacing.xl)
    .backgroundColor(qhColors(this.dark).surface)
    .borderRadius(qhRole(this.scope(), 'dialog').radius)
    .shadow({ radius: 12, color: qhColors(this.dark).shadowStrong, offsetX: 0, offsetY: 6 })
  }
}

@ComponentV2
export struct QhBottomSheet {
  @Consumer('qhAppearancePage') appearancePage: string = '';
  @Param page: string = '';
  @Param dark: boolean = false;
  @Param title: string = '快速录入';
  @Event onClose: () => void = () => {};
  @Local draft: string = GalleryFields.title;

  build() {
    Column({ space: QhSpacing.lg }) {
      Row() {
        Row()
          .width(38)
          .height(4)
          .borderRadius(2)
          .backgroundColor(qhColors(this.dark).line)
        Blank()
        QhIconButton({
          icon: 'close',
          dark: this.dark,
          onTap: () => {
            this.onClose();
          }
        })
      }
      .width('100%')
      .justifyContent(FlexAlign.Center)
      .alignItems(VerticalAlign.Center)
      Column({ space: QhSpacing.xs }) {
        Text(this.title)
          .width('100%')
          .fontSize(QhType.headlineSize)
          .fontWeight(QhWeights.bold)
          .fontColor(qhColors(this.dark).ink)
        Text('标题、描述和快捷选项保持在键盘上方。')
          .width('100%')
          .fontSize(QhType.bodyMediumSize)
          .fontColor(qhColors(this.dark).muted)
      }
      .alignItems(HorizontalAlign.Start)
      QhTextField({
        value: this.draft,
        placeholder: GalleryFields.placeholder,
        dark: this.dark,
        onValueChange: (value: string) => {
          this.draft = value;
        }
      })
      Row({ space: QhSpacing.xs }) {
        QhButton({
          label: '取消',
          tone: 'secondary',
          dark: this.dark,
          onTap: () => {
            this.onClose();
          }
        })
        Blank()
        QhButton({
          label: '保存任务',
          tone: 'primary',
          dark: this.dark,
          onTap: () => {
            this.onClose();
          }
        })
      }
      .width('100%')
    }
    .width('100%')
    .padding({
      left: QhSpacing.lg,
      right: QhSpacing.lg,
      top: QhSpacing.sm,
      bottom: QhSpacing.xl
    })
    .backgroundColor(qhColors(this.dark).surface)
    .borderRadius({ topLeft: qhRole(this.appearancePage, 'sheet').radius,
      topRight: qhRole(this.appearancePage, 'sheet').radius })
  }
}

@ComponentV2
export struct QhSnackbar {
  @Consumer('qhAppearancePage') appearancePage: string = '';
  @Param page: string = '';
  @Param dark: boolean = false;
  @Param message: string = '';
  @Param detail: string = '';
  @Param action: string = '';
  @Event onAction: () => void = () => {};

  private scope(): string {
    return this.page === '' ? this.appearancePage : this.page;
  }

  build() {
    Row({ space: qhRole(this.scope(), 'feedback').gap }) {
      Column({ space: QhSpacing.xxs }) {
        Text(this.message)
          .fontSize(QhType.bodyMediumSize)
          .fontColor(qhColors(this.dark).surface)
          .maxLines(2)
        if (this.detail.length > 0) {
          Text(this.detail)
            .fontSize(QhType.labelMediumSize)
            .fontColor(qhColors(this.dark).surface)
            .maxLines(3)
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      if (this.action.length > 0) {
        Row() {
          Text(this.action)
            .fontSize(QhType.labelLargeSize)
            .fontWeight(QhWeights.semibold)
            .fontColor(qhRoleColors(this.dark, this.scope(), 'feedback').primarySoft)
        }
        .height(QhControl.minTouch)
        .padding({ left: QhSpacing.sm, right: QhSpacing.sm })
        .alignItems(VerticalAlign.Center)
        .onClick(() => {
          this.onAction();
        })
        .accessibilityText(this.action)
      }
    }
    .width('100%')
    .constraintSize({ minHeight: 52 })
    .padding({ left: QhSpacing.md, right: QhSpacing.xs, top: QhSpacing.xs, bottom: QhSpacing.xs })
    .backgroundColor(qhColors(this.dark).ink)
    .borderRadius(qhRole(this.scope(), 'feedback').radius)
    .shadow({ radius: 8, color: qhColors(this.dark).shadowMedium, offsetX: 0, offsetY: 3 })
  }
}

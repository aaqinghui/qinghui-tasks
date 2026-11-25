import { QhControl, QhRadius, QhSpacing, QhType, QhWeights, qhColors } from '../theme/QinghuiTheme';
import { GalleryDialog, GalleryFields } from '../data/GalleryData';
import { QhButton, QhIconButton, QhTextField } from './QhPrimitives';

@ComponentV2
export struct QhDialog {
  @Param dark: boolean = false;
  @Param title: string = GalleryDialog.title;
  @Param body: string = GalleryDialog.body;
  @Param confirmLabel: string = GalleryDialog.confirm;
  @Param cancelLabel: string = GalleryDialog.cancel;
  @Param confirmTone: string = 'danger';
  @Event onCancel: () => void = () => {};
  @Event onConfirm: () => void = () => {};

  build() {
    Column({ space: QhSpacing.lg }) {
      Column({ space: QhSpacing.xs }) {
        Text(this.title)
          .width('100%')
          .fontSize(QhType.headlineSize)
          .fontWeight(QhWeights.bold)
          .fontColor(qhColors(this.dark).ink)
        Text(this.body)
          .width('100%')
          .fontSize(QhType.bodyLargeSize)
          .fontColor(qhColors(this.dark).mutedStrong)
          .lineHeight(QhType.bodyLargeLine)
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      Row({ space: QhSpacing.xs }) {
        Row() {
          QhButton({
            label: this.cancelLabel,
            tone: 'secondary',
            dark: this.dark,
            stretch: true,
            onTap: () => {
              this.onCancel();
            }
          })
        }
        .layoutWeight(1)
        Row() {
          QhButton({
            label: this.confirmLabel,
            tone: this.confirmTone,
            dark: this.dark,
            stretch: true,
            onTap: () => {
              this.onConfirm();
            }
          })
        }
        .layoutWeight(1)
      }
      .width('100%')
    }
    .width('86%')
    .constraintSize({ maxWidth: 340 })
    .padding(QhSpacing.xl)
    .backgroundColor(qhColors(this.dark).surface)
    .borderRadius(QhRadius.xl)
    .shadow({ radius: 12, color: qhColors(this.dark).shadowStrong, offsetX: 0, offsetY: 6 })
  }
}

@ComponentV2
export struct QhBottomSheet {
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
    .borderRadius({ topLeft: QhRadius.xl, topRight: QhRadius.xl })
  }
}

@ComponentV2
export struct QhSnackbar {
  @Param dark: boolean = false;
  @Param message: string = '';
  @Param detail: string = '';
  @Param action: string = '';
  @Event onAction: () => void = () => {};

  build() {
    Row({ space: QhSpacing.sm }) {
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
            .fontColor(qhColors(this.dark).primarySoft)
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
    .borderRadius(QhRadius.lg)
    .shadow({ radius: 8, color: qhColors(this.dark).shadowMedium, offsetX: 0, offsetY: 3 })
  }
}

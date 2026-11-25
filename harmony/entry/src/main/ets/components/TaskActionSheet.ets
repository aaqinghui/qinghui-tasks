import {
  QhMotion,
  QhRadius,
  QhSpacing,
  QhType,
  QhWeights,
  qhColors
} from '../theme/QinghuiTheme';
import { QhIcon } from './QhIcon';
import { QhIconButton } from './QhPrimitives';

@ComponentV2
export struct TaskActionSheet {
  @Param dark: boolean = false;
  @Param canSort: boolean = false;
  @Event onSort: () => void = () => {};
  @Event onClose: () => void = () => {};
  @Event onSelectTasks: () => void = () => {};
  @Event onSearch: () => void = () => {};
  @Event onSettings: () => void = () => {};

  @Builder
  actionRow(icon: string, label: string, onTap: () => void) {
    Row({ space: QhSpacing.sm }) {
      QhIcon({ name: icon, color: qhColors(this.dark).mutedStrong, iconSize: 21 })
      Text(label)
        .layoutWeight(1)
        .fontSize(QhType.titleSmallSize)
        .fontWeight(QhWeights.medium)
        .fontColor(qhColors(this.dark).ink)
    }
    .width('100%')
    .height(52)
    .padding({ left: QhSpacing.md, right: QhSpacing.md })
    .borderRadius(QhRadius.md)
    .onClick(onTap)
    .accessibilityText(label)
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(qhColors(this.dark).scrim)
        .onClick(() => {
          this.onClose();
        })
      Column({ space: QhSpacing.xs }) {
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
        .height(48)
        .alignItems(VerticalAlign.Center)
        Text('更多')
          .width('100%')
          .fontSize(QhType.titleLargeSize)
          .fontWeight(QhWeights.semibold)
          .fontColor(qhColors(this.dark).ink)
          .margin({ bottom: QhSpacing.xs })
        this.actionRow('checklist', '多选', (): void => {
          this.onSelectTasks();
        })
        if (this.canSort) {
          this.actionRow('sort', '排序方式', (): void => {
            this.onSort();
          })
        }
        this.actionRow('search', '搜索任务', (): void => {
          this.onSearch();
        })
        this.actionRow('settings', '设置', (): void => {
          this.onSettings();
        })
        Row().height(QhSpacing.sm)
      }
      .width('100%')
      .padding({
        left: QhSpacing.lg,
        right: QhSpacing.lg,
        top: QhSpacing.xs,
        bottom: QhSpacing.sm
      })
      .backgroundColor(qhColors(this.dark).surface)
      .borderRadius({ topLeft: QhRadius.xl, topRight: QhRadius.xl })
    }
    .width('100%')
    .height('100%')
    .transition(
      TransitionEffect.OPACITY
        .combine(TransitionEffect.translate({ y: 24 }))
        .animation({ duration: QhMotion.sheetMs, curve: Curve.FastOutSlowIn })
    )
  }
}

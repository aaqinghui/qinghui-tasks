import { qhAppearance, qhRole, qhRoleColors } from '../theme/AppearanceTheme';
import {
  QhMotion,
  QhRadius,
  QhSpacing,
  QhType,
  QhWeights,
  qhColors
} from '../theme/QinghuiTheme';
import { Task } from '../data/TaskModels';
import { QhIcon } from './QhIcon';
import { QhIconButton } from './QhPrimitives';

@ComponentV2
export struct TaskQuickActionsSheet {
  @Param page: string = '';
  @Provider('qhAppearancePage') appearancePage: string = '';

  aboutToAppear(): void { this.appearancePage = this.page; }
  @Param task: Task = new Task('', '');
  @Param dark: boolean = false;
  @Event onClose: () => void = () => {};
  @Event onTogglePinned: () => void = () => {};
  @Event onEdit: () => void = () => {};
  @Event onSkipOccurrence: () => void = () => {};

  @Builder
  actionRow(icon: string, label: string, color: string, onTap: () => void) {
    Row({ space: QhSpacing.sm }) {
      QhIcon({
        name: icon,
        color: color,
        iconSize: 21
      })
      Text(label)
        .layoutWeight(1)
        .fontSize(QhType.bodyLargeSize)
        .lineHeight(QhType.bodyLargeLine)
        .fontWeight(QhWeights.medium)
        .fontColor(color)
        .maxLines(1)
    }
    .width('100%')
    .constraintSize({ minHeight: 50 })
    .padding({ left: 14, right: 14 })
    .borderRadius(qhRole(this.appearancePage, 'row').radius)
    .focusable(true)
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
      Column({ space: 2 }) {
        Row() {
          Row()
            .width(38)
            .height(4)
            .borderRadius(2)
            .backgroundColor(qhColors(this.dark).line)
          Blank()
          QhIconButton({
            icon: 'close',
            label: '关闭快捷操作',
            dark: this.dark,
            onTap: () => {
              this.onClose();
            }
          })
        }
        .width('100%')
        .height(44)
        .alignItems(VerticalAlign.Center)
        Column({ space: 2 }) {
          Text(this.task.title)
            .width('100%')
            .fontSize(QhType.titleMediumSize)
            .fontWeight(QhWeights.semibold)
            .fontColor(qhColors(this.dark).ink)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Text(this.task.repeatInstanceDate.length > 0 ? '重复任务 · 快捷操作' : '任务快捷操作')
            .width('100%')
            .fontSize(QhType.labelMediumSize)
            .fontColor(qhColors(this.dark).muted)
        }
        .width('100%')
        .padding({ left: 14, right: 14, top: 4, bottom: 8 })
        .alignItems(HorizontalAlign.Start)
        if (!this.task.completed) {
          this.actionRow(
            'pin',
            this.task.pinned ? '取消置顶' : '置顶任务',
            qhRoleColors(this.dark, this.appearancePage, 'row').primary,
            () => {
              this.onTogglePinned();
            }
          )
        }
        this.actionRow(
          'edit',
          '编辑任务',
          qhColors(this.dark).ink,
          () => {
            this.onEdit();
          }
        )
        if (this.task.repeatInstanceDate.length > 0) {
          this.actionRow(
            'skip_next',
            '跳过本次',
            qhColors(this.dark).mutedStrong,
            () => {
              this.onSkipOccurrence();
            }
          )
        }
        Row().height(QhSpacing.sm)
      }
      .width('100%')
      .padding({
        left: 12,
        right: 12,
        top: 6,
        bottom: 8
      })
      .backgroundColor(qhColors(this.dark).surface)
      .borderRadius({ topLeft: qhRole(this.appearancePage, 'sheet').radius,
      topRight: qhRole(this.appearancePage, 'sheet').radius })
    }
    .width('100%')
    .height('100%')
    .transition(
      TransitionEffect.OPACITY
        .combine(TransitionEffect.translate({ y: 28 }))
        .animation({ duration: QhMotion.sheetMs, curve: Curve.FastOutSlowIn })
    )
  }
}

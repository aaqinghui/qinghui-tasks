import { qhAppearance, qhRole, qhRoleColors } from '../theme/AppearanceTheme';
import { QhBorder, QhControl, QhMotion, QhRadius, QhSpacing, QhType, QhWeights,
  qhColors, qhSecondaryContent } from '../theme/QinghuiTheme';
import { GalleryEmpty, GallerySection, GalleryTask, GalleryTaskState } from '../data/GalleryData';
import { QhIcon } from './QhIcon';
import { QhTaskCheckbox } from './QhPrimitives';

@ComponentV2
export struct QhSearchResultCard {
  @Consumer('qhAppearancePage') appearancePage: string = '';
  @Param title: string = '';
  @Param subtitle: string = '';
  @Param completed: boolean = false;
  @Param dark: boolean = false;
  @Param largeFont: boolean = false;
  @Event onOpen: () => void = () => {};
  @Local focused: boolean = false;
  @Local pressed: boolean = false;

  build() {
    Button({ type: ButtonType.Normal, stateEffect: false }) {
      Column({ space: QhSpacing.xxs }) {
        Text(this.title)
          .fontSize(QhType.bodyLargeSize)
          .fontWeight(QhWeights.medium)
          .fontColor(qhColors(this.dark).ink)
          .decoration({ type: this.completed ? TextDecorationType.LineThrough : TextDecorationType.None })
          .maxLines(this.largeFont ? 4 : 2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        if (this.subtitle.length > 0) {
          Text(this.subtitle)
            .fontSize(QhType.bodySmallSize)
            .fontColor(qhSecondaryContent(qhColors(this.dark), this.dark))
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .constraintSize({ minHeight: QhControl.taskRowMinHeight })
    .padding({ left: QhSpacing.sm, right: QhSpacing.sm, top: qhRole(this.appearancePage, 'row').gap, bottom: qhRole(this.appearancePage, 'row').gap })
    .backgroundColor(qhColors(this.dark).surface)
    .border({ width: this.focused ? QhBorder.focus : 0, color: qhRoleColors(this.dark, this.appearancePage, 'row').primary })
    .borderRadius(qhRole(this.appearancePage, 'row').radius)
    .scale({ x: this.pressed ? QhMotion.pressedScale : 1, y: this.pressed ? QhMotion.pressedScale : 1 })
    .animation({ duration: QhMotion.pressMs })
    .onTouch((event: TouchEvent) => {
      if (event.type === TouchType.Down || event.type === TouchType.Up || event.type === TouchType.Cancel) {
        this.pressed = event.type === TouchType.Down;
      }
    })
    .onClick(() => { this.onOpen(); })
    .focusable(true)
    .onFocus(() => { this.focused = true; })
    .onBlur(() => { this.focused = false; })
    .accessibilityGroup(true)
    .accessibilityRole(AccessibilityRoleType.BUTTON)
    .accessibilityText(this.subtitle.length > 0 ? `${this.title}，${this.subtitle}` : this.title)
    .accessibilityDescription(this.completed ? '已完成' : '')
  }
}

@ComponentV2
export struct QhGalleryTaskRow {
  @Param task: GalleryTask = new GalleryTask('', '', GalleryTaskState.Normal, '', '', '', '', '', '');
  @Param dark: boolean = false;
  @Param selected: boolean = false;
  @Param showDivider: boolean = true;
  @Event onToggle: () => void = () => {};
  @Event onTap: () => void = () => {};
  @Local pressed: boolean = false;

  private rowBackground(): string {
    if (this.pressed) {
      return qhColors(this.dark).primarySoft;
    }
    if (this.selected || this.task.state === GalleryTaskState.Selected) {
      return qhColors(this.dark).primarySoft;
    }
    return qhColors(this.dark).transparent;
  }

  private titleColor(): string {
    if (this.task.state === GalleryTaskState.Completed) {
      return qhColors(this.dark).muted;
    }
    if (this.task.state === GalleryTaskState.Overdue) {
      return qhColors(this.dark).ink;
    }
    return qhColors(this.dark).ink;
  }

  private categoryColor(): string {
    return this.task.categoryTone === 'green'
      ? qhColors(this.dark).green
      : qhColors(this.dark).highRed;
  }

  private categoryBackground(): string {
    return this.task.categoryTone === 'green'
      ? qhColors(this.dark).greenSoft
      : qhColors(this.dark).redSoft;
  }

  build() {
    Column() {
      Row({ space: QhSpacing.xs }) {
        QhTaskCheckbox({
          checked: this.task.state === GalleryTaskState.Completed,
          dark: this.dark,
          onCheckedChange: (checked: boolean) => {
            if (checked || this.task.state === GalleryTaskState.Completed) {
              this.onToggle();
            }
          }
        })
        Column({ space: 2 }) {
          Text(this.task.title)
            .width('100%')
            .fontSize(QhType.bodyLargeSize)
            .fontWeight(QhWeights.medium)
            .fontColor(this.titleColor())
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .decoration({
              type: this.task.state === GalleryTaskState.Completed
                ? TextDecorationType.LineThrough : TextDecorationType.None,
              color: qhColors(this.dark).muted
            })
          Text(this.task.note)
            .width('100%')
            .fontSize(QhType.bodySmallSize)
            .fontColor(qhColors(this.dark).muted)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          if (this.task.schedule.length > 0 || this.task.tag.length > 0 || this.task.priority.length > 0) {
            Row({ space: 7 }) {
              if (this.task.schedule.length > 0) {
                Text(this.task.schedule)
                  .fontSize(QhType.labelMediumSize)
                  .fontColor(this.task.state === GalleryTaskState.Overdue
                    ? qhColors(this.dark).highRed
                    : qhColors(this.dark).muted)
                  .maxLines(1)
              }
              if (this.task.priority.length > 0) {
                Text(`◆ ${this.task.priority}`)
                  .fontSize(QhType.labelMediumSize)
                  .fontColor(this.task.state === GalleryTaskState.Overdue
                    ? qhColors(this.dark).highRed
                    : qhColors(this.dark).amber)
                  .maxLines(1)
              }
              if (this.task.tag.length > 0) {
                Text(this.task.tag)
                  .fontSize(QhType.labelMediumSize)
                  .fontColor(qhColors(this.dark).primary)
                  .maxLines(1)
              }
            }
            .width('100%')
          }
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        Row({ space: 3 }) {
          Text(this.task.categoryIcon)
            .fontSize(10)
          Text(this.task.categoryName)
            .fontSize(10)
            .fontWeight(QhWeights.medium)
            .fontColor(this.categoryColor())
            .maxLines(1)
        }
        .constraintSize({ maxWidth: 94 })
        .padding({ left: 6, right: 6, top: 3, bottom: 3 })
        .backgroundColor(this.categoryBackground())
        .borderRadius(8)
        .margin({ top: 6 })
      }
      .width('100%')
      .constraintSize({ minHeight: QhControl.taskRowMinHeight })
      .padding(QhSpacing.sm)
      .alignItems(VerticalAlign.Top)
      .backgroundColor(this.rowBackground())
      .onTouch((event: TouchEvent) => {
        if (event.type === TouchType.Down) {
          this.pressed = true;
        } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
          this.pressed = false;
        }
      })
      .animation({ duration: QhMotion.pressMs })
      .onClick(() => {
        this.onTap();
      })
      .accessibilityText(`${this.task.title}，${this.task.note}`)
      if (this.showDivider) {
        Row()
          .width('100%')
          .height(0.7)
          .backgroundColor(qhColors(this.dark).line)
          .opacity(0.58)
          .margin({ left: 52, right: QhSpacing.sm })
      }
    }
    .width('100%')
  }
}

@ComponentV2
export struct QhSectionHeader {
  @Consumer('qhAppearancePage') appearancePage: string = '';
  @Param title: string = GallerySection.title;
  @Param count: number = GallerySection.count;
  @Param accentTone: string = 'green';
  @Param expanded: boolean = true;
  @Param collapsible: boolean = true;
  @Param inlineDisclosure: boolean = false;
  @Param actionLabel: string = '';
  @Param dark: boolean = false;
  @Event onToggle: () => void = () => {};
  @Event onAction: () => void = () => {};
  @Local pressed: boolean = false;

  build() {
    Row({ space: qhRole(this.appearancePage, 'heading').gap }) {
      Row()
        .width(7)
        .height(7)
        .borderRadius(4)
        .backgroundColor(this.accentTone === 'red'
          ? qhColors(this.dark).highRed
          : (this.accentTone === 'blue'
            ? qhRoleColors(this.dark, this.appearancePage, 'heading').primary
            : qhColors(this.dark).green))
      Text(this.title)
        .fontSize(QhType.titleMediumSize)
        .lineHeight(QhType.titleMediumLine)
        .fontWeight(QhWeights.semibold)
        .fontColor(qhColors(this.dark).ink)
      if (this.count >= 0) {
        Text(`${this.count}`)
          .fontSize(QhType.labelLargeSize)
          .fontColor(qhColors(this.dark).mutedStrong)
      }
      if (!this.inlineDisclosure || this.actionLabel.length > 0) { Blank() }
      if (this.actionLabel.length > 0) {
        Text(this.actionLabel)
          .height(QhControl.minTouch)
          .padding({ left: QhSpacing.xs, right: QhSpacing.xs })
          .fontSize(QhType.labelLargeSize)
          .fontWeight(QhWeights.semibold)
          .fontColor(qhRoleColors(this.dark, this.appearancePage, 'heading').primary)
          .textAlign(TextAlign.Center)
          .onClick(() => {
            this.onAction();
          })
          .accessibilityText(this.actionLabel)
      }
      if (this.collapsible) {
        Text(this.expanded ? '收起' : '展开')
          .fontSize(QhType.labelMediumSize)
          .fontColor(qhColors(this.dark).muted)
        QhIcon({ name: 'chevron_down', color: qhColors(this.dark).muted, iconSize: 18 })
          .rotate({ angle: this.expanded ? 180 : 0 })
      }
    }
    .width('100%')
    .padding({
      left: QhSpacing.md,
      right: 10,
      top: qhRole(this.appearancePage, 'heading').gap,
      bottom: qhRole(this.appearancePage, 'heading').gap
    })
    .borderRadius(qhRole(this.appearancePage, 'heading').radius)
    .backgroundColor(this.pressed ? qhColors(this.dark).canvas : qhColors(this.dark).surface)
    .animation({ duration: QhMotion.quickMs })
    .onTouch((event: TouchEvent) => {
      if (event.type === TouchType.Down) {
        this.pressed = true;
      } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
        this.pressed = false;
      }
    })
    .onClick(() => {
      this.onToggle();
    })
    .constraintSize({ minHeight: this.collapsible ? QhControl.minTouch : 0 })
    .accessibilityText(this.count >= 0 ? `${this.title}，${this.count} 项` : this.title)
  }
}

@ComponentV2
export struct QhEmptyState {
  @Consumer('qhAppearancePage') appearancePage: string = '';
  @Param dark: boolean = false;
  @Param title: string = GalleryEmpty.title;
  @Param body: string = GalleryEmpty.body;
  @Param emptyHeight: number = 190;
  @Param iconKind: string = 'inbox';
  @Param icon: string = '';
  @Param tone: string = 'primary';

  private resolvedIcon(): string {
    return this.icon.length > 0 ? this.icon : this.iconKind;
  }

  build() {
    Column({ space: qhRole(this.appearancePage, 'empty').gap }) {
      Stack({ alignContent: Alignment.Center }) {
        Row()
          .width(72)
          .height(72)
          .borderRadius(qhRole(this.appearancePage, 'empty').radius)
          .backgroundColor(this.tone === 'danger'
            ? qhColors(this.dark).redSoft
            : qhRoleColors(this.dark, this.appearancePage, 'empty').primarySoft)
        QhIcon({
          name: this.resolvedIcon(),
          color: this.tone === 'danger'
            ? qhColors(this.dark).highRed
            : qhRoleColors(this.dark, this.appearancePage, 'empty').primary,
          iconSize: QhControl.iconXl
        })
      }
      .width(72)
      .height(72)
      Text(this.title)
        .fontSize(QhType.titleMediumSize)
        .fontWeight(QhWeights.semibold)
        .fontColor(qhColors(this.dark).ink)
      Text(this.body)
        .fontSize(QhType.bodyMediumSize)
        .fontColor(qhColors(this.dark).muted)
        .textAlign(TextAlign.Center)
    }
    .width('100%')
    .height(this.emptyHeight)
    .padding({ left: QhSpacing.xxl, right: QhSpacing.xxl })
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
  }
}

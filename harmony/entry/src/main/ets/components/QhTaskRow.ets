import {
  QhControl,
  QhMotion,
  QhRadius,
  QhSpacing,
  QhType,
  QhWeights,
  qhColors,
  qhWithAlpha
} from '../theme/QinghuiTheme';
import { Task, TaskCategory, TaskPriority, TaskTag } from '../data/TaskModels';
import { QhTaskCheckbox } from './QhPrimitives';

@ComponentV2
export struct QhTaskRow {
  @Param task: Task = new Task('', '');
  @Param categories: TaskCategory[] = [];
  @Param tags: TaskTag[] = [];
  @Param today: string = '';
  @Param dark: boolean = false;
  @Param showDivider: boolean = true;
  @Param repeatActionLabel: string = '';
  @Event onToggle: () => void = () => {};
  @Event onTap: () => void = () => {};
  @Event onRepeatAction: () => void = () => {};
  @Local pressed: boolean = false;

  private categoryColor(): string {
    for (let index = 0; index < this.categories.length; index += 1) {
      if (this.categories[index].id === this.task.categoryId) {
        return this.categories[index].color;
      }
    }
    return qhColors(this.dark).primary;
  }

  private categoryIcon(): string {
    for (let index = 0; index < this.categories.length; index += 1) {
      if (this.categories[index].id === this.task.categoryId) {
        return this.categories[index].icon;
      }
    }
    return '☘️';
  }

  private categoryName(): string {
    for (let index = 0; index < this.categories.length; index += 1) {
      if (this.categories[index].id === this.task.categoryId) {
        return this.categories[index].name;
      }
    }
    return '生活';
  }

  private categoryBackground(): string {
    for (let index = 0; index < this.categories.length; index += 1) {
      if (this.categories[index].id === this.task.categoryId) {
        return qhWithAlpha(this.categories[index].color, '18');
      }
    }
    return qhColors(this.dark).primarySoft;
  }

  private firstTagName(): string {
    for (let index = 0; index < this.task.tagIds.length; index += 1) {
      const tagId = this.task.tagIds[index];
      for (let tagIndex = 0; tagIndex < this.tags.length; tagIndex += 1) {
        if (this.tags[tagIndex].id === tagId) {
          return `#${this.tags[tagIndex].name}`;
        }
      }
    }
    return '';
  }

  private scheduleLabel(): string {
    if (this.task.scheduleDate.length === 0) {
      return '';
    }
    const dateLabel = this.task.scheduleDate === this.today ? '今天' : this.task.scheduleDate;
    if (this.task.scheduleTime.length === 0) {
      return dateLabel;
    }
    return `${dateLabel} ${this.task.scheduleTime}`;
  }

  private isOverdue(): boolean {
    return !this.task.completed &&
      this.task.scheduleDate.length > 0 &&
      this.task.scheduleDate < this.today;
  }

  build() {
    Column() {
      Row({ space: QhSpacing.xs }) {
        QhTaskCheckbox({
          checked: this.task.completed,
          dark: this.dark,
          onCheckedChange: (checked: boolean) => {
            this.onToggle();
          }
        })
        Column({ space: 2 }) {
          Text(this.task.title)
            .width('100%')
            .fontSize(QhType.bodyLargeSize)
            .fontWeight(QhWeights.medium)
            .fontColor(this.task.completed ? qhColors(this.dark).muted : qhColors(this.dark).ink)
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .decoration({
              type: this.task.completed ? TextDecorationType.LineThrough : TextDecorationType.None,
              color: qhColors(this.dark).muted
            })
          if (this.task.note.length > 0) {
            Text(this.task.note)
              .width('100%')
              .fontSize(QhType.bodySmallSize)
              .fontColor(qhColors(this.dark).muted)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          Row({ space: 7 }) {
            if (this.scheduleLabel().length > 0) {
              Text(this.scheduleLabel())
                .fontSize(QhType.labelMediumSize)
                .fontColor(this.isOverdue() ? qhColors(this.dark).highRed : qhColors(this.dark).muted)
                .maxLines(1)
            }
            if (this.task.priority !== TaskPriority.none) {
              Text(`◆ ${TaskPriority.label(this.task.priority)}`)
                .fontSize(QhType.labelMediumSize)
                .fontColor(this.isOverdue() ? qhColors(this.dark).highRed : qhColors(this.dark).amber)
                .maxLines(1)
            }
            if (this.firstTagName().length > 0) {
              Text(this.firstTagName())
                .fontSize(QhType.labelMediumSize)
                .fontColor(qhColors(this.dark).primary)
                .maxLines(1)
            }
            if (this.task.repeatInstanceDate.length > 0 || this.task.repeatJson.length > 0) {
              Text('重复')
                .fontSize(QhType.labelMediumSize)
                .fontColor(qhColors(this.dark).mutedStrong)
                .maxLines(1)
            }
            if (this.repeatActionLabel.length > 0) {
              Blank()
              Text(this.repeatActionLabel)
                .height(36)
                .padding({ left: QhSpacing.xxs, right: QhSpacing.xxs })
                .fontSize(QhType.labelMediumSize)
                .fontWeight(QhWeights.semibold)
                .fontColor(qhColors(this.dark).primary)
                .textAlign(TextAlign.Center)
                .onClick(() => {
                  this.onRepeatAction();
                })
                .accessibilityText(this.repeatActionLabel)
            }
          }
          .width('100%')
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        Row({ space: 3 }) {
          Text(this.categoryIcon())
            .fontSize(10)
          Text(this.categoryName())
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
      .backgroundColor(this.pressed ? qhColors(this.dark).primarySoft : qhColors(this.dark).transparent)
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
      .accessibilityText(`${this.task.title}，${this.scheduleLabel()}`)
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
    .borderRadius(QhRadius.md)
  }
}

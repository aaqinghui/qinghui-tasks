import {
  QhBorder,
  QhMotion,
  QhRadius,
  QhSpacing,
  QhType,
  QhWeights,
  qhColors
} from '../theme/QinghuiTheme';
import {
  buildMatrixBoard,
  MatrixBoardData,
  MatrixGroupData,
  taskDateSummary
} from '../data/CalendarMatrixLogic';
import { Task, TaskCategory, TaskPriority } from '../data/TaskModels';
import { repeatRuleLabel } from '../data/RepeatProjection';
import { QhChip, QhFloatingActionButton } from './QhPrimitives';

@ComponentV2
struct MatrixQuadrantView {
  @Param group: MatrixGroupData = new MatrixGroupData('', '', '', []);
  @Param today: string = '';
  @Param dark: boolean = false;
  @Param accentColor: string = '';
  @Param panelColor: string = '';
  @Event onEditTask: (task: Task) => void = (task: Task) => {};
  @Local pressedTaskId: string = '';

  private metadata(task: Task): string {
    const parts: string[] = [];
    if (task.scheduleDate.length > 0) {
      parts.push(taskDateSummary(task, this.today));
    }
    if (task.priority !== TaskPriority.none) {
      parts.push(`${TaskPriority.label(task.priority)}优先级`);
    }
    if (task.repeatJson.length > 0) {
      parts.push(repeatRuleLabel(task.repeatJson));
    }
    return parts.join(' · ');
  }

  @Builder
  taskCard(task: Task) {
    Row() {
      Row()
        .width(3)
        .height(30)
        .borderRadius(2)
        .backgroundColor(this.accentColor)
        .margin({ left: QhSpacing.xs })
      Column({ space: 3 }) {
        Text(task.title)
          .width('100%')
          .fontSize(QhType.bodyMediumSize)
          .fontWeight(QhWeights.semibold)
          .fontColor(qhColors(this.dark).ink)
          .textAlign(TextAlign.Start)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        if (this.metadata(task).length > 0) {
          Text(this.metadata(task))
            .width('100%')
            .fontSize(QhType.labelMediumSize)
            .fontColor(qhColors(this.dark).mutedStrong)
            .textAlign(TextAlign.Start)
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
      }
      .layoutWeight(1)
      .padding({ left: QhSpacing.xs, right: 10, top: 10, bottom: 10 })
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .constraintSize({ minHeight: 64 })
    .backgroundColor(this.pressedTaskId === task.id
      ? qhColors(this.dark).primarySoft
      : qhColors(this.dark).surface)
    .border({ width: QhBorder.hairline, color: this.accentColor })
    .borderRadius(QhRadius.md)
    .shadow({
      radius: 3,
      color: qhColors(this.dark).shadowSoft,
      offsetX: 0,
      offsetY: 1
    })
    .animation({ duration: QhMotion.pressMs })
    .onTouch((event: TouchEvent) => {
      if (event.type === TouchType.Down) {
        this.pressedTaskId = task.id;
      } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
        this.pressedTaskId = '';
      }
    })
    .onClick(() => {
      this.onEditTask(task);
    })
    .accessibilityText(`${task.title}，${this.metadata(task)}，打开任务编辑器`)
  }

  build() {
    Column() {
      Row({ space: QhSpacing.xxs }) {
        Column({ space: 1 }) {
          Text(this.group.title)
            .fontSize(QhType.titleSmallSize)
            .fontWeight(QhWeights.semibold)
            .fontColor(qhColors(this.dark).ink)
            .maxLines(2)
          Text(this.group.subtitle)
            .fontSize(QhType.labelMediumSize)
            .fontColor(this.accentColor)
            .maxLines(1)
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        Text(`${this.group.tasks.length}`)
          .minFontSize(10)
          .maxFontSize(QhType.labelMediumSize)
          .fontColor(this.accentColor)
          .backgroundColor(qhColors(this.dark).surface)
          .borderRadius(10)
          .padding({ left: 6, right: 6, top: 2, bottom: 2 })
      }
      .width('100%')
      .padding({
        left: QhSpacing.sm,
        right: QhSpacing.xs,
        top: QhSpacing.sm,
        bottom: QhSpacing.xs
      })
      if (this.group.tasks.length === 0) {
        Column() {
          Text('暂无任务')
            .fontSize(QhType.labelMediumSize)
            .fontColor(qhColors(this.dark).mutedStrong)
        }
        .layoutWeight(1)
        .width('100%')
        .justifyContent(FlexAlign.Center)
      } else {
        Scroll() {
          Column({ space: QhSpacing.xs }) {
            ForEach(this.group.tasks, (task: Task) => {
              this.taskCard(task)
            }, (task: Task) => `${task.id}-${task.version}-${task.updatedAt}`)
            Row().height(72)
          }
          .width('100%')
          .padding({ left: QhSpacing.xs, right: QhSpacing.xs, bottom: QhSpacing.xs })
        }
        .layoutWeight(1)
        .width('100%')
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
      }
    }
    .layoutWeight(1)
    .height('100%')
    .backgroundColor(this.panelColor)
    .border({ width: QhBorder.hairline, color: this.accentColor })
    .borderRadius(QhRadius.lg)
    .clip(true)
    .accessibilityText(`${this.group.title}，${this.group.tasks.length} 项`)
  }
}

@ComponentV2
export struct MatrixView {
  @Param tasks: Task[] = [];
  @Param categories: TaskCategory[] = [];
  @Param today: string = '';
  @Param dark: boolean = false;
  @Param selectedCategoryId: string = 'all';
  @Event onSelectCategory: (categoryId: string) => void = (categoryId: string) => {};
  @Event onEditTask: (task: Task) => void = (task: Task) => {};
  @Event onAddTask: () => void = () => {};

  private board(): MatrixBoardData {
    return buildMatrixBoard(this.tasks, this.today, this.selectedCategoryId);
  }

  private accent(groupId: string): string {
    if (groupId === 'importantUrgent') {
      return qhColors(this.dark).highRed;
    }
    if (groupId === 'importantNotUrgent') {
      return qhColors(this.dark).primary;
    }
    if (groupId === 'notImportantUrgent') {
      return qhColors(this.dark).amber;
    }
    return qhColors(this.dark).green;
  }

  private backgroundFor(groupId: string): string {
    if (groupId === 'importantUrgent') {
      return qhColors(this.dark).redSoft;
    }
    if (groupId === 'importantNotUrgent') {
      return qhColors(this.dark).primarySoft;
    }
    if (groupId === 'notImportantUrgent') {
      return qhColors(this.dark).amberSoft;
    }
    return qhColors(this.dark).greenSoft;
  }

  @Builder
  filterStrip() {
    Scroll() {
      Row({ space: QhSpacing.xs }) {
        QhChip({
          label: '全部',
          selected: this.selectedCategoryId === 'all',
          dark: this.dark,
          onTap: () => {
            this.onSelectCategory('all');
          }
        })
        ForEach(this.categories, (category: TaskCategory) => {
          QhChip({
            label: `${category.icon} ${category.name}`,
            selected: this.selectedCategoryId === category.id,
            dark: this.dark,
            onTap: () => {
              this.onSelectCategory(category.id);
            }
          })
        }, (category: TaskCategory) => category.id)
      }
      .padding({ left: QhSpacing.sm, right: QhSpacing.sm })
    }
    .width('100%')
    .height(52)
    .scrollable(ScrollDirection.Horizontal)
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
  }

  @Builder
  quadrant(index: number) {
    MatrixQuadrantView({
      group: this.board().groups[index],
      today: this.today,
      dark: this.dark,
      accentColor: this.accent(this.board().groups[index].id),
      panelColor: this.backgroundFor(this.board().groups[index].id),
      onEditTask: (task: Task) => {
        this.onEditTask(task);
      }
    })
  }

  @Builder
  boardGrid() {
    Column({ space: QhSpacing.xs }) {
      Row({ space: QhSpacing.xs }) {
        this.quadrant(0)
        this.quadrant(1)
      }
      .layoutWeight(1)
      .width('100%')
      Row({ space: QhSpacing.xs }) {
        this.quadrant(2)
        this.quadrant(3)
      }
      .layoutWeight(1)
      .width('100%')
    }
    .layoutWeight(1)
    .width('100%')
    .padding({ left: QhSpacing.sm, right: QhSpacing.sm, bottom: QhSpacing.sm })
  }

  build() {
    Stack({ alignContent: Alignment.BottomEnd }) {
      Column() {
        this.filterStrip()
        this.boardGrid()
      }
      .width('100%')
      .height('100%')
      QhFloatingActionButton({
        dark: this.dark,
        onTap: () => {
          this.onAddTask();
        }
      })
        .margin({ right: QhSpacing.md, bottom: QhSpacing.md })
    }
    .width('100%')
    .height('100%')
  }
}

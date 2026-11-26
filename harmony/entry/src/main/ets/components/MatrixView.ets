import { appearanceMatrixSections } from '../theme/AppearanceLayouts';
import { qhAppearance, qhRole, qhRoleColors } from '../theme/AppearanceTheme';
import {
  QhBorder,
  QhMotion,
  QhRadius,
  QhSpacing,
  QhType,
  QhWeights,
  qhColors,
  qhSecondaryContent,
  qhWithAlpha
} from '../theme/QinghuiTheme';
import {
  buildMatrixBoard,
  MatrixBoardData,
  MatrixGroupData,
  filterMatrixTasksByCategories
} from '../data/CalendarMatrixLogic';
import { Task, TaskPriority } from '../data/TaskModels';
import { taskScheduleLabel } from '../data/TaskLogic';
import { QhFloatingActionButton } from './QhPrimitives';

@ComponentV2
struct MatrixQuadrantView {
  @Param stacked: boolean = false;
  @Param group: MatrixGroupData = new MatrixGroupData('', '', '', []);
  @Param today: string = '';
  @Param dark: boolean = false;
  @Param largeFont: boolean = false;
  @Param accentColor: string = '';
  @Param panelColor: string = '';
  @Event onEditTask: (task: Task) => void = (task: Task) => {};
  @Local pressedTaskId: string = '';
  private scroller: Scroller = new Scroller();

  private metadata(task: Task): string {
    const parts: string[] = [];
    if (task.scheduleDate.length > 0) {
      parts.push(taskScheduleLabel(task, this.today));
    }
    if (task.priority !== TaskPriority.none) {
      parts.push(`${TaskPriority.label(task.priority)}优先级`);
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
      Column({ space: QhSpacing.xxs }) {
        Text(task.title)
          .width('100%')
          .fontSize(QhType.bodyMediumSize)
          .lineHeight(QhType.bodyMediumLine)
          .fontWeight(QhWeights.semibold)
          .fontColor(qhColors(this.dark).ink)
          .textAlign(TextAlign.Start)
          .maxLines(this.largeFont ? 6 : 2)
          .textOverflow({ overflow: TextOverflow.Clip })
        if (this.metadata(task).length > 0) {
          Text(this.metadata(task))
            .width('100%')
            .fontSize(QhType.labelMediumSize)
            .lineHeight(QhType.labelMediumLine)
            .fontColor(qhSecondaryContent(qhColors(this.dark), this.dark))
            .textAlign(TextAlign.Start)
            .maxLines(this.largeFont ? 4 : 2)
            .textOverflow({ overflow: TextOverflow.Clip })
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
    .border({
      width: QhBorder.hairline,
      color: qhColors(this.dark).interactiveOutline
    })
    .borderRadius(qhRole('matrix', 'card').radius)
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
    .focusable(true)
    .accessibilityGroup(true)
    .accessibilityRole(AccessibilityRoleType.BUTTON)
    .accessibilityText(`${task.title}，${this.metadata(task)}，打开任务编辑器`)
  }

  @Builder
  tasksContent(reserveSpace: boolean) {
    Column({ space: qhRole('matrix', 'card').gap }) {
      if (this.group.tasks.length === 0) {
        Text('暂无任务')
          .fontSize(QhType.labelMediumSize)
          .fontColor(qhColors(this.dark).ink)
          .padding({ top: QhSpacing.xs, bottom: QhSpacing.sm })
      } else {
        ForEach(this.group.tasks, (task: Task) => {
          this.taskCard(task)
        }, (task: Task) => `${task.id}-${task.version}-${task.updatedAt}`)
        if (reserveSpace) { Blank().height(84) }
      }
    }
    .width('100%')
    .padding({ left: QhSpacing.xs, right: QhSpacing.xs, bottom: QhSpacing.xs })
  }

  build() {
    Column() {
      Row({ space: QhSpacing.xxs }) {
        Row()
          .width(3)
          .height(18)
          .borderRadius(2)
          .backgroundColor(this.accentColor)
        Column() {
          Text(this.group.title)
            .width('100%')
            .fontSize(QhType.titleSmallSize)
            .lineHeight(QhType.titleSmallLine)
            .fontWeight(QhWeights.semibold)
            .fontColor(qhColors(this.dark).ink)
            .textAlign(TextAlign.Start)
            .maxLines(this.largeFont ? 4 : 2)
            .textOverflow({ overflow: TextOverflow.Clip })
          Text(this.group.subtitle)
            .width('100%')
            .fontSize(QhType.labelMediumSize)
            .lineHeight(QhType.labelMediumLine)
            .fontColor(qhColors(this.dark).ink)
            .textAlign(TextAlign.Start)
            .maxLines(this.largeFont ? 3 : 2)
            .textOverflow({ overflow: TextOverflow.Clip })
            .margin({ top: 2 })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        Text(`${this.group.tasks.length}`)
          .minFontSize(10)
          .maxFontSize(QhType.labelMediumSize)
          .fontColor(qhColors(this.dark).ink)
          .backgroundColor(qhColors(this.dark).surface)
          .borderRadius(10)
          .padding({ left: 7, right: 7, top: 3, bottom: 3 })
      }
      .width('100%')
      .padding(QhSpacing.sm)
      .alignItems(VerticalAlign.Top)
      if (this.stacked) {
        this.tasksContent(false)
      } else {
        Scroll(this.scroller) { this.tasksContent(true) }
          .layoutWeight(1)
          .width('100%')
          .scrollBar(BarState.Off)
          .edgeEffect(EdgeEffect.Spring)
      }
    }
    .layoutWeight(this.stacked ? 0 : 1)
    .width(this.stacked ? '100%' : undefined)
    .height(this.stacked ? undefined : '100%')
    .backgroundColor(this.panelColor)
    .border({
      width: QhBorder.hairline,
      color: qhWithAlpha(this.accentColor, '2E')
    })
    .borderRadius(qhRole('matrix', 'quadrant').radius)
    .clip(true)
    .accessibilityText(`${this.group.title}，${this.group.tasks.length} 项`)
  }
}

@ComponentV2
export struct MatrixView {
  @Provider('qhAppearancePage') appearancePage: string = 'matrix';
  @Local viewportWidth: number = 390;

  private stacked(): boolean {
    return appearanceMatrixSections(qhAppearance('matrix').layout('matrix'), this.viewportWidth, this.largeFont);
  }
  @Param tasks: Task[] = [];
  @Param today: string = '';
  @Param dark: boolean = false;
  @Param largeFont: boolean = false;
  @Param selectedCategoryIds: string[] = [];
  @Event onEditTask: (task: Task) => void = (task: Task) => {};
  @Event onAddTask: () => void = () => {};

  @Computed
  get board(): MatrixBoardData {
    return buildMatrixBoard(filterMatrixTasksByCategories(this.tasks, this.selectedCategoryIds), this.today);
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
    const colors = qhRoleColors(this.dark, 'matrix', 'quadrant');
    if (groupId === 'importantUrgent') {
      return colors.redSoft;
    }
    if (groupId === 'importantNotUrgent') {
      return colors.primarySoft;
    }
    if (groupId === 'notImportantUrgent') {
      return colors.amberSoft;
    }
    return colors.greenSoft;
  }

  @Builder
  quadrant(index: number) {
    MatrixQuadrantView({
      group: this.board.groups[index],
      stacked: this.stacked(),
      today: this.today,
      dark: this.dark,
      largeFont: this.largeFont,
      accentColor: this.accent(this.board.groups[index].id),
      panelColor: this.backgroundFor(this.board.groups[index].id),
      onEditTask: (task: Task) => {
        this.onEditTask(task);
      }
    })
  }

  @Builder
  boardGrid() {
    Column({ space: qhRole('matrix', 'quadrant').gap }) {
      Row({ space: qhRole('matrix', 'quadrant').gap }) {
        this.quadrant(0)
        this.quadrant(1)
      }
      .layoutWeight(1)
      .width('100%')
      Row({ space: qhRole('matrix', 'quadrant').gap }) {
        this.quadrant(2)
        this.quadrant(3)
      }
      .layoutWeight(1)
      .width('100%')
    }
    .layoutWeight(1)
    .width('100%')
    .padding({
      left: QhSpacing.sm,
      right: QhSpacing.sm,
      top: QhSpacing.sm,
      bottom: QhSpacing.sm
    })
  }

  build() {
    Stack({ alignContent: Alignment.BottomEnd }) {
      Column() {
        if (this.stacked()) {
          Scroll() {
            Column({ space: qhRole('matrix', 'quadrant').gap }) {
              ForEach(this.board.groups, (group: MatrixGroupData, index: number) => {
                this.quadrant(index)
              }, (group: MatrixGroupData) => group.id)
              Blank().height(84)
            }
            .width('100%')
            .padding(QhSpacing.sm)
          }
          .layoutWeight(1)
          .width('100%')
        } else {
          this.boardGrid()
        }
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
    .onAreaChange((_old: Area, area: Area) => { this.viewportWidth = Number(area.width); })
  }
}

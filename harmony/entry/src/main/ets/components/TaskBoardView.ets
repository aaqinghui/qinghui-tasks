import { qhAppearance, qhRole, qhRoleColors } from '../theme/AppearanceTheme';
import { BoardColumn } from '../data/OrganizerModels';
import { BoardEdit, BoardGroup, boardColumnId, buildBoardGroups, visibleBoardColumns } from '../data/TaskBoardLogic';
import { isBatchSeries } from '../data/TaskBatchLogic';
import { taskScheduleLabel } from '../data/TaskLogic';
import { Task, TaskViewData } from '../data/TaskModels';
import { TaskRepository } from '../data/TaskRepository';
import { QhBorder, QhControl, QhRadius, QhSpacing, QhType, QhWeights, qhColors } from '../theme/QinghuiTheme';
import { ChoiceSheet } from './ChoiceSheet';
import { QhDialog } from './QhFeedback';
import { QhIcon } from './QhIcon';
import { QhTextButton } from './QhPrimitives';

const BOARD_VIEWPORT_ID: string = 'qh-list-board';
const BOARD_COLUMN_WIDTH: number = 264;
const BOARD_BATCH_SIZE: number = 40;

@ComponentV2
export struct TaskBoardView {
  @Provider('qhAppearancePage') appearancePage: string = 'work';
  @Param largeFont: boolean = false;

  private stacked(): boolean {
    return qhAppearance('work').layout('board') === 'sections' || this.largeFont;
  }

  private columnId(index: number): string { return `qh-board-column-${index}`; }
  @Param data: TaskViewData = new TaskViewData();
  @Param columns: BoardColumn[] = [];
  @Param revision: number = 0;
  @Param generation: number = 0;
  @Param today: string = '';
  @Param dark: boolean = false;
  @Param dismiss: number = 0;
  @Event onOpenTask: (task: Task) => void = (task: Task) => {};
  @Event onMoved: (edit: BoardEdit) => void = (edit: BoardEdit) => {};
  @Event onError: (message: string) => void = (message: string) => {};
  @Event onOverlayChange: (visible: boolean) => void = (visible: boolean) => {};
  @Local groups: BoardGroup[] = [];
  @Local focusedCardId: string = '';
  @Local picked: Task | undefined = undefined;
  @Local confirming: Task | undefined = undefined;
  @Local confirmingColumn: string = '';
  @Local dragged: Task | undefined = undefined;
  @Local dropIndex: number = -1;
  @Local limit: number = BOARD_BATCH_SIZE;
  @Local moving: boolean = false;
  private pointerX: number = 0;
  private pointerY: number = 0;
  private scrollTimer: number = -1;
  private scroller: Scroller = new Scroller();

  aboutToAppear(): void {
    this.rebuild();
  }

  aboutToDisappear(): void {
    this.closeOverlays();
    this.cancelDrag();
  }

  @Monitor('data', 'columns', 'revision')
  rebuild(): void {
    this.groups = buildBoardGroups(this.data.overdue.concat(this.data.current, this.data.completed), this.columns);
  }

  @Monitor('dismiss')
  closeOverlays(): void {
    if (this.picked === undefined && this.confirming === undefined) {
      return;
    }
    this.picked = undefined;
    this.confirming = undefined;
    this.onOverlayChange(false);
  }

  private chooseColumn(task: Task, column: string): void {
    this.closeOverlays();
    if (boardColumnId(task) === column) {
      return;
    }
    if (isBatchSeries(task)) {
      this.confirming = task;
      this.confirmingColumn = column;
      this.onOverlayChange(true);
    } else {
      this.move(task, column);
    }
  }

  private async move(task: Task, column: string): Promise<void> {
    if (this.moving) {
      return;
    }
    this.moving = true;
    try {
      const change = await TaskRepository.shared().moveBoardTask(task, column, this.generation);
      if (change !== undefined) {
        this.onMoved(change);
      }
    } catch (error) {
      this.onError('卡片移动失败，任务状态可能已改变，请重试。');
    } finally {
      this.moving = false;
    }
  }

  private startDrag(task: Task, event: GestureEvent): void {
    if (this.moving) {
      return;
    }
    this.dragged = task;
    this.drag(event);
    this.scrollTimer = setInterval(() => { this.scrollEdge(); }, 48);
  }

  private drag(event: GestureEvent): void {
    if (this.dragged === undefined) {
      return;
    }
    const finger = event.fingerList[0];
    if (finger !== undefined) {
      this.pointerX = finger.globalX;
      this.pointerY = finger.globalY;
    }
    this.updateDrop();
  }

  private updateDrop(): void {
    const ui = this.getUIContext();
    const area = ui.getComponentUtils().getRectangleById(BOARD_VIEWPORT_ID);
    const x = this.pointerX - ui.px2vp(area.windowOffset.x);
    const y = this.pointerY - ui.px2vp(area.windowOffset.y);
    if (x < 0 || x >= ui.px2vp(area.size.width) || y < 0 || y >= ui.px2vp(area.size.height)) {
      this.dropIndex = -1;
      return;
    }
    const index = this.groups.findIndex((_group: BoardGroup, position: number) => {
      const column = ui.getComponentUtils().getRectangleById(this.columnId(position));
      const start = this.stacked() ? ui.px2vp(column.windowOffset.y) : ui.px2vp(column.windowOffset.x);
      const size = this.stacked() ? ui.px2vp(column.size.height) : ui.px2vp(column.size.width);
      const coordinate = this.stacked() ? this.pointerY : this.pointerX;
      return coordinate >= start && coordinate < start + size;
    });
    this.dropIndex = index >= 0 && index < this.groups.length && !this.groups[index].sourceOnly ? index : -1;
  }

  private scrollEdge(): void {
    if (this.dragged === undefined) {
      return;
    }
    const ui = this.getUIContext();
    const area = ui.getComponentUtils().getRectangleById(BOARD_VIEWPORT_ID);
    const vertical = this.stacked();
    const position = vertical ? this.pointerY - ui.px2vp(area.windowOffset.y) :
      this.pointerX - ui.px2vp(area.windowOffset.x);
    const extent = ui.px2vp(vertical ? area.size.height : area.size.width);
    const delta = position >= 0 && position < 34 ? -12 : (position < extent && position > extent - 34 ? 12 : 0);
    if (delta !== 0) {
      const offset = this.scroller.offset();
      const next = Math.max(0, (vertical ? offset?.yOffset ?? 0 : offset?.xOffset ?? 0) + delta);
      this.scroller.scrollTo({ xOffset: vertical ? 0 : next, yOffset: vertical ? next : 0 });
      this.updateDrop();
    }
  }

  private finishDrag(event: GestureEvent): void {
    this.drag(event);
    const task = this.dragged;
    const column = this.groups[this.dropIndex]?.column.id;
    this.cancelDrag();
    if (task !== undefined && column !== undefined) {
      this.chooseColumn(task, column);
    }
  }

  private cancelDrag(): void {
    if (this.scrollTimer >= 0) {
      clearInterval(this.scrollTimer);
      this.scrollTimer = -1;
    }
    this.dragged = undefined;
    this.dropIndex = -1;
  }

  @Builder
  card(task: Task) {
    Column({ space: QhSpacing.xs }) {
      Column({ space: QhSpacing.xxs }) {
        Text(task.title)
          .width('100%').fontSize(QhType.bodyLargeSize).fontWeight(QhWeights.medium)
          .fontColor(qhColors(this.dark).ink)
          .maxLines(3).textOverflow({ overflow: TextOverflow.Ellipsis })
        if (task.repeatInstanceDate.length > 0) {
          Text(`仅本次 · ${task.repeatInstanceDate}`)
            .fontSize(QhType.labelMediumSize).fontColor(qhColors(this.dark).mutedStrong)
        } else if (task.repeatJson.length > 0) {
          Text('重复系列').fontSize(QhType.labelMediumSize).fontColor(qhColors(this.dark).mutedStrong)
        }
        if (task.scheduleDate.length > 0) {
          Text(taskScheduleLabel(task, this.today))
            .fontSize(QhType.labelMediumSize).fontColor(qhColors(this.dark).mutedStrong)
        }
        if (task.deadlineDate.length > 0) {
          Text(`截止 ${task.deadlineDate}`).fontSize(QhType.labelMediumSize)
            .fontColor(!task.completed && task.deadlineDate < this.today
              ? qhColors(this.dark).highRed : qhColors(this.dark).mutedStrong)
        }
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .padding(QhSpacing.xs)
      .constraintSize({ minHeight: QhControl.minTouch })
      .focusable(true)
      .onFocus(() => { this.focusedCardId = task.id; })
      .onBlur(() => {
        if (this.focusedCardId === task.id) { this.focusedCardId = ''; }
      })
      .onClick(() => { this.onOpenTask(task); })
      Row() {
        QhTextButton({
          label: '移动列', dark: this.dark, isEnabled: !this.moving,
          onTap: () => { this.picked = task; this.onOverlayChange(true); }
        })
        Blank()
        Row() {
          QhIcon({ name: 'sort', color: qhColors(this.dark).mutedStrong, iconSize: 22 })
        }
        .width(QhControl.minTouch)
        .height(QhControl.minTouch)
        .justifyContent(FlexAlign.Center)
        .accessibilityText(`拖动卡片：${task.title}`)
        .priorityGesture(
          PanGesture({ fingers: 1, direction: PanDirection.All, distance: 4 })
            .onActionStart((event: GestureEvent) => { this.startDrag(task, event); })
            .onActionUpdate((event: GestureEvent) => { this.drag(event); })
            .onActionEnd((event: GestureEvent) => { this.finishDrag(event); })
            .onActionCancel(() => { this.cancelDrag(); })
        )
      }
      .width('100%')
    }
    .width('100%')
    .padding(QhSpacing.xs)
    .borderRadius(qhRole('work', 'card').radius)
    .backgroundColor(qhColors(this.dark).surface)
    .border({ width: this.focusedCardId === task.id ? QhBorder.focus : 0,
      color: qhRoleColors(this.dark, 'work', 'card').primary })
    .opacity(this.dragged?.id === task.id ? 0.5 : 1)
  }

  @Builder
  cards(group: BoardGroup) {
    Column({ space: qhRole('work', 'card').gap }) {
      ForEach(group.tasks.slice(0, this.limit), (task: Task) => {
        this.card(task)
      }, (task: Task) => task.id)
      if (group.tasks.length === 0) {
        Text('暂无任务').fontSize(QhType.bodySmallSize).fontColor(qhColors(this.dark).mutedStrong)
          .width('100%').padding(QhSpacing.xs)
      }
      if (group.tasks.length > this.limit) {
        QhTextButton({ label: '显示更多任务', dark: this.dark, onTap: () => { this.limit += BOARD_BATCH_SIZE; } })
      }
      if (!this.stacked()) { Blank().height(QhSpacing.xxl) }
    }
    .width('100%')
  }

  @Builder
  column(group: BoardGroup, index: number) {
    Column({ space: QhSpacing.sm }) {
      Row({ space: QhSpacing.xs }) {
        Text(group.column.name)
          .layoutWeight(1).fontSize(QhType.titleMediumSize).fontWeight(QhWeights.semibold)
          .fontColor(qhColors(this.dark).ink)
          .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(String(group.tasks.length))
          .fontSize(QhType.labelLargeSize).fontColor(qhColors(this.dark).mutedStrong)
      }
      .width('100%')
      .padding(QhSpacing.xs)
      .accessibilityText(`${group.column.name}，${group.tasks.length} 项`)
      if (this.stacked()) {
        this.cards(group)
      } else {
        Scroll() { this.cards(group) }
          .width('100%')
          .layoutWeight(1)
          .enableScrollInteraction(this.dragged === undefined)
      }
    }
    .id(this.columnId(index))
    .width(this.stacked() ? '100%' : BOARD_COLUMN_WIDTH)
    .height(this.stacked() ? undefined : '100%')
    .padding(QhSpacing.xs)
    .backgroundColor(this.dropIndex === index ? qhRoleColors(this.dark, 'work', 'column').primarySoft : qhColors(this.dark).canvas)
    .border({ width: this.dropIndex === index ? QhBorder.focus : 0,
      color: qhRoleColors(this.dark, 'work', 'column').primary })
    .borderRadius(qhRole('work', 'column').radius)
  }

  @Builder
  columnsContent() {
    ForEach(this.groups, (group: BoardGroup, index: number) => {
      this.column(group, index)
    }, (group: BoardGroup) => `${group.column.id}-${this.revision}`)
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      Scroll(this.scroller) {
        if (this.stacked()) {
          Column({ space: qhRole('work', 'column').gap }) {
            this.columnsContent()
            Blank().height(84)
          }
          .width('100%')
          .padding(QhSpacing.sm)
        } else {
          Row({ space: qhRole('work', 'column').gap }) {
            this.columnsContent()
          }
          .height('100%')
          .padding(QhSpacing.sm)
        }
      }
      .id(BOARD_VIEWPORT_ID)
      .width('100%')
      .height('100%')
      .scrollable(this.stacked() ? ScrollDirection.Vertical : ScrollDirection.Horizontal)
      .enableScrollInteraction(this.dragged === undefined)
      .scrollBar(BarState.Auto)
      if (this.picked !== undefined) {
        ChoiceSheet({
          title: '移动到看板列', dark: this.dark,
          options: visibleBoardColumns(this.columns).map((column: BoardColumn) => column.name),
          selectedIndex: visibleBoardColumns(this.columns).findIndex((column: BoardColumn) =>
            this.picked !== undefined && column.id === boardColumnId(this.picked)),
          onClose: () => { this.closeOverlays(); },
          onSelect: (index: number) => {
            const task = this.picked;
            const column = visibleBoardColumns(this.columns)[index];
            if (task !== undefined && column !== undefined) {
              this.chooseColumn(task, column.id);
            }
          }
        })
      }
      if (this.confirming !== undefined) {
        QhDialog({
          title: '移动整个重复系列？', dark: this.dark,
          body: `将移动「${this.confirming.title}」系列。单次实例已有的覆盖仍会保留。`,
          confirmLabel: '移动系列', cancelLabel: '取消',
          onCancel: () => { this.closeOverlays(); },
          onConfirm: () => {
            const task = this.confirming;
            const column = this.confirmingColumn;
            this.closeOverlays();
            if (task !== undefined) {
              this.move(task, column);
            }
          }
        })
      }
    }
    .width('100%')
    .height('100%')
  }
}

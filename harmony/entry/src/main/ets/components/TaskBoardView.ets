import { qhAppearance, qhRole, qhRoleColors } from '../theme/AppearanceTheme';
import { QhControlPolicy } from '../interaction/QhControlPolicy';
import { BoardColumn } from '../data/OrganizerModels';
import { BOARD_COMPLETED, BoardEdit, BoardGroup, boardColumnId, buildBoardGroups, visibleBoardColumns } from '../data/TaskBoardLogic';
import { isBatchSeries } from '../data/TaskBatchLogic';
import { Task, TaskCategory, TaskTag, TaskViewData } from '../data/TaskModels';
import { TaskRepository } from '../data/TaskRepository';
import { QhBorder, QhControl, QhRadius, QhSpacing, QhType, QhWeights, qhColors } from '../theme/QinghuiTheme';
import { QhFormHost } from './QhFormHost';
import { QhDatePickerDialog } from './QhPickers';
import { QhTaskRow } from './QhTaskRow';
import { repeatOccurrence } from '../data/RepeatProjection';
import { QhTextButton } from './QhPrimitives';

const BOARD_VIEWPORT_ID: string = 'qh-list-board';
const BOARD_BATCH_SIZE: number = 40;

@ComponentV2
export struct TaskBoardView {
  @Provider('qhAppearancePage') appearancePage: string = 'work';
  @Param largeFont: boolean = false;

  private stacked(): boolean {
    return qhAppearance('work').layout('board') === 'sections' || this.largeFont;
  }

  private laneColor(): string {
    return qhRole('work', 'column').accent.length > 0
      ? qhRoleColors(this.dark, 'work', 'column').primarySoft : qhColors(this.dark).line;
  }

  private cardColor(): string {
    return qhRole('work', 'card').accent.length > 0
      ? qhRoleColors(this.dark, 'work', 'card').primarySoft : qhColors(this.dark).surface;
  }

  private columnId(index: number): string { return `qh-board-column-${index}`; }
  @Param data: TaskViewData = new TaskViewData();
  @Param categories: TaskCategory[] = [];
  @Param tags: TaskTag[] = [];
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
  @Local picked: Task | undefined = undefined;
  @Local confirming: Task | undefined = undefined;
  @Local chooseDate: boolean = false;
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
    this.chooseDate = false;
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
    this.scrollTimer = setInterval(() => { this.scrollEdge(); }, QhControlPolicy.boardTickMillis);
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
    const edge = QhControlPolicy.boardEdge;
    const step = QhControlPolicy.boardStep;
    const delta = position >= 0 && position < edge ? -step : (position < extent && position > extent - edge ? step : 0);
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
      QhTaskRow({ task: task, today: this.today, categories: this.categories, tags: this.tags,
        dark: this.dark, largeFont: this.largeFont, showDivider: false, dense: true, showCategory: false,
        onToggle: () => { this.chooseColumn(task, task.completed ? '' : BOARD_COMPLETED); },
        onTap: () => { this.onOpenTask(task); } })
      Row() {
        QhTextButton({ label: '移到…', dark: this.dark, isEnabled: !this.moving,
          onTap: () => { this.picked = task; this.onOverlayChange(true); } })
      }
      .width('100%')
      .justifyContent(FlexAlign.End)
    }
    .priorityGesture(
      GestureGroup(GestureMode.Sequence,
        LongPressGesture({ fingers: 1, duration: QhControlPolicy.longPressMillis }),
        PanGesture({ fingers: 1, direction: PanDirection.All, distance: QhSpacing.xxs })
          .onActionStart((event: GestureEvent) => { this.startDrag(task, event); })
          .onActionUpdate((event: GestureEvent) => { this.drag(event); })
          .onActionEnd((event: GestureEvent) => { this.finishDrag(event); })
          .onActionCancel(() => { this.cancelDrag(); })
      )
    )
    .id(`qh-board-card-${task.id}`)
    .width('100%')
    .padding({ left: QhSpacing.sm, right: QhSpacing.sm, top: QhSpacing.xs, bottom: QhSpacing.xs })
    .borderRadius(qhRole('work', 'card').radius)
    .backgroundColor(this.cardColor())
    .opacity(this.dragged?.id === task.id ? 0.5 : 1)
  }

  @Builder
  cards(group: BoardGroup) {
    Column({ space: QhSpacing.xs }) {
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
    Column({ space: QhSpacing.xs }) {
      Row({ space: QhSpacing.xs }) {
        Text(group.column.name)
          .layoutWeight(1).fontSize(QhType.titleMediumSize).fontWeight(QhWeights.semibold)
          .fontColor(qhColors(this.dark).ink)
          .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(`${group.tasks.length} 项`)
          .fontSize(QhType.labelLargeSize).fontColor(qhColors(this.dark).mutedStrong)
      }
      .width('100%')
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
    .width(this.stacked() ? '100%' : QhControl.boardColumnWidth)
    .height(this.stacked() ? undefined : '100%')
    .padding(QhSpacing.xs)
    .backgroundColor(this.dropIndex === index
      ? qhRoleColors(this.dark, 'work', 'column').primarySoft : this.laneColor())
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

  @Builder
  columnChoices() {
    Column({ space: QhSpacing.xs }) {
      ForEach(visibleBoardColumns(this.columns), (column: BoardColumn) => {
        if (this.picked && column.id !== boardColumnId(this.picked)) {
          QhTextButton({ label: column.name, dark: this.dark,
            onTap: () => { if (this.picked) { this.chooseColumn(this.picked, column.id); } } }).width('100%')
        }
      }, (column: BoardColumn) => column.id)
    }.width('100%')
  }

  @Builder
  seriesChoices() {
    Column() {
      QhTextButton({ label: '选择本次实例', dark: this.dark, onTap: () => { this.chooseDate = true; } })
      QhTextButton({ label: '整个系列', dark: this.dark, onTap: () => {
        const task = this.confirming;
        const column = this.confirmingColumn;
        this.closeOverlays();
        if (task) { this.move(task, column); }
      } })
    }
  }

  private moveOccurrence(date: string): void {
    const task = this.confirming;
    const column = this.confirmingColumn;
    this.closeOverlays();
    const occurrence = task ? repeatOccurrence(task, date) : undefined;
    if (occurrence && task && occurrence.projectId === task.projectId) { this.move(occurrence, column); }
    else { this.onError('这一天没有可移动的重复实例'); }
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
        QhFormHost({ presentation: 'dialog', page: 'work', dark: this.dark, title: `移动「${this.picked.title}」`,
          primaryLabel: '取消', secondaryLabel: '', onPrimary: () => { this.closeOverlays(); },
          onDismiss: () => { this.closeOverlays(); }, body: () => { this.columnChoices() } })
      }
      if (this.confirming !== undefined && !this.chooseDate) {
        QhFormHost({ presentation: 'dialog', page: 'work', dark: this.dark, title: '移动重复任务', primaryLabel: '取消', secondaryLabel: '',
          onPrimary: () => { this.closeOverlays(); }, onDismiss: () => { this.closeOverlays(); },
          body: () => { this.seriesChoices() } })
      }
      if (this.confirming !== undefined && this.chooseDate) {
        QhDatePickerDialog({ dark: this.dark, initialDate: this.today, title: '选择重复实例的原日期', allowClear: false,
          onDismiss: () => { this.closeOverlays(); }, onSelect: (date: string) => { this.moveOccurrence(date); } })
      }
    }
    .width('100%')
    .height('100%')
  }
}

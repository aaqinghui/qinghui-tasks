import { FrameCallback, RectShape } from '@kit.ArkUI';
import { QhInteractionRules } from '../interaction/QhInteractionRules';
import { QhProgressMotion } from './QhProgressMotion';
import { qhAppearance, qhRole, qhRoleColors } from '../theme/AppearanceTheme';
import {
  QhBorder,
  QhMotion,
  QhSpacing,
  QhType,
  QhWeights,
  qhColors,
  qhWithAlpha
} from '../theme/QinghuiTheme';
import {
  CalendarCellData,
  calendarMonthTasksOnDate,
  CalendarMonthData
} from '../data/CalendarMatrixLogic';
import { buildCalendarDayPanelRows, CalendarDayPanelRow } from '../data/CalendarDayPanelRows';
import { CompletedTasksMode, Task, TaskCategory } from '../data/TaskModels';
import { ExternalCalendarEvent } from '../data/ExternalCalendarModels';
import { externalEventsForDate } from '../data/ExternalCalendarLogic';
import { formatLongDate } from '../data/TaskLogic';
import {
  calendarMonthCellTaskCapacity,
  calendarMonthTaskTitle
} from '../data/CalendarViewLogic';
import { QhTaskRow } from './QhTaskRow';
import { QhIconButton, QhTextButton } from './QhPrimitives';
import { QhExternalEventRow } from './QhExternalCalendar';

class CalendarExpansionFrame extends FrameCallback {
  private readonly run: () => void;

  constructor(run: () => void) {
    super();
    this.run = run;
  }

  onFrame(_nanoTimestamp: number): void { this.run(); }
  onIdle(_nanoTimestamp: number): void {}
}

@ComponentV2
export struct QhCalendarMonthGrid {
  @Param viewportHeight: number = 0;
  @Param completedMode: string = CompletedTasksMode.collapse;
  @Param monthData: CalendarMonthData = new CalendarMonthData();
  @Param externalEvents: ExternalCalendarEvent[] = [];
  @Param categories: TaskCategory[] = [];
  @Param dark: boolean = false;
  @Param today: string = '';
  @Param selectedDate: string = '';
  @Param expandedDate: string = '';
  @Param maxTasksPerDay: number = 5;
  @Param maxTitleChars: number = 8;
  @Param calendarTaskFontScale: number = 1;
  @Event onSelectDate: (date: string) => void = (date: string) => {};
  @Event onEditTask: (task: Task) => void = (task: Task) => {};
  @Event onToggleTask: (task: Task) => void = (task: Task) => {};
  @Event onQuickActions: (task: Task) => void = (_task: Task) => {};
  @Event onSkipTask: (task: Task) => void = (task: Task) => {};
  @Event onAddTask: (date: string) => void = (date: string) => {};
  @Event onCloseExpanded: () => void = () => {};
  @Event onOpenExternalEvent: (event: ExternalCalendarEvent) => void =
    (event: ExternalCalendarEvent) => {};
  @Local completedExpanded: boolean = false;
  @Local panelDate: string = '';
  @Local motionAnchorDate: string = '';
  private previousExpandedDate: string = '';
  @Local expansion: number = 0;
  @Local compactContent: boolean = false;
  private readonly weekdayHeight: number = 28;
  private expansionGeneration: number = 0;

  aboutToAppear(): void {
    this.panelDate = this.expandedDate;
    this.previousExpandedDate = this.expandedDate;
    this.motionAnchorDate = QhInteractionRules.monthExpansionAnchor('', '', this.expandedDate);
    this.expansion = this.panelDate ? 1 : 0;
    this.compactContent = this.panelDate.length > 0;
  }

  private motion: QhProgressMotion = new QhProgressMotion();
  aboutToDisappear(): void {
    this.expansionGeneration += 1;
    this.motion.cancel();
  }

  @Monitor('expandedDate')
  animateSelection(): void {
    const target = this.expandedDate ? 1 : 0;
    this.motionAnchorDate = QhInteractionRules.monthExpansionAnchor(
      this.motionAnchorDate, this.previousExpandedDate, this.expandedDate);
    this.previousExpandedDate = this.expandedDate;
    if (this.expandedDate) {
      if (this.panelDate !== this.expandedDate) { this.completedExpanded = false; }
      this.panelDate = this.expandedDate;
    }
    const generation = ++this.expansionGeneration;
    const ui = this.getUIContext();
    // Start native motion after ArkUI has applied the monitored date and mounted the panel.
    ui.postFrameCallback(new CalendarExpansionFrame(() => {
      if (generation !== this.expansionGeneration) { return; }
      this.compactContent = target === 1;
      this.motion.settle(ui, this.expansion, target, QhMotion.emphasizedMs, 'ease-in-out',
        (value: number) => {
          if (generation === this.expansionGeneration) { this.expansion = value; }
        },
        () => {
          if (generation === this.expansionGeneration && target === 0) { this.panelDate = ''; }
        });
    }));
  }

  private gridHeight(): number { return Math.max(0, this.viewportHeight - this.weekdayHeight); }
  private rowHeight(): number { return this.gridHeight() / Math.max(1, this.monthData.weeks.length); }
  private compactHeight(): number { return Math.min(76, this.rowHeight()); }
  private panelHeight(): number {
    const retained = this.anchorWeekIndex + 1 < this.monthData.weeks.length ? 2 : 1;
    return Math.max(0, this.gridHeight() - retained * this.compactHeight());
  }

  private weekY(index: number): number {
    const anchor = this.anchorWeekIndex;
    const row = this.rowHeight();
    let end = 0;
    if (index < anchor) { end = (index - anchor) * row; }
    else if (index === anchor + 1) { end = this.compactHeight() + this.panelHeight(); }
    else if (index > anchor + 1) { end = this.gridHeight() + (index - anchor - 2) * row; }
    return index * row + (end - index * row) * this.expansion;
  }

  private retained(index: number): boolean {
    const anchor = this.anchorWeekIndex;
    return index === anchor || index === anchor + 1;
  }

  private categoryColor(categoryId: string): string {
    for (let index = 0; index < this.categories.length; index += 1) {
      if (this.categories[index].id === categoryId) {
        return this.categories[index].color;
      }
    }
    return qhColors(this.dark).green;
  }

  private externalForDate(date: string): ExternalCalendarEvent[] {
    return externalEventsForDate(this.externalEvents, date);
  }

  private cellCapacity(): number {
    return Math.min(this.maxTasksPerDay, calendarMonthCellTaskCapacity(
      Math.max(0, this.rowHeight() - 43),
      15,
      2,
      5
    ));
  }

  private displayedTaskCount(cell: CalendarCellData): number {
    const capacity = this.cellCapacity();
    const total = cell.tasks.length + this.externalForDate(cell.date).length;
    if (capacity <= 0) {
      return 0;
    }
    return total > capacity
      ? Math.max(0, capacity - 1)
      : Math.min(total, capacity);
  }

  private visibleTasks(cell: CalendarCellData): Task[] {
    return cell.tasks.slice(0, this.displayedTaskCount(cell));
  }

  private visibleExternal(cell: CalendarCellData): ExternalCalendarEvent[] {
    const remaining = Math.max(
      0,
      this.displayedTaskCount(cell) - this.visibleTasks(cell).length
    );
    return this.externalForDate(cell.date).slice(0, remaining);
  }

  private combinedOverflow(cell: CalendarCellData): number {
    return Math.max(
      0,
      cell.tasks.length +
        this.externalForDate(cell.date).length -
        this.visibleTasks(cell).length -
        this.visibleExternal(cell).length
    );
  }

  private cellColors(cell: CalendarCellData): string[] {
    const colors: string[] = [];
    cell.tasks.forEach((task: Task) => {
      colors.push(this.categoryColor(task.categoryId));
    });
    this.externalForDate(cell.date).forEach((event: ExternalCalendarEvent) => {
      colors.push(event.calendarColor);
    });
    return colors.slice(0, 3);
  }



  @Computed
  get selectedActiveTasks(): Task[] {
    return calendarMonthTasksOnDate(this.monthData, this.panelDate).filter((task: Task) => !task.completed);
  }

  @Computed
  get selectedCompletedTasks(): Task[] {
    return calendarMonthTasksOnDate(this.monthData, this.panelDate).filter((task: Task) => task.completed);
  }

  @Computed
  get selectedExternalEvents(): ExternalCalendarEvent[] { return this.externalForDate(this.panelDate); }

  @Computed
  get panelRows(): CalendarDayPanelRow[] {
    return buildCalendarDayPanelRows(this.panelDate, this.selectedActiveTasks, this.selectedExternalEvents,
      this.selectedCompletedTasks,
      this.completedMode === CompletedTasksMode.show || this.completedExpanded);
  }

  @Computed
  get anchorWeekIndex(): number {
    for (let weekIndex = 0; weekIndex < this.monthData.weeks.length; weekIndex += 1) {
      const cells = this.monthData.weeks[weekIndex].cells;
      for (let cellIndex = 0; cellIndex < cells.length; cellIndex += 1) {
        if (cells[cellIndex].date === this.motionAnchorDate) {
          return weekIndex;
        }
      }
    }
    return 0;
  }

  private isSelected(cell: CalendarCellData): boolean {
    const activeDate = this.expandedDate.length > 0 ? this.expandedDate : this.selectedDate;
    return activeDate.length > 0 ? cell.date === activeDate : cell.isSelected;
  }

  @Builder
  weekdayHeader() {
    Row() {
      ForEach(['一', '二', '三', '四', '五', '六', '日'], (label: string) => {
        Text(label)
          .layoutWeight(1)
          .height(this.weekdayHeight)
          .fontSize(QhType.labelMediumSize)
          .fontWeight(QhWeights.medium)
          .fontColor(qhColors(this.dark).mutedStrong)
          .textAlign(qhAppearance('calendar').explicitMonthLeft() ? TextAlign.Start : TextAlign.Center)
          .padding({ left: qhAppearance('calendar').explicitMonthLeft() ? QhSpacing.xxs : 0 })
      }, (label: string) => label)
    }
    .width('100%')
    .height(this.weekdayHeight)
  }

  @Builder
  categoryDots(cell: CalendarCellData) {
    Row({ space: 3 }) {
      ForEach(this.cellColors(cell), (color: string) => {
        Row()
          .width(5)
          .height(5)
          .borderRadius(3)
          .backgroundColor(color)
      }, (color: string, index: number) => `dot-${cell.date}-${index}-${color}`)
    }
    .height(7)
    .justifyContent(FlexAlign.Center)
  }

  @Builder
  taskBar(task: Task, cellDate: string) {
    Row({ space: 3 }) {
      Row()
        .width(2.5)
        .height(13)
        .borderRadius(2)
        .backgroundColor(this.categoryColor(task.categoryId))
      Text(calendarMonthTaskTitle(task.title, this.maxTitleChars))
        .layoutWeight(1)
        .fontSize(9.5 * this.calendarTaskFontScale)
        .fontColor(task.completed ? qhColors(this.dark).muted : qhColors(this.dark).ink)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Clip })
        .decoration({
          type: task.completed ? TextDecorationType.LineThrough : TextDecorationType.None,
          color: qhColors(this.dark).muted
        })
    }
    .width('100%')
    .height(15)
    .padding({ left: 2, right: 2 })
    .backgroundColor(qhWithAlpha(this.categoryColor(task.categoryId), '16'))
    .borderRadius(3)
    .onClick(() => {
      this.onSelectDate(cellDate);
    })
  }

  @Builder
  externalBar(event: ExternalCalendarEvent, cellDate: string) {
    Row({ space: 2 }) {
      Row()
        .width(2.5)
        .height(13)
        .borderRadius(2)
        .backgroundColor(event.calendarColor)
      Text(calendarMonthTaskTitle(event.title, this.maxTitleChars))
        .layoutWeight(1)
        .fontSize(9.5 * this.calendarTaskFontScale)
        .fontColor(qhColors(this.dark).ink)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .width('100%')
    .height(15)
    .padding({ left: 2, right: 2 })
    .backgroundColor(qhWithAlpha(event.calendarColor, '18'))
    .borderRadius(3)
    .onClick(() => {
      this.onSelectDate(cellDate);
    })
    .accessibilityText(`${cellDate}，${event.title}，只读外部日程`)
  }

  @Builder
  monthCell(cell: CalendarCellData) {
    Column({ space: 2 }) {
      Stack({ alignContent: Alignment.Center }) {
        if (this.isSelected(cell)) {
          Row()
            .width(26)
            .height(26)
            .borderRadius(qhRole('calendar', 'date').customRadius ? qhRole('calendar', 'date').radius : 13)
            .backgroundColor(qhRoleColors(this.dark, 'calendar', 'date').primary)
        } else if (cell.isToday) {
          Row()
            .width(26)
            .height(26)
            .borderRadius(qhRole('calendar', 'date').customRadius ? qhRole('calendar', 'date').radius : 13)
            .border({ width: QhBorder.focus, color: qhRoleColors(this.dark, 'calendar', 'date').primary })
        }
        Text(`${cell.dayOfMonth}`)
          .fontSize(QhType.labelLargeSize)
          .fontWeight(this.isSelected(cell) || cell.isToday ? QhWeights.semibold : QhWeights.regular)
          .fontColor(this.isSelected(cell)
            ? qhRoleColors(this.dark, 'calendar', 'date').onPrimary
            : (cell.inMonth ? qhColors(this.dark).ink : qhColors(this.dark).muted))
      }
      .width(28)
      .height(28)
      if (cell.inMonth) {
        Stack({ alignContent: Alignment.Top }) {
          Row() { this.categoryDots(cell) }
            .opacity(this.compactContent ? 1 : 0)
            .animation({ duration: QhMotion.emphasizedMs, curve: Curve.EaseInOut })
          Column({ space: 2 }) {
            ForEach(this.visibleTasks(cell), (task: Task) => {
              this.taskBar(task, cell.date)
            }, (task: Task) => `${cell.date}-${task.id}`)
            ForEach(this.visibleExternal(cell), (event: ExternalCalendarEvent) => {
              this.externalBar(event, cell.date)
            }, (event: ExternalCalendarEvent) =>
              `${cell.date}-external-${event.subscriptionId}-${event.calendarId}-${event.id}`)
            if (this.combinedOverflow(cell) > 0) {
              Text(`+${this.combinedOverflow(cell)}`)
                .width('100%')
                .fontSize(9)
                .fontWeight(QhWeights.medium)
                .fontColor(qhColors(this.dark).mutedStrong)
                .textAlign(TextAlign.Start)
                .padding({ left: 2 })
            }
          }
          .opacity(this.compactContent ? 0 : 1)
          .animation({ duration: QhMotion.emphasizedMs, curve: Curve.EaseInOut })
          .width('100%')
          .hitTestBehavior(this.compactContent ? HitTestMode.None : HitTestMode.Default)
          .alignItems(HorizontalAlign.Start)
        }.width('100%').layoutWeight(1)
      } else {
        Blank()
      }
    }
    .alignItems(qhAppearance('calendar').explicitMonthLeft() ? HorizontalAlign.Start : HorizontalAlign.Center)
    .layoutWeight(1)
    .height('100%')
    .padding({ left: 2, right: 2, top: 2, bottom: 2 })
    .backgroundColor(qhColors(this.dark).surface)
    .border({
      width: { bottom: QhBorder.hairline },
      color: qhWithAlpha(qhColors(this.dark).line, 'A6')
    })
    .onClick(() => {
      this.onSelectDate(cell.date);
    })
    .accessibilityText(
      `${cell.date}，${cell.tasks.length + this.externalForDate(cell.date).length} 项日程` +
      (cell.tasks.length > 0 ? `，${cell.tasks[0].title}` : '')
    )
  }

  @Builder
  week(index: number) {
    Row() {
      ForEach([0, 1, 2, 3, 4, 5, 6], (dayIndex: number) => {
        if (this.monthData.weeks[index]?.cells[dayIndex]) { this.monthCell(this.monthData.weeks[index].cells[dayIndex]) }
      }, (dayIndex: number) => dayIndex.toString())
    }
    .width('100%')
    .height(this.rowHeight())
    .clipShape(new RectShape({ width: '100%', height: this.retained(index)
      ? this.rowHeight() + (this.compactHeight() - this.rowHeight()) * this.expansion : this.rowHeight() }))
    .translate({ y: this.weekY(index) })
    .opacity(this.retained(index) ? 1 : 1 - this.expansion)
    .hitTestBehavior(this.expandedDate && !this.retained(index) ? HitTestMode.None : HitTestMode.Default)
    .accessibilityLevel(this.expandedDate && !this.retained(index) ? 'no-hide-descendants' : 'auto')
    .id(`month-week-${index}`)
  }

  @Monitor('completedMode')
  resetCompletedExpansion(): void { this.completedExpanded = false; }

  @Builder
  completedHeader() {
    Row({ space: QhSpacing.xs }) {
      Row()
        .width(7)
        .height(7)
        .borderRadius(4)
        .backgroundColor(qhColors(this.dark).green)
      Text('已完成')
        .fontSize(QhType.titleSmallSize)
        .fontWeight(QhWeights.semibold)
        .fontColor(qhColors(this.dark).ink)
      Text(`${this.selectedCompletedTasks.length}`)
        .fontSize(QhType.labelMediumSize)
        .fontColor(qhColors(this.dark).muted)
      Blank()
      if (this.completedMode === CompletedTasksMode.collapse) {
        QhTextButton({
          label: this.completedExpanded ? '收起' : '展开',
          dark: this.dark,
          onTap: () => {
            this.completedExpanded = !this.completedExpanded;
          }
        })
      }
    }
    .width('100%')
    .height(48)
    .padding({ left: QhSpacing.sm, right: QhSpacing.xxs })
    .border({ width: { top: QhBorder.hairline }, color: qhColors(this.dark).line })
  }

  @Builder
  dayPanelRow(row: RepeatItem<CalendarDayPanelRow>) {
    ListItem() {
      if (row.item.task !== undefined) {
        QhTaskRow({
          task: row.item.task,
          categories: this.categories,
          today: this.today,
          dark: this.dark,
          repeatActionLabel: !row.item.task.completed && row.item.task.repeatInstanceDate.length > 0 ? '跳过' : '',
          onQuickActions: () => {
            const task = row.item.task;
            if (task !== undefined) { this.onQuickActions(task); }
          },
          onToggle: () => {
            const task = row.item.task;
            if (task !== undefined) { this.onToggleTask(task); }
          },
          onTap: () => {
            const task = row.item.task;
            if (task !== undefined) { this.onEditTask(task); }
          },
          onRepeatAction: () => {
            const task = row.item.task;
            if (task !== undefined) { this.onSkipTask(task); }
          }
        })
      } else if (row.item.externalEvent !== undefined) {
        QhExternalEventRow({
          event: row.item.externalEvent,
          dark: this.dark,
          showDivider: row.item.showDivider,
          onTap: () => {
            const event = row.item.externalEvent;
            if (event !== undefined) { this.onOpenExternalEvent(event); }
          }
        })
      } else {
        this.completedHeader()
      }
    }
    .width('100%')
  }

  @Builder
  dayPanelList() {
    List() {
      Repeat(this.panelRows)
        .each((row: RepeatItem<CalendarDayPanelRow>) => {
          this.dayPanelRow(row)
        })
        .key((row: CalendarDayPanelRow) => row.key)
        .virtualScroll()
    }
    .layoutWeight(1)
    .width('100%')
    .id('calendar-day-task-list')
    .maintainVisibleContentPosition(true)
    .cachedCount(1)
    .contentEndOffset(QhSpacing.xs)
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
  }

  @Builder
  expandedPanel() {
    Column() {
      Row({ space: QhSpacing.xs }) {
        Column({ space: 1 }) {
          Text(this.panelDate === this.today ? '今天' : formatLongDate(this.panelDate))
            .fontSize(QhType.titleMediumSize)
            .fontWeight(QhWeights.semibold)
            .fontColor(qhColors(this.dark).ink)
            .maxLines(1)
          Text(this.selectedActiveTasks.length > 0
            ? `${this.selectedActiveTasks.length} 项待完成`
            : (this.selectedCompletedTasks.length > 0
              ? `${this.selectedCompletedTasks.length} 项已完成`
              : '这一天还没有安排'))
            .fontSize(QhType.labelMediumSize)
            .fontColor(qhColors(this.dark).muted)
            .maxLines(1)
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        QhIconButton({
          icon: 'add',
          label: '添加任务',
          dark: this.dark,
          onTap: () => {
            this.onAddTask(this.panelDate);
          }
        })
        QhIconButton({
          icon: 'close',
          label: '收起当天任务',
          dark: this.dark,
          onTap: () => {
            this.onCloseExpanded();
          }
        })
      }
      .width('100%')
      .height(56)
      .padding({ left: QhSpacing.sm, right: QhSpacing.xxs })
      .border({ width: { bottom: QhBorder.hairline }, color: qhColors(this.dark).line })
      if (this.selectedActiveTasks.length === 0 &&
        this.selectedCompletedTasks.length === 0 &&
        this.selectedExternalEvents.length === 0) {
        Column({ space: QhSpacing.xs }) {
          Text('这一天还没有安排')
            .fontSize(QhType.bodyMediumSize)
            .fontColor(qhColors(this.dark).muted)
          QhTextButton({
            label: '添加任务',
            dark: this.dark,
            onTap: () => {
              this.onAddTask(this.panelDate);
            }
          })
        }
        .layoutWeight(1)
        .width('100%')
        .justifyContent(FlexAlign.Center)
      } else {
        // The selected-day list is retained when details open over the calendar.
        // A different date gets its own list, as in the Android day panel.
        ForEach([this.panelDate], (_date: string) => {
          this.dayPanelList()
        }, (date: string) => date)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(qhRole('calendar', 'card').accent ? qhRoleColors(this.dark, 'calendar', 'card').primarySoft : qhColors(this.dark).canvas)
    .borderRadius(qhRole('calendar', 'card').radius)
  }

  build() {
    Column() {
      this.weekdayHeader()
      Stack({ alignContent: Alignment.TopStart }) {
        ForEach([0, 1, 2, 3, 4, 5], (index: number) => {
          if (index < this.monthData.weeks.length) { this.week(index) }
        }, (index: number) => index.toString())
        if (this.panelDate) {
          Stack({ alignContent: Alignment.TopStart }) {
            this.expandedPanel()
          }
          .id('month-day-panel')
          .width('100%')
          .height(this.panelHeight())
          .clipShape(new RectShape({ width: '100%', height: this.panelHeight() * this.expansion }))
          .opacity(this.expansion)
          .translate({ y: (this.anchorWeekIndex + 1) * this.rowHeight() * (1 - this.expansion) +
            this.compactHeight() * this.expansion })
          .hitTestBehavior(this.expandedDate ? HitTestMode.Default : HitTestMode.None)
          .accessibilityLevel(this.expandedDate ? 'auto' : 'no-hide-descendants')
        }
      }.width('100%').layoutWeight(1).clip(true)
    }.width('100%').height('100%').backgroundColor(qhColors(this.dark).surface)
  }
}

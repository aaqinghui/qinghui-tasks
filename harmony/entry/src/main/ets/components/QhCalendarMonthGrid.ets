import { qhAppearance, qhRole, qhRoleColors } from '../theme/AppearanceTheme';
import {
  QhBorder,
  QhControl,
  QhMotion,
  QhRadius,
  QhSpacing,
  QhType,
  QhWeights,
  qhColors,
  qhWithAlpha
} from '../theme/QinghuiTheme';
import {
  CalendarCellData,
  CalendarMonthData,
  CalendarWeekData
} from '../data/CalendarMatrixLogic';
import { Task, TaskCategory } from '../data/TaskModels';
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

@ComponentV2
export struct QhCalendarMonthGrid {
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
  @Event onShiftMonth: (delta: number) => void = (delta: number) => {};
  @Event onEditTask: (task: Task) => void = (task: Task) => {};
  @Event onToggleTask: (task: Task) => void = (task: Task) => {};
  @Event onSkipTask: (task: Task) => void = (task: Task) => {};
  @Event onAddTask: (date: string) => void = (date: string) => {};
  @Event onCloseExpanded: () => void = () => {};
  @Event onOpenExternalEvent: (event: ExternalCalendarEvent) => void =
    (event: ExternalCalendarEvent) => {};
  @Local swipeOffset: number = 0;
  @Local swipeActive: boolean = false;
  @Local completedExpanded: boolean = false;
  @Local cellHeight: number = 0;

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
      Math.max(0, this.cellHeight - 43),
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

  private finishSwipe(offset: number): void {
    this.swipeActive = false;
    this.swipeOffset = 0;
    if (Math.abs(offset) >= 54) {
      this.onShiftMonth(offset < 0 ? 1 : -1);
    }
  }

  private selectedActiveTasks(): Task[] {
    return this.monthData.selectedTasks.filter((task: Task) => !task.completed);
  }

  private selectedCompletedTasks(): Task[] {
    return this.monthData.selectedTasks.filter((task: Task) => task.completed);
  }

  private anchorWeekIndex(): number {
    for (let weekIndex = 0; weekIndex < this.monthData.weeks.length; weekIndex += 1) {
      const cells = this.monthData.weeks[weekIndex].cells;
      for (let cellIndex = 0; cellIndex < cells.length; cellIndex += 1) {
        if (cells[cellIndex].date === this.expandedDate) {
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
          .height(28)
          .fontSize(QhType.labelMediumSize)
          .fontWeight(QhWeights.medium)
          .fontColor(qhColors(this.dark).mutedStrong)
          .textAlign(qhAppearance('calendar').layout('month') === 'left' ? TextAlign.Start : TextAlign.Center)
          .padding({ left: qhAppearance('calendar').layout('month') === 'left' ? QhSpacing.xxs : 0 })
      }, (label: string) => label)
    }
    .width('100%')
    .height(28)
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
      Text(`只读 · ${event.title}`)
        .layoutWeight(1)
        .fontSize(8.5 * this.calendarTaskFontScale)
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
      this.onOpenExternalEvent(event);
    })
    .accessibilityText(`${cellDate}，${event.title}，只读外部日程`)
  }

  @Builder
  monthCell(cell: CalendarCellData, showTasks: boolean = true) {
    Column({ space: 2 }) {
      Stack({ alignContent: Alignment.Center }) {
        if (this.isSelected(cell)) {
          Row()
            .width(26)
            .height(26)
            .borderRadius(qhRole('calendar', 'date').radius)
            .backgroundColor(qhRoleColors(this.dark, 'calendar', 'date').primary)
        } else if (cell.isToday) {
          Row()
            .width(26)
            .height(26)
            .borderRadius(qhRole('calendar', 'date').radius)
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
        this.categoryDots(cell)
        if (showTasks) {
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
          .width('100%')
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)
        }
      } else {
        Blank()
      }
    }
    .alignItems(qhAppearance('calendar').layout('month') === 'left' ? HorizontalAlign.Start : HorizontalAlign.Center)
    .layoutWeight(1)
    .height('100%')
    .padding({ left: 2, right: 2, top: 2, bottom: 2 })
    .backgroundColor(qhColors(this.dark).surface)
    .border({
      width: { bottom: QhBorder.hairline, right: QhBorder.hairline },
      color: qhColors(this.dark).line
    })
    .onAreaChange((oldValue: Area, newValue: Area) => {
      const height = Number(newValue.height);
      if (height > 0 && Math.abs(height - this.cellHeight) > 0.5) {
        this.cellHeight = height;
      }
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
  weekRowFlex(week: CalendarWeekData, weekIndex: number) {
    Row() {
      ForEach(week.cells, (cell: CalendarCellData) => {
        this.monthCell(cell, true)
      }, (cell: CalendarCellData) => cell.date)
    }
    .width('100%')
    .layoutWeight(1)
  }

  @Builder
  weekRowFixed(week: CalendarWeekData, height: number) {
    Row() {
      ForEach(week.cells, (cell: CalendarCellData) => {
        this.monthCell(cell, false)
      }, (cell: CalendarCellData) => cell.date)
    }
    .width('100%')
    .height(height)
  }

  @Builder
  monthWeeks() {
    Column() {
      ForEach(this.monthData.weeks, (week: CalendarWeekData, weekIndex: number) => {
        this.weekRowFlex(week, weekIndex)
      }, (week: CalendarWeekData, index: number) => `${this.monthData.month}-${index}`)
    }
    .width('100%')
    .layoutWeight(1)
  }

  @Builder
  taskRow(task: Task) {
    QhTaskRow({
      task: task,
      categories: this.categories,
      today: this.today,
      dark: this.dark,
      repeatActionLabel: task.repeatInstanceDate.length > 0 ? '跳过' : '',
      onToggle: () => {
        this.onToggleTask(task);
      },
      onTap: () => {
        this.onEditTask(task);
      },
      onRepeatAction: () => {
        this.onSkipTask(task);
      }
    })
  }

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
      Text(`${this.selectedCompletedTasks().length}`)
        .fontSize(QhType.labelMediumSize)
        .fontColor(qhColors(this.dark).muted)
      Blank()
      QhTextButton({
        label: this.completedExpanded ? '收起' : '展开',
        dark: this.dark,
        onTap: () => {
          this.completedExpanded = !this.completedExpanded;
        }
      })
    }
    .width('100%')
    .height(48)
    .padding({ left: QhSpacing.sm, right: QhSpacing.xxs })
    .border({ width: { top: QhBorder.hairline }, color: qhColors(this.dark).line })
  }

  @Builder
  expandedPanel() {
    Column() {
      Row({ space: QhSpacing.xs }) {
        Column({ space: 1 }) {
          Text(this.expandedDate === this.today ? '今天' : formatLongDate(this.expandedDate))
            .fontSize(QhType.titleMediumSize)
            .fontWeight(QhWeights.semibold)
            .fontColor(qhColors(this.dark).ink)
            .maxLines(1)
          Text(this.selectedActiveTasks().length > 0
            ? `${this.selectedActiveTasks().length} 项待完成`
            : (this.selectedCompletedTasks().length > 0
              ? `${this.selectedCompletedTasks().length} 项已完成`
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
            this.onAddTask(this.expandedDate);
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
      if (this.selectedActiveTasks().length === 0 &&
        this.selectedCompletedTasks().length === 0 &&
        this.externalForDate(this.expandedDate).length === 0) {
        Column({ space: QhSpacing.xs }) {
          Text('这一天还没有安排')
            .fontSize(QhType.bodyMediumSize)
            .fontColor(qhColors(this.dark).muted)
          QhTextButton({
            label: '添加任务',
            dark: this.dark,
            onTap: () => {
              this.onAddTask(this.expandedDate);
            }
          })
        }
        .layoutWeight(1)
        .width('100%')
        .justifyContent(FlexAlign.Center)
      } else {
        Scroll() {
          Column() {
            ForEach(this.selectedActiveTasks(), (task: Task) => {
              this.taskRow(task)
            }, (task: Task) => `active-${task.id}-${task.completed}-${task.updatedAt}`)
            ForEach(this.externalForDate(this.expandedDate),
              (event: ExternalCalendarEvent, index: number) => {
                QhExternalEventRow({
                  event: event,
                  dark: this.dark,
                  showDivider: index < this.externalForDate(this.expandedDate).length - 1,
                  onTap: () => {
                    this.onOpenExternalEvent(event);
                  }
                })
              }, (event: ExternalCalendarEvent) =>
                `expanded-external-${event.subscriptionId}-${event.calendarId}-${event.id}`)
            if (this.selectedCompletedTasks().length > 0) {
              this.completedHeader()
              if (this.completedExpanded) {
                ForEach(this.selectedCompletedTasks(), (task: Task) => {
                  this.taskRow(task)
                }, (task: Task) => `completed-${task.id}-${task.completed}-${task.updatedAt}`)
              }
            }
          }
          .width('100%')
        }
        .layoutWeight(1)
        .width('100%')
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(qhColors(this.dark).surface)
    .border({
      width: QhBorder.hairline,
      color: qhColors(this.dark).line
    })
    .borderRadius(qhRole('calendar', 'card').radius)
    .transition(
      TransitionEffect.OPACITY
        .combine(TransitionEffect.translate({ y: 12 }))
        .animation({ duration: QhMotion.emphasizedMs, curve: Curve.FastOutSlowIn })
    )
  }

  build() {
    Column() {
      this.weekdayHeader()
      if (this.expandedDate.length > 0) {
        Column() {
          this.weekRowFixed(this.monthData.weeks[this.anchorWeekIndex()], 76)
        }
        .width('100%')
        .transition(TransitionEffect.OPACITY.animation({
          duration: QhMotion.emphasizedMs,
          curve: Curve.FastOutSlowIn
        }))
        Column() {
          this.expandedPanel()
        }
        .width('100%')
        .layoutWeight(1)
        .padding({
          bottom: QhSpacing.xs
        })
        if (this.anchorWeekIndex() + 1 < this.monthData.weeks.length) {
          Column() {
            this.weekRowFixed(this.monthData.weeks[this.anchorWeekIndex() + 1], 76)
          }
          .width('100%')
          .transition(TransitionEffect.OPACITY.animation({
            duration: QhMotion.emphasizedMs,
            curve: Curve.FastOutSlowIn
          }))
        }
      } else {
        Column() {
          this.monthWeeks()
        }
        .width('100%')
        .layoutWeight(1)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(qhColors(this.dark).surface)
    .clip(true)
    .translate({ x: this.swipeOffset })
    .animation({ duration: this.swipeActive ? 0 : QhMotion.standardMs, curve: Curve.EaseOut })
    .gesture(
      PanGesture({ fingers: 1, direction: PanDirection.Horizontal, distance: 12 })
        .onActionStart(() => {
          this.swipeActive = true;
        })
        .onActionUpdate((event: GestureEvent) => {
          this.swipeOffset = event.offsetX;
        })
        .onActionEnd((event: GestureEvent) => {
          this.finishSwipe(event.offsetX);
        })
        .onActionCancel(() => {
          this.swipeActive = false;
          this.swipeOffset = 0;
        })
    )
  }
}

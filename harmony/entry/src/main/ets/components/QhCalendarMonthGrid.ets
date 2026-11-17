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
  @Param expandedDate: string = '';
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

  private visibleExternal(cell: CalendarCellData): ExternalCalendarEvent[] {
    const remaining = Math.max(0, 2 - cell.visibleTasks.length);
    return this.externalForDate(cell.date).slice(0, remaining);
  }

  private combinedOverflow(cell: CalendarCellData): number {
    const externalHidden = this.externalForDate(cell.date).length -
      this.visibleExternal(cell).length;
    return cell.overflowCount + externalHidden;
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
          .textAlign(TextAlign.Center)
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
      Text(task.title)
        .layoutWeight(1)
        .fontSize(9.5)
        .fontColor(task.completed ? qhColors(this.dark).muted : qhColors(this.dark).ink)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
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
        .fontSize(8.5)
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
  monthCell(cell: CalendarCellData) {
    Column({ space: 2 }) {
      Stack({ alignContent: Alignment.Center }) {
        if (cell.isSelected) {
          Row()
            .width(26)
            .height(26)
            .borderRadius(13)
            .backgroundColor(qhColors(this.dark).primary)
        } else if (cell.isToday) {
          Row()
            .width(26)
            .height(26)
            .borderRadius(13)
            .border({ width: QhBorder.focus, color: qhColors(this.dark).primary })
        }
        Text(`${cell.dayOfMonth}`)
          .fontSize(QhType.labelLargeSize)
          .fontWeight(cell.isSelected || cell.isToday ? QhWeights.semibold : QhWeights.regular)
          .fontColor(cell.isSelected
            ? qhColors(this.dark).onPrimary
            : (cell.inMonth ? qhColors(this.dark).ink : qhColors(this.dark).muted))
      }
      .width('100%')
      .height(28)
      if (cell.inMonth) {
        this.categoryDots(cell)
        Column({ space: 2 }) {
          ForEach(cell.visibleTasks, (task: Task) => {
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
      } else {
        Blank()
      }
    }
    .layoutWeight(1)
    .height('100%')
    .padding({ left: 2, right: 2, top: 2, bottom: 2 })
    .backgroundColor(cell.isSelected ? qhColors(this.dark).primarySoft : qhColors(this.dark).surface)
    .border({ width: 0.5, color: qhColors(this.dark).line })
    .onClick(() => {
      this.onSelectDate(cell.date);
    })
    .accessibilityText(
      `${cell.date}，${cell.tasks.length + this.externalForDate(cell.date).length} 项日程` +
      (cell.tasks.length > 0 ? `，${cell.tasks[0].title}` : '')
    )
  }

  @Builder
  monthWeeks() {
    Column() {
      ForEach(this.monthData.weeks, (week: CalendarWeekData, weekIndex: number) => {
        Row() {
          ForEach(week.cells, (cell: CalendarCellData) => {
            this.monthCell(cell)
          }, (cell: CalendarCellData) => cell.date)
        }
        .width('100%')
        .layoutWeight(1)
      }, (week: CalendarWeekData, index: number) => `${this.monthData.month}-${index}`)
    }
    .width('100%')
    .layoutWeight(1)
  }

  @Builder
  expandedPanel() {
    Column() {
      Row({ space: QhSpacing.xs }) {
        Column({ space: 1 }) {
          Text(formatLongDate(this.expandedDate))
            .fontSize(QhType.titleMediumSize)
            .fontWeight(QhWeights.semibold)
            .fontColor(qhColors(this.dark).ink)
          Text(this.monthData.selectedTasks.length + this.externalForDate(this.expandedDate).length === 0
            ? '这一天还没有安排'
            : `${this.monthData.selectedTasks.length + this.externalForDate(this.expandedDate).length} 项日程`)
            .fontSize(QhType.labelMediumSize)
            .fontColor(qhColors(this.dark).muted)
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        QhTextButton({
          label: '添加',
          dark: this.dark,
          onTap: () => {
            this.onAddTask(this.expandedDate);
          }
        })
        QhIconButton({
          icon: 'close',
          dark: this.dark,
          onTap: () => {
            this.onCloseExpanded();
          }
        })
      }
      .width('100%')
      .height(52)
      .padding({ left: QhSpacing.sm, right: QhSpacing.xxs })
      .border({ width: { bottom: QhBorder.hairline }, color: qhColors(this.dark).line })
      if (this.monthData.selectedTasks.length + this.externalForDate(this.expandedDate).length === 0) {
        Column({ space: QhSpacing.xs }) {
          Text('点“添加”为这一天记下一件事')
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
            ForEach(this.monthData.selectedTasks, (task: Task) => {
              QhTaskRow({
                task: task,
                categories: this.categories,
                today: this.today,
                dark: this.dark,
                showDivider: false,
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
            }, (task: Task) => `${task.id}-${task.completed}-${task.updatedAt}`)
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
    .height(210)
    .backgroundColor(qhColors(this.dark).surface)
  }

  build() {
    Column() {
      this.weekdayHeader()
      Column() {
        this.monthWeeks()
        if (this.expandedDate.length === 0) {
          Row().height(56)
        }
      }
      .width('100%')
      .layoutWeight(1)
      if (this.expandedDate.length > 0) {
        this.expandedPanel()
      }
    }
    .width('100%')
    .height('100%')
    .padding({ left: QhSpacing.xs, right: QhSpacing.xs, top: QhSpacing.xs, bottom: QhSpacing.xs })
    .backgroundColor(qhColors(this.dark).surface)
    .borderRadius(QhRadius.lg)
    .border({ width: QhBorder.hairline, color: qhColors(this.dark).line })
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

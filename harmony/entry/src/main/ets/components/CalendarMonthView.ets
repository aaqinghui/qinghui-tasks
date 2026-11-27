import { monthPageDelta } from '../data/DirectManipulation';
import { qhOrder, qhRole } from '../theme/AppearanceTheme';
import {
  QhControl,
  QhRadius,
  QhSpacing,
  QhType,
  QhWeights,
  qhColors
} from '../theme/QinghuiTheme';
import {
  buildCalendarMonth, shiftMonth,
  CalendarMonthData
} from '../data/CalendarMatrixLogic';
import { CalendarMonthStyle } from '../data/CalendarViewLogic';
import { Task, TaskCategory } from '../data/TaskModels';
import { ExternalCalendarEvent } from '../data/ExternalCalendarModels';
import {
  externalEventsForDate
} from '../data/ExternalCalendarLogic';
import { QhCalendarMonthGrid } from './QhCalendarMonthGrid';
import { QhCalendarSimpleMonthGrid } from './QhCalendarSimpleMonthGrid';
import { QhFloatingActionButton, QhTextButton } from './QhPrimitives';
import { QhTaskRow } from './QhTaskRow';
import { formatLongDate } from '../data/TaskLogic';
import { QhExternalEventRow } from './QhExternalCalendar';

@ComponentV2
export struct CalendarMonthView {
  @Param tasks: Task[] = [];
  @Param externalEvents: ExternalCalendarEvent[] = [];
  @Param categories: TaskCategory[] = [];
  @Param month: string = '';
  @Param selectedDate: string = '';
  @Param expandedDate: string = '';
  @Param pendingCount: number = 0;
  @Param styleMode: string = CalendarMonthStyle.schedule;
  @Param maxTasksPerDay: number = 5;
  @Param maxTitleChars: number = 8;
  @Param calendarTaskFontScale: number = 1;
  @Param today: string = '';
  @Param dark: boolean = false;
  @Event onStyleChange: (style: string) => void = (style: string) => {};
  @Event onShiftMonth: (delta: number) => void = (delta: number) => {};
  @Event onSelectDate: (date: string) => void = (date: string) => {};
  @Event onAnchorDateChange: (date: string) => void = (date: string) => {};
  @Event onToday: () => void = () => {};
  @Event onCloseExpanded: () => void = () => {};
  @Event onAddTask: (date: string) => void = (date: string) => {};
  @Event onEditTask: (task: Task) => void = (task: Task) => {};
  @Event onToggleTask: (task: Task) => void = (task: Task) => {};
  @Event onQuickActions: (task: Task) => void = (_task: Task) => {};
  @Event onSkipTask: (task: Task) => void = (task: Task) => {};
  @Event onOpenExternalEvent: (event: ExternalCalendarEvent) => void =
    (event: ExternalCalendarEvent) => {};

  @Local monthSlot: number = 1;

  @Computed
  get previousMonth(): CalendarMonthData { return buildCalendarMonth(this.tasks, shiftMonth(this.month, -1), '', this.today); }

  @Computed
  get nextMonth(): CalendarMonthData { return buildCalendarMonth(this.tasks, shiftMonth(this.month, 1), '', this.today); }

  private pageData(slot: number): CalendarMonthData {
    const delta = monthPageDelta(slot, this.monthSlot);
    return delta === 0 ? this.monthSnapshot : (delta < 0 ? this.previousMonth : this.nextMonth);
  }

  @Computed
  get monthSnapshot(): CalendarMonthData {
    return buildCalendarMonth(this.tasks, this.month, this.selectedDate, this.today);
  }

  private selectedExternalEvents(): ExternalCalendarEvent[] {
    return externalEventsForDate(this.externalEvents, this.selectedDate);
  }

  private selectedItemCount(): number {
    return this.monthSnapshot.selectedTasks.length + this.selectedExternalEvents().length;
  }

  @Builder
  simpleSelectedDay() {
    Column() {
      Row({ space: QhSpacing.xs }) {
        Column({ space: 1 }) {
          Text(formatLongDate(this.selectedDate))
            .fontSize(QhType.titleSmallSize)
            .fontWeight(QhWeights.semibold)
            .fontColor(qhColors(this.dark).ink)
            .maxLines(1)
          Text(this.selectedItemCount() === 0
            ? '这一天还没有安排'
            : `${this.selectedItemCount()} 项日程`)
            .fontSize(QhType.labelMediumSize)
            .fontColor(qhColors(this.dark).muted)
            .maxLines(1)
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        QhTextButton({
          label: '添加',
          dark: this.dark,
          onTap: () => {
            this.onAddTask(this.selectedDate);
          }
        })
      }
      .width('100%')
      .height(48)
      .padding({ left: QhSpacing.sm, right: QhSpacing.xs })
      .border({ width: { bottom: 1 }, color: qhColors(this.dark).line })
      if (this.selectedItemCount() === 0) {
        Column({ space: QhSpacing.xs }) {
          Text('点“添加”为这一天记下一件事')
            .fontSize(QhType.bodySmallSize)
            .fontColor(qhColors(this.dark).muted)
          QhTextButton({
            label: '添加任务',
            dark: this.dark,
            onTap: () => {
              this.onAddTask(this.selectedDate);
            }
          })
        }
        .layoutWeight(1)
        .width('100%')
        .justifyContent(FlexAlign.Center)
      } else {
        Scroll() {
          Column() {
            ForEach(this.monthSnapshot.selectedTasks, (task: Task) => {
              QhTaskRow({
                onQuickActions: () => { this.onQuickActions(task); },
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
            }, (task: Task) => `simple-${task.id}-${task.completed}-${task.updatedAt}`)
            ForEach(this.selectedExternalEvents(), (event: ExternalCalendarEvent, index: number) => {
              QhExternalEventRow({
                event: event,
                dark: this.dark,
                showDivider: index < this.selectedExternalEvents().length - 1,
                onTap: () => {
                  this.onOpenExternalEvent(event);
                }
              })
            }, (event: ExternalCalendarEvent) =>
              `simple-external-${event.subscriptionId}-${event.calendarId}-${event.id}`)
          }
          .width('100%')
        }
        .layoutWeight(1)
        .width('100%')
        .align(Alignment.TopStart)
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
      }
    }
    .width('100%')
    .layoutWeight(1)
    .backgroundColor(qhColors(this.dark).surface)
  }

  @Builder
  monthPager(simple: boolean) {
    Swiper() {
      ForEach([0, 1, 2], (slot: number) => {
        Column() {
          if (simple) {
        QhCalendarSimpleMonthGrid({
          tasks: this.tasks,
          externalEvents: this.externalEvents,
          categories: this.categories,
          month: this.pageData(slot).month,
          selectedDate: this.selectedDate,
          today: this.today,
          dark: this.dark,
          onSelectDate: (date: string) => {
            this.onAnchorDateChange(date);
          }
        })
          } else {
        QhCalendarMonthGrid({
          monthData: this.pageData(slot),
          externalEvents: this.externalEvents,
          categories: this.categories,
          dark: this.dark,
          today: this.today,
          selectedDate: this.selectedDate,
          expandedDate: slot === this.monthSlot ? this.expandedDate : '',
          maxTasksPerDay: this.maxTasksPerDay,
          maxTitleChars: this.maxTitleChars,
          calendarTaskFontScale: this.calendarTaskFontScale,
          onSelectDate: (date: string) => {
            this.onSelectDate(date);
          },
          onEditTask: (task: Task) => {
            this.onEditTask(task);
          },
          onToggleTask: (task: Task) => {
            this.onToggleTask(task);
          },
          onQuickActions: this.onQuickActions,
          onSkipTask: (task: Task) => {
            this.onSkipTask(task);
          },
          onOpenExternalEvent: (event: ExternalCalendarEvent) => {
            this.onOpenExternalEvent(event);
          },
          onAddTask: (date: string) => {
            this.onAddTask(date);
          },
          onCloseExpanded: () => {
            this.onCloseExpanded();
          }
        })
          }
        }.width('100%').height('100%')
      }, (slot: number) => slot.toString())
    }.id('calendar-month-pager').width('100%').height('100%').index(this.monthSlot).loop(true).indicator(false)
    .disableSwipe(!simple && this.expandedDate.length > 0)
    .displayCount(1).cachedCount(1).onChange((slot: number) => {
      const delta = monthPageDelta(slot, this.monthSlot);
      if (delta !== 0) { this.monthSlot = slot; this.onShiftMonth(delta); }
    })
  }

  @Builder
  simpleMonthBody() {
    Column() {
      Column() {
        this.monthPager(true)
      }
      .width('100%')
      .height(320)
      Column() {
        this.simpleSelectedDay()
      }
      .layoutWeight(1)
      .width('100%')
    }
    .width('100%')
    .height('100%')
    .padding(QhSpacing.xs)
  }

  @Builder
  monthGrid() {
    if (this.styleMode === CalendarMonthStyle.simple) {
      Column() {
        this.simpleMonthBody()
      }
      .layoutWeight(1)
      .width('100%')
    } else {
      Column() {
        this.monthPager(false)
      }
      .layoutWeight(1)
      .width('100%')
    }
  }

  build() {
    Stack({ alignContent: Alignment.BottomEnd }) {
      Column() {
        ForEach(qhOrder('calendar'), (slot: string) => {
          if (slot === 'summary') {
            if (qhOrder('calendar')[0] !== 'summary') {
              Text(`${this.styleMode === CalendarMonthStyle.simple ? '简约月历' : '日程月历'} · ${this.pendingCount} 项待完成`)
                .width('100%')
                .fontSize(QhType.labelMediumSize)
                .fontColor(qhColors(this.dark).mutedStrong)
                .padding({ left: QhSpacing.sm, right: QhSpacing.sm,
                  top: qhRole('calendar', 'heading').gap, bottom: qhRole('calendar', 'heading').gap })
            }
          } else {
            this.monthGrid()
          }
        }, (slot: string) => slot)
      }
      .width('100%')
      .height('100%')
      if (this.styleMode === CalendarMonthStyle.schedule && this.expandedDate.length === 0) {
        QhFloatingActionButton({
          dark: this.dark,
          onTap: () => {
            this.onAddTask(this.selectedDate);
          }
        })
          .margin({
            right: QhSpacing.md,
            bottom: QhSpacing.md
          })
      }
    }
    .width('100%')
    .height('100%')
  }
}

import {
  QhControl,
  QhRadius,
  QhSpacing,
  QhType,
  QhWeights,
  qhColors
} from '../theme/QinghuiTheme';
import {
  buildCalendarMonth,
  CalendarMonthData
} from '../data/CalendarMatrixLogic';
import { CalendarMonthStyle } from '../data/CalendarViewLogic';
import { Task, TaskCategory } from '../data/TaskModels';
import { ExternalCalendarEvent } from '../data/ExternalCalendarModels';
import {
  externalEventCountForMonth,
  externalEventsForDate
} from '../data/ExternalCalendarLogic';
import { QhCalendarMonthGrid } from './QhCalendarMonthGrid';
import { QhCalendarSimpleMonthGrid } from './QhCalendarSimpleMonthGrid';
import { QhFloatingActionButton, QhIconButton, QhTextButton } from './QhPrimitives';
import { QhTaskRow } from './QhTaskRow';
import { formatLongDate } from '../data/TaskLogic';
import { QhEmptyState } from './QhBusiness';
import { QhExternalEventRow } from './QhExternalCalendar';

@ComponentV2
export struct CalendarMonthView {
  @Param tasks: Task[] = [];
  @Param externalEvents: ExternalCalendarEvent[] = [];
  @Param categories: TaskCategory[] = [];
  @Param month: string = '';
  @Param selectedDate: string = '';
  @Param expandedDate: string = '';
  @Param styleMode: string = CalendarMonthStyle.schedule;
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
  @Event onSkipTask: (task: Task) => void = (task: Task) => {};
  @Event onOpenExternalEvent: (event: ExternalCalendarEvent) => void =
    (event: ExternalCalendarEvent) => {};

  private monthData(): CalendarMonthData {
    return buildCalendarMonth(this.tasks, this.month, this.selectedDate, this.today);
  }

  private externalMonthCount(): number {
    return externalEventCountForMonth(this.externalEvents, this.month);
  }

  private totalMonthItems(): number {
    return this.monthData().totalTasks + this.externalMonthCount();
  }

  private selectedExternalEvents(): ExternalCalendarEvent[] {
    return externalEventsForDate(this.externalEvents, this.selectedDate);
  }

  private selectedItemCount(): number {
    return this.monthData().selectedTasks.length + this.selectedExternalEvents().length;
  }

  @Builder
  monthHeader() {
    Row({ space: QhSpacing.xs }) {
      QhIconButton({
        icon: 'chevron_left',
        label: '上个月',
        dark: this.dark,
        onTap: () => {
          this.onShiftMonth(-1);
        }
      })
      Column({ space: 1 }) {
        Text(this.monthData().title)
          .fontSize(QhType.titleLargeSize)
          .minFontSize(13)
          .maxFontSize(QhType.titleLargeSize)
          .fontWeight(QhWeights.semibold)
          .fontColor(qhColors(this.dark).ink)
          .maxLines(1)
        Text(this.totalMonthItems() === 0
          ? '本月暂无日程'
          : `本月 ${this.totalMonthItems()} 项日程`)
          .fontSize(QhType.labelMediumSize)
          .fontColor(qhColors(this.dark).muted)
          .maxLines(1)
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Center)
      QhTextButton({
        label: this.styleMode === CalendarMonthStyle.schedule ? '简约' : '日程',
        dark: this.dark,
        onTap: () => {
          this.onStyleChange(this.styleMode === CalendarMonthStyle.schedule
            ? CalendarMonthStyle.simple
            : CalendarMonthStyle.schedule);
        }
      })
      QhTextButton({
        label: '今天',
        dark: this.dark,
        onTap: () => {
          this.onToday();
        }
      })
      QhIconButton({
        icon: 'chevron_right',
        label: '下个月',
        dark: this.dark,
        onTap: () => {
          this.onShiftMonth(1);
        }
      })
    }
    .width('100%')
    .height(48)
    .padding({ left: QhSpacing.xxs, right: QhSpacing.xxs })
    .alignItems(VerticalAlign.Center)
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
            ForEach(this.monthData().selectedTasks, (task: Task) => {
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
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
      }
    }
    .width('100%')
    .height(210)
    .backgroundColor(qhColors(this.dark).surface)
  }

  @Builder
  simpleMonthBody() {
    Column({ space: QhSpacing.xs }) {
      Column() {
        QhCalendarSimpleMonthGrid({
          tasks: this.tasks,
          externalEvents: this.externalEvents,
          categories: this.categories,
          month: this.month,
          selectedDate: this.selectedDate,
          today: this.today,
          dark: this.dark,
          onSelectDate: (date: string) => {
            this.onAnchorDateChange(date);
          },
          onShiftMonth: (delta: number) => {
            this.onShiftMonth(delta);
          }
        })
      }
      .layoutWeight(1)
      .width('100%')
      this.simpleSelectedDay()
    }
    .width('100%')
    .height('100%')
  }

  build() {
    Stack({ alignContent: Alignment.BottomEnd }) {
      Column({ space: QhSpacing.xs }) {
        this.monthHeader()
        if (this.totalMonthItems() === 0) {
          QhEmptyState({
            dark: this.dark,
            title: '这个月没有安排',
            body: '轻触日期，或使用右下角按钮添加一项日程。',
            iconKind: 'calendar',
            emptyHeight: 180
          })
        }
        if (this.styleMode === CalendarMonthStyle.simple) {
          Column() {
            this.simpleMonthBody()
          }
          .layoutWeight(1)
          .width('100%')
        } else {
          Column() {
            QhCalendarMonthGrid({
              monthData: this.monthData(),
              externalEvents: this.externalEvents,
              categories: this.categories,
              dark: this.dark,
              today: this.today,
              expandedDate: this.expandedDate,
              onSelectDate: (date: string) => {
                this.onSelectDate(date);
              },
              onShiftMonth: (delta: number) => {
                this.onShiftMonth(delta);
              },
              onEditTask: (task: Task) => {
                this.onEditTask(task);
              },
              onToggleTask: (task: Task) => {
                this.onToggleTask(task);
              },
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
          .layoutWeight(1)
          .width('100%')
          .backgroundColor(qhColors(this.dark).surface)
          .borderRadius(QhRadius.lg)
        }
      }
      .width('100%')
      .height('100%')
      .padding({
        left: QhSpacing.sm,
        right: QhSpacing.sm,
        top: QhSpacing.xs,
        bottom: QhSpacing.xs
      })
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

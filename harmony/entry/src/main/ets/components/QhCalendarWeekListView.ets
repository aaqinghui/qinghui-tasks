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
  buildCalendarAgenda,
  CalendarAgendaDay
} from '../data/CalendarViewLogic';
import { Task, TaskCategory } from '../data/TaskModels';
import { ExternalCalendarEvent } from '../data/ExternalCalendarModels';
import { externalEventsForDate } from '../data/ExternalCalendarLogic';
import { formatLongDate } from '../data/TaskLogic';
import { QhEmptyState } from './QhBusiness';
import { QhFloatingActionButton } from './QhPrimitives';
import { QhTaskRow } from './QhTaskRow';
import { QhExternalEventRow } from './QhExternalCalendar';

@ComponentV2
export struct QhCalendarWeekListView {
  @Param tasks: Task[] = [];
  @Param externalEvents: ExternalCalendarEvent[] = [];
  @Param categories: TaskCategory[] = [];
  @Param dates: string[] = [];
  @Param today: string = '';
  @Param categoryId: string = 'all';
  @Param dark: boolean = false;
  @Event onShiftPage: (delta: number) => void = (delta: number) => {};
  @Event onAddTask: (date: string, time: string) => void =
    (date: string, time: string) => {};
  @Event onEditTask: (task: Task) => void = (task: Task) => {};
  @Event onToggleTask: (task: Task) => void = (task: Task) => {};
  @Event onQuickActions: (task: Task) => void = (_task: Task) => {};
  @Event onSkipTask: (task: Task) => void = (task: Task) => {};
  @Event onOpenExternalEvent: (event: ExternalCalendarEvent) => void =
    (event: ExternalCalendarEvent) => {};
  @Local swipeOffset: number = 0;
  @Local swipeActive: boolean = false;

  private agenda(): CalendarAgendaDay[] {
    return buildCalendarAgenda(this.tasks, this.dates, this.today, this.categoryId).days;
  }

  private dayTasks(day: CalendarAgendaDay): Task[] {
    const result: Task[] = [];
    const append = (task: Task): void => {
      const exists = result.some((candidate: Task) =>
        candidate.id === task.id &&
        candidate.scheduleDate === task.scheduleDate &&
        candidate.repeatInstanceDate === task.repeatInstanceDate);
      if (!exists) {
        result.push(task);
      }
    };
    day.allDayTasks.forEach((task: Task) => {
      append(task);
    });
    day.timedTasks.forEach((item) => {
      append(item.task);
    });
    return result;
  }

  private externalForDate(date: string): ExternalCalendarEvent[] {
    return externalEventsForDate(this.externalEvents, date);
  }

  private groupCount(day: CalendarAgendaDay): number {
    return this.dayTasks(day).length + this.externalForDate(day.date).length;
  }

  private totalItems(): number {
    let total = 0;
    this.agenda().forEach((day: CalendarAgendaDay) => {
      total += this.groupCount(day);
    });
    return total;
  }

  private finishSwipe(offset: number): void {
    this.swipeActive = false;
    this.swipeOffset = 0;
    if (Math.abs(offset) >= 54) {
      this.onShiftPage(offset < 0 ? 1 : -1);
    }
  }

  @Builder
  groupCard(day: CalendarAgendaDay) {
    Column() {
      Row() {
        Text(day.date === this.today ? '今天' : formatLongDate(day.date))
          .layoutWeight(1)
          .fontSize(QhType.titleSmallSize)
          .fontWeight(QhWeights.semibold)
          .fontColor(qhColors(this.dark).ink)
          .maxLines(1)
        Text(`${this.groupCount(day)}`)
          .fontSize(QhType.labelMediumSize)
          .fontColor(qhColors(this.dark).muted)
      }
      .width('100%')
      .constraintSize({ minHeight: 40 })
      .padding({ left: QhSpacing.sm, right: QhSpacing.sm })
      .alignItems(VerticalAlign.Center)
      Row()
        .width('100%')
        .height(QhBorder.hairline)
        .backgroundColor(qhColors(this.dark).line)
      ForEach(this.dayTasks(day), (task: Task) => {
        QhTaskRow({
          onQuickActions: () => { this.onQuickActions(task); },
          task: task,
          categories: this.categories,
          today: this.today,
          dark: this.dark,
          showDivider: true,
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
      }, (task: Task) => `week-list-${day.date}-${task.id}-${task.completed}-${task.updatedAt}`)
      ForEach(this.externalForDate(day.date),
        (event: ExternalCalendarEvent, index: number) => {
          QhExternalEventRow({
            event: event,
            dark: this.dark,
            showDivider: index < this.externalForDate(day.date).length - 1,
            onTap: () => {
              this.onOpenExternalEvent(event);
            }
          })
        }, (event: ExternalCalendarEvent) =>
          `week-list-external-${day.date}-${event.subscriptionId}-${event.calendarId}-${event.id}`)
    }
    .width('100%')
    .backgroundColor(qhColors(this.dark).surface)
    .border({ width: QhBorder.hairline, color: qhColors(this.dark).line })
    .borderRadius(QhRadius.lg)
    .clip(true)
  }

  @Builder
  listBody() {
    Scroll() {
      Column({ space: QhSpacing.sm }) {
        ForEach(this.agenda(), (day: CalendarAgendaDay) => {
          this.groupCard(day)
        }, (day: CalendarAgendaDay) => `week-group-${day.date}`)
        Row().height(96)
      }
      .width('100%')
      .constraintSize({ minHeight: '100%' })
      .justifyContent(this.totalItems() === 0 ? FlexAlign.Center : FlexAlign.Start)
      .padding({
        left: QhSpacing.sm,
        right: QhSpacing.sm,
        top: QhSpacing.xs,
        bottom: QhSpacing.xs
      })
    }
    .width('100%')
    .height('100%')
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
  }

  build() {
    Stack({ alignContent: Alignment.BottomEnd }) {
      Column() {
        if (this.totalItems() === 0) {
          Column() {
            QhEmptyState({
              dark: this.dark,
              title: '这一周没有安排',
              body: '轻触右下角的 +，为这一周留出时间。',
              iconKind: 'event_note',
              emptyHeight: 260
            })
          }
          .layoutWeight(1)
          .width('100%')
        } else {
          Column() {
            this.listBody()
          }
          .layoutWeight(1)
          .width('100%')
        }
      }
      .width('100%')
      .height('100%')
      .translate({ x: this.swipeOffset })
      .animation({
        duration: this.swipeActive ? 0 : QhMotion.standardMs,
        curve: Curve.EaseOut
      })
      QhFloatingActionButton({
        dark: this.dark,
        onTap: () => {
          this.onAddTask(this.dates.length > 0 ? this.dates[0] : this.today, '');
        }
      })
        .margin({ right: QhSpacing.md, bottom: QhSpacing.md })
    }
    .width('100%')
    .height('100%')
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

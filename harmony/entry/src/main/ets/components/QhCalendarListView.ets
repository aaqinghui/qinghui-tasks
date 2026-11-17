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
  buildCalendarListGroups,
  CalendarListGroup,
  monthEnd,
  monthStart
} from '../data/CalendarViewLogic';
import { Task, TaskCategory } from '../data/TaskModels';
import { ExternalCalendarEvent } from '../data/ExternalCalendarModels';
import { externalEventsForDate } from '../data/ExternalCalendarLogic';
import { QhEmptyState } from './QhBusiness';
import { QhFloatingActionButton } from './QhPrimitives';
import { QhTaskRow } from './QhTaskRow';
import { QhExternalEventRow } from './QhExternalCalendar';

@ComponentV2
export struct QhCalendarListView {
  @Param tasks: Task[] = [];
  @Param externalEvents: ExternalCalendarEvent[] = [];
  @Param categories: TaskCategory[] = [];
  @Param month: string = '';
  @Param selectedDate: string = '';
  @Param today: string = '';
  @Param categoryId: string = 'all';
  @Param dark: boolean = false;
  @Event onShiftMonth: (delta: number) => void = (delta: number) => {};
  @Event onToday: () => void = () => {};
  @Event onAddTask: (date: string) => void = (date: string) => {};
  @Event onEditTask: (task: Task) => void = (task: Task) => {};
  @Event onToggleTask: (task: Task) => void = (task: Task) => {};
  @Event onSkipTask: (task: Task) => void = (task: Task) => {};
  @Event onOpenExternalEvent: (event: ExternalCalendarEvent) => void =
    (event: ExternalCalendarEvent) => {};
  @Local swipeOffset: number = 0;
  @Local swipeActive: boolean = false;

  private groups(): CalendarListGroup[] {
    return buildCalendarListGroups(this.tasks, this.month, this.categoryId);
  }

  private groupDates(): string[] {
    const dates: string[] = [];
    this.groups().forEach((group: CalendarListGroup) => {
      dates.push(group.date);
    });
    const start = monthStart(this.month);
    const end = monthEnd(this.month);
    const scoped = this.externalEvents.filter((event: ExternalCalendarEvent) =>
      event.startDate <= end && event.endDate >= start);
    scoped.forEach((event: ExternalCalendarEvent) => {
      const first = event.startDate > start ? event.startDate : start;
      const last = event.endDate < end ? event.endDate : end;
      let cursor = first;
      while (cursor <= last) {
        if (dates.indexOf(cursor) < 0 && externalEventsForDate(scoped, cursor).length > 0) {
          dates.push(cursor);
        }
        cursor = this.nextDate(cursor);
      }
    });
    dates.sort();
    return dates;
  }

  private nextDate(date: string): string {
    const value = new Date(`${date}T12:00:00Z`);
    value.setUTCDate(value.getUTCDate() + 1);
    return value.toISOString().substring(0, 10);
  }

  private taskGroup(date: string): CalendarListGroup {
    const found = this.groups().find((group: CalendarListGroup) => group.date === date);
    if (found !== undefined) {
      return found;
    }
    const fallback = new CalendarListGroup();
    fallback.date = date;
    fallback.label = date;
    return fallback;
  }

  private externalForDate(date: string): ExternalCalendarEvent[] {
    return externalEventsForDate(this.externalEvents, date);
  }

  private groupCount(date: string): number {
    return this.taskGroup(date).tasks.length + this.externalForDate(date).length;
  }

  private totalItems(): number {
    let count = 0;
    const dates = this.groupDates();
    for (let index = 0; index < dates.length; index += 1) {
      count += this.groupCount(dates[index]);
    }
    return count;
  }

  private finishSwipe(offset: number): void {
    this.swipeActive = false;
    this.swipeOffset = 0;
    if (Math.abs(offset) >= 54) {
      this.onShiftMonth(offset < 0 ? 1 : -1);
    }
  }

  @Builder
  groupCard(date: string) {
    Column() {
      Row() {
        Text(this.taskGroup(date).label)
          .layoutWeight(1)
          .fontSize(QhType.titleSmallSize)
          .fontWeight(QhWeights.semibold)
          .fontColor(qhColors(this.dark).ink)
          .maxLines(1)
        Text(`${this.groupCount(date)}`)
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
      ForEach(this.taskGroup(date).tasks, (task: Task, index: number) => {
        QhTaskRow({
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
      }, (task: Task) => `list-${date}-${task.id}-${task.completed}-${task.updatedAt}`)
      ForEach(this.externalForDate(date), (event: ExternalCalendarEvent, index: number) => {
        QhExternalEventRow({
          event: event,
          dark: this.dark,
          showDivider: index < this.externalForDate(date).length - 1,
          onTap: () => {
            this.onOpenExternalEvent(event);
          }
        })
      }, (event: ExternalCalendarEvent) =>
        `external-${date}-${event.subscriptionId}-${event.calendarId}-${event.id}`)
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
        ForEach(this.groupDates(), (date: string) => {
          this.groupCard(date)
        }, (date: string) => `${date}-${this.groupCount(date)}`)
        Row().height(96)
      }
      .width('100%')
      .constraintSize({ minHeight: '100%' })
      .justifyContent(this.groupDates().length === 0 ? FlexAlign.Center : FlexAlign.Start)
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
      Column({ space: QhSpacing.xs }) {
        if (this.groupDates().length === 0) {
          Column() {
            QhEmptyState({
              dark: this.dark,
              title: '这个月没有安排',
              body: '切换月份，或为选中的日期添加一项任务；外部日历也会显示在这里。',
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
      .layoutWeight(1)
      .width('100%')
      .padding({ left: QhSpacing.xs, right: QhSpacing.xs })
      .translate({ x: this.swipeOffset })
      .animation({ duration: this.swipeActive ? 0 : QhMotion.standardMs, curve: Curve.EaseOut })
      QhFloatingActionButton({
        dark: this.dark,
        onTap: () => {
          this.onAddTask(this.selectedDate);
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

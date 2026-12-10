// List/week calendar view with horizontal swipe paging. A swipe shifts the range only
// after passing QhControlPolicy.calendarPagerSwipe, and the pan accepts only horizontal
// direction so vertical list scrolling is unaffected. Android mirror:
// design/QhCalendarList.kt + QhCalendarSelectedDayTasks.kt.
import { QhControlPolicy } from '../interaction/QhControlPolicy';
import { qhOrder, qhRole } from '../theme/AppearanceTheme';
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
  buildCalendarListData,
  CalendarListData,
  CalendarListGroup,
  calendarRangeDates,
  CalendarViewMode
} from '../data/CalendarViewLogic';
import { CompletedTasksMode, Task, TaskCategory } from '../data/TaskModels';
import { ExternalCalendarEvent } from '../data/ExternalCalendarModels';
import { externalEventsForDate } from '../data/ExternalCalendarLogic';
import { QhEmptyState, QhSectionHeader } from './QhBusiness';
import { QhFloatingActionButton } from './QhPrimitives';
import { QhTaskRow } from './QhTaskRow';
import { QhExternalEventRow } from './QhExternalCalendar';

@ComponentV2
export struct QhCalendarListView {
  @Param week: boolean = false;
  @Param tasks: Task[] = [];
  @Param externalEvents: ExternalCalendarEvent[] = [];
  @Param categories: TaskCategory[] = [];
  @Param selectedDate: string = '';
  @Param today: string = '';
  @Param categoryId: string = 'all';
  @Param completedMode: string = CompletedTasksMode.collapse;
  @Param dark: boolean = false;
  @Event onSelectDate: (date: string) => void = (date: string) => {};
  @Event onShiftRange: (delta: number) => void = (delta: number) => {};
  @Event onToday: () => void = () => {};
  @Event onAddTask: (date: string) => void = (date: string) => {};
  @Event onEditTask: (task: Task) => void = (task: Task) => {};
  @Event onToggleTask: (task: Task) => void = (task: Task) => {};
  @Event onQuickActions: (task: Task) => void = (_task: Task) => {};
  @Event onSkipTask: (task: Task) => void = (task: Task) => {};
  @Event onOpenExternalEvent: (event: ExternalCalendarEvent) => void =
    (event: ExternalCalendarEvent) => {};
  @Local swipeOffset: number = 0;
  @Local swipeActive: boolean = false;
  @Local completedExpanded: boolean = false;
  private scroller: Scroller = new Scroller();
  private weekLabels: string[] = ['一', '二', '三', '四', '五', '六', '日'];

  aboutToAppear(): void {
    this.completedExpanded = this.completedMode === CompletedTasksMode.show;
  }

  @Monitor('selectedDate')
  onSelectedDateChanged(): void {
    this.completedExpanded = this.completedMode === CompletedTasksMode.show;
    this.scroller.scrollTo({ xOffset: 0, yOffset: 0 });
  }

  private rangeDates(): string[] {
    return calendarRangeDates(this.selectedDate, this.week ? CalendarViewMode.week : CalendarViewMode.list);
  }

  private startDate(): string {
    const dates = this.rangeDates();
    return dates.length > 0 ? dates[0] : this.selectedDate;
  }

  private endDate(): string {
    const dates = this.rangeDates();
    return dates.length > 0 ? dates[dates.length - 1] : this.selectedDate;
  }

  @Computed
  get listData(): CalendarListData {
    return buildCalendarListData(
      this.tasks,
      this.startDate(),
      this.endDate(),
      this.categoryId,
      this.completedMode === CompletedTasksMode.hide
    );
  }

  @Computed
  get groupDates(): string[] {
    const data = this.listData;
    const dates: string[] = [];
    data.groups.forEach((group: CalendarListGroup) => {
      dates.push(group.date);
    });
    this.rangeDates().forEach((date: string) => {
      if (this.externalForDate(date).length > 0 && dates.indexOf(date) < 0) {
        dates.push(date);
      }
    });
    dates.sort();
    return dates;
  }

  private taskGroup(date: string): CalendarListGroup {
    const found = this.listData.groups.find((group: CalendarListGroup) =>
      group.date === date);
    if (found !== undefined) {
      return found;
    }
    const fallback = new CalendarListGroup();
    fallback.date = date;
    fallback.label = this.groupLabel(date);
    return fallback;
  }

  private groupLabel(date: string): string {
    if (date === this.today) {
      return '今天';
    }
    const tomorrow = new Date(`${this.today}T12:00:00Z`);
    tomorrow.setUTCDate(tomorrow.getUTCDate() + 1);
    if (date === tomorrow.toISOString().substring(0, 10)) {
      return '明天';
    }
    const labels: string[] = ['星期日', '星期一', '星期二', '星期三', '星期四', '星期五', '星期六'];
    const value = new Date(`${date}T12:00:00Z`);
    return `${Number(date.substring(5, 7))}月${Number(date.substring(8, 10))}日 ${labels[value.getUTCDay()]}`;
  }

  private weekdayLabel(date: string): string {
    const value = new Date(`${date}T12:00:00Z`);
    return this.weekLabels[(value.getUTCDay() + 6) % 7];
  }

  private dayNumber(date: string): string {
    return `${Number(date.substring(8, 10))}`;
  }

  private externalForDate(date: string): ExternalCalendarEvent[] {
    return externalEventsForDate(this.externalEvents, date);
  }

  private hasTasksOnDate(date: string): boolean {
    return this.listData.taskDates.indexOf(date) >= 0;
  }

  private groupCount(date: string): number {
    return this.taskGroup(date).tasks.length + this.externalForDate(date).length;
  }

  private visibleCompleted(): boolean {
    if (this.completedMode === CompletedTasksMode.hide) {
      return false;
    }
    return this.completedMode === CompletedTasksMode.show || this.completedExpanded;
  }

  // Reset the drag offset before reporting the shift: the range is replaced in place, so
  // the spring-back must animate toward zero instead of carrying the finger offset into
  // the newly rendered days.
  private finishSwipe(offset: number): void {
    this.swipeActive = false;
    this.swipeOffset = 0;
    if (Math.abs(offset) >= QhControlPolicy.calendarPagerSwipe) {
      this.onShiftRange(offset < 0 ? 1 : -1);
    }
  }

  @Builder
  dateStrip() {
    Row({ space: 6 }) {
      ForEach(this.rangeDates(), (date: string) => {
        Column({ space: 1 }) {
          Text(this.weekdayLabel(date))
            .fontSize(QhType.labelMediumSize)
            .lineHeight(QhType.labelMediumLine)
            .fontColor(date === this.selectedDate
              ? qhColors(this.dark).onPrimary
              : qhColors(this.dark).muted)
            .maxLines(1)
          Text(this.dayNumber(date))
            .fontSize(QhType.bodyLargeSize)
            .lineHeight(QhType.bodyLargeLine)
            .fontWeight(QhWeights.semibold)
            .fontColor(date === this.selectedDate
              ? qhColors(this.dark).onPrimary
              : qhColors(this.dark).ink)
            .maxLines(1)
          Row()
            .width(3)
            .height(3)
            .borderRadius(2)
            .backgroundColor(this.hasTasksOnDate(date) || this.externalForDate(date).length > 0
              ? (date === this.selectedDate
                ? qhColors(this.dark).onPrimary
                : qhColors(this.dark).primary)
              : qhColors(this.dark).transparent)
        }
        .layoutWeight(1)
        .constraintSize({ minHeight: 58 })
        .justifyContent(FlexAlign.Center)
        .borderRadius(QhRadius.lg)
        .backgroundColor(date === this.selectedDate
          ? qhColors(this.dark).primary
          : qhColors(this.dark).transparent)
        .onClick(() => {
          this.onSelectDate(date);
        })
        .accessibilityText(this.groupLabel(date))
      }, (date: string) => date)
    }
    .width('100%')
    .padding({ left: QhSpacing.sm, right: QhSpacing.sm, top: QhSpacing.xxs, bottom: QhSpacing.xxs })
    .backgroundColor(qhColors(this.dark).surface)
    .border({
      width: { bottom: QhBorder.hairline },
      color: qhColors(this.dark).line
    })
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
      ForEach(this.taskGroup(date).tasks, (task: Task) => {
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
      }, (task: Task) => `list-${date}-${task.id}-${task.repeatInstanceDate}-${task.completed}-${task.updatedAt}`)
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
  completedSection() {
    Column() {
      QhSectionHeader({
        title: '已完成',
        count: this.listData.completed.length,
        accentTone: 'green',
        expanded: this.visibleCompleted(),
        collapsible: this.completedMode === CompletedTasksMode.collapse,
        dark: this.dark,
        onToggle: () => {
          this.completedExpanded = !this.completedExpanded;
        }
      })
      if (this.visibleCompleted()) {
        Column() {
          ForEach(this.listData.completed, (task: Task, index: number) => {
            QhTaskRow({
              onQuickActions: () => { this.onQuickActions(task); },
              task: task,
              categories: this.categories,
              today: this.today,
              dark: this.dark,
              showDivider: index < this.listData.completed.length - 1,
              onToggle: () => {
                this.onToggleTask(task);
              },
              onTap: () => {
                this.onEditTask(task);
              }
            })
          }, (task: Task) => `list-done-${task.id}-${task.updatedAt}`)
        }
        .width('100%')
      }
    }
    .width('100%')
    .backgroundColor(qhColors(this.dark).surface)
    .borderRadius(QhRadius.lg)
    .clip(true)
  }

  @Builder
  listBody() {
    Scroll(this.scroller) {
      Column({ space: QhSpacing.sm }) {
        ForEach(this.groupDates.filter((date: string) => date < this.selectedDate), (date: string) => {
          this.groupCard(date)
        }, (date: string) => `${date}-${this.groupCount(date)}`)
        ForEach(qhOrder('agenda'), (slot: string) => {
          ForEach(this.groupDates.filter((date: string) => slot === 'thursday' ? date === this.selectedDate :
            date > this.selectedDate), (date: string) => {
            this.groupCard(date)
          }, (date: string) => `${date}-${this.groupCount(date)}`)
        }, (slot: string) => slot)
        if (this.listData.completed.length > 0 && this.completedMode !== CompletedTasksMode.hide) {
          this.completedSection()
        }
        Row().height(96)
      }
      .width('100%')
      .constraintSize({ minHeight: '100%' })
      .justifyContent(this.groupDates.length === 0 &&
        this.listData.completed.length === 0 ? FlexAlign.Center : FlexAlign.Start)
      .padding({
        left: QhSpacing.sm,
        right: QhSpacing.sm,
        top: QhSpacing.xs,
        bottom: QhSpacing.xs
      })
    }
    .layoutWeight(1)
    .width('100%')
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
  }

  build() {
    Stack({ alignContent: Alignment.BottomEnd }) {
      Column({ space: 0 }) {
        if (!this.week) { this.dateStrip() }
        if (this.groupDates.length === 0 &&
          (this.listData.completed.length === 0 ||
            this.completedMode === CompletedTasksMode.hide)) {
          Column() {
            QhEmptyState({
              dark: this.dark,
              title: this.week ? '这一周没有安排' : '这段时间没有安排',
              body: '切换日期，或为选中的日期添加一项任务；外部日历也会显示在这里。',
              iconKind: 'event_note',
              emptyHeight: 260
            })
          }
          .layoutWeight(1)
          .width('100%')
        } else {
          this.listBody()
        }
      }
      .width('100%')
      .height('100%')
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
      PanGesture({ fingers: 1, direction: PanDirection.Horizontal, distance: QhControlPolicy.calendarPan })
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

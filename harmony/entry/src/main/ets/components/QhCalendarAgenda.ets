import {
  QhBorder,
  QhMotion,
  QhRadius,
  QhSpacing,
  QhType,
  QhWeights,
  qhColors,
  qhWithAlpha
} from '../theme/QinghuiTheme';
import {
  buildCalendarAgenda,
  CalendarAgendaData,
  CalendarAgendaDay,
  CalendarAgendaTask,
  calendarRangeLabel,
  clockFromMinutes
} from '../data/CalendarViewLogic';
import { Task, TaskCategory } from '../data/TaskModels';
import {
  ExternalAgendaData,
  ExternalCalendarEvent,
  ExternalTimedOccurrence
} from '../data/ExternalCalendarModels';
import {
  buildExternalAgenda,
  externalEventIdentity,
  externalEventTimeLabel
} from '../data/ExternalCalendarLogic';
import {
  QhFloatingActionButton,
  QhIconButton,
  QhTextButton
} from './QhPrimitives';

const HOUR_HEIGHT: number = 64;
const TIME_LABEL_WIDTH: number = 64;

@ComponentV2
export struct QhCalendarAgenda {
  @Param tasks: Task[] = [];
  @Param externalEvents: ExternalCalendarEvent[] = [];
  @Param categories: TaskCategory[] = [];
  @Param dates: string[] = [];
  @Param today: string = '';
  @Param categoryId: string = 'all';
  @Param dark: boolean = false;
  @Event onShiftPage: (delta: number) => void = (delta: number) => {};
  @Event onToday: () => void = () => {};
  @Event onSelectDate: (date: string) => void = (date: string) => {};
  @Event onAddTask: (date: string, time: string) => void =
    (date: string, time: string) => {};
  @Event onEditTask: (task: Task) => void = (task: Task) => {};
  @Event onOpenExternalEvent: (event: ExternalCalendarEvent) => void =
    (event: ExternalCalendarEvent) => {};
  @Local scroller: Scroller = new Scroller();
  @Local swipeOffset: number = 0;
  @Local swipeActive: boolean = false;
  @Local currentMinute: number = new Date().getHours() * 60 + new Date().getMinutes();
  private refreshTimer: number = -1;
  private scrolled: boolean = false;

  aboutToAppear(): void {
    this.currentMinute = new Date().getHours() * 60 + new Date().getMinutes();
    this.refreshTimer = setInterval(() => {
      this.currentMinute = new Date().getHours() * 60 + new Date().getMinutes();
    }, 60000);
    setTimeout(() => {
      if (!this.scrolled) {
        this.scrolled = true;
        this.scroller.scrollTo({ xOffset: 0, yOffset: this.initialScrollOffset() });
      }
    }, 120);
  }

  aboutToDisappear(): void {
    if (this.refreshTimer >= 0) {
      clearInterval(this.refreshTimer);
      this.refreshTimer = -1;
    }
  }

  private agenda(): CalendarAgendaData {
    return buildCalendarAgenda(this.tasks, this.dates, this.today, this.categoryId);
  }

  private externalAgenda(): ExternalAgendaData {
    return buildExternalAgenda(this.externalEvents, this.dates);
  }

  private totalItems(): number {
    return this.agenda().totalTasks + this.externalAgenda().totalEvents;
  }

  private initialScrollOffset(): number {
    if (this.dates.indexOf(this.today) >= 0) {
      return Math.max(0, this.currentMinute / 60 * HOUR_HEIGHT - 180);
    }
    const data = this.agenda();
    let earliest = 8 * 60;
    for (let dayIndex = 0; dayIndex < data.days.length; dayIndex += 1) {
      const timed = data.days[dayIndex].timedTasks;
      if (timed.length > 0) {
        earliest = Math.min(earliest, timed[0].startMinutes);
      }
    }
    const external = this.externalAgenda();
    for (let dayIndex = 0; dayIndex < external.days.length; dayIndex += 1) {
      const timed = external.days[dayIndex].timedEvents;
      if (timed.length > 0) {
        earliest = Math.min(earliest, timed[0].startMinutes);
      }
    }
    return Math.max(0, earliest / 60 * HOUR_HEIGHT - 120);
  }

  private categoryColor(categoryId: string): string {
    for (let index = 0; index < this.categories.length; index += 1) {
      if (this.categories[index].id === categoryId) {
        return this.categories[index].color;
      }
    }
    return qhColors(this.dark).primary;
  }

  private allDayTaskCount(): number {
    const days = this.agenda().days;
    let count = 0;
    for (let index = 0; index < days.length; index += 1) {
      if (days[index].allDayTasks.length > 0) {
        count = Math.max(count, Math.min(3, days[index].allDayTasks.length));
      }
    }
    return count;
  }

  private externalAllDayEvents(): ExternalCalendarEvent[] {
    const result: ExternalCalendarEvent[] = [];
    const seen: Record<string, boolean> = {};
    const days = this.externalAgenda().days;
    for (let dayIndex = 0; dayIndex < days.length; dayIndex += 1) {
      const events = days[dayIndex].allDayEvents;
      for (let eventIndex = 0; eventIndex < events.length; eventIndex += 1) {
        const key = externalEventIdentity(events[eventIndex]);
        if (seen[key] !== true) {
          seen[key] = true;
          result.push(events[eventIndex]);
        }
      }
    }
    return result.slice(0, 3);
  }

  private externalAllDayStartIndex(event: ExternalCalendarEvent): number {
    const days = this.externalAgenda().days;
    for (let index = 0; index < days.length; index += 1) {
      for (let eventIndex = 0; eventIndex < days[index].allDayEvents.length; eventIndex += 1) {
        if (externalEventIdentity(days[index].allDayEvents[eventIndex]) ===
          externalEventIdentity(event)) {
          return index;
        }
      }
    }
    return 0;
  }

  private externalAllDayEndIndex(event: ExternalCalendarEvent): number {
    const days = this.externalAgenda().days;
    for (let index = days.length - 1; index >= 0; index -= 1) {
      for (let eventIndex = 0; eventIndex < days[index].allDayEvents.length; eventIndex += 1) {
        if (externalEventIdentity(days[index].allDayEvents[eventIndex]) ===
          externalEventIdentity(event)) {
          return index;
        }
      }
    }
    return this.externalAllDayStartIndex(event);
  }

  private hasMultiDayAllDay(): boolean {
    const days = this.agenda().days;
    for (let dayIndex = 0; dayIndex < days.length; dayIndex += 1) {
      const tasks = days[dayIndex].allDayTasks;
      for (let taskIndex = 0; taskIndex < tasks.length; taskIndex += 1) {
        if (tasks[taskIndex].endDate > tasks[taskIndex].scheduleDate) {
          return true;
        }
      }
    }
    return false;
  }

  private sameTask(left: Task, right: Task): boolean {
    return left.id === right.id &&
      left.scheduleDate === right.scheduleDate &&
      left.repeatInstanceDate === right.repeatInstanceDate;
  }

  private allDayRangeTasks(): Task[] {
    const result: Task[] = [];
    const days = this.agenda().days;
    for (let dayIndex = 0; dayIndex < days.length; dayIndex += 1) {
      const tasks = days[dayIndex].allDayTasks;
      for (let taskIndex = 0; taskIndex < tasks.length; taskIndex += 1) {
        let exists = false;
        for (let resultIndex = 0; resultIndex < result.length; resultIndex += 1) {
          if (this.sameTask(result[resultIndex], tasks[taskIndex])) {
            exists = true;
            break;
          }
        }
        if (!exists) {
          result.push(tasks[taskIndex]);
        }
      }
    }
    return result.slice(0, 3);
  }

  private allDayStartIndex(task: Task): number {
    const days = this.agenda().days;
    for (let index = 0; index < days.length; index += 1) {
      for (let taskIndex = 0; taskIndex < days[index].allDayTasks.length; taskIndex += 1) {
        if (this.sameTask(days[index].allDayTasks[taskIndex], task)) {
          return index;
        }
      }
    }
    return 0;
  }

  private allDayEndIndex(task: Task): number {
    const days = this.agenda().days;
    for (let index = days.length - 1; index >= 0; index -= 1) {
      for (let taskIndex = 0; taskIndex < days[index].allDayTasks.length; taskIndex += 1) {
        if (this.sameTask(days[index].allDayTasks[taskIndex], task)) {
          return index;
        }
      }
    }
    return this.allDayStartIndex(task);
  }

  private finishSwipe(offset: number): void {
    this.swipeActive = false;
    this.swipeOffset = 0;
    if (Math.abs(offset) >= 54) {
      this.onShiftPage(offset < 0 ? 1 : -1);
    }
  }

  private pad2(value: number): string {
    return value < 10 ? `0${value}` : `${value}`;
  }

  @Builder
  rangeHeader() {
    Row({ space: QhSpacing.xs }) {
      QhIconButton({
        icon: 'chevron_left',
        label: '上一页',
        dark: this.dark,
        onTap: () => {
          this.onShiftPage(-1);
        }
      })
      Column({ space: 1 }) {
        Text(calendarRangeLabel(this.dates))
          .fontSize(QhType.titleSmallSize)
          .fontWeight(QhWeights.semibold)
          .fontColor(qhColors(this.dark).ink)
          .maxLines(2)
          .textAlign(TextAlign.Center)
        Text(this.totalItems() === 0
          ? '当前范围暂无任务'
          : `${this.totalItems()} 项日程`)
          .fontSize(QhType.labelMediumSize)
          .fontColor(qhColors(this.dark).muted)
          .maxLines(1)
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Center)
      QhTextButton({
        label: '今天',
        dark: this.dark,
        onTap: () => {
          this.onToday();
        }
      })
      QhIconButton({
        icon: 'chevron_right',
        label: '下一页',
        dark: this.dark,
        onTap: () => {
          this.onShiftPage(1);
        }
      })
    }
    .width('100%')
    .constraintSize({ minHeight: 48 })
    .padding({ left: QhSpacing.xxs, right: QhSpacing.xxs })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  dayHeader(day: CalendarAgendaDay) {
    Column({ space: 1 }) {
      Text(day.weekdayLabel)
        .fontSize(9)
        .fontWeight(QhWeights.medium)
        .fontColor(day.isToday ? qhColors(this.dark).primary : qhColors(this.dark).muted)
        .maxFontScale(1.5)
        .maxLines(1)
      Text(day.label)
        .fontSize(QhType.labelLargeSize)
        .fontWeight(day.isToday ? QhWeights.semibold : QhWeights.medium)
        .fontColor(day.isToday ? qhColors(this.dark).primary : qhColors(this.dark).ink)
        .maxFontScale(1.5)
        .maxLines(1)
    }
    .layoutWeight(1)
    .height(40)
    .justifyContent(FlexAlign.Center)
    .borderRadius(QhRadius.sm)
    .backgroundColor(day.isToday ? qhColors(this.dark).primarySoft : qhColors(this.dark).transparent)
    .onClick(() => {
      this.onSelectDate(day.date);
    })
    .accessibilityText(`${day.date}，${day.weekdayLabel}`)
  }

  @Builder
  dayHeaders() {
    Row() {
      Column() {
        Text('日期')
          .fontSize(9)
          .fontColor(qhColors(this.dark).muted)
          .maxFontScale(1.5)
      }
      .width(TIME_LABEL_WIDTH)
      .height(40)
      .justifyContent(FlexAlign.Center)
      ForEach(this.agenda().days, (day: CalendarAgendaDay) => {
        this.dayHeader(day)
      }, (day: CalendarAgendaDay) => day.date)
    }
    .width('100%')
    .height(44)
    .padding({ top: 2, bottom: 2 })
  }

  @Builder
  allDayBar(task: Task, rowIndex: number) {
    Row({ space: 2 }) {
      Row()
        .width(2)
        .height(12)
        .borderRadius(1)
        .backgroundColor(this.categoryColor(task.categoryId))
      Text(task.title)
        .layoutWeight(1)
        .fontSize(8)
        .fontColor(task.completed ? qhColors(this.dark).muted : qhColors(this.dark).ink)
        .maxFontScale(1.4)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .width(`${(this.allDayEndIndex(task) - this.allDayStartIndex(task) + 1) /
      Math.max(1, this.dates.length) * 100}%`)
    .height(18)
    .padding({ left: 2, right: 2 })
    .backgroundColor(qhWithAlpha(this.categoryColor(task.categoryId), '18'))
    .borderRadius(3)
    .position({
      x: `${this.allDayStartIndex(task) / Math.max(1, this.dates.length) * 100}%`,
      y: rowIndex * 20
    })
    .onClick(() => {
      this.onEditTask(task);
    })
    .accessibilityText(`${task.title}，跨日任务`)
  }

  @Builder
  allDayRow() {
    if (this.allDayTaskCount() > 0) {
      Row() {
        Column({ space: 1 }) {
          Text('全天')
            .fontSize(9)
            .fontWeight(QhWeights.medium)
            .fontColor(qhColors(this.dark).mutedStrong)
            .maxFontScale(1.5)
          Text(this.hasMultiDayAllDay() ? '跨日' : '未定时')
            .fontSize(8)
            .fontColor(qhColors(this.dark).muted)
            .maxFontScale(1.5)
        }
        .width(TIME_LABEL_WIDTH)
        .justifyContent(FlexAlign.Center)
        Stack({ alignContent: Alignment.TopStart }) {
          ForEach(this.allDayRangeTasks(), (task: Task, index: number) => {
            this.allDayBar(task, index)
          }, (task: Task, index: number) =>
            `all-range-${task.id}-${task.scheduleDate}-${task.repeatInstanceDate}-${index}`)
        }
        .layoutWeight(1)
        .height('100%')
        .padding({ left: 1, right: 1 })
      }
      .width('100%')
      .height(Math.max(28, this.allDayRangeTasks().length * 20 + 8))
      .padding({ left: 0, right: 0, bottom: 4 })
      .backgroundColor(qhColors(this.dark).canvas)
      .border({ width: { bottom: QhBorder.hairline }, color: qhColors(this.dark).line })
    }
  }

  @Builder
  externalAllDayBar(event: ExternalCalendarEvent, rowIndex: number) {
    Row({ space: 3 }) {
      Row()
        .width(2)
        .height(12)
        .borderRadius(1)
        .backgroundColor(event.calendarColor)
      Text(event.title)
        .layoutWeight(1)
        .fontSize(8)
        .fontColor(qhColors(this.dark).ink)
        .maxFontScale(1.4)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
      Text('只读')
        .fontSize(6)
        .fontColor(qhColors(this.dark).muted)
        .maxFontScale(1.3)
        .maxLines(1)
    }
    .width(`${(this.externalAllDayEndIndex(event) - this.externalAllDayStartIndex(event) + 1) /
      Math.max(1, this.dates.length) * 100}%`)
    .height(18)
    .padding({ left: 2, right: 2 })
    .backgroundColor(qhWithAlpha(event.calendarColor, '18'))
    .borderRadius(3)
    .position({
      x: `${this.externalAllDayStartIndex(event) / Math.max(1, this.dates.length) * 100}%`,
      y: rowIndex * 20
    })
    .onClick(() => {
      this.onOpenExternalEvent(event);
    })
    .accessibilityText(`${event.title}，${externalEventTimeLabel(event)}，只读外部日程`)
  }

  @Builder
  externalAllDayRow() {
    if (this.externalAllDayEvents().length > 0) {
      Row() {
        Column({ space: 1 }) {
          Text('外部')
            .fontSize(9)
            .fontWeight(QhWeights.medium)
            .fontColor(qhColors(this.dark).mutedStrong)
            .maxFontScale(1.5)
          Text('只读')
            .fontSize(8)
            .fontColor(qhColors(this.dark).muted)
            .maxFontScale(1.5)
        }
        .width(TIME_LABEL_WIDTH)
        .justifyContent(FlexAlign.Center)
        Stack({ alignContent: Alignment.TopStart }) {
          ForEach(this.externalAllDayEvents(), (event: ExternalCalendarEvent, index: number) => {
            this.externalAllDayBar(event, index)
          }, (event: ExternalCalendarEvent) => `external-all-${externalEventIdentity(event)}`)
        }
        .layoutWeight(1)
        .height('100%')
        .padding({ left: 1, right: 1 })
      }
      .width('100%')
      .height(Math.max(28, this.externalAllDayEvents().length * 20 + 8))
      .padding({ left: 0, right: 0, bottom: 4 })
      .backgroundColor(qhColors(this.dark).canvas)
      .border({ width: { bottom: QhBorder.hairline }, color: qhColors(this.dark).line })
    }
  }

  @Builder
  timedTask(day: CalendarAgendaDay, item: CalendarAgendaTask) {
    Row({ space: 3 }) {
      Row()
        .width(3)
        .height('100%')
        .borderRadius(2)
        .backgroundColor(this.categoryColor(item.task.categoryId))
      Column({ space: 1 }) {
        Text(item.task.title)
          .width('100%')
          .fontSize(this.dates.length > 3 ? 8 : 9)
          .fontWeight(QhWeights.medium)
          .fontColor(item.task.completed ? qhColors(this.dark).muted : qhColors(this.dark).ink)
          .maxFontScale(1.35)
          .maxLines(this.dates.length > 3 ? 3 : 2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        if (this.dates.length <= 3) {
          Text(`${clockFromMinutes(item.startMinutes)}–${clockFromMinutes(item.endMinutes)}`)
            .width('100%')
            .fontSize(8)
            .fontColor(qhColors(this.dark).muted)
            .maxFontScale(1.35)
            .maxLines(1)
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .height(Math.max(this.dates.length > 3 ? 40 : 32,
      (item.endMinutes - item.startMinutes) / 60 * HOUR_HEIGHT - 2))
    .padding({ left: 2, right: 2, top: 3, bottom: 3 })
    .backgroundColor(qhWithAlpha(this.categoryColor(item.task.categoryId), '22'))
    .border({
      width: 1,
      color: this.categoryColor(item.task.categoryId)
    })
    .borderRadius(5)
    .position({
      x: 0,
      y: item.startMinutes / 60 * HOUR_HEIGHT
    })
    .onClick(() => {
      this.onEditTask(item.task);
    })
    .accessibilityText(
      `${item.task.title}，${clockFromMinutes(item.startMinutes)}到${clockFromMinutes(item.endMinutes)}`
    )
  }

  @Builder
  externalTimedTask(day: CalendarAgendaDay, item: ExternalTimedOccurrence) {
    Row({ space: 3 }) {
      Row()
        .width(3)
        .height('100%')
        .borderRadius(2)
        .backgroundColor(item.event.calendarColor)
      Column({ space: 1 }) {
        Text(item.event.title)
          .width('100%')
          .fontSize(this.dates.length > 3 ? 8 : 9)
          .fontWeight(QhWeights.medium)
          .fontColor(qhColors(this.dark).ink)
          .maxFontScale(1.35)
          .maxLines(this.dates.length > 3 ? 3 : 2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        if (this.dates.length <= 3) {
          Text(`${clockFromMinutes(item.startMinutes)}–${clockFromMinutes(item.endMinutes)} · 只读`)
            .width('100%')
            .fontSize(8)
            .fontColor(qhColors(this.dark).muted)
            .maxFontScale(1.35)
            .maxLines(1)
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .height(Math.max(this.dates.length > 3 ? 40 : 32,
      (item.endMinutes - item.startMinutes) / 60 * HOUR_HEIGHT - 2))
    .padding({ left: 2, right: 2, top: 3, bottom: 3 })
    .backgroundColor(qhWithAlpha(item.event.calendarColor, '18'))
    .border({
      width: 1,
      color: item.event.calendarColor
    })
    .borderRadius(5)
    .position({
      x: 0,
      y: item.startMinutes / 60 * HOUR_HEIGHT
    })
    .onClick(() => {
      this.onOpenExternalEvent(item.event);
    })
    .accessibilityText(
      `${item.event.title}，${clockFromMinutes(item.startMinutes)}到${
        clockFromMinutes(item.endMinutes)}，只读外部日程`
    )
  }

  @Builder
  dayGrid(day: CalendarAgendaDay) {
    Stack({ alignContent: Alignment.TopStart }) {
      Column() {
        ForEach([0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23],
          (hour: number) => {
            Row()
              .width('100%')
              .height(HOUR_HEIGHT)
              .border({ width: { bottom: 0.5 }, color: qhColors(this.dark).line })
              .onClick(() => {
                this.onAddTask(day.date, `${this.pad2(hour)}:00`);
              })
              .accessibilityText(`${day.date} ${this.pad2(hour)}点，新建任务`)
          }, (hour: number) => `${day.date}-${hour}`)
      }
      .width('100%')
      .height(24 * HOUR_HEIGHT)
      ForEach(day.timedTasks, (item: CalendarAgendaTask) => {
        this.timedTask(day, item)
      }, (item: CalendarAgendaTask) => `${day.date}-${item.task.id}-${item.startMinutes}`)
      ForEach(this.externalAgenda().days[this.dates.indexOf(day.date)].timedEvents,
        (item: ExternalTimedOccurrence) => {
          this.externalTimedTask(day, item)
        }, (item: ExternalTimedOccurrence) =>
          `${day.date}-external-${externalEventIdentity(item.event)}-${item.startMinutes}`)
      if (day.isToday) {
        Row({ space: 0 }) {
          Row()
            .width(6)
            .height(6)
            .borderRadius(3)
            .backgroundColor(qhColors(this.dark).highRed)
          Row()
            .layoutWeight(1)
            .height(1.5)
            .backgroundColor(qhColors(this.dark).highRed)
        }
        .width('100%')
        .height(8)
        .position({
          x: 0,
          y: this.currentMinute / 60 * HOUR_HEIGHT
        })
      }
    }
    .layoutWeight(1)
    .height(24 * HOUR_HEIGHT)
    .border({ width: { right: 0.5 }, color: qhColors(this.dark).line })
  }

  @Builder
  timeLabels() {
    Column() {
      ForEach([0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23],
        (hour: number) => {
          Text(`${this.pad2(hour)}:00`)
            .width('100%')
            .height(HOUR_HEIGHT)
            .fontSize(9)
            .fontColor(qhColors(this.dark).muted)
            .maxFontScale(1.6)
            .textAlign(TextAlign.End)
            .padding({ right: 4, top: 2 })
        }, (hour: number) => `time-${hour}`)
    }
    .width(TIME_LABEL_WIDTH)
    .height(24 * HOUR_HEIGHT)
  }

  @Builder
  timeline() {
    Scroll(this.scroller) {
      Row() {
        this.timeLabels()
        ForEach(this.agenda().days, (day: CalendarAgendaDay) => {
          this.dayGrid(day)
        }, (day: CalendarAgendaDay) => `grid-${day.date}`)
      }
      .width('100%')
      .height(24 * HOUR_HEIGHT)
    }
    .layoutWeight(1)
    .width('100%')
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
  }

  build() {
    Stack({ alignContent: Alignment.BottomEnd }) {
      Column() {
        this.rangeHeader()
        this.dayHeaders()
        this.allDayRow()
        this.externalAllDayRow()
        this.timeline()
      }
      .width('100%')
      .height('100%')
      .padding({ left: QhSpacing.xs, right: QhSpacing.xs })
      .backgroundColor(qhColors(this.dark).surface)
      .borderRadius(QhRadius.lg)
      .border({ width: QhBorder.hairline, color: qhColors(this.dark).line })
      .clip(true)
      .translate({ x: this.swipeOffset })
      .animation({ duration: this.swipeActive ? 0 : QhMotion.standardMs, curve: Curve.EaseOut })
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

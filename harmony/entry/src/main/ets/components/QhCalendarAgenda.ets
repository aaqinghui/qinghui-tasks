// Day/week timeline used by the calendar page. It owns scroll-to-now, timed drag and
// edge auto-scroll; drop coordinates are converted from window space through the
// timeline's own rect so nested scrolling and insets cannot skew the target slot.
// Android mirror: design/QhCalendarAgenda.kt; tick/edge/step values: QhControlPolicy.
import { QhControlPolicy } from '../interaction/QhControlPolicy';
import { appearanceTimelineHourHeight, appearanceTimelineMinute } from '../theme/AppearanceLayouts';
import { qhAppearance, qhRole, qhRoleColors } from '../theme/AppearanceTheme';
import { QhFormHost } from './QhFormHost';
import { CalendarPlanningSheet } from './CalendarPlanningSheet';
import {
  calendarScheduleConflicts, ScheduleEdit, ScheduleSlot, scheduleDuration, snapPlanningMinutes
} from '../data/CalendarScheduleLogic';
import { calendarTasksForRange } from '../data/CalendarMatrixLogic';
import { supportsRepeatExpansion } from '../data/RepeatProjection';
import { TaskRepository } from '../data/TaskRepository';
import {
  QhBorder,
  QhControl,
  QhRadius,
  QhSpacing,
  QhType,
  QhWeights,
  qhAccentContent,
  qhColors,
  qhSecondaryContent,
  qhWithAlpha
} from '../theme/QinghuiTheme';
import {
  buildCalendarAgenda,
  CalendarAgendaData,
  CalendarAgendaDay,
  CalendarAgendaTask,
  calendarRangeLabel,
  clockFromMinutes,
  parseClockMinutes
} from '../data/CalendarViewLogic';
import { Task, TaskCategory } from '../data/TaskModels';
import {
  ExternalAgendaData,
  ExternalAgendaDay,
  ExternalCalendarEvent,
  ExternalTimedOccurrence
} from '../data/ExternalCalendarModels';
import {
  buildExternalAgenda,
  externalEventIdentity,
  externalEventTimeLabel
} from '../data/ExternalCalendarLogic';
import {
  QhButton, QhChip, QhFloatingActionButton
} from './QhPrimitives';

const TIME_LABEL_WIDTH: number = 64;

@ComponentV2
export struct QhCalendarAgenda {
  private drawnHourHeight: number = 0;

  private hourHeight(): number {
    return appearanceTimelineHourHeight(qhAppearance('calendar').layout('timeline'));
  }

  // Appearance timeline density changes the hour height. Keep the same wall-clock time
  // under the viewport instead of the same pixel offset, otherwise a density switch
  // silently scrolls the agenda to a different hour.
  private preserveVisibleTime(): void {
    const height = this.hourHeight();
    const previous = this.drawnHourHeight;
    this.drawnHourHeight = height;
    if (previous > 0 && previous !== height) {
      const offset = this.scroller.offset()?.yOffset ?? 0;
      this.scroller.scrollTo({ xOffset: 0, yOffset: appearanceTimelineMinute(offset, previous) / 60 * height });
    }
  }

  @Param tasks: Task[] = [];
  @Param hideCompleted: boolean = false;
  @Param externalEvents: ExternalCalendarEvent[] = [];
  @Param categories: TaskCategory[] = [];
  @Param dates: string[] = [];
  @Param today: string = '';
  @Param categoryId: string = 'all';
  @Param dark: boolean = false;
  @Param active: boolean = true;
  @Param planningEnabled: boolean = false;
  @Param planningTasks: Task[] = [];
  @Param conflictTasks: Task[] = [];
  @Param conflictingEvents: ExternalCalendarEvent[] = [];
  @Param planningDate: string = '';
  @Param planningDismissal: number = 0;
  @Event onPlanningVisibility: (visible: boolean) => void = (visible: boolean) => {};
  @Event onScheduled: (edit: ScheduleEdit) => void = (edit: ScheduleEdit) => {};
  @Event onPlanningError: (message: string) => void = (message: string) => {};
  @Event onShiftPage: (delta: number) => void = (delta: number) => {};
  @Event onToday: () => void = () => {};
  @Event onSelectDate: (date: string) => void = (date: string) => {};
  @Event onAddTask: (date: string, time: string) => void =
    (date: string, time: string) => {};
  @Event onAddSlot: (date: string, time: string) => void = (_date: string, _time: string) => {};
  @Event onEditTask: (task: Task) => void = (task: Task) => {};
  @Event onOpenExternalEvent: (event: ExternalCalendarEvent) => void =
    (event: ExternalCalendarEvent) => {};
  @Local scroller: Scroller = new Scroller();
  private swipeActive: boolean = false;
  @Local currentMinute: number = new Date().getHours() * 60 + new Date().getMinutes();
  @Local projectedAgenda: CalendarAgendaData = new CalendarAgendaData();
  @Local projectedExternal: ExternalAgendaData = new ExternalAgendaData();
  @Local planningPickerOpen: boolean = false;
  @Local planningTarget: Task | undefined = undefined;
  @Local planningSlot: ScheduleSlot | undefined = undefined;
  @Local draggingTask: Task | undefined = undefined;
  @Local dragSlot: ScheduleSlot | undefined = undefined;
  @Local planningBusy: boolean = false;
  @Computed
  get waitingTasks(): Task[] {
    const first = this.dates[0] ?? this.today;
    const last = this.dates[this.dates.length - 1] ?? first;
    return this.planningTasks.filter((task: Task) => !task.deleted && !task.completed && task.kanbanStatus !== 'abandoned' &&
      !supportsRepeatExpansion(task) && task.scheduleTime.length === 0)
      .concat(calendarTasksForRange(this.planningTasks, first, last).filter((task: Task) =>
        !task.completed && task.kanbanStatus !== 'abandoned' && task.repeatInstanceDate.length > 0 && task.scheduleTime.length === 0));
  }
  @Local adjustTiming: boolean = false;
  @Local overlaps: string[] = [];
  private pointerX: number = -1;
  private pointerY: number = -1;
  private dragDuration: number = 30;
  private planningGeneration: number = -1;
  private dragScrollTimer: number = -1;
  private refreshTimer: number = -1;
  private scrollTimer: number = -1;
  private scrolled: boolean = false;

  aboutToAppear(): void {
    this.updateAgenda();
    this.currentMinute = new Date().getHours() * 60 + new Date().getMinutes();
    this.refreshTimer = setInterval(() => {
      this.currentMinute = new Date().getHours() * 60 + new Date().getMinutes();
    }, 60000);
    if (this.active) {
      this.scheduleInitialScroll();
    }
  }

  @Monitor('active')
  onActiveChanged(): void {
    if (this.active && !this.scrolled) {
      this.scheduleInitialScroll();
    }
    if (!this.active && (this.planningPickerOpen || this.planningTarget !== undefined)) {
      this.closePlanning();
    }
  }

  @Monitor('dates')
  onDatesChanged(): void {
    if (this.active && !this.scrolled) {
      this.scheduleInitialScroll();
    }
  }

  @Monitor('today')
  onTodayChanged(): void {
    if (this.active && !this.scrolled) {
      this.scheduleInitialScroll();
    }
  }

  aboutToDisappear(): void {
    this.cancelDrag();
    if (this.refreshTimer >= 0) {
      clearInterval(this.refreshTimer);
      this.refreshTimer = -1;
    }
    if (this.scrollTimer >= 0) {
      clearTimeout(this.scrollTimer);
      this.scrollTimer = -1;
    }
  }

  // Scroll once, after layout settles. active/dates/today can arrive in any order during
  // startup; the `scrolled` latch makes later arrivals harmless and avoids yanking the
  // timeline after the user has already moved it.
  private scheduleInitialScroll(): void {
    if (this.dates.length === 0 || this.today.length === 0) {
      return;
    }
    if (this.scrollTimer >= 0) {
      clearTimeout(this.scrollTimer);
    }
    this.scrollTimer = setTimeout(() => {
      this.scrollTimer = -1;
      if (this.scrolled) {
        return;
      }
      this.scroller.scrollTo({ xOffset: 0, yOffset: this.initialScrollOffset() });
      this.scrolled = true;
    }, 120);
  }

  @Monitor('tasks', 'dates', 'today', 'categoryId', 'externalEvents', 'hideCompleted')
  updateAgenda(): void {
    this.projectedAgenda = buildCalendarAgenda(this.tasks, this.dates, this.today, this.categoryId, this.hideCompleted);
    this.projectedExternal = buildExternalAgenda(this.externalEvents, this.dates);
  }

  private agenda(): CalendarAgendaData {
    return this.projectedAgenda;
  }

  private externalAgenda(): ExternalAgendaData {
    return this.projectedExternal;
  }

  @Monitor('planningDismissal')
  closePlanning(): void {
    if (!this.planningPickerOpen && this.planningTarget === undefined && this.draggingTask === undefined) {
      return;
    }
    this.overlaps = [];
    this.planningTarget = undefined;
    this.planningSlot = undefined;
    this.cancelDrag();
    this.onPlanningVisibility(false);
  }

  private chooseTask(task: Task): void {
    this.planningGeneration = TaskRepository.shared().accountGeneration;
    this.planningTarget = task;
    this.overlaps = [];
    this.onPlanningVisibility(true);
    this.planningSlot = new ScheduleSlot(
      task.scheduleTime ? task.scheduleDate : (this.planningDate || this.today), task.scheduleTime || '09:00', scheduleDuration(task));
  }

  private tapSlot(date: string, hour: number): void {
    this.onAddSlot(date, `${this.pad2(hour)}:00`);
  }

  private timelineId(): string {
    return `qh-planning-grid-${this.dates.length}`;
  }

  private updateDropSlot(): void {
    const context = this.getUIContext();
    const rect = context.getComponentUtils().getRectangleById(this.timelineId());
    const left = context.px2vp(rect.windowOffset.x) + TIME_LABEL_WIDTH;
    const top = context.px2vp(rect.windowOffset.y);
    const width = context.px2vp(rect.size.width) - TIME_LABEL_WIDTH;
    const height = context.px2vp(rect.size.height);
    const x = this.pointerX - left;
    const y = this.pointerY - top;
    if (x < 0 || x >= width || width <= 0 || y < 0 || y >= height || this.dates.length === 0) {
      this.dragSlot = undefined;
      return;
    }
    const index = Math.min(this.dates.length - 1, Math.floor(x / width * this.dates.length));
    const offset = this.scroller.offset()?.yOffset ?? 0;
    const time = clockFromMinutes(snapPlanningMinutes(appearanceTimelineMinute(y + offset, this.hourHeight())));
    this.dragSlot = new ScheduleSlot(this.dates[index], time, this.dragDuration);
  }

  private startDrag(task: Task, event: GestureEvent): void {
    if (!this.planningEnabled || this.planningBusy) {
      return;
    }
    this.dragDuration = scheduleDuration(task);
    this.draggingTask = task;
    this.planningGeneration = TaskRepository.shared().accountGeneration;
    this.swipeActive = false;
    this.moveDrag(event);
    this.dragScrollTimer = setInterval(() => { this.scrollDragAtEdge(); }, QhControlPolicy.agendaTickMillis);
  }

  private moveDrag(event: GestureEvent): void {
    if (this.draggingTask === undefined) {
      return;
    }
    const finger = event.fingerList[0];
    if (finger !== undefined) {
      this.pointerX = finger.globalX;
      this.pointerY = finger.globalY;
    }
    this.updateDropSlot();
  }

  // Edge scroll is a timer, not a scroll callback: the finger can rest at the edge while
  // the timeline must keep moving. The drop slot is recomputed after every programmatic
  // scroll so the drop target follows the content under the stationary finger.
  private scrollDragAtEdge(): void {
    if (this.dragSlot === undefined) {
      return;
    }
    const context = this.getUIContext();
    const rect = context.getComponentUtils().getRectangleById(this.timelineId());
    const top = context.px2vp(rect.windowOffset.y);
    const bottom = top + context.px2vp(rect.size.height);
    const edge = QhControlPolicy.agendaEdge;
    const step = QhControlPolicy.agendaStep;
    const scroll = this.pointerY < top + edge ? -step : (this.pointerY > bottom - edge ? step : 0);
    if (scroll !== 0) {
      const offset = this.scroller.offset()?.yOffset ?? 0;
      this.scroller.scrollTo({ xOffset: 0, yOffset: Math.max(0, offset + scroll) });
      this.updateDropSlot();
    }
  }

  private cancelDrag(): void {
    if (this.dragScrollTimer >= 0) {
      clearInterval(this.dragScrollTimer);
      this.dragScrollTimer = -1;
    }
    this.draggingTask = undefined;
    this.dragSlot = undefined;
    this.pointerX = -1;
    this.pointerY = -1;
  }

  private finishDrag(event: GestureEvent): void {
    this.moveDrag(event);
    const task = this.draggingTask;
    const slot = this.dragSlot;
    this.cancelDrag();
    if (task === undefined || slot === undefined) {
      return;
    }
    this.proposeSchedule(task, slot);
  }

  private proposeSchedule(task: Task, slot: ScheduleSlot): void {
    try {
      const overlap = calendarScheduleConflicts(task, slot, this.conflictTasks, this.conflictingEvents);
      if (overlap.length > 0) {
        this.overlaps = overlap;
        this.planningTarget = task;
        this.planningSlot = slot;
        this.onPlanningVisibility(true);
      } else {
        this.saveSchedule(task, slot);
      }
    } catch (error) {
      this.onPlanningError('排期超出可用范围，请重试。');
    }
  }

  private async saveSchedule(task: Task, slot: ScheduleSlot): Promise<void> {
    if (this.planningBusy) {
      return;
    }
    this.planningBusy = true;
    try {
      const edit = await TaskRepository.shared().scheduleTask(task, slot, this.planningGeneration);
      this.closePlanning();
      if (edit !== undefined) {
        this.onScheduled(edit);
      }
    } catch (error) {
      this.onPlanningError('排期保存失败，请重新选择任务或时段。');
    } finally {
      this.planningBusy = false;
    }
  }

  @Builder
  planningControls() {
    if (this.planningEnabled) {
      Row({ space: QhSpacing.xs }) {
        QhButton({ label: this.planningPickerOpen ? '收起待安排' : '待安排', tone: 'secondary', stretch: true,
          dark: this.dark, onTap: () => { this.planningPickerOpen = !this.planningPickerOpen; } }).layoutWeight(1)
        QhButton({ label: this.adjustTiming ? '完成调整' : '调整排期', tone: 'secondary', stretch: true,
          dark: this.dark, onTap: () => { this.adjustTiming = !this.adjustTiming; } }).layoutWeight(1)
      }.width('100%')
      if (this.planningPickerOpen) {
        if (this.waitingTasks.length === 0) {
          Text('没有待安排的任务').fontSize(QhType.bodySmallSize).fontColor(qhColors(this.dark).muted)
        } else {
          List({ space: QhSpacing.xs }) {
            ForEach(this.waitingTasks, (task: Task) => {
              ListItem() {
                QhChip({ label: task.title, dark: this.dark, onTap: () => { this.chooseTask(task); } })
                  .priorityGesture(
                    GestureGroup(GestureMode.Sequence, LongPressGesture({ fingers: 1, duration: QhControlPolicy.longPressMillis }),
                      PanGesture({ fingers: 1, direction: PanDirection.All, distance: QhSpacing.xxs })
                        .onActionStart((event: GestureEvent) => { this.startDrag(task, event); })
                        .onActionUpdate((event: GestureEvent) => { this.moveDrag(event); })
                        .onActionEnd((event: GestureEvent) => { this.finishDrag(event); })
                        .onActionCancel(() => { this.cancelDrag(); }))
                  )
              }
            }, (task: Task) => task.id)
          }.listDirection(Axis.Horizontal).width('100%').height(QhControl.minTouch)
        }
      }
      if (this.adjustTiming) {
        Text('点任务选择时段，也可以长按拖动。').width('100%').fontSize(QhType.bodySmallSize)
          .fontColor(qhColors(this.dark).muted)
      }
    }
  }

  @Builder
  conflictDetails() {
    Column({ space: QhSpacing.sm }) {
      if (this.planningSlot) {
        Text(`${this.planningSlot.date} ${this.planningSlot.time} · ${this.planningSlot.duration} 分钟`)
          .fontColor(qhColors(this.dark).ink)
      }
      ForEach(this.overlaps, (overlap: string) => {
        Text(overlap).fontColor(qhColors(this.dark).mutedStrong)
      }, (overlap: string, index: number) => `${index}-${overlap}`)
    }.width('100%').alignItems(HorizontalAlign.Start)
  }

  private initialScrollOffset(): number {
    if (this.dates.indexOf(this.today) >= 0) {
      return Math.max(0, this.currentMinute / 60 * this.hourHeight() - 180);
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
    return Math.max(0, earliest / 60 * this.hourHeight() - 120);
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
    if (Math.abs(offset) >= QhControlPolicy.calendarSwipe) {
      this.onShiftPage(offset < 0 ? 1 : -1);
    }
  }

  private pad2(value: number): string {
    return value < 10 ? `0${value}` : `${value}`;
  }

  private columnWidth(): number {
    if (this.dates.length === 1) {
      return 320;
    }
    return this.dates.length === 3 ? 120 : 84;
  }

  @Builder
  dayHeader(day: CalendarAgendaDay) {
    Column({ space: 1 }) {
      Text(day.weekdayLabel)
        .fontSize(QhType.labelMediumSize)
        .fontWeight(QhWeights.medium)
        .fontColor(day.isToday ? qhAccentContent(qhRoleColors(this.dark, 'calendar', 'date'), this.dark)
          : qhSecondaryContent(qhColors(this.dark), this.dark))
        .maxFontScale(1.5)
        .maxLines(1)
      Text(day.label)
        .fontSize(QhType.titleSmallSize)
        .fontWeight(day.isToday ? QhWeights.semibold : QhWeights.medium)
        .fontColor(day.isToday ? qhAccentContent(qhRoleColors(this.dark, 'calendar', 'date'), this.dark)
          : qhColors(this.dark).ink)
        .maxFontScale(1.5)
        .maxLines(1)
    }
    .width(this.columnWidth())
    .height(52)
    .justifyContent(FlexAlign.Center)
    .borderRadius(qhRole('calendar', 'date').radius)
    .backgroundColor(day.isToday ? qhColors(this.dark).primary : qhColors(this.dark).transparent)
    .onClick(() => {
      this.onSelectDate(day.date);
    })
    .accessibilityText(`${day.date}，${day.weekdayLabel}`)
  }

  @Builder
  dayHeaders() {
    Row() {
      Column().width(TIME_LABEL_WIDTH).height(52)
      Scroll() {
        Row() {
          ForEach(this.agenda().days, (day: CalendarAgendaDay) => {
            this.dayHeader(day)
          }, (day: CalendarAgendaDay) => day.date)
        }
        .width(this.columnWidth() * Math.max(1, this.dates.length))
        .height(52)
      }
      .layoutWeight(1)
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height(52)
    .padding({ top: 2, bottom: 2 })
    .border({ width: { bottom: QhBorder.hairline }, color: qhColors(this.dark).line })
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
    .border({ width: QhBorder.hairline, color: qhColors(this.dark).interactiveOutline })
    .borderRadius(qhRole('calendar', 'event').radius)
    .position({
      x: `${this.allDayStartIndex(task) / Math.max(1, this.dates.length) * 100}%`,
      y: rowIndex * 20
    })
    .onClick(() => {
      if (this.planningEnabled && this.adjustTiming) { this.chooseTask(task); } else { this.onEditTask(task); }
    })
    .priorityGesture(
      GestureGroup(GestureMode.Sequence,
        LongPressGesture({ fingers: 1, duration: QhControlPolicy.longPressMillis }),
        PanGesture({ fingers: 1, direction: PanDirection.All, distance: 4 })
          .onActionStart((event: GestureEvent) => { this.startDrag(task, event); })
          .onActionUpdate((event: GestureEvent) => { this.moveDrag(event); })
          .onActionEnd((event: GestureEvent) => { this.finishDrag(event); })
          .onActionCancel(() => { this.cancelDrag(); })
      )
    )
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
            .fontColor(qhSecondaryContent(qhColors(this.dark), this.dark))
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
    .border({ width: QhBorder.hairline, color: qhColors(this.dark).interactiveOutline })
    .borderRadius(qhRole('calendar', 'event').radius)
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
            .fontColor(qhSecondaryContent(qhColors(this.dark), this.dark))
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
      (item.endMinutes - item.startMinutes) / 60 * this.hourHeight() - 2))
    .padding({ left: 2, right: 2, top: 3, bottom: 3 })
    .backgroundColor(qhWithAlpha(this.categoryColor(item.task.categoryId), '22'))
    .border({ width: QhBorder.hairline, color: qhColors(this.dark).interactiveOutline })
    .borderRadius(qhRole('calendar', 'event').radius)
    .position({
      x: 0,
      y: item.startMinutes / 60 * this.hourHeight()
    })
    .onClick(() => {
      if (this.planningEnabled && this.adjustTiming) { this.chooseTask(item.task); } else { this.onEditTask(item.task); }
    })
    .priorityGesture(
      GestureGroup(GestureMode.Sequence,
        LongPressGesture({ fingers: 1, duration: QhControlPolicy.longPressMillis }),
        PanGesture({ fingers: 1, direction: PanDirection.All, distance: 4 })
          .onActionStart((event: GestureEvent) => { this.startDrag(item.task, event); })
          .onActionUpdate((event: GestureEvent) => { this.moveDrag(event); })
          .onActionEnd((event: GestureEvent) => { this.finishDrag(event); })
          .onActionCancel(() => { this.cancelDrag(); })
      )
    )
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
      (item.endMinutes - item.startMinutes) / 60 * this.hourHeight() - 2))
    .padding({ left: 2, right: 2, top: 3, bottom: 3 })
    .backgroundColor(qhWithAlpha(item.event.calendarColor, '18'))
    .border({ width: QhBorder.hairline, color: qhColors(this.dark).interactiveOutline })
    .borderRadius(qhRole('calendar', 'event').radius)
    .position({
      x: 0,
      y: item.startMinutes / 60 * this.hourHeight()
    })
    .onClick(() => {
      this.onOpenExternalEvent(item.event);
    })
    .accessibilityText(
      `${item.event.title}，${clockFromMinutes(item.startMinutes)}到${
        clockFromMinutes(item.endMinutes)}，只读外部日程`
    )
  }

  private externalEventsOn(date: string): ExternalTimedOccurrence[] {
    // A retained day can draw once after its date has left the current projection.
    return this.projectedExternal.days.find((day: ExternalAgendaDay) => day.date === date)?.timedEvents ?? [];
  }

  @Builder
  dayGrid(day: CalendarAgendaDay) {
    Stack({ alignContent: Alignment.TopStart }) {
      Column() {
        ForEach([0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23],
          (hour: number) => {
            Row()
              .width('100%')
              .height(this.hourHeight())
              .border({ width: { bottom: QhBorder.hairline }, color: qhColors(this.dark).line })
              .id(`agenda-slot-${day.date}-${this.pad2(hour)}`)
              .onClick(() => { this.tapSlot(day.date, hour); })
              .accessibilityText(`${day.date} ${this.pad2(hour)}点，${this.planningTarget !== undefined ? '安排任务' : '新建任务'}`)
          }, (hour: number) => `${day.date}-${hour}`)
      }
      .width('100%')
      .height(24 * this.hourHeight())
      ForEach(day.timedTasks, (item: CalendarAgendaTask) => {
        this.timedTask(day, item)
      }, (item: CalendarAgendaTask) => `${day.date}-${item.task.id}-${item.startMinutes}`)
      ForEach(this.externalEventsOn(day.date),
        (item: ExternalTimedOccurrence) => {
          this.externalTimedTask(day, item)
        }, (item: ExternalTimedOccurrence) =>
          `${day.date}-external-${externalEventIdentity(item.event)}-${item.startMinutes}`)
      if (this.dragSlot !== undefined && this.dragSlot.date === day.date) {
        Text(this.dragSlot.time)
          .width('100%')
          .height(28)
          .fontSize(QhType.labelMediumSize)
          .fontColor(qhColors(this.dark).ink)
          .textAlign(TextAlign.Center)
          .backgroundColor(qhRoleColors(this.dark, 'calendar', 'time').primarySoft)
          .border({ width: QhBorder.hairline, color: qhColors(this.dark).primary })
          .borderRadius(qhRole('calendar', 'time').radius)
          .position({ x: 0, y: parseClockMinutes(this.dragSlot.time) / 60 * this.hourHeight() })
          .hitTestBehavior(HitTestMode.None)
      }
      if (day.isToday) {
        Row({ space: 0 }) {
          Row()
            .width(6)
            .height(6)
            .borderRadius(qhRole('calendar', 'event').radius)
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
          y: this.currentMinute / 60 * this.hourHeight()
        })
      }
    }
    .width(this.columnWidth())
    .height(24 * this.hourHeight())
    .border({ width: { right: QhBorder.hairline }, color: qhColors(this.dark).line })
  }

  @Builder
  timeLabels() {
    Column() {
      ForEach([0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23],
        (hour: number) => {
          Text(`${this.pad2(hour)}:00`)
            .width('100%')
            .height(this.hourHeight())
            .fontSize(9)
            .fontColor(qhSecondaryContent(qhColors(this.dark), this.dark))
            .maxFontScale(1.6)
            .textAlign(TextAlign.End)
            .padding({ right: 4, top: 2 })
        }, (hour: number) => `time-${hour}`)
    }
    .width(TIME_LABEL_WIDTH)
    .height(24 * this.hourHeight())
    .onAreaChange(() => { this.preserveVisibleTime(); })
    .border({ width: { right: QhBorder.hairline }, color: qhColors(this.dark).line })
  }

  @Builder
  timeline() {
    Scroll(this.scroller) {
      Scroll() {
        Row() {
          this.timeLabels()
          ForEach(this.agenda().days, (day: CalendarAgendaDay) => {
            this.dayGrid(day)
          }, (day: CalendarAgendaDay) => `grid-${day.date}`)
        }
        .width(TIME_LABEL_WIDTH + this.columnWidth() * Math.max(1, this.dates.length))
        .height(24 * this.hourHeight())
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .height(24 * this.hourHeight())
    }
    .layoutWeight(1)
    .width('100%')
    .id(this.timelineId())
    .enableScrollInteraction(this.draggingTask === undefined)
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
  }

  build() {
    Stack({ alignContent: Alignment.BottomEnd }) {
      Column() {
        if (this.dates.length > 1) {
          this.dayHeaders()
        }
        this.planningControls()
        this.allDayRow()
        this.externalAllDayRow()
        this.timeline()
      }
      .width('100%')
      .height('100%')
      .padding({ left: QhSpacing.xs, right: QhSpacing.xs })
      .backgroundColor(qhColors(this.dark).surface)
      .borderRadius(qhRole('calendar', 'time').radius)
      .border({ width: QhBorder.hairline, color: qhColors(this.dark).line })
      .clip(true)
      QhFloatingActionButton({
        dark: this.dark,
        onTap: () => {
          this.onAddTask(this.dates.length > 0 ? this.dates[0] : this.today, '');
        }
      })
        .margin({ right: QhSpacing.md, bottom: QhSpacing.md })
      if (this.planningTarget !== undefined && this.planningSlot !== undefined) {
        if (this.overlaps.length > 0) {
          QhFormHost({ presentation: 'dialog', page: 'timeline', dark: this.dark, title: '时段重叠', primaryLabel: '继续安排',
            primaryEnabled: !this.planningBusy, onDismiss: () => { this.closePlanning(); },
            onPrimary: () => {
              if (this.planningTarget && this.planningSlot) { this.saveSchedule(this.planningTarget, this.planningSlot); }
            }, body: () => { this.conflictDetails() } })
        } else {
          CalendarPlanningSheet({
            dark: this.dark, task: this.planningTarget, initial: this.planningSlot, busy: this.planningBusy,
            onClose: () => { this.closePlanning(); }, onSave: (slot: ScheduleSlot) => {
              if (this.planningTarget) { this.proposeSchedule(this.planningTarget, slot); }
            }
          })
        }
      }
    }
    .width('100%')
    .height('100%')
    .gesture(
      PanGesture({ fingers: 1, direction: PanDirection.Horizontal, distance: 12 })
        .onActionStart(() => {
          this.swipeActive = this.draggingTask === undefined && this.planningSlot === undefined;
        })
        .onActionEnd((event: GestureEvent) => {
          if (this.swipeActive) { this.finishSwipe(event.offsetX); }
        })
        .onActionCancel(() => {
          this.swipeActive = false;
        })
    )
  }
}

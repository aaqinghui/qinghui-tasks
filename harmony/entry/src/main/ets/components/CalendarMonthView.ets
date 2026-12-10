// Month pager wrapper: three fixed slots with one visible month. Swiping reports at most
// one month delta and is disabled while a day panel is expanded, so the horizontal
// pager gesture never fights the day panel. Projection cache is owned above this view
// and refreshed on revision. Android mirrors: design/QhCalendarMonthPager.kt and
// QhCalendarMonthPage.kt.
import { qhOrder, qhRole } from '../theme/AppearanceTheme';
import { QhInteractionRules } from '../interaction/QhInteractionRules';
import {
  QhControl,
  QhRadius,
  QhSpacing,
  QhType,
  QhWeights,
  qhColors
} from '../theme/QinghuiTheme';
import {
  CALENDAR_MONTH_PAGE_COUNT,
  calendarMonthForPage,
  calendarMonthPageIndex,
  calendarMonthTasksOnDate,
  CalendarMonthProjectionCache,
  CalendarMonthData
} from '../data/CalendarMatrixLogic';
import { CalendarMonthStyle } from '../data/CalendarViewLogic';
import { CompletedTasksMode, Task, TaskCategory } from '../data/TaskModels';
import { ExternalCalendarEvent } from '../data/ExternalCalendarModels';
import {
  externalEventsForDate
} from '../data/ExternalCalendarLogic';
import { QhCalendarMonthGrid } from './QhCalendarMonthGrid';
import { QhCalendarSimpleMonthGrid } from './QhCalendarSimpleMonthGrid';
import { QhFloatingActionButton, QhTextButton } from './QhPrimitives';
import { QhSectionHeader } from './QhBusiness';
import { QhTaskRow } from './QhTaskRow';
import { formatLongDate } from '../data/TaskLogic';
import { QhExternalEventRow } from './QhExternalCalendar';

class CalendarMonthPages implements IDataSource {
  private listeners: DataChangeListener[] = [];

  totalCount(): number { return CALENDAR_MONTH_PAGE_COUNT; }
  getData(index: number): number { return index; }
  registerDataChangeListener(listener: DataChangeListener): void {
    if (this.listeners.indexOf(listener) < 0) {
      this.listeners.push(listener);
    }
  }
  unregisterDataChangeListener(listener: DataChangeListener): void {
    this.listeners = this.listeners.filter((item: DataChangeListener) => item !== listener);
  }
  clearListeners(): void {
    this.listeners = [];
  }
  notifyReload(): void {
    this.listeners.slice().forEach((listener: DataChangeListener) => {
      listener.onDataReloaded();
    });
  }
}

@ComponentV2
export struct CalendarMonthView {
  @Param tasks: Task[] = [];
  @Param completedMode: string = CompletedTasksMode.collapse;
  @Param monthCache: CalendarMonthProjectionCache = new CalendarMonthProjectionCache();
  @Param revision: number = 0;
  @Param externalEvents: ExternalCalendarEvent[] = [];
  @Param categories: TaskCategory[] = [];
  @Param month: string = '';
  @Param selectedDate: string = '';
  @Param expandedDate: string = '';
  @Param pendingCount: number = 0;
  @Param styleMode: string = CalendarMonthStyle.schedule;
  @Param showLunar: boolean = false;
  @Param showHolidays: boolean = false;
  @Param showObservances: boolean = false;
  @Param largeFont: boolean = false;
  @Param maxTasksPerDay: number = QhInteractionRules.calendarTaskLimitDefault;
  @Param maxTitleChars: number = QhInteractionRules.calendarTitleCharsLong;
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

  @Local simpleCompletedExpanded: boolean = false;
  @Local scheduleViewportHeight: number = 0;
  @Local scheduleViewportWidth: number = 0;
  private readonly monthPages: CalendarMonthPages = new CalendarMonthPages();

  private pageData(slot: number): CalendarMonthData {
    return this.monthCache.get(this.tasks, calendarMonthForPage(slot), this.today,
      this.completedMode === CompletedTasksMode.hide, this.revision,
      this.showLunar, this.showHolidays, this.showObservances);
  }

  @Computed
  get selectedTasks(): Task[] {
    return calendarMonthTasksOnDate(this.pageData(calendarMonthPageIndex(this.month)), this.selectedDate);
  }

  @Computed
  get simpleActiveTasks(): Task[] {
    return this.selectedTasks.filter((task: Task) => !task.completed);
  }

  @Computed
  get simpleCompletedTasks(): Task[] {
    return this.selectedTasks.filter((task: Task) => task.completed);
  }

  @Monitor('selectedDate', 'completedMode')
  resetSimpleCompleted(): void { this.simpleCompletedExpanded = false; }

  @Monitor('tasks', 'revision', 'monthCache', 'showLunar', 'showHolidays', 'showObservances')
  refreshMonthProjection(): void {
    this.monthCache.clear();
    this.monthPages.notifyReload();
  }

  aboutToDisappear(): void {
    this.monthPages.clearListeners();
  }

  private showSimpleCompleted(): boolean {
    return this.completedMode === CompletedTasksMode.show || this.simpleCompletedExpanded;
  }

  private annotationsEnabled(): boolean {
    return this.showLunar || this.showHolidays;
  }

  @Computed
  get selectedExternalEvents(): ExternalCalendarEvent[] {
    return externalEventsForDate(this.externalEvents, this.selectedDate);
  }

  private selectedItemCount(): number {
    return this.selectedTasks.length + this.selectedExternalEvents.length;
  }

  @Builder
  simpleTaskRow(task: Task) {
    QhTaskRow({
      task: task,
      categories: this.categories,
      today: this.today,
      dark: this.dark,
      repeatActionLabel: !task.completed && task.repeatInstanceDate.length > 0 ? '跳过' : '',
      onQuickActions: () => { this.onQuickActions(task); },
      onToggle: () => { this.onToggleTask(task); },
      onTap: () => { this.onEditTask(task); },
      onRepeatAction: () => { this.onSkipTask(task); }
    })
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
            ForEach(this.simpleActiveTasks, (task: Task) => {
              this.simpleTaskRow(task)
            }, (task: Task) => `simple-${task.id}-${task.completed}-${task.updatedAt}`)
            ForEach(this.selectedExternalEvents, (event: ExternalCalendarEvent, index: number) => {
              QhExternalEventRow({
                event: event,
                dark: this.dark,
                showDivider: index < this.selectedExternalEvents.length - 1,
                onTap: () => {
                  this.onOpenExternalEvent(event);
                }
              })
            }, (event: ExternalCalendarEvent) =>
              `simple-external-${event.subscriptionId}-${event.calendarId}-${event.id}`)
            if (this.simpleCompletedTasks.length > 0) {
              QhSectionHeader({
                title: '已完成',
                count: this.simpleCompletedTasks.length,
                accentTone: 'green',
                expanded: this.showSimpleCompleted(),
                collapsible: this.completedMode === CompletedTasksMode.collapse,
                dark: this.dark,
                onToggle: () => { this.simpleCompletedExpanded = !this.simpleCompletedExpanded; }
              })
              if (this.showSimpleCompleted()) {
                ForEach(this.simpleCompletedTasks, (task: Task) => {
                  this.simpleTaskRow(task)
                }, (task: Task) => `simple-completed-${task.id}-${task.updatedAt}`)
              }
            }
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
      LazyForEach(this.monthPages, (slot: number) => {
        Column() {
          if (simple) {
            QhCalendarSimpleMonthGrid({
              monthData: this.pageData(slot),
              externalEvents: this.externalEvents,
              categories: this.categories,
              selectedDate: this.selectedDate,
              dark: this.dark,
              showLunar: this.showLunar,
              showHolidays: this.showHolidays,
              largeFont: this.largeFont,
              onSelectDate: (date: string) => {
                this.onAnchorDateChange(date);
              }
            })
          } else {
            QhCalendarMonthGrid({
              completedMode: this.completedMode,
              monthData: this.pageData(slot),
              viewportHeight: this.scheduleViewportHeight,
              viewportWidth: this.scheduleViewportWidth,
              externalEvents: this.externalEvents,
              categories: this.categories,
              dark: this.dark,
              today: this.today,
              selectedDate: this.selectedDate,
              expandedDate: slot === calendarMonthPageIndex(this.month) ? this.expandedDate : '',
              maxTasksPerDay: this.maxTasksPerDay,
              maxTitleChars: this.maxTitleChars,
              showLunar: this.showLunar,
              showHolidays: this.showHolidays,
              largeFont: this.largeFont,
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
    }
    .id('calendar-month-pager')
    .width('100%')
    .height('100%')
    .index(calendarMonthPageIndex(this.month))
    .loop(false)
    .indicator(false)
    .disableSwipe(!simple && this.expandedDate.length > 0)
    .displayCount(1)
    .cachedCount(1)
    .onChange((slot: number) => {
      const delta = slot - calendarMonthPageIndex(this.month);
      if (delta !== 0) { this.onShiftMonth(delta); }
    })
  }

  @Builder
  simpleMonthBody() {
    Column() {
      Column() {
        this.monthPager(true)
      }
      .width('100%')
      .height(this.annotationsEnabled() ? (this.largeFont ? 460 : 400) : 320)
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
      .onAreaChange((_previous: Area, area: Area) => {
        const height = Number(area.height);
        const width = Number(area.width);
        if (width > 0 && this.scheduleViewportWidth !== width) {
          this.scheduleViewportWidth = width;
        }
        if (height > 0 && this.scheduleViewportHeight !== height) {
          this.scheduleViewportHeight = height;
        }
      })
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

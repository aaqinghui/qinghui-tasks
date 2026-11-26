import { ScheduleEdit } from '../data/CalendarScheduleLogic';
import { qhColors } from '../theme/QinghuiTheme';
import {
  CalendarMonthStyle,
  CalendarViewMode,
  calendarRangeDates
} from '../data/CalendarViewLogic';
import { CompletedTasksMode, Task, TaskCategory } from '../data/TaskModels';
import { ExternalCalendarEvent } from '../data/ExternalCalendarModels';
import { CalendarMonthView } from './CalendarMonthView';
import { QhCalendarAgenda } from './QhCalendarAgenda';
import { QhCalendarListView } from './QhCalendarListView';
import { QhCalendarWeekListView } from './QhCalendarWeekListView';
import { QhCalendarYearView } from './QhCalendarYearView';
import {
  QhExternalCalendarStatus,
  QhExternalEventDetailSheet
} from './QhExternalCalendar';

@ComponentV2
export struct CalendarWorkspace {
  @Provider('qhAppearancePage') appearancePage: string = 'calendar';
  @Param largeFont: boolean = false;
  @Param tasks: Task[] = [];
  @Param planningEnabled: boolean = false;
  @Param planningTasks: Task[] = [];
  @Param conflictTasks: Task[] = [];
  @Param conflictingEvents: ExternalCalendarEvent[] = [];
  @Param planningDismissal: number = 0;
  @Event onPlanningVisibility: (visible: boolean) => void = (visible: boolean) => {};
  @Event onScheduled: (edit: ScheduleEdit) => void = (edit: ScheduleEdit) => {};
  @Event onPlanningError: (message: string) => void = (message: string) => {};
  @Param categories: TaskCategory[] = [];
  @Param today: string = '';
  @Param dark: boolean = false;
  @Param viewMode: string = CalendarViewMode.month;
  @Param selectedDate: string = '';
  @Param month: string = '';
  @Param pendingCount: number = 0;
  @Param monthStyle: string = CalendarMonthStyle.schedule;
  @Param weekGrid: boolean = true;
  @Param categoryId: string = 'all';
  @Param expandedDate: string = '';
  @Param completedMode: string = CompletedTasksMode.collapse;
  @Param maxTasksPerDay: number = 5;
  @Param maxTitleChars: number = 8;
  @Param calendarTaskFontScale: number = 1;
  @Param externalEvents: ExternalCalendarEvent[] = [];
  @Param externalLoading: boolean = false;
  @Param externalMessage: string = '';
  @Param externalTone: string = 'warning';
  @Event onSelectDate: (date: string) => void = (date: string) => {};
  @Event onAnchorDateChange: (date: string) => void = (date: string) => {};
  @Event onShiftRange: (delta: number) => void = (delta: number) => {};
  @Event onShiftMonth: (delta: number) => void = (delta: number) => {};
  @Event onShiftYear: (delta: number) => void = (delta: number) => {};
  @Event onToday: () => void = () => {};
  @Event onMonthStyleChange: (style: string) => void = (style: string) => {};
  @Event onOpenMonth: (month: string) => void = (month: string) => {};
  @Event onAddTask: (date: string, time: string) => void =
    (date: string, time: string) => {};
  @Event onEditTask: (task: Task) => void = (task: Task) => {};
  @Event onToggleTask: (task: Task) => void = (task: Task) => {};
  @Event onSkipTask: (task: Task) => void = (task: Task) => {};
  @Event onCloseExpanded: () => void = () => {};
  @Event onRetryExternal: () => void = () => {};
  @Local selectedExternalEvent: ExternalCalendarEvent | undefined = undefined;

  @Builder
  listView() {
    QhCalendarListView({
      tasks: this.tasks,
      externalEvents: this.externalEvents,
      categories: this.categories,
      selectedDate: this.selectedDate,
      today: this.today,
      categoryId: this.categoryId,
      completedMode: this.completedMode,
      dark: this.dark,
      onSelectDate: (date: string) => {
        this.onSelectDate(date);
      },
      onShiftRange: (delta: number) => {
        this.onShiftRange(delta);
      },
      onToday: () => {
        this.onToday();
      },
      onAddTask: (date: string) => {
        this.onAddTask(date, '');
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
        this.selectedExternalEvent = event;
      }
    })
  }

  @Builder
  agendaView(dayCount: number) {
    QhCalendarAgenda({
      tasks: this.tasks,
      planningEnabled: this.planningEnabled && dayCount !== 3,
      planningTasks: this.planningTasks,
      conflictTasks: this.conflictTasks,
      conflictingEvents: this.conflictingEvents,
      planningDate: this.selectedDate,
      planningDismissal: this.planningDismissal,
      onPlanningVisibility: this.onPlanningVisibility,
      onScheduled: this.onScheduled,
      onPlanningError: this.onPlanningError,
      externalEvents: this.externalEvents,
      categories: this.categories,
      dates: calendarRangeDates(
        this.selectedDate,
        dayCount === 1
          ? CalendarViewMode.day
          : (dayCount === 3 ? CalendarViewMode.threeDay : CalendarViewMode.week)
      ),
      today: this.today,
      categoryId: this.categoryId,
      dark: this.dark,
      active: (dayCount === 1 && this.viewMode === CalendarViewMode.day) ||
        (dayCount === 3 && this.viewMode === CalendarViewMode.threeDay) ||
        (dayCount === 7 && this.viewMode === CalendarViewMode.week && this.weekGrid),
      onShiftPage: (delta: number) => {
        this.onShiftRange(delta);
      },
      onToday: () => {
        this.onToday();
      },
      onAddTask: (date: string, time: string) => {
        this.onAddTask(date, time);
      },
      onEditTask: (task: Task) => {
        this.onEditTask(task);
      },
      onSelectDate: (date: string) => {
        this.onAnchorDateChange(date);
      },
      onOpenExternalEvent: (event: ExternalCalendarEvent) => {
        this.selectedExternalEvent = event;
      }
    })
  }

  @Builder
  weekListView() {
    QhCalendarWeekListView({
      tasks: this.tasks,
      externalEvents: this.externalEvents,
      categories: this.categories,
      dates: calendarRangeDates(this.selectedDate, CalendarViewMode.week),
      today: this.today,
      categoryId: this.categoryId,
      dark: this.dark,
      onShiftPage: (delta: number) => {
        this.onShiftRange(delta);
      },
      onAddTask: (date: string, time: string) => {
        this.onAddTask(date, time);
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
        this.selectedExternalEvent = event;
      }
    })
  }

  @Builder
  monthView() {
    CalendarMonthView({
      pendingCount: this.pendingCount,
      tasks: this.categoryId === 'all' ? this.tasks :
        this.tasks.filter((task: Task) => task.categoryId === this.categoryId),
      externalEvents: this.externalEvents,
      categories: this.categories,
      month: this.month,
      selectedDate: this.selectedDate,
      expandedDate: this.expandedDate,
      styleMode: this.monthStyle,
      maxTasksPerDay: this.maxTasksPerDay,
      maxTitleChars: this.maxTitleChars,
      calendarTaskFontScale: this.calendarTaskFontScale,
      today: this.today,
      dark: this.dark,
      onStyleChange: (style: string) => {
        this.onMonthStyleChange(style);
      },
      onShiftMonth: (delta: number) => {
        this.onShiftMonth(delta);
      },
      onSelectDate: (date: string) => {
        this.onSelectDate(date);
      },
      onAnchorDateChange: (date: string) => {
        this.onAnchorDateChange(date);
      },
      onToday: () => {
        this.onToday();
      },
      onCloseExpanded: () => {
        this.onCloseExpanded();
      },
      onAddTask: (date: string) => {
        this.onAddTask(date, '');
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
        this.selectedExternalEvent = event;
      }
    })
  }

  @Builder
  yearView() {
    QhCalendarYearView({
      largeFont: this.largeFont,
      tasks: this.tasks,
      categories: this.categories,
      selectedDate: this.selectedDate,
      today: this.today,
      categoryId: this.categoryId,
      dark: this.dark,
      onShiftYear: (delta: number) => {
        this.onShiftYear(delta);
      },
      onToday: () => {
        this.onToday();
      },
      onOpenMonth: (month: string) => {
        this.onOpenMonth(month);
      }
    })
  }

  @Builder
  retainedModes() {
    Column() {
      this.listView()
    }
    .width('100%')
    .height('100%')
    .visibility(this.viewMode === CalendarViewMode.list
      ? Visibility.Visible
      : Visibility.None)
    .accessibilityLevel(this.viewMode === CalendarViewMode.list
      ? 'auto'
      : 'no-hide-descendants')
    Column() {
      this.agendaView(1)
    }
    .width('100%')
    .height('100%')
    .visibility(this.viewMode === CalendarViewMode.day
      ? Visibility.Visible
      : Visibility.None)
    .accessibilityLevel(this.viewMode === CalendarViewMode.day
      ? 'auto'
      : 'no-hide-descendants')
    Column() {
      this.agendaView(3)
    }
    .width('100%')
    .height('100%')
    .visibility(this.viewMode === CalendarViewMode.threeDay
      ? Visibility.Visible
      : Visibility.None)
    .accessibilityLevel(this.viewMode === CalendarViewMode.threeDay
      ? 'auto'
      : 'no-hide-descendants')
    Column() {
      this.agendaView(7)
    }
    .width('100%')
    .height('100%')
    .visibility(this.viewMode === CalendarViewMode.week && this.weekGrid
      ? Visibility.Visible
      : Visibility.None)
    .accessibilityLevel(this.viewMode === CalendarViewMode.week && this.weekGrid
      ? 'auto'
      : 'no-hide-descendants')
    Column() {
      this.weekListView()
    }
    .width('100%')
    .height('100%')
    .visibility(this.viewMode === CalendarViewMode.week && !this.weekGrid
      ? Visibility.Visible
      : Visibility.None)
    .accessibilityLevel(this.viewMode === CalendarViewMode.week && !this.weekGrid
      ? 'auto'
      : 'no-hide-descendants')
    Column() {
      this.monthView()
    }
    .width('100%')
    .height('100%')
    .visibility(this.viewMode === CalendarViewMode.month
      ? Visibility.Visible
      : Visibility.None)
    .accessibilityLevel(this.viewMode === CalendarViewMode.month
      ? 'auto'
      : 'no-hide-descendants')
    Column() {
      this.yearView()
    }
    .width('100%')
    .height('100%')
    .visibility(this.viewMode === CalendarViewMode.year
      ? Visibility.Visible
      : Visibility.None)
    .accessibilityLevel(this.viewMode === CalendarViewMode.year
      ? 'auto'
      : 'no-hide-descendants')
  }

  build() {
    Stack() {
      Column() {
        QhExternalCalendarStatus({
          dark: this.dark,
          loading: this.externalLoading,
          message: this.externalMessage,
          tone: this.externalTone,
          onRetry: () => {
            this.onRetryExternal();
          }
        })
        Stack() {
          this.retainedModes()
        }
        .layoutWeight(1)
        .width('100%')
      }
      .width('100%')
      .height('100%')
      .backgroundColor(qhColors(this.dark).canvas)
      if (this.selectedExternalEvent !== undefined) {
        QhExternalEventDetailSheet({
          event: this.selectedExternalEvent,
          dark: this.dark,
          onClose: () => {
            this.selectedExternalEvent = undefined;
          }
        })
      }
    }
    .width('100%')
    .height('100%')
  }
}

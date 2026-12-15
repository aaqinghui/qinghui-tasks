// Root page of the HarmonyOS app: owns activeSection, the bottom bar, the side drawer,
// the child NavPathStack and the task editor mounted above that stack.
// activeSection is the only truth for bar selection, drawer highlight and visible main
// section; do not introduce a second page flag. Android counterpart is MainActivity.kt
// plus RetainedPageHost.kt; cross-end rules live in docs/DESIGN.md#navigation-motion
// and design/parity/presentations.json.
import { TaskScreenRefresh } from '../data/TaskScreenRefresh';
import { projectMatrixInBackground } from '../data/MatrixProjectionWork';
import { CompletionTarget, QhInteractionRules } from '../interaction/QhInteractionRules';
import { QhDialogWindow } from '../components/QhDialogWindow';
import { bundleManager } from '@kit.AbilityKit';
import { accessibility } from '@kit.AccessibilityKit';
import { ChildNavigation } from '../components/QhChildNavigation';
import { QhInlineSearchBar } from '../components/QhInlineSearchBar';
import { resolveTaskHome } from '../data/TaskHome';
import { SyncSettingsPage } from './SyncSettingsPage';
import { QhSettingsHome } from '../components/QhSettingsHome';
import { AgentPage } from '../components/AgentPage';
import { AgentRuntimeHost } from '../agent/AgentRuntimeHost';
import { AgentKeyboardSession } from '../agent/AgentKeyboardSession';
import { AgentKeyboardCurve, AgentKeyboardMotion } from '../agent/AgentKeyboardMotion';
import { AppearancePage } from './AppearancePage';
import { AppearanceRules, appearanceDevicePreferences, parseAppearanceRules } from '../theme/AppearanceRules';
import { persistAppearanceProfile, readAppearanceProfile } from '../theme/AppearancePreferences';
import { setQhAppearance } from '../theme/AppearanceTheme';
import { TaskFormPublisher } from '../forms/TaskFormPublisher';
import { RecentlyDeletedPage } from './RecentlyDeletedPage';
import { WeeklyReviewPage } from './WeeklyReviewPage';
import { BoardEdit } from '../data/TaskBoardLogic';
import { BoardColumn, BoardColumnsData, OrganizerEntity, OrganizerKind } from '../data/OrganizerModels';
import { TaskBoardView } from '../components/TaskBoardView';
import { ListTemplatesPage, SaveTemplateDialog } from './ListTemplatesPage';
import {
  calendarSearchDates,
  CurrentTaskSearchScope,
  filterTaskListsAndTags,
  matchTaskText,
  projectCalendarSearchTasks,
  SearchJumpState
} from '../data/GlobalSearchLogic';
import { ScheduleEdit } from '../data/CalendarScheduleLogic';
import { DayPlanPage } from './DayPlanPage';
import { DayPlanItem } from '../data/OrganizerModels';
import { addHandPickedTasks } from '../data/DayPlanLogic';
import { common, ConfigurationConstant, systemConfiguration } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { FrameCallback, KeyboardAvoidMode, uiAppearance, window } from '@kit.ArkUI';
import { inputMethod } from '@kit.IMEKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { QhBottomBar, QhSegmented, QhTopBar } from '../components/QhNavigation';
import {
  QhButton,
  QhFloatingActionButton,
  QhTextButton,
  QhIconButton
} from '../components/QhPrimitives';
import { requestQhFocus } from '../components/QhFocus';
import { QhEmptyState } from '../components/QhBusiness';
import { QhDialog, QhSnackbar } from '../components/QhFeedback';
import { QhExternalEventDialog } from '../components/QhExternalCalendar';
import { QhDrawerHost } from '../components/QhDrawerHost';
import { TaskDrawer } from '../components/TaskDrawer';
import { TaskQuickActionsSheet } from '../components/TaskQuickActionsSheet';
import { CalendarWorkspace } from '../components/CalendarWorkspace';
import {
  CALENDAR_MENU_TRIGGER,
  QhCalendarPageHeader
} from '../components/QhCalendarHeader';
import { QhDatePickerDialog } from '../components/QhPickers';
import { MatrixView } from '../components/MatrixView';
import {
  ContextFilterSelection,
  ContextFilterSheet
} from '../components/ContextFilterSheet';
import { TaskListSelection, TaskListView } from '../components/TaskListView';
import { QhTaskBatchBar } from '../components/QhTaskBatchBar';
import { QhChoiceDialog } from '../components/QhChoiceDialog';
import { TASK_MENU_TRIGGER, TASK_SELECTION_HEADING, TaskPageHeader } from '../components/TaskPageHeader';
import { TaskFilterSheet } from '../components/TaskFilterSheet';
import { QuickCaptureDraft, TaskQuickAddSheet } from '../components/TaskQuickAddSheet';
import { QhPullToRefresh } from '../components/QhPullToRefresh';
import { GallerySnackbar } from '../data/GalleryData';
import {
  AppPreferences, TaskSortSettings,
  AppTextSize,
  MainSection,
  ThemeMode,
  ThemePalette
} from '../data/AppPreferences';
import {
  cloneTask,
  countActiveTasks,
  countTodayTasks,
  formatLongDate,
  makeNewTask,
  sortTasks,
  todayIso
} from '../data/TaskLogic';
import {
  buildFilteredTaskPageViewData,
  criteriaForTaskView,
  filterCriteriaEquals,
  normalizeFilterName,
  SavedTaskFilter,
  sanitizeFilterCriteria,
  sanitizeSavedFilters,
  searchTasksForView,
  TASK_FILTER_ALL,
  TaskFilterCriteria,
  TaskFilterDateScope,
} from '../data/TaskFilterLogic';
import {
  CompletedTasksMode,
  FutureTaskGroup,
  Task,
  TaskCategory,
  TaskPriority,
  TaskProject,
  TaskTag,
  TaskView,
  TaskViewData
} from '../data/TaskModels';
import { futureActiveTaskCount, visibleCompletedTasks } from '../data/TaskViewLogic';
import { TaskRepository } from '../data/TaskRepository';
import { isBatchSeries, TaskBatchAction, TaskBatchResult, TaskBatchTarget } from '../data/TaskBatchLogic';
import { applyTaskListSort, concreteProjectId, TaskSortMode } from '../data/TaskOrderLogic';
import { HttpSettingsStore } from '../data/HttpSettingsStore';
import {
  subscribeReminderLaunch,
  subscribeReminderNotice,
  subscribeShareLaunch,
  subscribeFormLaunch,
  subscribeTaskChanged,
  TaskChangeEvent,
  TaskChangeListener,
  unsubscribeReminderLaunch,
  unsubscribeReminderNotice,
  unsubscribeShareLaunch,
  unsubscribeFormLaunch,
  unsubscribeTaskChanged
} from '../data/TaskChangeBus';
import { ReminderLaunchIntents } from '../data/ReminderLaunchIntents';
import { ShareLaunchIntents } from '../data/ShareLaunchIntents';
import {
  FormLaunchIntents,
  FormLaunchTarget
} from '../data/FormLaunchIntents';
import {
  TASK_FORM_ACTION_CALENDAR,
  TASK_FORM_SOURCE_WEEK_CALENDAR
} from '../forms/TaskFormProjection';
import {
  CalendarMonthProjectionCache,
  calendarMonthTasksOnDate,
  filterMatrixTasksByCategories,
  projectMatrixOccurrences,
  shiftMonth,
  shiftSelectedDateMonth
} from '../data/CalendarMatrixLogic';
import {
  CalendarMonthStyle,
  calendarHeaderPendingCount,
  CalendarViewMode,
  isCalendarMonthStyle,
  isCalendarViewMode,
  normalizeCalendarSelection,
  shiftCalendarViewDate,
  shiftSelectedDateYear
} from '../data/CalendarViewLogic';
import {
  addDaysIso,
  isValidIsoDate,
  withRepeatInstanceSkipped
} from '../data/RepeatProjection';
import { SettingsPlaceholderPage } from './SettingsPlaceholderPage';
import { TaskEditorPage } from './TaskEditorPage';
import { TaskSearchPage } from './TaskSearchPage';
import { TaskManagementPage } from './TaskManagementPage';
import { CompletedArchivePage } from './CompletedArchivePage';
import { ExternalCalendarPage } from './ExternalCalendarPage';
import { SyncEngine, SyncStatusListener } from '../data/SyncEngine';
import { SyncOutcome, SyncTaskStatus } from '../data/HttpSyncModels';
import {
  ExternalCalendarEvent,
  ExternalCalendarSessionState,
  ExternalEventWindow
} from '../data/ExternalCalendarModels';
import {
  EXTERNAL_CALENDAR_CACHE_TTL_MS,
  externalCalendarWindow,
  externalWindowIsBounded,
  filterExternalEventsToWindow,
  ExternalErrorKind
} from '../data/ExternalCalendarLogic';
import { ExternalCalendarCache } from '../data/ExternalCalendarCache';
import {
  ExternalCalendarHttpClient,
  ExternalCalendarSession,
  externalHttpErrorKind,
  externalHttpErrorUserMessage
} from '../data/ExternalCalendarHttp';
import {
  subscribeExternalCalendarChanged,
  unsubscribeExternalCalendarChanged
} from '../data/ExternalCalendarChangeBus';
import {
  QhBorder,
  QhRadius,
  QhControl,
  QhMotion,
  QhSpacing,
  QhType,
  qhAccentContent,
  qhColors,
  setSystemAccent,
  setThemePalette
} from '../theme/QinghuiTheme';
import { QhSystemBarScrim } from '../theme/QhSystemBarScrim';
import { QhControlPolicy } from '../interaction/QhControlPolicy';

const EXTERNAL_LOG_DOMAIN: number = 0x0000;
const TASK_SORT_HEADING: string = 'qh-task-sort-heading';
const CALENDAR_DATE_HEADING: string = 'qh-calendar-date-heading';
const CONTEXT_FILTER_HEADING: string = 'qh-context-filter-heading';
const MATRIX_FILTER_TRIGGER: string = 'qh-matrix-filter';

// HarmonyOS API 26 caps the system font scale at 1.45; Android switches at 1.5.
const LARGE_FONT_SCALE: number = QhControlPolicy.largeFontScale;

interface CompletionUndo {
  readonly target: CompletionTarget;
  readonly generation: number;
  readonly version: number;
}

interface TaskBatchRequest {
  readonly action: TaskBatchAction;
  readonly value: string;
  readonly targets: TaskBatchTarget[];
  readonly seriesIds: Set<string>;
  readonly generation: number;
}

class KeyboardMotionFrame extends FrameCallback {
  private readonly token: number;
  private readonly tick: (token: number) => void;

  constructor(token: number, tick: (token: number) => void) {
    super();
    this.token = token;
    this.tick = tick;
  }

  onFrame(_frameTimeInNano: number): void { this.tick(this.token); }
  onIdle(_timeLeftInNano: number): void {}
}

@Entry
@ComponentV2
struct Index {
  private quickAddBack: (() => void) | undefined = undefined;
  private editorBack: (() => void) | undefined = undefined;
  @Local hiddenFilters: string[] = [];
  private homeWorkspace: string = '';
  private readonly screenRefresh = new TaskScreenRefresh();
  @Local homeGeneration: number = -1;
  @Local homeCategory: string = '';
  private drawerScrollY: number = 0;
  @Local accountLabel: string = '';
  @Local workspaceLabel: string = '';
  @Provider('qhChildNavigation') childNavigation: ChildNavigation = new ChildNavigation();
  private pathStack: NavPathStack = new NavPathStack();
  private readonly taskChangeListener: TaskChangeListener =
    (event: TaskChangeEvent): void => {
      if (event.reason === 'account-data-cleared') {
        // A failed reload may retain a previous snapshot only within the same account.
        this.tasks = [];
        this.matrixWorkToken += 1;
        this.matrixWorkSource = undefined;
        this.matrixProjectedSource = undefined;
        this.matrixProjectedDay = '';
        this.matrixProjection = [];
        this.matrixHasProjection = false;
        this.matrixProjectionFailed = false;
        this.projects = [];
        this.categories = [];
        this.tags = [];
        this.todayPlan = [];
        this.boardLayouts = [];
        this.savedFilters = [];
        this.calendarPlanningTasks = [];
        this.calendarMonthCache.clear();
        this.viewData = new TaskViewData();
        this.selectedView = TaskView.todayView();
        this.hiddenFilters = [];
        this.accountLabel = '';
        this.workspaceLabel = '';
        this.homeGeneration = -1;
        this.inboxCount = 0;
        this.todayCount = 0;
        this.upcomingCount = 0;
        this.completedCount = 0;
        this.listRevision += 1;
        this.quickActionTask = undefined;
        this.resetTaskSelection();
        this.managerOrigin = undefined;
        this.searchJump = undefined;
        this.searchJumpActive = false;
        this.searchOpen = false;
        this.activeFilterId = '';
        this.homeCategory = '';
        this.taskFilterCriteria = new TaskFilterCriteria();
        this.searchQuery = '';
        this.searchGlobal = true;
        this.searchScope = undefined;
        this.externalDetail = undefined;
        this.externalEvents = [];
        this.externalLoading = false;
        this.externalMessage = '';
        this.restoreSearchAfterEditor = false;
        this.boardShownProjects = [];
        this.dismissSnackbar();
        this.taskSortSheetOpen = false;
        this.taskSortMode = TaskSortMode.date;
      }
      if (!this.loading && this.initError.length === 0) {
        this.reload().catch(() => {
          this.showSnackbar('任务列表刷新失败，请重试。', '');
        });
      }
    };
  private readonly noticeListener = (message: string): void => {
    if (this.snackbarVisible && (this.batchUndo !== undefined || this.pendingScheduleUndo !== undefined ||
      this.pendingBoardUndo !== undefined || this.completionUndo !== undefined)) {
      this.snackbarDetail = message;
    } else {
      this.showSnackbar(message, '');
    }
  };
  private readonly launchListener = (): void => {
    this.consumePendingLaunches();
  };
  private readonly shareLaunchListener = (): void => {
    this.consumePendingLaunches();
  };
  private readonly formLaunchListener = (): void => {
    this.consumePendingLaunches();
  };
  private keyboardLifecycleSupported: boolean = false;
  private keyboardSession: AgentKeyboardSession = new AgentKeyboardSession();
  private keyboardHideFallbackTimer: number = -1;
  private keyboardLayoutTargetPx: number = 0;
  private keyboardMotionDirection: number = 0;
  private keyboardMotionConfig: window.WindowAnimationConfig | undefined = undefined;
  private keyboardMotionAnimated: boolean | undefined = undefined;
  private keyboardMotion: AgentKeyboardMotion | undefined = undefined;
  private keyboardFrameQueued: boolean = false;
  private keyboardFrameToken: number = 0;
  private readonly keyboardHeightListener = (height: number): void => {
    this.handleKeyboardHeightChange(height);
    const started = this.keyboardSession.onHeightChanged(
      height, this.isAssistantConversation(), this.agentComposerActive);
    if (started) {
      this.onKeyboardSessionStarted();
    }
    if (height > 0) {
      this.keyboardVisible = true;
    } else if (!this.keyboardLifecycleSupported) {
      this.finishKeyboardSession();
    } else {
      // Keep ownership until didHide. Clearing on blur would make the shell expand
      // while the IME is still moving down.
      this.scheduleKeyboardFinishFallback();
    }
  };
  private readonly keyboardWillShowListener = (info: window.KeyboardInfo): void => {
    this.keyboardMotionDirection = 1;
    this.keyboardMotionConfig = info.config;
    this.keyboardMotionAnimated = info.animated;
    this.startKeyboardLayout(
      Math.max(0, info.endRect.height), info.config, info.animated, 1);
    if (this.keyboardSession.onWillShow(
      this.isAssistantConversation(), this.agentComposerActive)) {
      this.onKeyboardSessionStarted();
    }
  };
  private readonly keyboardWillHideListener = (info: window.KeyboardInfo): void => {
    this.keyboardMotionDirection = -1;
    this.keyboardMotionConfig = info.config;
    this.keyboardMotionAnimated = info.animated;
    this.startKeyboardLayout(0, info.config, info.animated, -1);
    this.keyboardSession.onWillHide();
    this.scheduleKeyboardFinishFallback();
    if (!this.keyboardSession.assistantOwned()) {
      this.getUIContext().getFocusController().clearFocus();
    }
  };
  private readonly keyboardDidHideListener = (_info: window.KeyboardInfo): void => {
    const assistantOwned = this.keyboardSession.assistantOwned();
    if (this.keyboardSession.consumeDidHide()) {
      this.clearKeyboardSessionUi(assistantOwned);
    }
  };
  private readonly syncListener: SyncStatusListener = (outcome: SyncOutcome): void => {
    if (outcome.status === SyncTaskStatus.success ||
      outcome.status === SyncTaskStatus.conflict) {
      if (outcome.pulled > 0 || outcome.pushed > 0 || outcome.conflicts > 0) {
        this.reload().catch(() => {
        });
      }
    }
    if (outcome.status !== SyncTaskStatus.running && this.syncReady && !this.loading && !this.initError) {
      this.refreshAccountPresentation().catch(() => {});
    }
    if (outcome.authExpired) {
      this.externalEvents = [];
      this.externalLoading = false;
      this.externalMessage = '';
      this.showSnackbar('登录已失效，请重新登录。本地任务仍保留。', '同步设置');
    }
  };
  private readonly agentTaskListener = (): void => {
    SyncEngine.shared().autoSync().catch(() => {
    });
  };
  private readonly externalCalendarListener = (): void => {
    this.ensureExternalCalendarWindow(true).catch(() => {
    });
  };
  private syncReady: boolean = false;
  private appearanceContext: common.ApplicationContext | undefined = undefined;
  private systemColorMode: ConfigurationConstant.ColorMode = ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT;
  private readonly systemAppearanceListener: systemConfiguration.UpdatedCallback = {
    onColorModeUpdated: (mode: ConfigurationConstant.ColorMode): void => {
      this.systemColorMode = mode;
      const dark = this.resolveDark(this.themeMode);
      if (dark !== this.dark) {
        this.dark = dark;
        this.applySystemBars();
        const context = this.getUIContext().getHostContext() as common.UIAbilityContext | undefined;
        if (context !== undefined) { TaskFormPublisher.request(context); }
      }
    },
    onFontSizeScaleUpdated: (scale: number): void => {
      this.systemFontBaseScale = scale;
      this.systemFontBaseReady = true;
      this.largeFont = scale * AppTextSize.scale(this.appTextSize) >= LARGE_FONT_SCALE;
      if (this.appTextSize !== AppTextSize.standard) { this.applyAppTextSize(this.appTextSize); }
    }
  };
  @Local systemFontBaseScale: number = 1;
  private appFontMultiplier: number = 1;
  private systemFontBaseReady: boolean = false;
  @Local dark: boolean = false;
  @Local appliedAppearance: AppearanceRules = new AppearanceRules();
  @Local appearanceSaving: boolean = false;
  @Local themeMode: string = ThemeMode.system;
  @Local themePalette: string = ThemePalette.qinghui;
  @Local appTextSize: string = AppTextSize.standard;
  @Local dynamicColor: boolean = false;
  @Local loading: boolean = true;
  @Local initError: string = '';
  @Local tasks: Task[] = [];
  @Local matrixProjection: Task[] = [];
  @Local matrixHasProjection: boolean = false;
  @Local matrixProjectionFailed: boolean = false;
  private matrixProjectedSource: Task[] | undefined = undefined;
  private matrixProjectedDay: string = '';
  private matrixWorkSource: Task[] | undefined = undefined;
  private matrixWorkDay: string = '';
  private matrixWorkToken: number = 0;
  @Local projects: TaskProject[] = [];
  @Local categories: TaskCategory[] = [];
  @Local tags: TaskTag[] = [];
  @Local selectedView: TaskView = TaskView.todayView();
  @Local viewData: TaskViewData = new TaskViewData();
  @Local taskCompletionPendingCount: number = 0;
  @Local listRevision: number = 0;
  @Local inboxCount: number = 0;
  @Local todayCount: number = 0;
  @Local upcomingCount: number = 0;
  @Local completedCount: number = 0;
  @Local activeSection: string = MainSection.tasks;
  @Local agentPageOpen: boolean = false;
  @Local agentComposerActive: boolean = false;
  @Local agentBackSignal: number = 0;
  @Local keyboardVisible: boolean = false;
  @Local keyboardLayoutHeightPx: number = 0;
  @Local keyboardMotionActive: boolean = false;
  private shellWindow: window.Window | undefined = undefined;
  @Local host: AgentRuntimeHost = AgentRuntimeHost.shared();
  @Local mainSections: string[] = MainSection.defaults();
  @Local drawerOpen: boolean = false;
  @Local managerOrigin: SearchJumpState | undefined = undefined;
  @Local headerMenuOpen: boolean = false;
  @Local taskSelection: TaskListSelection = new TaskListSelection();
  @Local batchAction: TaskBatchAction | undefined = undefined;
  @Local batchSeriesConfirmation: TaskBatchRequest | undefined = undefined;
  @Local batchProjects: TaskProject[] = [];
  @Local batchBusy: boolean = false;
  @Local taskSortSheetOpen: boolean = false;
  @Local taskSortMode: string = TaskSortMode.date;
  @Local reordering: boolean = false;
  private taskSortReadRevision: number = 0;
  private readonly taskSortReads = new Map<string, Promise<TaskSortSettings>>();
  private readonly taskSortSettings = new Map<string, TaskSortSettings>();
  private readonly taskSortWrites = new Map<string, Promise<void>>();
  private selectionGeneration: number = 0;
  private batchUndo: TaskBatchResult | undefined = undefined;
  @Local quickActionTask: Task | undefined = undefined;
  @Local quickAddOpen: boolean = false;
  @Local quickAddInitialDate: string = todayIso();
  @Local quickAddInitialTime: string = '';
  @Local quickAddInitialTitle: string = '';
  @Local quickAddInitialNote: string = '';
  @Local quickAddRestoredDraft: QuickCaptureDraft | undefined = undefined;
  @Local editorQuickCapture: QuickCaptureDraft | undefined = undefined;
  private returnToQuickCapture: boolean = false;
  @Local editorOpen: boolean = false;
  @Local editorClosing: boolean = false;
  @Local editorTaskId: string = '';
  @Local editorDraftTask: Task | undefined = undefined;
  @Local editorDraftTags: TaskTag[] = [];
  @Local editorDraftRequiresDiscard: boolean = true;
  @Local editorAdvancedOpen: boolean = false;
  @Local editorDirty: boolean = false;
  @Local editorDiscardOpen: boolean = false;
  @Local completedExpanded: boolean = false;
  @Local completedMode: string = CompletedTasksMode.collapse;
  @Local trashRetentionDays: number = QhInteractionRules.trashRetentionDefaultDays;
  @Local calendarMaxTasks: number = QhInteractionRules.calendarTaskLimitDefault;
  @Local calendarTitleChars: number = QhInteractionRules.calendarTitleCharsLong;
  @Local taskFilterCriteria: TaskFilterCriteria = new TaskFilterCriteria();
  @Local activeFilterId: string = '';
  @Local savedFilters: SavedTaskFilter[] = [];
  @Local taskFilterSheetOpen: boolean = false;
  @Local searchOpen: boolean = false;
  @Local searchQuery: string = '';
  @Local searchGlobal: boolean = true;
  @Local searchJumpActive: boolean = false;
  @Local searchSourceRevision: number = 0;
  private searchScope: CurrentTaskSearchScope | undefined = undefined;
  private searchToday: string = todayIso();
  private searchJump: SearchJumpState | undefined = undefined;
  private taskViewScroller: Scroller = new Scroller();
  @Local restoreSearchAfterEditor: boolean = false;
  @Local calendarMonth: string = todayIso().substring(0, 7);
  private readonly calendarMonthCache: CalendarMonthProjectionCache = new CalendarMonthProjectionCache();
  @Local calendarSelectedDate: string = todayIso();
  @Local calendarExpandedDate: string = '';
  @Local calendarViewMode: string = CalendarViewMode.month;
  @Local calendarMonthStyle: string = CalendarMonthStyle.schedule;
  @Local calendarWeekGrid: boolean = true;
  @Local calendarShowLunar: boolean = false;
  @Local calendarShowHolidays: boolean = false;
  @Local calendarShowObservances: boolean = false;
  @Local calendarCategoryIds: string[] = [];
  @Local calendarProjectId: string = 'all';
  @Local calendarTagId: string = 'all';
  @Local calendarDatePickerOpen: boolean = false;
  @Local largeFont: boolean = false;
  @Local matrixCategoryIds: string[] = [];
  @Local matrixProjectId: string = 'all';
  @Local matrixTagId: string = 'all';
  @Local matrixPriority: string = 'all';
  @Local contextFilterOpen: boolean = false;
  @Local contextFilterTarget: string = '';
  @Local cutoutTopInset: number = 0;
  @Local cutoutLeftInset: number = 0;
  @Local cutoutRightInset: number = 0;
  @Local externalDetail?: ExternalCalendarEvent;
  @Local externalEvents: ExternalCalendarEvent[] = [];
  @Local externalLoading: boolean = false;
  @Local externalMessage: string = '';
  @Local externalTone: string = 'warning';
  private externalFetchKey: string = '';
  private externalVisibleWindow: string = '';
  private externalFetching: Promise<void> | undefined = undefined;
  @Local boardLayouts: OrganizerEntity[] = [];
  @Local boardShownProjects: string[] = [];
  @Local boardDismissal: number = 0;
  @Local saveTemplateProject: TaskProject | undefined = undefined;
  @Local boardOverlayOpen: boolean = false;
  private pendingBoardUndo: BoardEdit | undefined = undefined;
  @Local planningDismissal: number = 0;
  private calendarPlanningOpen: boolean = false;
  private pendingScheduleUndo: ScheduleEdit | undefined = undefined;
  private calendarPlanningTasks: Task[] = [];
  @Local snackbarVisible: boolean = false;
  @Local snackbarMessage: string = '';
  @Local snackbarDetail: string = '';
  @Local snackbarAction: string = '';
  @Local taskPullRefreshing: boolean = false;
  private completionUndo: CompletionUndo | undefined = undefined;
  private snackbarTimer: number = -1;
  private snackbarRevision: number = 0;

  aboutToAppear(): void {
    this.pathStack.setInterception({ didShow: (_from: NavDestinationContext | NavBar, to: NavDestinationContext | NavBar) => {
      this.childNavigation.showRoute(
        typeof to === 'string' ? '' : to.pathInfo.name,
        this.pathStack.size()
      );
    } });
    this.updateKeyboardAvoidMode();
    this.largeFont = this.detectLargeFont();
    this.observeSystemAppearance();
    this.dark = this.resolveDark(this.themeMode);
    this.applySystemBars();
    subscribeTaskChanged(this.taskChangeListener);
    subscribeReminderNotice(this.noticeListener);
    subscribeReminderLaunch(this.launchListener);
    subscribeShareLaunch(this.shareLaunchListener);
    subscribeFormLaunch(this.formLaunchListener);
    SyncEngine.shared().subscribe(this.syncListener);
    this.host.subscribeTaskChanged(this.agentTaskListener);
    subscribeExternalCalendarChanged(this.externalCalendarListener);
    this.initialize();
  }

  aboutToDisappear(): void {
    this.matrixWorkToken += 1;
    this.matrixWorkSource = undefined;
    this.dismissSnackbar();
    this.shellWindow?.off('keyboardHeightChange', this.keyboardHeightListener);
    this.shellWindow?.off('keyboardWillShow', this.keyboardWillShowListener);
    this.shellWindow?.off('keyboardWillHide', this.keyboardWillHideListener);
    this.shellWindow?.off('keyboardDidHide', this.keyboardDidHideListener);
    this.keyboardSession.forceDidHide();
    this.clearKeyboardFinishFallback();
    this.keyboardMotion = undefined;
    this.keyboardMotionActive = false;
    this.keyboardMotionDirection = 0;
    this.keyboardMotionConfig = undefined;
    this.keyboardMotionAnimated = undefined;
    this.keyboardFrameToken += 1;
    this.keyboardFrameQueued = false;
    this.keyboardLayoutHeightPx = 0;
    this.keyboardLayoutTargetPx = 0;
    this.shellWindow = undefined;
    this.appearanceContext?.offSystemConfigurationUpdated(this.systemAppearanceListener);
    this.appearanceContext = undefined;
    unsubscribeTaskChanged(this.taskChangeListener);
    unsubscribeReminderNotice(this.noticeListener);
    unsubscribeReminderLaunch(this.launchListener);
    unsubscribeShareLaunch(this.shareLaunchListener);
    unsubscribeFormLaunch(this.formLaunchListener);
    SyncEngine.shared().unsubscribe(this.syncListener);
    this.host.unsubscribeTaskChanged(this.agentTaskListener);
    unsubscribeExternalCalendarChanged(this.externalCalendarListener);
  }

  private drawerCanOpen(): boolean {
    return this.childNavigation.drawerAvailable() && this.pathStack.size() === 0 &&
      !this.searchOpen && this.externalDetail === undefined && this.managerOrigin === undefined &&
      (this.activeSection !== MainSection.calendar || this.calendarViewMode === CalendarViewMode.list ||
        this.calendarViewMode === CalendarViewMode.year) &&
      !this.editorOpen &&
      !this.quickAddOpen &&
      !this.taskFilterSheetOpen &&
      !this.contextFilterOpen &&
      !this.headerMenuOpen &&
      !this.taskSelection.active &&
      !this.taskSortSheetOpen;
  }

  onPageShow(): void {
    this.applyAppTextSize(this.appTextSize);
    this.consumePendingLaunches();
    this.refreshMatrixProjection();
    if (this.syncReady) {
      SyncEngine.shared().autoSync().catch(() => {
      });
    }
  }

  private isAssistantConversation(): boolean {
    return this.activeSection === MainSection.assistant && !this.agentPageOpen &&
      !this.editorOpen && this.settingsForm.length === 0 && this.childNavigation.route.length === 0;
  }

  @Monitor('activeSection', 'agentPageOpen', 'editorOpen', 'settingsForm', 'childNavigation.route')
  updateKeyboardAvoidMode(): void {
    // The assistant consumes one inset inside its stable chat surface. Resizing the
    // page as well would count the keyboard twice and move the top chrome.
    this.getUIContext().setKeyboardAvoidMode(this.assistantOwnsKeyboardLayout()
      ? KeyboardAvoidMode.NONE : KeyboardAvoidMode.RESIZE_WITH_CARET);
  }

  private onKeyboardSessionStarted(): void {
    this.clearKeyboardFinishFallback();
    this.updateKeyboardAvoidMode();
  }

  @Monitor('agentComposerActive')
  onAgentComposerActiveChanged(): void {
    this.keyboardSession.claimComposer(this.isAssistantConversation(), this.agentComposerActive);
    this.updateKeyboardAvoidMode();
  }

  private finishKeyboardSession(): void {
    if (!this.keyboardSession.visible()) { return; }
    const assistantOwned = this.keyboardSession.assistantOwned();
    this.keyboardSession.forceDidHide();
    this.clearKeyboardSessionUi(assistantOwned);
  }

  private clearKeyboardSessionUi(assistantOwned: boolean): void {
    // Back may arrive between willShow and the first positive height.
    // The session was valid even if the bottom bar never disappeared.
    // Clear focus after the IME animation. Transferring it during the animation can
    // trigger a second avoidance pass, or steal focus from a newly opened subpage.
    const clearFocus = !assistantOwned || this.isAssistantConversation();
    this.keyboardVisible = false;
    if (this.keyboardLayoutTargetPx !== 0) {
      this.startKeyboardLayout(0, undefined, undefined, -1);
    }
    this.clearKeyboardFinishFallback();
    if (clearFocus) {
      this.getUIContext().getFocusController().clearFocus();
    }
    this.updateKeyboardAvoidMode();
  }

  private scheduleKeyboardFinishFallback(): void {
    if (!this.keyboardSession.visible()) { return; }
    this.clearKeyboardFinishFallback();
    const sessionId = this.keyboardSession.sessionId();
    this.keyboardHideFallbackTimer = setTimeout(() => {
      this.keyboardHideFallbackTimer = -1;
      if (this.keyboardSession.visible() && this.keyboardSession.sessionId() === sessionId) {
        this.finishKeyboardSession();
      }
    }, QhMotion.emphasizedMs * 2);
  }

  private clearKeyboardFinishFallback(): void {
    if (this.keyboardHideFallbackTimer < 0) { return; }
    clearTimeout(this.keyboardHideFallbackTimer);
    this.keyboardHideFallbackTimer = -1;
  }

  private assistantComposerOwnsKeyboard(): boolean {
    return this.keyboardSession.composerOwned() ||
      (this.isAssistantConversation() && (
        this.agentComposerActive ||
        this.keyboardLayoutTargetPx > 0 ||
        this.keyboardLayoutHeightPx > 0
      ));
  }

  private assistantOwnsKeyboardLayout(): boolean {
    return this.keyboardSession.assistantOwned() ||
      (!this.keyboardSession.visible() && this.isAssistantConversation());
  }

  private assistantBottomChromeHeight(): number {
    if (this.activeSection !== MainSection.assistant || this.agentPageOpen ||
      this.mainSections.length <= 1) {
      return 0;
    }
    return this.largeFont ? 80 : QhControl.bottomBarHeight;
  }

  private handleKeyboardHeightChange(heightPx: number): void {
    const target = Math.max(0, heightPx);
    if (this.keyboardMotionActive && this.keyboardMotion !== undefined) {
      // Every callback during a live motion belongs to that motion unless it
      // lands outside the whole start-to-target band. That keeps positive
      // intermediate heights from reversing a willHide motion.
      const motion = this.keyboardMotion;
      const resolvedTarget = motion.resolveReportedTarget(target);
      if (Math.abs(resolvedTarget - this.keyboardLayoutTargetPx) <= 0.01) {
        return;
      }
      const previousDirection = this.keyboardMotionDirection;
      const direction = resolvedTarget > motion.startPx() ? 1 : -1;
      this.keyboardMotionDirection = direction;
      this.startKeyboardLayout(
        resolvedTarget,
        direction === previousDirection ? this.keyboardMotionConfig : undefined,
        direction === previousDirection ? this.keyboardMotionAnimated : undefined,
        direction);
      return;
    }
    const direction = target > 0 ? 1 : -1;
    if (this.keyboardMotionDirection === direction) {
      if (Math.abs(this.keyboardLayoutTargetPx - target) <= 1) {
        return;
      }
      this.startKeyboardLayout(
        target, this.keyboardMotionConfig, this.keyboardMotionAnimated, direction);
      return;
    }
    this.keyboardMotionDirection = direction;
    this.startKeyboardLayout(target, undefined, undefined, direction);
  }

  private startKeyboardLayout(
    heightPx: number,
    config: window.WindowAnimationConfig | undefined,
    animated: boolean | undefined,
    direction: number,
  ): void {
    const target = Math.max(0, heightPx);
    const reduceMotion = accessibility.isAnimationReduceEnabledSync();
    if (this.keyboardMotionActive &&
      Math.abs(this.keyboardLayoutTargetPx - target) < 0.01 &&
      animated !== false && !reduceMotion) {
      return;
    }
    this.keyboardLayoutTargetPx = target;
    if (animated === false || reduceMotion || Math.abs(this.keyboardLayoutHeightPx - target) < 0.01) {
      this.finishKeyboardLayout(target);
      return;
    }
    this.keyboardMotion = this.createKeyboardMotion(
      this.keyboardLayoutHeightPx, target, config, direction);
    this.keyboardMotionActive = true;
    this.scheduleKeyboardMotionFrame();
  }

  private finishKeyboardLayout(targetPx: number): void {
    this.keyboardMotion = undefined;
    this.keyboardMotionActive = false;
    this.keyboardLayoutHeightPx = targetPx;
    this.keyboardLayoutTargetPx = targetPx;
  }

  private createKeyboardMotion(
    fromPx: number,
    targetPx: number,
    config: window.WindowAnimationConfig | undefined,
    direction: number,
  ): AgentKeyboardMotion {
    const now = Date.now();
    if (config !== undefined) {
      const params = config.param ?? [];
      if (config.curve === window.WindowAnimationCurve.LINEAR) {
        return new AgentKeyboardMotion(
          fromPx, targetPx, AgentKeyboardCurve.LINEAR, config.duration ?? 240, [], now);
      }
      if (config.curve === window.WindowAnimationCurve.CUBIC_BEZIER && params.length >= 4) {
        return new AgentKeyboardMotion(
          fromPx, targetPx, AgentKeyboardCurve.CUBIC_BEZIER, config.duration ?? 240, params, now);
      }
      if (config.curve === window.WindowAnimationCurve.INTERPOLATION_SPRING && params.length >= 4) {
        return new AgentKeyboardMotion(
          fromPx, targetPx, AgentKeyboardCurve.SPRING, 0, params, now);
      }
    }
    const velocity = direction > 0 ? 0 : 4;
    return new AgentKeyboardMotion(
      fromPx, targetPx, AgentKeyboardCurve.SPRING, 0, [velocity, 1, 342, 37], now);
  }

  private scheduleKeyboardMotionFrame(): void {
    if (this.keyboardFrameQueued) {
      return;
    }
    this.keyboardFrameQueued = true;
    const token = ++this.keyboardFrameToken;
    this.getUIContext().postFrameCallback(
      new KeyboardMotionFrame(token, (callbackToken: number) => {
        this.onKeyboardMotionFrame(callbackToken);
      }));
  }

  private onKeyboardMotionFrame(token: number): void {
    if (token !== this.keyboardFrameToken) {
      return;
    }
    this.keyboardFrameQueued = false;
    const motion = this.keyboardMotion;
    if (motion === undefined) {
      this.keyboardMotionActive = false;
      return;
    }
    const now = Date.now();
    if (motion.doneAt(now)) {
      this.finishKeyboardLayout(motion.targetPx());
      return;
    }
    this.keyboardLayoutHeightPx = Math.max(0, motion.valueAt(now));
    this.scheduleKeyboardMotionFrame();
  }

  private async requestKeyboardHide(): Promise<void> {
    if (!this.keyboardSession.visible() && this.agentComposerActive && this.isAssistantConversation()) {
      // A hardware keyboard or an interrupted focus request may never emit didHide.
      this.getUIContext().getFocusController().clearFocus();
      return;
    }
    const sessionId = this.keyboardSession.sessionId();
    this.keyboardSession.onWillHide();
    try {
      await inputMethod.getController().hideTextInput();
      if (this.keyboardSession.visible() && this.keyboardSession.sessionId() === sessionId) {
        this.scheduleKeyboardFinishFallback();
      }
    } catch (_) {
      // A detached input client may reject without dispatching didHide. Allow
      // another Back to retry, but leave a newer keyboard session alone.
      if (this.keyboardSession.visible() && this.keyboardSession.sessionId() === sessionId) {
        this.finishKeyboardSession();
      }
    }
  }

  // Unwind one active layer at a time. Returning false after every layer is closed
  // lets the system background the app.
  onBackPress(): boolean {
    if (this.handleEditorBack()) { return true; }
    if (this.childNavigation.dismissLayer(this.childNavigation.route)) { return true; }
    if (this.externalDetail) { this.externalDetail = undefined; return true; }
    if (this.boardOverlayOpen && this.activeSection === MainSection.tasks) {
      this.boardDismissal += 1;
      this.boardOverlayOpen = false;
      return true;
    }
    if (this.calendarPlanningOpen && this.activeSection === MainSection.calendar) {
      this.planningDismissal += 1;
      this.calendarPlanningOpen = false;
      return true;
    }
    if (this.contextFilterOpen) {
      this.closeContextFilter();
      return true;
    }
    if (this.calendarDatePickerOpen) {
      this.closeCalendarDatePicker();
      return true;
    }
    if (this.taskFilterSheetOpen) {
      this.setTaskFilterOpen(false);
      this.consumePendingLaunches();
      return true;
    }
    if (this.taskSortSheetOpen) {
      this.closeTaskSortSheet();
      return true;
    }
    if (this.quickActionTask !== undefined) {
      this.quickActionTask = undefined;
      return true;
    }
    if (this.batchSeriesConfirmation !== undefined) {
      this.batchSeriesConfirmation = undefined;
      return true;
    }
    if (this.batchAction !== undefined) {
      this.batchAction = undefined;
      return true;
    }
    if (this.taskSelection.active) {
      this.cancelTaskSelection();
      return true;
    }
    if (this.quickAddOpen) {
      if (this.quickAddBack) { this.quickAddBack(); } else { this.setQuickAddOpen(false); }
      return true;
    }
    if (this.activeSection === MainSection.assistant &&
      (this.agentComposerActive || this.keyboardVisible) &&
      this.settingsForm.length === 0 && this.childNavigation.route.length === 0) {
      // A Back delivered to the page during IME dismissal still belongs to that
      // keyboard session. Consume it before closing a subpage or backgrounding.
      if (!this.keyboardSession.hiding()) {
        this.requestKeyboardHide();
      }
      return true;
    }
    if (this.activeSection === MainSection.assistant && this.agentPageOpen) {
      this.agentBackSignal += 1;
      return true;
    }
    if (this.pathStack.size() === 0 && !this.drawerOpen && !this.searchOpen && this.activeSection === MainSection.calendar && this.calendarExpandedDate.length > 0) {
      this.updateCalendarExpanded('');
      return true;
    }
    if (this.drawerOpen) {
      this.drawerOpen = false;
      return true;
    }
    if (this.pathStack.size() > 0) {
      const names = this.pathStack.getAllPathName();
      const currentRoute = names.length > 0 ? names[names.length - 1] : '';
      if (currentRoute === 'management') {
        this.closeManagement();
        return true;
      }
      if (currentRoute === 'completed') {
        this.closeCompletedArchive();
        return true;
      }
      this.popChildPage();
      return true;
    }
    if (this.searchOpen) { this.closeTaskSearch(); return true; }
    if (this.searchJumpActive) {
      this.returnFromSearchJump();
      return true;
    }
    if (this.managerOrigin !== undefined) { this.returnToFilterManager(); return true; }
    const root = this.mainSections[0] ?? MainSection.tasks;
    if (this.activeSection !== root) {
      this.selectMainSection(root);
      return true;
    }
    return false;
  }

  private selectMainSection(section: string): void {
    if (this.searchOpen) { this.closeTaskSearch(); }
    if (section !== this.activeSection) { this.leaveTaskPreview(); }
    this.activeSection = section;
    this.drawerOpen = false;
    this.headerMenuOpen = false;
    this.calendarDatePickerOpen = false;
    if (this.contextFilterOpen) { this.closeContextFilter(); }
    if (section === MainSection.calendar) {
      this.ensureExternalCalendarWindow(false).catch(() => {});
    }
  }

  // Window listeners are attached once per window; re-attaching would stack keyboard
  // callbacks and make IME height jump. Bar colors stay with QhSystemBarScrim so a
  // modal scrim and the page theme cannot overwrite each other.
  private applySystemBars(): void {
    const hostContext = this.getUIContext().getHostContext();
    if (hostContext === undefined) {
      return;
    }
    window.getLastWindow(hostContext as common.UIAbilityContext).then((windowClass: window.Window) => {
      if (this.shellWindow !== windowClass) {
        this.shellWindow?.off('keyboardHeightChange', this.keyboardHeightListener);
        this.shellWindow?.off('keyboardWillShow', this.keyboardWillShowListener);
        this.shellWindow?.off('keyboardWillHide', this.keyboardWillHideListener);
        this.shellWindow?.off('keyboardDidHide', this.keyboardDidHideListener);
        this.shellWindow = windowClass;
        windowClass.on('keyboardHeightChange', this.keyboardHeightListener);
        try {
          windowClass.on('keyboardWillShow', this.keyboardWillShowListener);
          windowClass.on('keyboardWillHide', this.keyboardWillHideListener);
          windowClass.on('keyboardDidHide', this.keyboardDidHideListener);
          this.keyboardLifecycleSupported = true;
        } catch (_) {
          windowClass.off('keyboardWillShow', this.keyboardWillShowListener);
          windowClass.off('keyboardWillHide', this.keyboardWillHideListener);
          windowClass.off('keyboardDidHide', this.keyboardDidHideListener);
          this.keyboardLifecycleSupported = false;
        }
      }
      this.applyCutoutInsets(windowClass);
      // The controller owns system bar colors so an active modal scrim and the
      // theme base cannot overwrite each other.
      QhSystemBarScrim.attach(windowClass, this.dark);
    }).catch((error: BusinessError) => {
      console.error(`Task shell window lookup failed: ${error.message}`);
    });
  }

  private applyCutoutInsets(windowClass: window.Window): void {
    try {
      const cutout = windowClass.getWindowAvoidArea(window.AvoidAreaType.TYPE_CUTOUT);
      const system = windowClass.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM);
      if (!cutout.visible) {
        this.cutoutTopInset = 0;
        this.cutoutLeftInset = 0;
        this.cutoutRightInset = 0;
        return;
      }
      const top = Math.max(0, cutout.topRect.height - system.topRect.height);
      const left = Math.max(0, cutout.leftRect.width - system.leftRect.width);
      const right = Math.max(0, cutout.rightRect.width - system.rightRect.width);
      this.cutoutTopInset = top > 0 ? this.getUIContext().px2vp(top) : 0;
      this.cutoutLeftInset = left > 0 ? this.getUIContext().px2vp(left) : 0;
      this.cutoutRightInset = right > 0 ? this.getUIContext().px2vp(right) : 0;
    } catch (error) {
      this.cutoutTopInset = 0;
      this.cutoutLeftInset = 0;
      this.cutoutRightInset = 0;
    }
  }

  private resolveDark(mode: string): boolean {
    if (mode === ThemeMode.dark) {
      return true;
    }
    if (mode === ThemeMode.light) {
      return false;
    }
    return this.systemColorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
  }

  private observeSystemAppearance(): void {
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext | undefined;
    if (context !== undefined) {
      this.systemColorMode = context.config.colorMode ?? ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT;
      this.appearanceContext = context.getApplicationContext();
      this.appearanceContext.onSystemConfigurationUpdated(this.systemAppearanceListener);
    }
  }

  private systemAccent(): string {
    try {
      const value = this.getUIContext().getHostContext()?.resourceManager.getColorSync($r('sys.color.ohos_id_color_activated').id);
      return value === undefined ? '' : '#' + (value & 0xFFFFFF).toString(16).padStart(6, '0');
    } catch (_) { return ''; }
  }

  private applyAppearance(): void {
    setSystemAccent(this.dynamicColor ? this.systemAccent() : '');
    this.dark = this.resolveDark(this.themeMode);
    const mode = this.themeMode === ThemeMode.system ? ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET :
      (this.dark ? ConfigurationConstant.ColorMode.COLOR_MODE_DARK : ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT);
    try {
      this.appearanceContext?.setColorMode(mode);
    } catch (error) {
      console.error('QH native color mode update failed');
    }
    this.applySystemBars();
  }

  private detectLargeFont(): boolean {
    let systemScale = 1;
    try {
      const scale = uiAppearance.getFontScale();
      if (typeof scale === 'number' && scale > 0) {
        systemScale = scale;
      }
    } catch (error) {
      console.error('QH system font scale read failed');
    }
    const hostContext = this.getUIContext().getHostContext();
    if (hostContext === undefined) {
      return systemScale >= QhControlPolicy.largeFontScale;
    }
    const configScale = (hostContext as common.UIAbilityContext).config.fontSizeScale;
    const effectiveScale = typeof configScale === 'number'
      ? Math.max(systemScale, configScale)
      : systemScale;
    return effectiveScale >= LARGE_FONT_SCALE;
  }

  private applyAppTextSize(size: string, explicit: boolean = false): void {
    const hostContext = this.getUIContext().getHostContext();
    if (hostContext === undefined) {
      return;
    }
    try {
      const currentScale = Math.max(1, uiAppearance.getFontScale());
      if (!this.systemFontBaseReady) {
        this.systemFontBaseScale = currentScale;
        this.systemFontBaseReady = true;
      }
      const multiplier = AppTextSize.scale(size);
      if (!explicit && multiplier === 1) {
        this.largeFont = this.detectLargeFont();
        return;
      }
      const targetScale = this.systemFontBaseScale * multiplier;
      const applicationContext = (hostContext as common.UIAbilityContext).getApplicationContext();
      applicationContext.setFontSizeScale(
        Math.min(2, Math.max(0.5, targetScale))
      );
      this.appFontMultiplier = multiplier;
    } catch (error) {
      console.error('QH application font scale update failed');
    }
    this.largeFont = this.detectLargeFont();
  }

  private async applyAppearanceRules(draft: AppearanceRules, mode: string = this.themeMode,
    brand: string = this.themePalette, dynamic: boolean = this.dynamicColor): Promise<boolean> {
    const context = this.getUIContext().getHostContext();
    if (context === undefined || this.appearanceSaving) {
      return false;
    }
    this.appearanceSaving = true;
    try {
      const saved = await persistAppearanceProfile(context as common.UIAbilityContext, draft, mode, brand, dynamic);
      this.appliedAppearance = saved.rules;
      this.themeMode = saved.display.mode;
      this.themePalette = saved.display.brand;
      this.dynamicColor = saved.display.dynamic;
      setThemePalette(saved.display.brand);
      setQhAppearance(saved.rules);
      this.applyAppearance();
      TaskFormPublisher.request(context as common.UIAbilityContext);
      return true;
    } catch (error) {
      console.error('QH appearance rule save failed');
      return false;
    } finally {
      this.appearanceSaving = false;
    }
  }

  private async changeThemeMode(mode: string): Promise<void> {
    const next = parseAppearanceRules(JSON.stringify(this.appliedAppearance));
    next.mode = next.mode === undefined ? undefined : mode;
    if (!await this.applyAppearanceRules(next, mode)) {
      this.showSnackbar('主题模式保存失败', '');
    }
  }

  private async changeThemePalette(palette: string): Promise<void> {
    const next = parseAppearanceRules(JSON.stringify(this.appliedAppearance));
    next.brand = next.brand === undefined ? undefined : palette;
    if (!await this.applyAppearanceRules(next, this.themeMode, palette, false)) {
      this.showSnackbar('品牌配色保存失败', '');
    }
  }

  private async changeAppTextSize(size: string): Promise<void> {
    this.appTextSize = size;
    this.applyAppTextSize(size, true);
    try {
      await AppPreferences.shared().setAppTextSize(size);
    } catch (error) {
      console.error('QH application text size save failed');
    }
  }

  private async changeMainSections(sections: string[]): Promise<void> {
    if (sections.length === 0) {
      return;
    }
    this.mainSections = sections.slice();
    if (this.mainSections.indexOf(this.activeSection) < 0) {
      this.activeSection = this.mainSections[0];
    }
    try {
      await AppPreferences.shared().setMainSections(this.mainSections);
    } catch (error) {
      console.error('QH main section preference save failed');
    }
  }

  private async initialize(): Promise<void> {
    this.loading = true;
    this.initError = '';
    try {
      const hostContext = this.getUIContext().getHostContext();
      if (hostContext === undefined) {
        throw new Error('UIAbilityContext is unavailable');
      }
      await TaskRepository.shared().initialize(hostContext as common.UIAbilityContext);
      await AppPreferences.shared().initialize(hostContext as common.UIAbilityContext);
      await SyncEngine.shared().initialize(hostContext as common.UIAbilityContext);
      await ExternalCalendarCache.shared().initialize(hostContext as common.UIAbilityContext);
      this.syncReady = true;
      const profile = await readAppearanceProfile(hostContext as common.UIAbilityContext);
      this.appliedAppearance = profile?.rules ?? new AppearanceRules();
      const display = profile?.display ?? appearanceDevicePreferences(
        this.appliedAppearance,
        await AppPreferences.shared().getThemeMode(),
        await AppPreferences.shared().getThemePalette(),
        await AppPreferences.shared().getDynamicColor()
      );
      this.themeMode = display.mode;
      this.themePalette = display.brand;
      this.dynamicColor = display.dynamic;
      setThemePalette(display.brand);
      setQhAppearance(this.appliedAppearance);
      this.appTextSize = await AppPreferences.shared().getAppTextSize();
      this.applyAppTextSize(this.appTextSize);
      this.completedMode = await AppPreferences.shared().getCompletedTasksMode();
      this.trashRetentionDays = await AppPreferences.shared().getTrashRetentionDays();
      this.calendarMaxTasks = await AppPreferences.shared().getCalendarMaxTasks();
      this.calendarTitleChars = await AppPreferences.shared().getCalendarTitleChars();
      this.mainSections = await AppPreferences.shared().getMainSections();
      if (QhControlPolicy.stateRestoreMainSection) {
        const savedSection = await AppPreferences.shared().getActiveMainSection();
        if (savedSection.length > 0 &&
          QhControlPolicy.stateRestorableSections.indexOf(savedSection) >= 0 &&
          this.mainSections.indexOf(savedSection) >= 0) {
          this.activeSection = savedSection;
        }
      }
      if (this.mainSections.indexOf(this.activeSection) < 0) {
        this.activeSection = this.mainSections[0];
      }
      const filterState = await AppPreferences.shared().getTaskFilterState();
      this.activeFilterId = filterState.activeFilterId;
      this.taskFilterCriteria = filterState.criteria;
      this.applyAppearance();
      const savedView = await AppPreferences.shared().getCalendarView();
      const savedDate = await AppPreferences.shared().getCalendarSelectedDate();
      const savedStyle = await AppPreferences.shared().getCalendarMonthStyle();
      const savedCategories = await AppPreferences.shared().getCalendarCategories();
      const savedProject = await AppPreferences.shared().getCalendarProject();
      const savedTag = await AppPreferences.shared().getCalendarTag();
      const savedWeekGrid = await AppPreferences.shared().getCalendarWeekGrid();
      const savedShowLunar = await AppPreferences.shared().getCalendarShowLunar();
      const savedShowHolidays = await AppPreferences.shared().getCalendarShowHolidays();
      const savedShowObservances = await AppPreferences.shared().getCalendarShowObservances();
      this.calendarViewMode = isCalendarViewMode(savedView) ? savedView : CalendarViewMode.month;
      this.calendarSelectedDate = isValidIsoDate(savedDate) ? savedDate : todayIso();
      this.calendarMonth = this.calendarSelectedDate.substring(0, 7);
      this.calendarMonthStyle = isCalendarMonthStyle(savedStyle)
        ? savedStyle
        : CalendarMonthStyle.schedule;
      this.calendarWeekGrid = savedWeekGrid;
      this.calendarShowLunar = savedShowLunar;
      this.calendarShowHolidays = savedShowHolidays;
      if (!savedShowHolidays && savedShowObservances) {
        this.calendarShowObservances = false;
        AppPreferences.shared().setCalendarShowObservances(false).catch(() => {
          console.error('QH calendar observance normalization failed');
        });
      } else {
        this.calendarShowObservances = savedShowObservances;
      }
      this.calendarCategoryIds = savedCategories;
      this.calendarProjectId = savedProject.length > 0 ? savedProject : 'all';
      this.calendarTagId = savedTag.length > 0 ? savedTag : 'all';
      this.matrixCategoryIds = await AppPreferences.shared().getMatrixCategories();
      this.matrixProjectId = await AppPreferences.shared().getMatrixProject();
      this.matrixTagId = await AppPreferences.shared().getMatrixTag();
      this.matrixPriority = await AppPreferences.shared().getMatrixPriority();
      await TaskRepository.shared().purgeExpiredTrash(this.trashRetentionDays);
      await this.reload();
    } catch (error) {
      this.initError = '本地数据初始化失败，请重试。';
    } finally {
      this.loading = false;
      this.consumePendingLaunches();
      if (this.syncReady) {
        SyncEngine.shared().autoSync().catch(() => {
        });
      }
    }
  }

  private consumePendingLaunches(): void {
    if (this.loading || this.editorOpen || this.quickAddOpen || this.editorDiscardOpen ||
      this.taskSelection.active) {
      return;
    }
    const formTarget = FormLaunchIntents.takeNext();
    if (formTarget !== undefined) {
      this.applyFormLaunch(formTarget);
      if (this.editorOpen || this.quickAddOpen) {
        return;
      }
    }
    const shareError = ShareLaunchIntents.takeNextError();
    if (shareError.length > 0) {
      this.showSnackbar(shareError, '');
    }
    const shared = ShareLaunchIntents.takeNext();
    if (shared !== undefined) {
      this.headerMenuOpen = false;
      this.openQuickCapture(todayIso(), '', shared.title, shared.note);
      return;
    }
    const taskKey = ReminderLaunchIntents.takeTaskKey();
    if (taskKey.length > 0) {
      this.headerMenuOpen = false;
      this.openEditorById(taskKey);
    }
  }

  private applyFormLaunch(target: FormLaunchTarget): void {
    while (this.pathStack.size() > 0) {
      this.pathStack.pop(false);
    }
    this.childNavigation.clearRoute();
    this.searchOpen = false;
    this.searchQuery = '';
    this.contextFilterOpen = false;
    this.boardOverlayOpen = false;
    this.settingsForm = '';
    this.quickActionTask = undefined;
    this.externalDetail = undefined;
    this.calendarPlanningOpen = false;
    this.drawerOpen = false;
    this.headerMenuOpen = false;
    if (target.action === TASK_FORM_ACTION_CALENDAR) {
      const date = target.date.length > 0 ? target.date : todayIso();
      this.activeSection = MainSection.calendar;
      this.anchorCalendarDate(date);
      this.changeCalendarView(target.date.length > 0 ? CalendarViewMode.day : CalendarViewMode.week);
      return;
    }
    const fromWeek = target.source === TASK_FORM_SOURCE_WEEK_CALENDAR;
    if (fromWeek) {
      const date = isValidIsoDate(target.date) ? target.date : todayIso();
      this.activeSection = MainSection.calendar;
      this.anchorCalendarDate(date);
      this.changeCalendarView(CalendarViewMode.week);
    } else {
      this.activeSection = MainSection.tasks;
      this.selectView(TaskView.todayView()).catch(() => {
        this.showSnackbar('任务加载失败，请重试。', '');
      });
    }
    if (target.action === 'task' && target.taskId.length > 0) {
      this.openEditorById(target.taskKey());
    } else if (target.action === 'quick_add') {
      this.openNewTaskEditor(todayIso());
    }
  }

  private todayPlan: DayPlanItem[] = [];
  private todayPlanDate: string = '';

  private async refreshAccountPresentation(): Promise<void> {
    const generation = TaskRepository.shared().accountGeneration;
    const account = await HttpSettingsStore.shared().getAccount();
    if (generation !== TaskRepository.shared().accountGeneration) { return; }
    if (generation !== this.homeGeneration || (account?.workspaceId ?? '') !== this.homeWorkspace) {
      await this.reload();
    } else {
      this.accountLabel = account?.displayName || account?.email || '';
      this.workspaceLabel = account?.workspaceName ?? '';
    }
  }

  private reload(): Promise<void> {
    return this.screenRefresh.refresh(() => TaskRepository.shared().accountGeneration,
      (valid: () => boolean) => this.readTaskScreen(valid));
  }

  private async readTaskScreen(valid: () => boolean): Promise<void> {
    const repository = TaskRepository.shared();
    const generation = repository.accountGeneration;
    const today = todayIso();
    const tasks = await repository.getAllTasks();
    if (!valid()) { return; }
    const projects = await repository.getProjects();
    const categories = await repository.getCategories();
    const tags = await repository.getTags();
    const plan = await repository.dayPlan(today);
    const boards = await repository.organizerEntities(OrganizerKind.boardColumns);
    const filters = await repository.getTaskFilters();
    if (!valid()) { return; }
    const account = await HttpSettingsStore.shared().getAccount();
    const workspace = account?.workspaceId ?? '';
    const restore = generation !== this.homeGeneration || workspace !== this.homeWorkspace;
    const home = restore ? await AppPreferences.shared().taskHome(workspace) : '';
    const hidden: string[] = restore ? await AppPreferences.shared().hiddenDrawerFilters(workspace) : [];
    if (!valid()) { return; }

    const sanitized = sanitizeSavedFilters(filters, projects, categories, tags);
    // Resolve the restored project's legacy preference before the first projection.
    // A concurrent manual sort takes precedence over a slow preference read.
    if (!this.taskSortSettings.has(workspace)) {
      const project = restore ? concreteProjectId(resolveTaskHome(home, projects, categories, sanitized).view) :
        this.taskOrderProjectId();
      const revision = this.taskSortReadRevision;
      try {
        const loaded = await this.readTaskSortSettings(workspace, project);
        if (valid() && revision === this.taskSortReadRevision && !this.taskSortSettings.has(workspace)) {
          this.cacheTaskSortSettings(workspace, loaded);
        }
      } catch (_) {
        console.warn('QH task sort preference read failed');
      }
      if (!valid()) { return; }
    }

    // Publish source rows and their derived view in one turn, without intervening awaits.
    const activeProjects = new Set<string>(projects.filter((project: TaskProject) => !project.archived)
      .map((project: TaskProject) => project.id));
    this.tasks = tasks;
    this.calendarMonthCache.clear();
    this.projects = projects;
    this.categories = categories;
    this.tags = tags;
    this.todayPlan = plan;
    this.boardLayouts = boards;
    this.todayPlanDate = today;
    this.calendarPlanningTasks = tasks.filter((task: Task) => activeProjects.has(task.projectId));
    this.savedFilters = sanitized;
    this.accountLabel = account?.displayName || account?.email || '';
    this.workspaceLabel = account?.workspaceName ?? '';
    if (restore) {
      this.homeGeneration = generation;
      this.homeWorkspace = workspace;
      this.hiddenFilters = hidden;
      this.restoreTaskHome(home);
    } else if (!this.searchJumpActive && this.homeKey() !== '' && !this.validTaskHome()) {
      this.restoreTaskHome('today');
      this.rememberTaskHome();
    }
    if (this.searchOpen || this.searchJumpActive) { this.searchSourceRevision += 1; }
    if (this.searchJumpActive && !this.searchJumpTargetExists()) {
      this.returnFromSearchJump();
    }
    this.reconcileTaskFilter();
    this.calendarCategoryIds = this.calendarCategoryIds.filter((id: string) =>
      this.categories.some((category: TaskCategory) => category.id === id));
    if (this.calendarProjectId !== 'all' &&
      !this.projects.some((project: TaskProject) => project.id === this.calendarProjectId)) {
      this.calendarProjectId = 'all';
    }
    if (this.calendarTagId !== 'all' &&
      !this.tags.some((tag: TaskTag) => tag.id === this.calendarTagId)) {
      this.calendarTagId = 'all';
    }
    this.projectCurrentTaskView(today);
    this.inboxCount = countActiveTasks(
      this.tasks.filter((task: Task) => task.projectId === 'inbox')
    );
    this.todayCount = this.selectedView.type === TaskView.today && this.activeFilterId.length === 0
      ? this.viewData.activeCount() : countTodayTasks(this.tasks, today);
    this.upcomingCount = futureActiveTaskCount(this.tasks, today);
    this.completedCount = this.tasks.filter((task: Task) =>
      !task.deleted && task.completed).length;
    if (this.matrixCategoryIds.some((categoryId: string) =>
      !this.categories.some((category: TaskCategory) => category.id === categoryId))) {
      this.matrixCategoryIds = [];
    }
    if (this.matrixProjectId !== 'all' &&
      !this.projects.some((project: TaskProject) => project.id === this.matrixProjectId)) {
      this.matrixProjectId = 'all';
    }
    if (this.matrixTagId !== 'all' &&
      !this.tags.some((tag: TaskTag) => tag.id === this.matrixTagId)) {
      this.matrixTagId = 'all';
    }
    console.info(
      `QH task reload: ${this.selectedView.title} active=${this.viewData.activeCount()} ` +
      `tasks=${this.tasks.length}`
    );
  }

  private taskOrderProjectId(): string {
    return this.activeFilterId.length === 0 ? concreteProjectId(this.selectedView) : '';
  }

  private sameTaskSortView(workspace: string, projectId: string, generation: number): boolean {
    return workspace === this.homeWorkspace && projectId === this.taskOrderProjectId() &&
      generation === this.homeGeneration && generation === TaskRepository.shared().accountGeneration;
  }

  private projectedTaskSortMode(settings: TaskSortSettings): string {
    if (this.activeFilterId.length > 0) {
      return this.taskFilterCriteria.projectId === TASK_FILTER_ALL ? TaskSortMode.date : settings.mode;
    }
    const project = this.taskOrderProjectId();
    if (project.length > 0) { return settings.effective(project); }
    return this.selectedView.type === TaskView.all ? settings.mode : TaskSortMode.date;
  }

  // One in-flight read per workspace. The project argument only seeds defaults inside
  // the stored settings map, so concurrent callers must share the read instead of
  // racing separate preference reads that could resolve out of order.
  private readTaskSortSettings(workspace: string, project: string): Promise<TaskSortSettings> {
    const pending = this.taskSortReads.get(workspace);
    if (pending !== undefined) { return pending; }
    const read = AppPreferences.shared().getTaskSortSettings(workspace, project);
    this.taskSortReads.set(workspace, read);
    const release = (): void => {
      if (this.taskSortReads.get(workspace) === read) { this.taskSortReads.delete(workspace); }
    };
    read.then(release, release);
    return read;
  }

  private cacheTaskSortSettings(workspace: string, loaded: TaskSortSettings): TaskSortSettings {
    const settings = loaded.needsMigration ? new TaskSortSettings(loaded.mode, loaded.manualProjects) : loaded;
    this.taskSortSettings.set(workspace, settings);
    if (loaded.needsMigration) {
      this.writeTaskSortSettings(workspace, settings).catch(() => {
        // Keep the old preferences available for retry on the next load.
        if (this.taskSortSettings.get(workspace) === settings) { this.taskSortSettings.delete(workspace); }
        console.warn('QH task sort preference migration will retry');
      });
    }
    return settings;
  }

  private async loadTaskSortMode(generation: number): Promise<boolean> {
    const revision = ++this.taskSortReadRevision;
    const projectId = this.taskOrderProjectId();
    const workspace = this.homeWorkspace;
    if (!this.sameTaskSortView(workspace, projectId, generation)) { return false; }
    try {
      const loaded = this.taskSortSettings.get(workspace) ??
        await this.readTaskSortSettings(workspace, projectId);
      if (revision !== this.taskSortReadRevision || !this.sameTaskSortView(workspace, projectId, generation)) {
        return false;
      }
      const settings = this.cacheTaskSortSettings(workspace, loaded);
      const mode = this.projectedTaskSortMode(settings);
      const changed = this.taskSortMode !== mode;
      this.taskSortMode = mode;
      return changed;
    } catch (_) {
      console.warn('QH task sort preference read failed');
      return false;
    }
  }

  private writeTaskSortSettings(workspace: string, settings: TaskSortSettings): Promise<void> {
    const previous = this.taskSortWrites.get(workspace) ?? Promise.resolve();
    const write = previous.catch(() => {}).then(() => AppPreferences.shared().setTaskSortSettings(workspace, settings));
    this.taskSortWrites.set(workspace, write);
    const release = (): void => {
      if (this.taskSortWrites.get(workspace) === write) { this.taskSortWrites.delete(workspace); }
    };
    write.then(release, release);
    return write;
  }

  private refreshTaskSortForView(): void {
    this.loadTaskSortMode(this.homeGeneration).then((changed: boolean) => {
      if (changed) { this.projectCurrentTaskView(todayIso()); }
    });
  }

  private locallySearched(tasks: Task[]): Task[] {
    return this.searchOpen && !this.searchGlobal
      ? matchTaskText(tasks, this.searchQuery, this.tags, this.boardLayouts) : tasks;
  }

  private workspaceResults(): boolean {
    return this.searchOpen && (this.searchGlobal || this.activeSection === MainSection.profile ||
      (this.activeSection === MainSection.calendar && this.searchQuery.trim().length > 0));
  }

  private projectCurrentTaskView(today: string): void {
    const pageCriteria = new TaskFilterCriteria(
      this.taskFilterCriteria.projectId,
      this.taskFilterCriteria.categoryId,
      this.taskFilterCriteria.tagId,
      this.taskFilterCriteria.priority,
      this.taskFilterCriteria.dateScope,
      this.activeFilterId.length === 0 ? true : this.taskFilterCriteria.includeCompleted
    );
    const projectedTasks = this.locallySearched(this.tasks);
    const data = buildFilteredTaskPageViewData(
      projectedTasks,
      this.selectedView,
      pageCriteria,
      today
    );
    if (this.selectedView.type === TaskView.today && this.activeFilterId.length === 0 &&
      this.todayPlanDate === today) {
      addHandPickedTasks(data, projectedTasks, this.projects, this.todayPlan);
    }
    const sortSettings = this.taskSortSettings.get(this.homeWorkspace);
    if (sortSettings !== undefined) { this.taskSortMode = this.projectedTaskSortMode(sortSettings); }
    if (this.selectedView.type === TaskView.all || this.taskOrderProjectId().length > 0) {
      applyTaskListSort(data, this.taskSortMode, this.tasks);
    }
    this.viewData = data;
    this.reconcileTaskSelection();
    this.listRevision += 1;
  }

  private taskSortValue(): string {
    if (this.taskOrderProjectId().length === 0) {
      return '';
    }
    return TaskSortMode.summaryLabel(this.taskSortMode);
  }

  private openTaskSortSheet(): void {
    this.taskSortSheetOpen = true;
  }

  private closeTaskSortSheet(): void {
    this.taskSortSheetOpen = false;
    requestQhFocus(this.getUIContext(), TASK_MENU_TRIGGER);
  }

  private async changeTaskSortMode(index: number): Promise<void> {
    this.closeTaskSortSheet();
    const mode = TaskSortMode.values()[index];
    const projectId = this.taskOrderProjectId();
    const workspace = this.homeWorkspace;
    const generation = this.homeGeneration;
    if (mode === undefined || projectId.length === 0 || !this.sameTaskSortView(workspace, projectId, generation)) {
      return;
    }
    let applied: TaskSortSettings | undefined = undefined;
    try {
      const read = this.taskSortSettings.get(workspace) ??
        await this.readTaskSortSettings(workspace, projectId);
      const current = this.taskSortSettings.get(workspace) ?? read;
      if (current.effective(projectId) === mode && !current.needsMigration) { return; }
      applied = current.withSelection(projectId, mode);
      this.taskSortSettings.set(workspace, applied);
      if (workspace === this.homeWorkspace && generation === this.homeGeneration &&
        generation === TaskRepository.shared().accountGeneration) {
        ++this.taskSortReadRevision;
        this.taskSortMode = this.projectedTaskSortMode(applied);
        this.projectCurrentTaskView(todayIso());
      }
      await this.writeTaskSortSettings(workspace, applied);
    } catch (_) {
      if (applied !== undefined && this.taskSortSettings.get(workspace) !== applied) { return; }
      if (applied !== undefined) { this.taskSortSettings.delete(workspace); }
      if (workspace === this.homeWorkspace && generation === this.homeGeneration &&
        generation === TaskRepository.shared().accountGeneration) {
        this.showSnackbar('排序方式保存失败，请重试。', '');
        this.refreshTaskSortForView();
      }
    }
  }

  private async reorderTasks(sourceId: string, targetId: string, before: boolean): Promise<void> {
    const projectId = this.taskOrderProjectId();
    if (projectId.length === 0 || this.taskSortMode !== TaskSortMode.manual || this.reordering || this.batchBusy) {
      return;
    }
    this.reordering = true;
    const repository = TaskRepository.shared();
    const generation = this.homeGeneration;
    try {
      const result = await repository.reorderTasks(projectId, sourceId, targetId, before, generation);
      if (generation === repository.accountGeneration && result.changedCount > 0) {
        this.showSnackbar('已更新手动顺序', GallerySnackbar.action, undefined, result);
      }
    } catch (error) {
      this.showSnackbar('排序保存失败，请重试。', '');
    } finally {
      this.reordering = false;
    }
  }

  private async ensureExternalCalendarWindow(force: boolean = false): Promise<void> {
    if (this.activeSection !== MainSection.calendar && !force) {
      return;
    }
    const window = externalCalendarWindow(
      this.calendarViewMode,
      this.calendarSelectedDate,
      this.calendarMonth
    );
    this.externalVisibleWindow = window.key();
    if (!externalWindowIsBounded(window)) {
      this.externalEvents = [];
      this.externalMessage = '';
      this.externalLoading = false;
      return;
    }
    const generation = TaskRepository.shared().accountGeneration;
    const session = await ExternalCalendarSession.load();
    if (generation !== TaskRepository.shared().accountGeneration || this.externalVisibleWindow !== window.key()) {
      return;
    }
    if (!session.authenticated) {
      this.externalEvents = [];
      this.externalMessage = '';
      this.externalLoading = false;
      return;
    }
    try {
      const cached = await ExternalCalendarCache.shared().getEvents(
        session.workspaceId,
        window
      );
      if (generation !== TaskRepository.shared().accountGeneration || this.externalVisibleWindow !== window.key()) {
        return;
      }
      this.externalEvents = filterExternalEventsToWindow(cached, window);
      hilog.info(EXTERNAL_LOG_DOMAIN, 'QinghuiExternal',
        'events cache loaded count=%{public}d window=%{public}s..%{public}s',
        this.externalEvents.length, window.from, window.to);
      if (!force && await ExternalCalendarCache.shared().hasFreshWindow(
        session.workspaceId,
        window,
        EXTERNAL_CALENDAR_CACHE_TTL_MS
      )) {
        if (generation !== TaskRepository.shared().accountGeneration || this.externalVisibleWindow !== window.key()) { return; }
        this.externalLoading = false;
        this.externalMessage = '';
        return;
      }
    } catch (error) {
      // Network refresh can still recover when the optional cache is unavailable.
    }
    if (generation === TaskRepository.shared().accountGeneration && this.externalVisibleWindow === window.key()) {
      await this.fetchExternalCalendarWindow(session, window, generation);
    }
  }

  private async fetchExternalCalendarWindow(
    session: ExternalCalendarSessionState,
    window: ExternalEventWindow,
    generation: number
  ): Promise<void> {
    const key = `${session.workspaceId}:${window.key()}`;
    if (this.externalFetching !== undefined && this.externalFetchKey === key) {
      await this.externalFetching;
      return;
    }
    this.externalFetchKey = key;
    const run = this.runExternalCalendarFetch(session, window, generation);
    this.externalFetching = run;
    try {
      await run;
    } finally {
      if (this.externalFetching === run) {
        this.externalFetching = undefined;
        this.externalFetchKey = '';
      }
    }
  }

  private async runExternalCalendarFetch(
    session: ExternalCalendarSessionState,
    window: ExternalEventWindow,
    generation: number
  ): Promise<void> {
    this.externalLoading = true;
    try {
      const client = new ExternalCalendarHttpClient(session.serverUrl, session.deviceId);
      const remote = await client.listEvents(session.token, window);
      if (generation !== TaskRepository.shared().accountGeneration || this.externalVisibleWindow !== window.key()) {
        return;
      }
      await ExternalCalendarCache.shared().replaceWindowEvents(
        session.workspaceId,
        window,
        remote
      );
      const cached = await ExternalCalendarCache.shared().getEvents(
        session.workspaceId,
        window
      );
      if (generation !== TaskRepository.shared().accountGeneration || this.externalVisibleWindow !== window.key()) {
        return;
      }
      this.externalEvents = filterExternalEventsToWindow(cached, window);
      hilog.info(EXTERNAL_LOG_DOMAIN, 'QinghuiExternal',
        'events fetch ok count=%{public}d window=%{public}s..%{public}s',
        remote.length, window.from, window.to);
      this.externalMessage = remote.length >= QhControlPolicy.externalCalendarMaxEvents
        ? `当前窗口外部日程较多，已显示前 ${QhControlPolicy.externalCalendarMaxEvents} 项；请缩小日历范围查看。`
        : '';
      this.externalTone = remote.length >= QhControlPolicy.externalCalendarMaxEvents ? 'warning' : 'muted';
    } catch (error) {
      if (generation !== TaskRepository.shared().accountGeneration || this.externalVisibleWindow !== window.key()) {
        return;
      }
      if (externalHttpErrorKind(error) === ExternalErrorKind.unauthorized) {
        if (!await SyncEngine.shared().invalidateExpiredSession(session.serverUrl, session.token, session.workspaceId)) { return; }
        hilog.warn(EXTERNAL_LOG_DOMAIN, 'QinghuiExternal',
          'events unauthorized; external cache cleared');
        this.externalEvents = [];
        this.externalMessage = '';
        this.externalTone = 'danger';
      } else {
        hilog.warn(EXTERNAL_LOG_DOMAIN, 'QinghuiExternal',
          'events fetch failed kind=%{public}s', externalHttpErrorKind(error));
        this.externalMessage = externalHttpErrorUserMessage(error, '读取外部日程') +
          (this.externalEvents.length > 0 ? ' 当前显示本机缓存。' : '');
        this.externalTone = 'warning';
      }
    } finally {
      if (generation === TaskRepository.shared().accountGeneration && this.externalVisibleWindow === window.key()) {
        this.externalLoading = false;
      }
    }
  }

  private reconcileTaskFilter(): void {
    const before = this.taskFilterCriteria.clone();
    const beforeId = this.activeFilterId;
    if (this.activeFilterId.length > 0) {
      const active = this.savedFilters.find((filter: SavedTaskFilter) =>
        filter.id === this.activeFilterId && !filter.deleted);
      if (active === undefined) {
        this.activeFilterId = '';
        this.taskFilterCriteria = new TaskFilterCriteria();
      } else {
        this.taskFilterCriteria = sanitizeFilterCriteria(
          active.criteria,
          this.projects,
          this.categories,
          this.tags
        );
      }
    } else {
      this.taskFilterCriteria = sanitizeFilterCriteria(
        this.taskFilterCriteria,
        this.projects,
        this.categories,
        this.tags
      );
    }
    if (beforeId !== this.activeFilterId ||
      !filterCriteriaEquals(before, this.taskFilterCriteria)) {
      this.persistTaskFilterState();
    }
  }

  private persistTaskFilterState(): void {
    if (this.searchJumpActive || this.managerOrigin !== undefined) { return; }
    AppPreferences.shared().setTaskFilterState(
      this.activeFilterId,
      this.taskFilterCriteria
    ).catch(() => {
      console.error('QH task filter state save failed');
    });
  }

  private homeKey(): string {
    if (this.activeFilterId) { return 'filter:' + this.activeFilterId; }
    if (this.homeCategory) { return 'category:' + this.homeCategory; }
    if (this.selectedView.type === TaskView.project) { return 'project:' + this.selectedView.projectId; }
    return this.selectedView.type;
  }

  private validTaskHome(): boolean {
    if (this.activeFilterId) { return this.savedFilters.some((f: SavedTaskFilter) => f.id === this.activeFilterId && !f.deleted); }
    if (this.homeCategory) { return this.categories.some((c: TaskCategory) => c.id === this.homeCategory); }
    return this.selectedView.type !== TaskView.project || this.projects.some((p: TaskProject) => p.id === this.selectedView.projectId && !p.archived);
  }

  private restoreTaskHome(key: string): void {
    const resolved = resolveTaskHome(key, this.projects, this.categories, this.savedFilters);
    this.selectedView = resolved.view;
    this.homeCategory = resolved.categoryId;
    this.activeFilterId = resolved.filterId;
    this.taskFilterCriteria = resolved.criteria;
    if (key !== '' || this.activeFilterId !== '') {
      this.activeSection = MainSection.tasks;
    }
  }

  private async setFilterVisibility(key: string, visible: boolean): Promise<void> {
    const next = this.hiddenFilters.filter((value: string) => value !== key);
    if (!visible) { next.push(key); }
    this.hiddenFilters = next;
    try { await AppPreferences.shared().setHiddenDrawerFilters(this.homeWorkspace, next); }
    catch (_) { this.showSnackbar('侧栏设置保存失败', ''); }
  }

  private rememberTaskHome(): void {
    if (this.homeGeneration !== TaskRepository.shared().accountGeneration || this.searchJumpActive || this.managerOrigin !== undefined) { return; }
    AppPreferences.shared().setTaskHome(this.homeWorkspace, this.homeKey()).catch(() => {
      this.showSnackbar('主页保存失败，请重新选择', '');
    });
  }

  // Persist only restorable main sections; temporarily selected views (search results,
  // managed filters, filtered views) must not become the cold-start home. Android's
  // TaskUiStateStore.kt consumes the same QhControlPolicy.stateRestorableSections list.
  @Monitor('activeSection')
  saveActiveSection(): void {
    if (QhControlPolicy.stateRestoreMainSection &&
      QhControlPolicy.stateRestorableSections.indexOf(this.activeSection) >= 0 &&
      this.mainSections.indexOf(this.activeSection) >= 0) {
      AppPreferences.shared().setActiveMainSection(this.activeSection).catch(() => {});
    }
  }

  private async selectView(view: TaskView): Promise<void> {
    this.resetTaskSelection();
    this.taskSortSheetOpen = false;
    this.selectedView = view;
    if (this.activeFilterId.length > 0) {
      this.activeFilterId = '';
      this.persistTaskFilterState();
    }
    this.activeSection = MainSection.tasks;
    this.drawerOpen = false;
    this.headerMenuOpen = false;
    this.rememberTaskHome();
    this.taskSortMode = this.projectedTaskSortMode(this.taskSortSettings.get(this.homeWorkspace) ?? new TaskSortSettings());
    this.projectCurrentTaskView(todayIso());
    this.refreshTaskSortForView();
  }

  private async selectProject(projectId: string, projectName: string): Promise<void> {
    this.activeFilterId = '';
    this.taskFilterCriteria = new TaskFilterCriteria();
    this.persistTaskFilterState();
    await this.selectView(TaskView.projectView(projectId, projectName));
  }

  private async selectAllTasks(): Promise<void> {
    this.activeFilterId = '';
    this.taskFilterCriteria = new TaskFilterCriteria();
    this.persistTaskFilterState();
    await this.selectView(TaskView.allView());
  }

  private async selectInbox(): Promise<void> {
    this.activeFilterId = '';
    this.taskFilterCriteria = new TaskFilterCriteria();
    this.persistTaskFilterState();
    await this.selectView(TaskView.inboxView());
  }

  private async selectCategory(categoryId: string): Promise<void> {
    this.activeFilterId = '';
    this.taskFilterCriteria = new TaskFilterCriteria(
      TASK_FILTER_ALL,
      categoryId,
      TASK_FILTER_ALL,
      TASK_FILTER_ALL,
      TaskFilterDateScope.all,
      false
    );
    this.persistTaskFilterState();
    this.homeCategory = categoryId;
    await this.selectView(TaskView.allView());
  }

  private openCompletedFromDrawer(): void {
    this.drawerOpen = false;
    this.openCompletedArchive();
  }

  @Monitor('activeSection', 'tasks', 'loading')
  onMatrixInputsChanged(): void {
    this.refreshMatrixProjection();
  }

  private refreshMatrixProjection(): void {
    if (this.loading || this.activeSection !== MainSection.matrix) {
      if (this.matrixWorkSource !== undefined) {
        this.matrixWorkToken += 1;
        this.matrixWorkSource = undefined;
      }
      return;
    }
    const today = todayIso();
    const tasks = this.tasks;
    if ((this.matrixProjectedSource === tasks && this.matrixProjectedDay === today) ||
      (this.matrixWorkSource === tasks && this.matrixWorkDay === today)) {
      return;
    }
    if (this.matrixProjectedDay !== today) { this.matrixHasProjection = false; }
    this.matrixProjectionFailed = false;
    this.matrixWorkSource = tasks;
    this.matrixWorkDay = today;
    const token = ++this.matrixWorkToken;
    const generation = TaskRepository.shared().accountGeneration;
    const isCurrent = (): boolean =>
      token === this.matrixWorkToken && this.activeSection === MainSection.matrix && tasks === this.tasks &&
      generation === TaskRepository.shared().accountGeneration;
    projectMatrixInBackground(tasks, today, isCurrent).then((result: Task[] | undefined): void => {
      if (!isCurrent() || result === undefined) { return; }
      this.matrixProjectedDay = today;
      this.matrixProjectedSource = tasks;
      this.matrixWorkSource = undefined;
      this.matrixProjection = result;
      this.matrixHasProjection = true;
    }).catch((): void => {
      if (!isCurrent()) { return; }
      this.matrixWorkSource = undefined;
      this.matrixProjectionFailed = true;
    });
  }

  private matrixListTasks(): Task[] {
    const tasks = filterTaskListsAndTags(this.matrixProjection, this.matrixProjectId, this.matrixTagId);
    return this.matrixPriority === 'all' ? tasks : tasks.filter((task: Task) => task.priority === this.matrixPriority);
  }

  private calendarFilterActive(): boolean {
    return this.calendarCategoryIds.length > 0 ||
      this.calendarProjectId !== 'all' ||
      this.calendarTagId !== 'all';
  }

  private matrixFilterActive(): boolean {
    return this.matrixCategoryIds.length > 0 ||
      this.matrixProjectId !== 'all' ||
      this.matrixTagId !== 'all' || this.matrixPriority !== 'all';
  }

  private openContextFilter(target: string): void {
    this.contextFilterTarget = target;
    // QhModalFrame owns the host animation; a second animateTo here would fight it.
    this.contextFilterOpen = true;
    requestQhFocus(this.getUIContext(), CONTEXT_FILTER_HEADING);
  }

  private closeContextFilter(): void {
    this.contextFilterOpen = false;
    if (this.contextFilterTarget === this.activeSection) {
      requestQhFocus(this.getUIContext(), this.contextFilterTarget === MainSection.calendar
        ? CALENDAR_MENU_TRIGGER : MATRIX_FILTER_TRIGGER);
    }
  }

  private setQuickAddOpen(open: boolean): void {
    this.quickAddOpen = open;
    if (!open) {
      this.quickAddBack = undefined;
      this.quickAddRestoredDraft = undefined;
    }
  }

  private setTaskFilterOpen(open: boolean): void {
    this.taskFilterSheetOpen = open;
  }

  private applyContextFilter(selection: ContextFilterSelection): void {
    if (this.contextFilterTarget === MainSection.calendar) {
      this.calendarCategoryIds = selection.categoryIds.slice();
      this.calendarProjectId = selection.projectId;
      this.calendarTagId = selection.tagId;
      this.calendarExpandedDate = '';
      AppPreferences.shared().setCalendarCategories(this.calendarCategoryIds).catch(() => {
        console.error('QH calendar category preference save failed');
      });
      AppPreferences.shared().setCalendarProject(this.calendarProjectId).catch(() => {
        console.error('QH calendar project preference save failed');
      });
      AppPreferences.shared().setCalendarTag(this.calendarTagId).catch(() => {
        console.error('QH calendar tag preference save failed');
      });
    } else {
      this.matrixCategoryIds = selection.categoryIds.slice();
      this.matrixProjectId = selection.projectId;
      this.matrixTagId = selection.tagId;
      this.matrixPriority = selection.priority;
      AppPreferences.shared().setMatrixPriority(this.matrixPriority).catch(() => {
        console.error('QH matrix priority preference save failed');
      });
      AppPreferences.shared().setMatrixCategories(this.matrixCategoryIds).catch(() => {
        console.error('QH matrix categories preference save failed');
      });
      AppPreferences.shared().setMatrixProject(this.matrixProjectId).catch(() => {
        console.error('QH matrix project preference save failed');
      });
      AppPreferences.shared().setMatrixTag(this.matrixTagId).catch(() => {
        console.error('QH matrix tag preference save failed');
      });
    }
    this.closeContextFilter();
  }

  // Selection is a transient mode, not a saved page: reloads reconcile the id set to
  // tasks still visible under the current completed/future grouping, so hidden rows
  // can never be mutated by a batch action.
  private startTaskSelection(): void {
    if (this.loading || this.initError.length > 0) {
      requestQhFocus(this.getUIContext(), TASK_MENU_TRIGGER);
      return;
    }
    this.selectionGeneration = TaskRepository.shared().accountGeneration;
    this.taskSelection.active = true;
    this.dismissSnackbar();
    requestQhFocus(this.getUIContext(), TASK_SELECTION_HEADING);
  }

  private resetTaskSelection(): void {
    this.taskSelection.active = false;
    this.taskSelection.ids = new Set<string>();
    this.batchAction = undefined;
    this.batchSeriesConfirmation = undefined;
    this.batchProjects = [];
  }

  private cancelTaskSelection(): void {
    if (!this.batchBusy) {
      this.resetTaskSelection();
      this.consumePendingLaunches();
      if (!this.quickAddOpen && !this.editorOpen) {
        requestQhFocus(this.getUIContext(), TASK_MENU_TRIGGER);
      }
    }
  }

  private toggleTaskSelection(task: Task): void {
    if (this.batchBusy) {
      return;
    }
    const ids = new Set<string>(this.taskSelection.ids);
    if (ids.has(task.id)) {
      ids.delete(task.id);
    } else {
      ids.add(task.id);
    }
    this.taskSelection.ids = ids;
  }

  private visibleSelectedTasks(): Task[] {
    const tasks = this.viewData.overdue.concat(this.viewData.current).concat(visibleCompletedTasks(
      this.viewData.completed, this.completedMode, this.completedExpanded
    ));
    this.viewData.futureGroups.forEach((group: FutureTaskGroup) => {
      group.active.concat(visibleCompletedTasks(group.completed, this.completedMode, this.completedExpanded))
        .forEach((task: Task) => tasks.push(task));
    });
    return tasks.filter((task: Task) => this.taskSelection.ids.has(task.id));
  }

  private reconcileTaskSelection(): void {
    if (this.taskSelection.active && this.taskSelection.ids.size > 0) {
      const ids = new Set<string>(this.visibleSelectedTasks().map((task: Task) => task.id));
      if (ids.size !== this.taskSelection.ids.size) {
        this.taskSelection.ids = ids;
      }
    }
  }

  private openBatchAction(action: TaskBatchAction): void {
    if (this.batchBusy || this.batchSeriesConfirmation !== undefined || this.taskSelection.ids.size === 0) {
      return;
    }
    if (action === TaskBatchAction.move) {
      this.batchProjects = this.projects.filter((project: TaskProject) => !project.archived);
    }
    this.dismissSnackbar();
    this.batchAction = action;
  }

  private proposeTaskBatch(action: TaskBatchAction, value: string): void {
    this.batchAction = undefined;
    if (!this.taskSelection.active || this.batchBusy || this.batchSeriesConfirmation !== undefined) {
      return;
    }
    const tasks = this.visibleSelectedTasks();
    const request: TaskBatchRequest = {
      action: action,
      value: value,
      targets: tasks.map((task: Task) => new TaskBatchTarget(task)),
      seriesIds: new Set<string>(tasks.filter(isBatchSeries).map((task: Task) => task.id)),
      generation: this.selectionGeneration
    };
    if (request.seriesIds.size > 0) {
      this.batchSeriesConfirmation = request;
    } else {
      this.submitTaskBatch(request);
    }
  }

  private confirmTaskBatch(): void {
    const request = this.batchSeriesConfirmation;
    this.batchSeriesConfirmation = undefined;
    if (request !== undefined) {
      this.submitTaskBatch(request);
    }
  }

  private async submitTaskBatch(request: TaskBatchRequest): Promise<void> {
    if (!this.taskSelection.active || this.batchBusy || request.targets.length === 0) {
      return;
    }
    this.batchBusy = true;
    const repository = TaskRepository.shared();
    try {
      const result = await repository.applyTaskBatch(
        request.targets, request.action, request.value, request.generation, request.seriesIds
      );
      if (request.generation !== repository.accountGeneration) {
        return;
      }
      const skipped = result.skippedCount > 0 ? `，跳过 ${result.skippedCount} 项已失效的选择` : '';
      if (result.changedCount === 0) {
        this.showSnackbar(`没有任务需要更新${skipped}。`, '');
        return;
      }
      this.resetTaskSelection();
      const label = request.action === TaskBatchAction.move ? '移动' : '改期';
      this.showSnackbar(`已${label} ${result.changedCount} 项任务${skipped}`, GallerySnackbar.action, undefined, result);
      this.consumePendingLaunches();
    } catch (error) {
      this.showSnackbar('批量操作失败，请重试。', '');
    } finally {
      this.batchBusy = false;
    }
  }

  private async undoBatchEdit(): Promise<void> {
    const undo = this.batchUndo;
    if (undo === undefined || this.batchBusy) {
      return;
    }
    this.batchBusy = true;
    try {
      const result = await TaskRepository.shared().undoTaskBatch(undo);
      const skipped = result.skippedCount > 0 ? `，保留 ${result.skippedCount} 项后续变更` : '';
      const message = undo.orderOnly
        ? (result.changedCount > 0 ? '已撤销手动排序' : '顺序已更新，已保留后续变更。')
        : `已撤销 ${result.changedCount} 项${skipped}`;
      this.showSnackbar(message, '');
    } catch (error) {
      this.showSnackbar('撤销失败，请重试。', GallerySnackbar.action, undefined, undo);
    } finally {
      this.batchBusy = false;
    }
  }

  private async toggleTask(task: Task, deferCompletionFeedback: boolean = false): Promise<void> {
    const repository = TaskRepository.shared();
    const generation = repository.accountGeneration;
    const target = QhInteractionRules.completionTarget(task.id, task.repeatSeriesId, task.repeatInstanceDate);
    const startedAt = Date.now();
    try {
      const updated = await repository.setCompletionForTarget(target, !task.completed, generation);
      await this.reload();
      if (updated !== undefined && !task.completed && generation === repository.accountGeneration) {
        if (deferCompletionFeedback) {
          const remaining = this.completionHoldMillis() - (Date.now() - startedAt);
          if (remaining > 0) {
            await this.delay(remaining);
          }
        }
        if (generation !== repository.accountGeneration) {
          return;
        }
        this.showSnackbar(`已完成「${task.title}」`, GallerySnackbar.action, {
          target: target, generation: generation, version: updated.version
        }, undefined, QhInteractionRules.completionFeedbackMillis);
      }
    } catch (error) {
      if (generation === repository.accountGeneration) {
        this.showSnackbar('任务状态更新失败，请重试。');
      }
    }
  }

  private async refreshTasksFromPull(): Promise<void> {
    if (this.taskPullRefreshing) {
      return;
    }
    this.taskPullRefreshing = true;
    try {
      const account = await SyncEngine.shared().accountState();
      if (!account.authenticated) {
        this.showSnackbar('登录清辉服务器后可同步任务。', '同步设置');
        return;
      }
      const outcome = await SyncEngine.shared().syncNow(false);
      if (outcome.status === SyncTaskStatus.failed ||
        outcome.status === SyncTaskStatus.offline ||
        outcome.status === SyncTaskStatus.authRequired) {
        this.showSnackbar(outcome.message.length > 0 ? outcome.message : '同步失败，请稍后重试。', '');
      }
    } catch (error) {
      this.showSnackbar('同步失败，请稍后重试。', '');
    } finally {
      this.taskPullRefreshing = false;
    }
  }

  private async skipRepeatOccurrence(task: Task): Promise<void> {
    if (task.repeatSeriesId.length === 0 || task.repeatInstanceDate.length === 0) {
      return;
    }
    try {
      const series = await TaskRepository.shared().getTask(task.repeatSeriesId);
      if (series === undefined) {
        throw new Error('Repeat series is unavailable');
      }
      const updated = withRepeatInstanceSkipped(series, task.repeatInstanceDate);
      await TaskRepository.shared().saveTask(updated, false);
      await this.reload();
      this.showSnackbar('已跳过本次重复任务', '');
    } catch (error) {
      this.showSnackbar('跳过本次失败，请重试。', '');
    }
  }

  private async undoCompletion(): Promise<void> {
    const undo = this.completionUndo;
    if (undo === undefined) { return; }
    this.dismissSnackbar();
    const revision = this.snackbarRevision;
    const repository = TaskRepository.shared();
    try {
      const updated = await repository.setCompletionForTarget(undo.target, false, undo.generation, undo.version);
      await this.reload();
      if (updated === undefined && this.snackbarRevision === revision && undo.generation === repository.accountGeneration) {
        this.showSnackbar('任务已更新，无法撤销。');
      }
    } catch (error) {
      if (this.snackbarRevision === revision && undo.generation === repository.accountGeneration) {
        this.showSnackbar('撤销失败，请重试。');
      }
    }
  }

  private async postponeOverdue(): Promise<void> {
    if (this.viewData.overdue.length === 0) {
      return;
    }
    const generation = this.homeGeneration;
    const overdue = this.viewData.overdue.slice();
    const targetDate = todayIso();
    let postponed = 0;
    for (const task of overdue) {
      if (generation !== this.homeGeneration) { return; }
      try {
        if (await TaskRepository.shared().postponeTask(task, targetDate, generation)) {
          postponed += 1;
        }
      } catch (error) {
        // Keep the successful writes and show exactly how many rows did not move.
      }
    }
    if (generation === this.homeGeneration) {
      await this.reload();
      if (generation !== this.homeGeneration) { return; }
      const skipped = overdue.length - postponed;
      this.showSnackbar(skipped > 0 ? `已顺延 ${postponed} 个任务，${skipped} 个未顺延` :
        `已顺延 ${postponed} 个任务`, '');
    }
  }

  private dismissSnackbar(): void {
    if (this.snackbarTimer >= 0) {
      clearTimeout(this.snackbarTimer);
      this.snackbarTimer = -1;
    }
    this.snackbarRevision += 1;
    this.snackbarVisible = false;
    this.completionUndo = undefined;
    this.pendingScheduleUndo = undefined;
    this.pendingBoardUndo = undefined;
    this.batchUndo = undefined;
  }

  private delay(millis: number): Promise<void> {
    return new Promise<void>((resolve: () => void) => {
      setTimeout(resolve, millis);
    });
  }

  private completionHoldMillis(): number {
    return accessibility.isAnimationReduceEnabledSync() ? 0 : QhInteractionRules.completionHoldMillis;
  }

  private showSnackbar(
    message: string,
    action: string = '',
    completionUndo?: CompletionUndo,
    batchUndo: TaskBatchResult | undefined = undefined,
    durationMillis: number = QhInteractionRules.shortFeedbackMillis
  ): void {
    this.dismissSnackbar();
    this.batchUndo = batchUndo;
    this.snackbarMessage = message;
    this.snackbarDetail = '';
    this.snackbarAction = action;
    this.completionUndo = completionUndo;
    this.snackbarVisible = true;
    const revision = this.snackbarRevision;
    const effectiveDuration = durationMillis > 0
      ? durationMillis
      : QhInteractionRules.shortFeedbackMillis;
    this.snackbarTimer = setTimeout(() => {
      if (this.snackbarRevision === revision) {
        this.dismissSnackbar();
      }
    }, effectiveDuration);
  }

  private async undoBoardMove(): Promise<void> {
    const edit = this.pendingBoardUndo;
    if (edit !== undefined) {
      try {
        const restored = await TaskRepository.shared().undoBoardMove(edit);
        this.showSnackbar(restored ? '已撤销卡片移动' : '卡片已再次改变，无法撤销', '');
      } catch (error) {
        this.showSnackbar('撤销失败，请重试。', GallerySnackbar.action);
        this.pendingBoardUndo = edit;
      }
    }
  }

  private async undoCalendarSchedule(): Promise<void> {
    const edit = this.pendingScheduleUndo;
    if (edit === undefined) {
      return;
    }
    try {
      const restored = await TaskRepository.shared().undoSchedule(edit);
      this.showSnackbar(restored ? '已撤销排期' : '时段已再次调整，无法撤销', '');
    } catch (error) {
      this.showSnackbar('撤销排期失败，请重试', GallerySnackbar.action);
      this.pendingScheduleUndo = edit;
    }
  }

  private openEditor(task: Task): void {
    this.openEditorById(task.id);
  }

  private async toggleTaskPinned(task: Task): Promise<void> {
    try {
      let target = task;
      if (task.repeatSeriesId.length > 0) {
        const series = await TaskRepository.shared().getTask(task.repeatSeriesId);
        if (series === undefined) {
          throw new Error('Repeat series is unavailable');
        }
        target = series;
      }
      const updated = cloneTask(target);
      updated.pinned = !target.pinned;
      await TaskRepository.shared().saveTask(updated, false);
      await this.reload();
      this.showSnackbar(updated.pinned ? '已置顶任务' : '已取消置顶', '');
    } catch (error) {
      this.showSnackbar('置顶操作失败，请重试。', '');
    }
  }

  // Opening a task resets every draft flag before the page mounts. Closing is two
  // phase: closeEditor() starts the exit animation and finishEditorClose() runs in
  // onClosed, so a queued launch or the search page is not restored under a closing sheet.
  private openEditorById(taskId: string): void {
    this.editorTaskId = taskId;
    this.editorDraftTask = undefined;
    this.editorDraftTags = [];
    this.editorQuickCapture = undefined;
    this.returnToQuickCapture = false;
    this.editorAdvancedOpen = false;
    this.editorDirty = false;
    this.editorOpen = true;
  }

  private openQuickAddEditor(task: Task, draftTags: TaskTag[], capture: QuickCaptureDraft): void {
    this.setQuickAddOpen(false);
    this.openEditorDraft(task, true, draftTags, capture);
  }

  private openEditorDraft(task: Task, requiresDiscard: boolean, draftTags: TaskTag[] = [],
    capture: QuickCaptureDraft | undefined = undefined): void {
    this.editorTaskId = '';
    this.editorDraftTask = task;
    this.editorDraftTags = draftTags;
    this.editorQuickCapture = capture;
    this.returnToQuickCapture = false;
    this.editorDraftRequiresDiscard = requiresDiscard;
    this.editorAdvancedOpen = false;
    this.editorDirty = requiresDiscard;
    this.editorOpen = true;
  }

  private openNewTaskEditor(date: string, time: string = ''): void {
    this.openEditorDraft(
      makeNewTask('', '', this.quickAddProjectId(), 'life', date, time, TaskPriority.none),
      false
    );
  }

  private openCalendarSlotEditor(date: string, time: string): void {
    this.openEditorDraft(makeNewTask('', '', 'inbox', 'life', date, time, TaskPriority.none), false);
  }

  private handleEditorBack(): boolean {
    if (!this.editorOpen) { return false; }
    if (this.editorBack) {
      this.editorBack();
    } else {
      this.closeEditor();
    }
    // Keep the source route while the editor is saving or animating out.
    return true;
  }

  private closeEditor(): void {
    if (!this.editorOpen || this.editorClosing) { return; }
    this.editorDiscardOpen = false;
    this.editorClosing = true;
  }

  private finishEditorClose(): void {
    if (!this.editorClosing) { return; }
    const capture = this.returnToQuickCapture ? this.editorQuickCapture : undefined;
    this.editorOpen = false;
    this.editorBack = undefined;
    this.editorClosing = false;
    this.editorDraftTask = undefined;
    this.editorDraftTags = [];
    this.editorQuickCapture = undefined;
    this.returnToQuickCapture = false;
    this.editorAdvancedOpen = false;
    this.editorDirty = false;
    if (this.restoreSearchAfterEditor) {
      this.restoreSearchAfterEditor = false;
      this.searchOpen = true;
    }
    if (capture !== undefined) {
      this.quickAddRestoredDraft = capture;
      this.setQuickAddOpen(true);
    }
    this.consumePendingLaunches();
  }

  private openQuickCapture(date: string, time: string = '', title: string = '', note: string = ''): void {
    this.quickAddRestoredDraft = undefined;
    this.quickAddInitialDate = date;
    this.quickAddInitialTime = time;
    this.quickAddInitialTitle = title;
    this.quickAddInitialNote = note;
    this.setQuickAddOpen(true);
  }

  private updateCalendarExpanded(date: string): void {
    this.calendarExpandedDate = date;
  }

  private selectCalendarDate(date: string): void {
    const shouldRefresh = this.calendarViewMode !== CalendarViewMode.month || date.substring(0, 7) !== this.calendarMonth;
    const dateChanged = this.calendarSelectedDate !== date;
    const expandedDate = QhInteractionRules.expandedMonthDate(this.calendarMonth, this.calendarExpandedDate, date,
      this.calendarViewMode === CalendarViewMode.month && this.calendarMonthStyle === CalendarMonthStyle.schedule);
    this.calendarSelectedDate = date;
    this.calendarMonth = date.substring(0, 7);
    this.updateCalendarExpanded(expandedDate);
    if (dateChanged) {
      AppPreferences.shared().setCalendarSelectedDate(date).catch(() => {
        console.error('QH calendar date preference save failed');
      });
    }
    if (shouldRefresh) {
      this.ensureExternalCalendarWindow(false).catch(() => {
      });
    }
  }

  private anchorCalendarDate(date: string): void {
    const shouldRefresh = this.calendarViewMode !== CalendarViewMode.month || date.substring(0, 7) !== this.calendarMonth;
    this.calendarSelectedDate = date;
    this.calendarMonth = date.substring(0, 7);
    this.updateCalendarExpanded('');
    AppPreferences.shared().setCalendarSelectedDate(date).catch(() => {
      console.error('QH calendar date preference save failed');
    });
    if (shouldRefresh) {
      this.ensureExternalCalendarWindow(false).catch(() => {
      });
    }
  }

  private changeCalendarView(mode: string): void {
    this.calendarViewMode = isCalendarViewMode(mode) ? mode : CalendarViewMode.month;
    this.updateCalendarExpanded('');
    AppPreferences.shared().setCalendarView(this.calendarViewMode).catch(() => {
      console.error('QH calendar view preference save failed');
    });
    this.ensureExternalCalendarWindow(false).catch(() => {
    });
  }

  private changeCalendarMonthStyle(style: string): void {
    this.calendarMonthStyle = isCalendarMonthStyle(style)
      ? style
      : CalendarMonthStyle.schedule;
    this.updateCalendarExpanded('');
    AppPreferences.shared().setCalendarMonthStyle(this.calendarMonthStyle).catch(() => {
      console.error('QH calendar style preference save failed');
    });
  }

  private changeCalendarWeekGrid(weekGrid: boolean): void {
    this.calendarWeekGrid = weekGrid;
    AppPreferences.shared().setCalendarWeekGrid(weekGrid).catch(() => {
      console.error('QH calendar week grid preference save failed');
    });
  }

  private openCalendarDatePicker(): void {
    this.calendarDatePickerOpen = true;
    requestQhFocus(this.getUIContext(), CALENDAR_DATE_HEADING);
  }

  private closeCalendarDatePicker(): void {
    this.calendarDatePickerOpen = false;
    requestQhFocus(this.getUIContext(), CALENDAR_MENU_TRIGGER);
  }

  @Computed
  get calendarVisibleTasks(): Task[] {
    return filterMatrixTasksByCategories(filterTaskListsAndTags(this.tasks, this.calendarProjectId, this.calendarTagId),
      this.calendarCategoryIds);
  }

  @Computed
  get calendarPendingCount(): number {
    if (this.calendarViewMode === CalendarViewMode.month) {
      const projection = this.calendarMonthCache.get(this.calendarVisibleTasks, this.calendarMonth, todayIso(),
        this.completedMode === CompletedTasksMode.hide, this.listRevision,
        this.calendarShowLunar, this.calendarShowHolidays, this.calendarShowObservances);
      const taskCount = calendarMonthTasksOnDate(
        projection,
        this.calendarSelectedDate
      ).filter((task: Task) => !task.completed).length;
      const externalCount = this.externalEvents.filter((event: ExternalCalendarEvent) =>
        event.startDate <= this.calendarSelectedDate &&
        event.endDate >= this.calendarSelectedDate).length;
      return taskCount + externalCount;
    }
    return calendarHeaderPendingCount(
      this.calendarVisibleTasks,
      this.calendarViewMode,
      this.calendarSelectedDate,
      'all',
      this.externalEvents
    );
  }

  private shiftCalendarMonth(delta: number): void {
    this.calendarMonth = shiftMonth(this.calendarMonth, delta);
    this.calendarSelectedDate = shiftSelectedDateMonth(this.calendarSelectedDate, delta);
    this.calendarExpandedDate = '';
    AppPreferences.shared().setCalendarSelectedDate(this.calendarSelectedDate).catch(() => {
      console.error('QH calendar date preference save failed');
    });
    this.ensureExternalCalendarWindow(false).catch(() => {
    });
  }

  private shiftCalendarRange(delta: number): void {
    this.anchorCalendarDate(
      shiftCalendarViewDate(this.calendarSelectedDate, this.calendarViewMode, delta)
    );
  }

  private shiftCalendarYear(delta: number): void {
    this.anchorCalendarDate(shiftSelectedDateYear(this.calendarSelectedDate, delta));
  }

  private openCalendarMonth(month: string): void {
    this.calendarSelectedDate = normalizeCalendarSelection(this.calendarSelectedDate, month);
    this.calendarMonth = month;
    this.updateCalendarExpanded('');
    this.changeCalendarView(CalendarViewMode.month);
    AppPreferences.shared().setCalendarSelectedDate(this.calendarSelectedDate).catch(() => {
      console.error('QH calendar date preference save failed');
    });
    this.ensureExternalCalendarWindow(false).catch(() => {
    });
  }

  private jumpCalendarToday(): void {
    this.anchorCalendarDate(todayIso());
  }

  private openSettings(): void {
    this.drawerOpen = false;
    this.pathStack.pushPathByName('settings', '', true);
  }

  private viewManagedFilter(filter: SavedTaskFilter): void {
    this.managerOrigin = this.captureTaskViewOrigin();
    this.popChildPage(false);
    this.applySavedTaskFilter(filter);
  }

  private captureTaskViewOrigin(): SearchJumpState {
    return new SearchJumpState(this.selectedView, this.taskFilterCriteria.clone(), this.activeFilterId,
      this.taskViewScroller.offset()?.yOffset ?? 0, this.completedExpanded, this.activeSection, this.homeCategory,
      this.taskSortMode);
  }

  private restoreTaskViewOrigin(origin: SearchJumpState): void {
    this.selectedView = origin.view;
    this.taskFilterCriteria = origin.criteria;
    this.activeFilterId = origin.filterId;
    this.homeCategory = origin.categoryId;
    this.activeSection = origin.section;
    this.completedExpanded = origin.completedExpanded;
    const settings = this.taskSortSettings.get(this.homeWorkspace);
    this.taskSortMode = settings ? this.projectedTaskSortMode(settings) : origin.sortMode;
    this.reconcileTaskFilter();
    this.projectCurrentTaskView(todayIso());
    this.taskViewScroller.scrollTo({ xOffset: 0, yOffset: origin.scrollOffset });
    this.refreshTaskSortForView();
  }

  private restoreManagerOrigin(): void {
    const origin = this.managerOrigin;
    if (!origin) { return; }
    this.managerOrigin = undefined;
    this.restoreTaskViewOrigin(origin);
  }

  private returnToFilterManager(): void {
    this.restoreManagerOrigin();
    this.pathStack.pushPathByName('management', 'filters', true);
  }

  // Child pages live in NavPathStack, not in local open flags, so the system push/back
  // gesture and onBackPress share one route source. Consumers that change task data pass
  // a reload callback and refresh only once the route has popped.
  private openManagement(): void {
    this.drawerOpen = false;
    this.pathStack.pushPathByName('management', '', () => { this.reload().catch(() => { this.showSnackbar('管理结果刷新失败，请重试。', ''); }); }, true);
  }

  private closeManagement(animated: boolean = true): void {
    this.popChildPage(animated);
  }

  private openCompletedArchive(): void {
    this.pathStack.pushPathByName('completed', '', () => { this.reload().catch(() => { this.showSnackbar('已完成任务刷新失败，请重试。', ''); }); }, true);
  }

  private closeCompletedArchive(animated: boolean = true): void {
    this.popChildPage(animated);
  }

  private popChildPage(animated: boolean = true): void {
    const pathNames = this.pathStack.getAllPathName();
    if (pathNames.length > 0) {
      this.pathStack.pop(animated);
    }
    this.childNavigation.closeCurrent(pathNames);
  }

  private async changeCompletedMode(mode: string): Promise<void> {
    const next = CompletedTasksMode.isValid(mode) ? mode : CompletedTasksMode.collapse;
    this.completedMode = next;
    this.completedExpanded = next === CompletedTasksMode.show;
    try {
      await AppPreferences.shared().setCompletedTasksMode(next);
    } catch (error) {
      this.showSnackbar('已完成显示设置保存失败，请重试。', '');
    }
  }

  private async changeTrashRetention(days: number): Promise<void> {
    const next = QhInteractionRules.trashRetentionDays.indexOf(days) >= 0
      ? days : QhInteractionRules.trashRetentionDefaultDays;
    this.trashRetentionDays = next;
    try {
      await AppPreferences.shared().setTrashRetentionDays(next);
      const purged = await TaskRepository.shared().purgeExpiredTrash(next);
      if (purged > 0) {
        SyncEngine.shared().autoSync().catch(() => {
          console.error('QH trash retention sync request failed');
        });
      }
      await this.reload();
    } catch (error) {
      this.showSnackbar('最近删除保留时间保存失败，请重试。', '');
    }
  }

  private async applyTaskFilter(criteria: TaskFilterCriteria): Promise<void> {
    this.taskFilterCriteria = sanitizeFilterCriteria(
      criteria,
      this.projects,
      this.categories,
      this.tags
    );
    this.activeFilterId = '';
    this.setTaskFilterOpen(false);
    this.persistTaskFilterState();
    try {
      await this.reload();
    } catch (error) {
      this.showSnackbar('筛选结果加载失败，请重试。', '');
    }
  }

  private async applySavedTaskFilter(filter: SavedTaskFilter): Promise<void> {
    this.homeCategory = '';
    this.activeFilterId = filter.id;
    this.taskFilterCriteria = sanitizeFilterCriteria(
      filter.criteria,
      this.projects,
      this.categories,
      this.tags
    );
    this.selectedView = TaskView.allView();
    this.activeSection = MainSection.tasks;
    this.drawerOpen = false;
    this.rememberTaskHome();
    this.persistTaskFilterState();
    this.taskSortMode = this.projectedTaskSortMode(this.taskSortSettings.get(this.homeWorkspace) ?? new TaskSortSettings());
    this.projectCurrentTaskView(todayIso());
    this.refreshTaskSortForView();
  }

  private async clearTaskFilter(): Promise<void> {
    this.activeFilterId = '';
    this.taskFilterCriteria = new TaskFilterCriteria();
    this.persistTaskFilterState();
    try {
      await this.reload();
    } catch (error) {
      this.showSnackbar('清空筛选失败，请重试。', '');
    }
  }

  private async saveTaskFilter(
    name: string,
    criteria: TaskFilterCriteria
  ): Promise<void> {
    try {
      const normalized = normalizeFilterName(name);
      const current = this.savedFilters.find((filter: SavedTaskFilter) =>
        filter.id === this.activeFilterId && !filter.deleted);
      const filter = current === undefined
        ? new SavedTaskFilter(
          `filter_${Date.now()}_${Math.floor(Math.random() * 1000000)}`,
          normalized,
          criteria.clone(),
          1,
          Date.now(),
          false
        )
        : new SavedTaskFilter(
          current.id,
          normalized,
          criteria.clone(),
          current.version + 1,
          Date.now(),
          false
        );
      const saved = await TaskRepository.shared().upsertTaskFilter(filter);
      this.homeCategory = '';
      this.selectedView = TaskView.allView();
      this.activeFilterId = saved.id;
      this.rememberTaskHome();
      this.taskFilterCriteria = sanitizeFilterCriteria(
        saved.criteria,
        this.projects,
        this.categories,
        this.tags
      );
      this.setTaskFilterOpen(false);
      this.persistTaskFilterState();
      await this.reload();
      this.showSnackbar(`已保存筛选器「${saved.name}」`, '');
    } catch (error) {
      this.showSnackbar('筛选器保存失败，请重试。', '');
    }
  }

  private async deleteActiveTaskFilter(): Promise<void> {
    if (this.activeFilterId.length === 0) {
      return;
    }
    try {
      await TaskRepository.shared().deleteTaskFilter(this.activeFilterId);
      this.restoreTaskHome('today'); this.rememberTaskHome();
      this.taskFilterCriteria = new TaskFilterCriteria();
      this.setTaskFilterOpen(false);
      this.persistTaskFilterState();
      await this.reload();
      this.showSnackbar('已删除筛选器', '');
    } catch (error) {
      this.showSnackbar('筛选器删除失败，请重试。', '');
    }
  }

  private activeTaskFilter(): SavedTaskFilter {
    const found = this.savedFilters.find((filter: SavedTaskFilter) =>
      filter.id === this.activeFilterId && !filter.deleted);
    return found === undefined ? new SavedTaskFilter('', '') : found;
  }

  private currentTaskSearchScope(today: string): CurrentTaskSearchScope {
    const completedMode = this.completedMode;
    if (this.activeSection === MainSection.calendar) {
      const focusedDay = this.calendarViewMode === CalendarViewMode.month &&
        this.calendarMonthStyle === CalendarMonthStyle.simple ? this.calendarSelectedDate : this.calendarExpandedDate;
      const dates = calendarSearchDates(this.calendarViewMode, this.calendarSelectedDate, this.calendarMonth, focusedDay);
      const projectId = this.calendarProjectId;
      const tagId = this.calendarTagId;
      const categoryIds = this.calendarCategoryIds.slice();
      const calendarWindow = new ExternalEventWindow(dates[0] ?? '', dates[dates.length - 1] ?? '');
      return new CurrentTaskSearchScope((tasks: Task[]): Task[] =>
        projectCalendarSearchTasks(filterMatrixTasksByCategories(filterTaskListsAndTags(tasks, projectId, tagId), categoryIds),
          dates, 'all', completedMode === CompletedTasksMode.hide), calendarWindow);
    }
    if (this.activeSection === MainSection.matrix) {
      const projectId = this.matrixProjectId;
      const tagId = this.matrixTagId;
      const categoryIds = this.matrixCategoryIds.slice();
      const priority = this.matrixPriority;
      return new CurrentTaskSearchScope((tasks: Task[]): Task[] => {
        const scoped = filterMatrixTasksByCategories(
          filterTaskListsAndTags(projectMatrixOccurrences(tasks, today), projectId, tagId), categoryIds);
        return sortTasks(scoped.filter((task: Task) => !task.deleted && !task.completed &&
          (priority === 'all' || task.priority === priority)), false);
      });
    }
    const view = this.selectedView;
    const criteria = this.taskFilterCriteria.clone();
    return new CurrentTaskSearchScope((tasks: Task[], projects: TaskProject[], dayPlan: DayPlanItem[]): Task[] =>
      searchTasksForView(tasks, view, criteria, completedMode, '', today, projects, dayPlan, this.tags, this.boardLayouts));
  }

  private openTaskSearch(): void {
    if (this.searchOpen) { this.closeTaskSearch(); return; }
    this.restoreSearchJumpOrigin();
    this.headerMenuOpen = false;
    this.drawerOpen = false;
    this.searchQuery = '';
    this.searchGlobal = true;
    this.searchToday = todayIso();
    this.searchScope = this.currentTaskSearchScope(this.searchToday);
    this.restoreSearchAfterEditor = false;
    this.searchOpen = true;
  }

  private closeTaskSearch(): void {
    if (this.externalDetail) { this.externalDetail = undefined; return; }
    this.restoreSearchAfterEditor = false;
    this.searchOpen = false;
    this.searchQuery = '';
    this.projectCurrentTaskView(todayIso());
    if (this.activeSection === MainSection.calendar) {
      requestQhFocus(this.getUIContext(), CALENDAR_MENU_TRIGGER);
    }
  }

  private openSearchedTask(taskId: string): void {
    this.restoreSearchAfterEditor = true;
    this.openEditorById(taskId);
  }

  private async jumpFromSearch(projectId: string, tagId: string): Promise<void> {
    const project = this.projects.find((item: TaskProject) => item.id === projectId);
    if (project === undefined || (tagId && !this.liveSearchTag(projectId, tagId))) {
      return;
    }
    if (!this.searchJumpActive) {
      this.searchJump = this.captureTaskViewOrigin();
    }
    this.searchJumpActive = true;
    this.homeCategory = '';
    this.activeFilterId = '';
    this.taskFilterCriteria = new TaskFilterCriteria('all', 'all', tagId || 'all');
    this.searchOpen = false;
    await this.selectView(projectId === 'inbox' ? TaskView.inboxView() : TaskView.projectView(projectId, project.name));
    this.taskViewScroller.scrollTo({ xOffset: 0, yOffset: 0 });
  }

  private liveSearchTag(projectId: string, tagId: string): boolean {
    return tagId === 'all' || this.tags.some((tag: TaskTag) => tag.projectId === projectId && tag.id === tagId);
  }

  private searchJumpTargetExists(): boolean {
    const projectId = this.selectedView.projectId;
    return this.projects.some((project: TaskProject) => project.id === projectId) &&
      this.liveSearchTag(projectId, this.taskFilterCriteria.tagId);
  }

  private restoreSearchJumpOrigin(): void {
    const origin = this.searchJump;
    if (!origin) { return; }
    this.searchJump = undefined;
    this.searchJumpActive = false;
    this.restoreTaskViewOrigin(origin);
  }

  private returnFromSearchJump(): void {
    if (!this.searchJump) { return; }
    this.searchOpen = true;
    this.restoreSearchJumpOrigin();
  }

  private leaveTaskPreview(): void {
    this.restoreSearchJumpOrigin();
    this.restoreManagerOrigin();
  }

  private async saveQuickTask(task: Task, draftTags: TaskTag[]): Promise<void> {
    await TaskRepository.shared().saveTask(task, true, draftTags);
    this.setQuickAddOpen(false);
    await this.reload();
    this.consumePendingLaunches();
  }

  private taskTitle(): string {
    if (this.activeSection === MainSection.matrix) {
      return '矩阵';
    }
    if (this.activeSection === MainSection.calendar) {
      return '日历';
    }
    if (this.activeFilterId.length > 0) {
      return this.activeTaskFilter().name;
    }
    const category = this.categories.find((c: TaskCategory) => c.id === this.homeCategory);
    return category?.name ?? this.selectedView.title;
  }

  private taskFilterCriteriaForCurrentView(): TaskFilterCriteria {
    return criteriaForTaskView(this.taskFilterCriteria, this.selectedView);
  }

  private taskAppearancePage(): string {
    if (this.selectedView.type === TaskView.today || this.selectedView.type === TaskView.inbox ||
      this.selectedView.type === TaskView.upcoming) {
      return this.selectedView.type;
    }
    return 'work';
  }

  private activeAppearancePage(): string {
    return this.activeSection === MainSection.tasks ? this.taskAppearancePage() : this.activeSection;
  }

  private agentProjectNames(): Map<string, string> {
    const names = new Map<string, string>();
    this.projects.forEach((project: TaskProject) => {
      names.set(project.id, project.name);
    });
    return names;
  }

  private taskSectionTitle(): string {
    if (this.activeFilterId.length > 0) {
      return this.activeTaskFilter().name;
    }
    if (this.selectedView.type === TaskView.today) {
      return '今天';
    }
    if (this.selectedView.type === TaskView.inbox) {
      return '收集箱';
    }
    if (this.selectedView.type === TaskView.upcoming) {
      return '未来 7 天';
    }
    return '任务';
  }

  private quickAddProjectId(): string {
    return this.selectedView.type === TaskView.project ? this.selectedView.projectId : 'inbox';
  }

  private ordinaryListSelected(): boolean {
    return this.selectedView.type === TaskView.project && this.activeFilterId.length === 0 &&
      this.projects.some((project: TaskProject) => project.id === this.selectedView.projectId && !project.archived);
  }

  private showingBoard(): boolean {
    return !this.taskSelection.active && this.ordinaryListSelected() &&
      this.boardShownProjects.indexOf(this.selectedView.projectId) >= 0;
  }

  private visibleBoardColumns(): BoardColumn[] {
    const layout = this.boardLayouts.find((entry: OrganizerEntity) => entry.id === this.selectedView.projectId);
    return layout === undefined ? [] : (layout.data as BoardColumnsData).columns;
  }

  @Builder
  taskPage() {
    Column() {
      if (!this.searchOpen && this.ordinaryListSelected() && !this.taskSelection.active) {
        Row() {
          QhSegmented({
            page: 'work',
            labels: ['列表', '看板'],
            selected: this.showingBoard() ? 1 : 0,
            fixedWidth: QhControl.boardModeWidth,
            dark: this.dark,
            onSelect: (index: number) => {
              const projectId = this.selectedView.projectId;
              this.boardShownProjects = index === 1
                ? (this.boardShownProjects.indexOf(projectId) >= 0
                  ? this.boardShownProjects : this.boardShownProjects.concat([projectId]))
                : this.boardShownProjects.filter((id: string) => id !== projectId);
            }
          })
        }
        .width('100%')
        .padding({
          left: QhSpacing.md,
          right: QhSpacing.md,
          top: QhSpacing.xs,
          bottom: QhSpacing.xs
        })
      }
      Stack({ alignContent: Alignment.BottomEnd }) {
        if (this.showingBoard()) {
          TaskBoardView({
            data: this.viewData, columns: this.visibleBoardColumns(), revision: this.listRevision,
            categories: this.categories, tags: this.tags,
            generation: this.homeGeneration, today: todayIso(), dark: this.dark, largeFont: this.largeFont, dismiss: this.boardDismissal,
            onOpenTask: (task: Task) => { this.openEditor(task); },
            onMoved: (edit: BoardEdit) => {
              this.showSnackbar('已移动卡片', GallerySnackbar.action);
              this.pendingBoardUndo = edit;
            },
            onError: (message: string) => { this.showSnackbar(message, ''); },
            onOverlayChange: (visible: boolean) => { this.boardOverlayOpen = visible; }
          })
        } else {
          this.taskListContent()
        }
        if (this.showingBoard() && !this.boardOverlayOpen) {
          QhFloatingActionButton({ page: 'work', dark: this.dark, onTap: () => { this.openNewTaskEditor(todayIso()); } })
            .margin({ right: QhSpacing.md, bottom: QhSpacing.md })
        }
      }
      .width('100%')
      .layoutWeight(1)
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  taskListContent() {
    Stack({ alignContent: Alignment.BottomEnd }) {
      QhPullToRefresh({
        refreshing: this.taskPullRefreshing,
        refreshEnabled: !this.taskSelection.active &&
          this.taskSortMode !== TaskSortMode.manual && !this.reordering && !this.batchBusy,
        dark: this.dark,
        onRefresh: () => {
          this.refreshTasksFromPull().catch(() => {
          });
        }
      }) {
        TaskListView({
        page: this.taskAppearancePage(),
        viewKey: this.homeKey(),
        data: this.viewData,
        scroller: this.taskViewScroller,
        categories: this.categories,
        tags: this.tags,
        kanbanColumns: this.visibleBoardColumns(),
        today: todayIso(),
        dark: this.dark,
        largeFont: this.largeFont,
        currentSectionTitle: this.taskSectionTitle(),
        emptyIconKind: this.selectedView.type === TaskView.today
          ? 'today'
          : (this.selectedView.type === TaskView.inbox
            ? 'inbox'
            : (this.selectedView.type === TaskView.upcoming ? 'event_note' : 'tune')),
        emptyTitle: this.selectedView.type === TaskView.today
          ? '今天没有安排'
          : (this.selectedView.type === TaskView.inbox
            ? '收集箱是空的'
            : (this.selectedView.type === TaskView.upcoming
              ? '未来没有待办'
              : (this.selectedView.type === TaskView.all
                ? '这里还没有任务'
                : '这份清单还没有任务'))),
        emptyBody: this.selectedView.type === TaskView.today
          ? '先记下一件事，稍后再整理。'
          : (this.selectedView.type === TaskView.inbox
            ? '先记下来，稍后再整理到合适的清单'
            : (this.selectedView.type === TaskView.upcoming
              ? '轻触右下角的 +，记下一件要做的事'
              : (this.selectedView.type === TaskView.all
                ? '轻触右下角的 +，记下一件要做的事'
                : '轻触右下角的 +，记下一件要做的事'))),
        completedMode: this.completedMode,
        completedExpanded: this.completedExpanded,
        revision: this.listRevision,
        selection: this.taskSelection,
        reorderEnabled: this.taskSortMode === TaskSortMode.manual && this.taskOrderProjectId().length > 0 &&
          !this.reordering && !this.batchBusy,
        onReorder: (sourceId: string, targetId: string, before: boolean) => {
          this.reorderTasks(sourceId, targetId, before);
        },
        onToggleTask: (task: Task) => {
          if (this.taskSelection.active) {
            this.toggleTaskSelection(task);
          } else {
            this.toggleTask(task, true);
          }
        },
        onEditTask: (task: Task) => {
          if (this.taskSelection.active) {
            this.toggleTaskSelection(task);
          } else {
            this.openEditor(task);
          }
        },
        onQuickActions: (task: Task) => {
          this.quickActionTask = task;
        },
        onCompletionPendingCountChanged: (count: number) => {
          this.taskCompletionPendingCount = count;
        },
        onToggleCompleted: () => {
          this.completedExpanded = !this.completedExpanded;
          this.reconcileTaskSelection();
        },
        onPostponeOverdue: () => {
          this.postponeOverdue();
        }
        })
      }
      if (!this.taskSelection.active) {
        QhFloatingActionButton({
          page: this.taskAppearancePage(),
          dark: this.dark,
          onTap: () => {
            const today = todayIso();
            this.openNewTaskEditor(this.selectedView.type === TaskView.upcoming ? addDaysIso(today, 1) : today);
          }
        })
          .margin({ right: QhSpacing.md, bottom: QhSpacing.md })
      }
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  matrixPage() {
    if (this.matrixHasProjection) {
      MatrixView({
        tasks: this.locallySearched(this.matrixListTasks()),
        today: todayIso(),
        dark: this.dark,
        largeFont: this.largeFont,
        selectedCategoryIds: this.matrixCategoryIds,
        onEditTask: (task: Task) => {
          this.openEditor(task);
        },
        onAddTask: () => {
          this.openNewTaskEditor(todayIso());
        }
      })
    } else {
      Column() {
        Text(this.matrixProjectionFailed ? '矩阵暂时无法加载，切回此页可重试。' : '正在加载…')
          .fontColor(qhColors(this.dark).ink)
          .fontSize(QhType.bodyMediumSize)
      }
      .width('100%')
      .height('100%')
      .justifyContent(FlexAlign.Center)
    }
  }

  @Builder
  calendarPage() {
    Column() {
      CalendarWorkspace({
        onQuickActions: (task: Task) => { this.quickActionTask = task; },
        onOpenExternalEvent: (event: ExternalCalendarEvent) => { this.externalDetail = event; },
        pendingCount: this.calendarPendingCount,
        monthCache: this.calendarMonthCache,
        revision: this.listRevision,
        largeFont: this.largeFont,
        tasks: this.calendarVisibleTasks,
        planningEnabled: true,
        planningTasks: this.calendarPlanningTasks,
        conflictTasks: this.tasks,
        conflictingEvents: this.externalEvents,
        planningDismissal: this.planningDismissal,
        onPlanningVisibility: (visible: boolean) => { this.calendarPlanningOpen = visible; },
        onScheduled: (edit: ScheduleEdit) => {
          this.showSnackbar('已保存排期', GallerySnackbar.action);
          this.pendingScheduleUndo = edit;
        },
        onPlanningError: (message: string) => { this.showSnackbar(message, ''); },
        externalEvents: this.externalEvents,
        externalMessage: this.externalMessage,
        categories: this.categories,
        today: todayIso(),
        dark: this.dark,
        viewMode: this.calendarViewMode,
        selectedDate: this.calendarSelectedDate,
        month: this.calendarMonth,
        monthStyle: this.calendarMonthStyle,
        weekGrid: this.calendarWeekGrid,
        showLunar: this.calendarShowLunar,
        showHolidays: this.calendarShowHolidays,
        showObservances: this.calendarShowObservances,
        maxTasksPerDay: this.calendarMaxTasks,
        maxTitleChars: this.calendarTitleChars,
        expandedDate: this.calendarExpandedDate,
        completedMode: this.completedMode,
        onSelectDate: (date: string) => {
          this.selectCalendarDate(date);
        },
        onAnchorDateChange: (date: string) => {
          this.anchorCalendarDate(date);
        },
        onShiftRange: (delta: number) => {
          this.shiftCalendarRange(delta);
        },
        onShiftMonth: (delta: number) => {
          this.shiftCalendarMonth(delta);
        },
        onShiftYear: (delta: number) => {
          this.shiftCalendarYear(delta);
        },
        onToday: () => {
          this.jumpCalendarToday();
        },
        onMonthStyleChange: (style: string) => {
          this.changeCalendarMonthStyle(style);
        },
        onOpenMonth: (month: string) => {
          this.openCalendarMonth(month);
        },
        onAddTask: (date: string, time: string) => {
          this.openNewTaskEditor(date, time);
        },
        onAddSlot: (date: string, time: string) => {
          this.openCalendarSlotEditor(date, time);
        },
        onEditTask: (task: Task) => {
          this.openEditor(task);
        },
        onToggleTask: (task: Task) => {
          this.toggleTask(task);
        },
        onSkipTask: (task: Task) => {
          this.skipRepeatOccurrence(task);
        },
        onCloseExpanded: () => {
          this.updateCalendarExpanded('');
        },
        onRetryExternal: () => {
          this.ensureExternalCalendarWindow(true).catch(() => {
          });
        }
      })
    }
    .width('100%')
    .height('100%')
  }


  @Builder
  displayPreferences() {
    SettingsPlaceholderPage({ section: 'appearance', dark: this.dark, themeMode: this.themeMode,
      themePalette: this.themePalette, appTextSize: this.appTextSize, dynamicColor: this.dynamicColor,
      onThemeModeChange: (mode: string) => {
        this.changeThemeMode(mode);
      },
      onThemePaletteChange: (palette: string) => {
        this.changeThemePalette(palette);
      },
      onAppTextSizeChange: (size: string) => {
        this.changeAppTextSize(size);
      },
      onDynamicColorChange: (enabled: boolean) => {
        if (enabled && !this.systemAccent()) { this.showSnackbar('此设备暂时无法读取系统强调色', ''); return; }
        this.applyAppearanceRules(this.appliedAppearance, this.themeMode, this.themePalette, enabled);
      }
    })
  }

  @Builder
  settingsHome(profile: boolean) {
    QhSettingsHome({ profile: profile, dark: this.dark, account: this.accountLabel, workspace: this.workspaceLabel,
      onNavigate: () => { if (profile) { this.drawerOpen = true; } else { this.popChildPage(); } },
      onOpen: (route: string) => {
        if (route === 'about') { this.showAbout(profile); return; }
        if (route === 'sync' || route === 'account') {
          this.settingsFormTrigger = `settings-home-${profile}-${route}`;
          this.settingsForm = route;
          return;
        }
        this.pathStack.pushPathByName(route, '', () => {
          requestQhFocus(this.getUIContext(), `settings-home-${profile}-${route}`);
        }, true);
      } })
  }

  @Local settingsForm: string = '';
  private settingsFormTrigger: string = '';

  private closeSettingsForm(): void {
    this.settingsForm = '';
    if (this.settingsFormTrigger) { requestQhFocus(this.getUIContext(), this.settingsFormTrigger); }
  }

  private noticeWindow: QhDialogWindow = new QhDialogWindow();

  @Builder
  aboutNotice() {
    Row() {
      QhDialog({ page: 'settings', dark: this.dark, notice: true, windowHosted: true,
        title: QhInteractionRules.settingsHomeLabel('about'), confirmLabel: '知道了',
        body: `版本 ${bundleManager.getBundleInfoForSelfSync(bundleManager.BundleFlag.GET_BUNDLE_INFO_DEFAULT).versionName}\n\n本地优先的多用户任务与日程应用。任务默认保存在本机 SQLite，可在设置中登录自己的清辉服务器，或配置 S3 兼容存储备份。\n\n数据与凭据不会写入源码或调试日志；服务器 Token 和对象存储密钥使用系统安全存储加密保存。`,
        onConfirm: () => { this.closeAbout(); }, onCancel: () => { this.closeAbout(); } })
    }.justifyContent(FlexAlign.Center).width('100%')
  }

  private closeAbout(): void { this.noticeWindow.close(this.getUIContext()); }

  private showAbout(profile: boolean): void {
    const ui = this.getUIContext();
    this.noticeWindow.show(ui, this.dark, () => { this.aboutNotice(); },
      () => { requestQhFocus(ui, `settings-home-${profile}-about`); });
  }

  @Builder
  inlineSearch() {
    Column() {
      if (this.activeSection === MainSection.profile) {
        QhTopBar({ title: '我的', dark: this.dark, showBack: true, showSearch: false, showMore: false,
          onBack: () => { this.closeTaskSearch(); } })
      }
      QhInlineSearchBar({ query: this.searchQuery, global: this.searchGlobal, dark: this.dark,
        fontScale: this.systemFontBaseScale * AppTextSize.scale(this.appTextSize),
        calendar: this.activeSection === MainSection.calendar,
        onQueryChange: (value: string) => { this.searchQuery = value; this.projectCurrentTaskView(todayIso()); },
        onScopeChange: (global: boolean) => { this.searchGlobal = global; this.projectCurrentTaskView(todayIso()); } })
      TaskSearchPage({
        dark: this.dark,
        today: this.searchToday,
        currentScope: this.searchScope,
        boardLayouts: this.boardLayouts,
        externalEvents: this.externalEvents,
        initialQuery: this.searchQuery,
        initialGlobal: this.searchGlobal,
        sourceRevision: this.searchSourceRevision,
        largeFont: this.largeFont,
        onScopeChange: (global: boolean) => { this.searchGlobal = global; },
        allowTaskCompletion: this.activeSection === MainSection.tasks || this.activeSection === MainSection.calendar,
        onToggleTask: (task: Task) => { this.toggleTask(task); },
        onOpenList: (projectId: string, tagId: string) => {
          this.jumpFromSearch(projectId, tagId);
        },
        onOpenExternal: (event: ExternalCalendarEvent) => { this.externalDetail = event; },
        onClose: () => {
          this.closeTaskSearch();
        },
        onOpenTask: (taskId: string) => {
          this.openSearchedTask(taskId);
        },
        onQueryChange: (query: string) => {
          this.searchQuery = query;
        }
      }).layoutWeight(1)
    }
    .id('qh-inline-search-overlay')
    .width('100%')
    .height('100%')
    .visibility(this.searchOpen ? Visibility.Visible : Visibility.Hidden)
    .hitTestBehavior(this.searchOpen ? HitTestMode.Default : HitTestMode.None)
    .accessibilityLevel(this.searchOpen ? 'auto' : 'no-hide-descendants')
  }

  @Builder
  bodyContent() {
    if (this.loading) {
      Column({ space: QhSpacing.sm }) {
        Text('正在准备本地任务…')
          .fontSize(QhType.bodyMediumSize)
          .fontColor(qhColors(this.dark).muted)
      }
      .width('100%')
      .height('100%')
      .justifyContent(FlexAlign.Center)
    } else if (this.initError.length > 0) {
      Column({ space: QhSpacing.md }) {
        QhEmptyState({
          dark: this.dark,
          title: '任务暂时无法读取',
          body: this.initError,
          emptyHeight: 200,
          iconKind: 'close',
          tone: 'danger'
        })
        QhButton({
          label: '重试',
          tone: 'primary',
          dark: this.dark,
          onTap: () => {
            this.initialize();
          }
        })
      }
      .width('100%')
      .height('100%')
      .justifyContent(FlexAlign.Center)
    } else {
      Stack() {
        Column() {
          this.taskPage()
        }
        .width('100%')
        .height('100%')
        .visibility(this.activeSection === MainSection.tasks ? Visibility.Visible : Visibility.None)
        .accessibilityLevel(this.activeSection === MainSection.tasks ? 'auto' : 'no-hide-descendants')
        Column() {
          this.matrixPage()
        }
        .width('100%')
        .height('100%')
        .visibility(this.activeSection === MainSection.matrix ? Visibility.Visible : Visibility.None)
        .accessibilityLevel(this.activeSection === MainSection.matrix ? 'auto' : 'no-hide-descendants')
        Column() { this.settingsHome(true) }.width('100%').height('100%')
          .visibility(this.activeSection === MainSection.profile ? Visibility.Visible : Visibility.None)
          .accessibilityLevel(this.activeSection === MainSection.profile ? 'auto' : 'no-hide-descendants')
        Column() {
          AgentPage({
            dark: this.dark,
            active: this.activeSection === MainSection.assistant,
            backSignal: this.agentBackSignal,
            keyboardHeightPx: this.assistantComposerOwnsKeyboard()
              ? this.keyboardLayoutHeightPx : 0,
            keyboardMotionActive: this.keyboardMotionActive,
            bottomChromeHeight: this.assistantBottomChromeHeight(),
            host: this.host,
            workspaceGeneration: this.homeGeneration,
            projectNames: this.agentProjectNames(),
            onOpenTask: (taskId: string) => { this.openEditorById(taskId); },
            onPageOpenChange: (open: boolean) => { this.agentPageOpen = open; },
            onComposerActiveChange: (active: boolean) => { this.agentComposerActive = active; }
          })
        }
        .width('100%')
        .height('100%')
        .visibility(this.activeSection === MainSection.assistant ? Visibility.Visible : Visibility.None)
        .accessibilityLevel(this.activeSection === MainSection.assistant ? 'auto' : 'no-hide-descendants')
        Column() {
          this.calendarPage()
        }
        .width('100%')
        .height('100%')
        .visibility(this.activeSection === MainSection.calendar ? Visibility.Visible : Visibility.None)
        .accessibilityLevel(this.activeSection === MainSection.calendar ? 'auto' : 'no-hide-descendants')
      }
      .width('100%')
      .height('100%')
    }
  }

  @Builder
  matrixFilterButton() {
    QhIconButton({
      focusId: MATRIX_FILTER_TRIGGER,
      icon: 'filter',
      label: this.matrixFilterActive() ? '筛选，已启用' : '筛选',
      dark: this.dark,
      palette: this.themePalette,
      active: this.matrixFilterActive(),
      iconColor: this.matrixFilterActive()
        ? qhAccentContent(qhColors(this.dark, this.themePalette), this.dark)
        : qhColors(this.dark).ink,
      onTap: () => {
        this.openContextFilter(MainSection.matrix);
      }
    })
  }

  @Builder
  homeDestination() {
    Column() {
      if (this.activeSection === MainSection.calendar) {
        QhCalendarPageHeader({
          selectedDate: this.calendarSelectedDate,
          viewMode: this.calendarViewMode,
          monthStyle: this.calendarMonthStyle,
          weekGrid: this.calendarWeekGrid,
          pendingCount: this.calendarPendingCount,
          externalMessage: this.externalMessage,
          onRetryExternal: () => {
            this.ensureExternalCalendarWindow(true).catch(() => {
            });
          },
          filterActive: this.calendarFilterActive(),
          dark: this.dark,
          largeFont: this.largeFont,
          palette: this.themePalette,
          menuOpen: this.headerMenuOpen,
          onMenu: () => {
            this.drawerOpen = true;
          },
          onPrevious: () => {
            this.shiftCalendarRange(-1);
          },
          onNext: () => {
            this.shiftCalendarRange(1);
          },
          onMenuVisibilityChange: (visible: boolean) => {
            this.headerMenuOpen = visible;
          },
          onToday: () => {
            this.jumpCalendarToday();
          },
          onPickDate: () => {
            this.openCalendarDatePicker();
          },
          onSearch: () => {
            this.openTaskSearch();
          },
          onOpenFilter: () => {
            this.openContextFilter(MainSection.calendar);
          },
          onSelectMode: (mode: string) => {
            this.changeCalendarView(mode);
          },
          onSelectMonthStyle: (style: string) => {
            this.changeCalendarMonthStyle(style);
          },
          onSelectWeekGrid: (grid: boolean) => {
            this.changeCalendarWeekGrid(grid);
          }
        })
      } else if (this.activeSection === MainSection.matrix) {
        QhTopBar({
          title: '矩阵', page: 'matrix',
          searching: this.searchOpen,
          dark: this.dark,
          minHeight: QhControl.matrixHeaderHeight,
          iconColor: qhColors(this.dark).ink,
          boldTitle: true,
          showDivider: false,
          showMenu: true,
          showSearch: true,
          showMore: false,
          onMenu: () => {
            this.drawerOpen = true;
          },
          onSearch: () => {
            this.openTaskSearch();
          },
          trailingAction: () => {
            if (!this.searchOpen) { this.matrixFilterButton(); }
          }
        })
      } else if (this.activeSection === MainSection.tasks) {
        TaskPageHeader({
          page: this.taskAppearancePage(),
          title: this.taskTitle(),
          showTemplates: !this.searchOpen && (this.selectedView.type === TaskView.inbox || this.ordinaryListSelected()),
          templateActions: !this.searchOpen && this.ordinaryListSelected(),
          searching: this.searchOpen,
          inboxRail: this.selectedView.type === TaskView.inbox,
          namedFilter: this.activeFilterId !== '',
          onSaveTemplate: () => { this.saveTemplateProject = this.projects.find((p: TaskProject) => p.id === this.selectedView.projectId); },
          onApplyTemplate: () => { this.pathStack.pushPathByName('templates', '', true); },
          jumpActive: this.searchJumpActive || this.managerOrigin !== undefined,
          backLabel: this.searchJumpActive ? '返回搜索' : '返回筛选器管理',
          backFocusId: this.searchJumpActive
            ? 'qh-task-back-to-search'
            : (this.managerOrigin !== undefined ? 'qh-task-back-to-filter-manager' : ''),
          onBackToSearch: () => { if (this.searchJumpActive) { this.returnFromSearchJump(); } else { this.returnToFilterManager(); } },
          dateLabel: formatLongDate(todayIso()),
          pendingCount: this.viewData.activeCount() + this.taskCompletionPendingCount,
          showTodayMeta: this.selectedView.type === TaskView.today,
          showFilter: this.selectedView.type === TaskView.project ||
            this.selectedView.type === TaskView.all,
          filterActive: !this.taskFilterCriteriaForCurrentView().isDefault() ||
            this.activeFilterId.length > 0,
          criteria: this.taskFilterCriteriaForCurrentView(),
          projects: this.projects,
          categories: this.categories,
          tags: this.tags,
          dark: this.dark,
          largeFont: this.largeFont,
          palette: this.themePalette,
          actionsEnabled: !this.loading && this.initError.length === 0,
          sortValue: this.taskSortValue(),
          menuOpen: this.headerMenuOpen,
          choosing: this.taskSelection.active,
          selectionCount: this.taskSelection.ids.size,
          busy: this.batchBusy,
          onCancelSelection: () => {
            this.cancelTaskSelection();
          },
          onMenu: () => {
            this.drawerOpen = true;
          },
          onSearch: () => {
            this.openTaskSearch();
          },
          onWeeklyReview: () => { this.pathStack.pushPathByName('weeklyReview', '', true); },
          onPlanToday: () => { this.pathStack.pushPathByName('dayPlan', todayIso(), true); },
          onSelectTasks: () => {
            this.startTaskSelection();
          },
          onSort: () => {
            this.openTaskSortSheet();
          },
          onMenuVisibilityChange: (visible: boolean) => {
            this.headerMenuOpen = visible;
          },
          onOpenFilter: () => {
            this.setTaskFilterOpen(true);
          }
        })
      }
      Stack() {
        Column() { this.bodyContent() }.width('100%').height('100%')
          .visibility(this.workspaceResults() ? Visibility.None : Visibility.Visible)
          .accessibilityLevel(this.workspaceResults() ? 'no-hide-descendants' : 'auto')
        if (this.workspaceResults() || this.searchJumpActive) { this.inlineSearch() }
      }
      .layoutWeight(1)
      .width('100%')
      if (this.taskSelection.active) {
        QhTaskBatchBar({
          dark: this.dark,
          isEnabled: this.taskSelection.ids.size > 0 && !this.batchBusy,
          onReschedule: () => {
            this.openBatchAction(TaskBatchAction.reschedule);
          },
          onMove: () => {
            this.openBatchAction(TaskBatchAction.move);
          }
        })
      } else if (!(this.activeSection === MainSection.assistant && this.agentPageOpen)) {
        // Only assistant subpages cover the bottom bar. Keeping it mounted during the
        // IME motion avoids a second height change outside the conversation viewport.
        QhBottomBar({
          page: this.activeAppearancePage(),
          largeFont: this.largeFont,
          sections: this.mainSections,
          selectedSection: this.activeSection,
          dark: this.dark,
          onSelect: (section: string) => { this.selectMainSection(section); }
        })
      }
    }
    .width('100%')
    .height('100%')
  }

  // Drawer is transient navigation: every selection closes it, and its scroll offset is
  // kept here so reopening restores the previous position (Android side drawer behaves
  // the same; see docs/DESIGN.md#navigation-motion).
  @Builder
  drawerPanel() {
    TaskDrawer({
        hidden: this.hiddenFilters, homeCategory: this.homeCategory,
        projects: this.projects,
        categories: this.categories,
        tasks: this.tasks,
        selectedView: this.selectedView,
        selectedCategoryId: this.taskFilterCriteria.categoryId,
        savedFilters: this.savedFilters,
        activeFilterId: this.activeFilterId,
        inboxCount: this.inboxCount,
        todayCount: this.todayCount,
        upcomingCount: this.upcomingCount,
        completedCount: this.completedCount,
        today: todayIso(),
        dark: this.dark,
        largeFont: this.largeFont,
        scrollY: this.drawerScrollY,
        onScrollY: (y: number) => { this.drawerScrollY = y; },
        onSelectView: (view: TaskView) => {
          this.leaveTaskPreview();
          this.homeCategory = '';
          this.taskFilterCriteria = new TaskFilterCriteria();
          this.activeFilterId = '';
          this.persistTaskFilterState();
          if (view.type === TaskView.project) {
            this.selectProject(view.projectId, view.title);
          } else if (view.type === TaskView.all) {
            this.selectAllTasks();
          } else if (view.type === TaskView.inbox) {
            this.selectInbox();
          } else {
            this.selectView(view);
          }
        },
        onSelectCategory: (categoryId: string) => {
          this.leaveTaskPreview();
          this.selectCategory(categoryId);
        },
        onApplySaved: (filter: SavedTaskFilter) => {
          this.leaveTaskPreview();
          this.applySavedTaskFilter(filter);
        },
        onOpenRecentlyDeleted: () => {
          this.drawerOpen = false;
          this.pathStack.pushPathByName('recentlyDeleted', '', true);
        },
        onOpenReview: () => {
          this.drawerOpen = false;
          this.pathStack.pushPathByName('weeklyReview', '', true);
        },
        onShowCompleted: () => {
          this.openCompletedFromDrawer();
        },
        onOpenSearch: () => {
          this.drawerOpen = false;
          this.openTaskSearch();
        },
        onOpenManagement: () => {
          this.openManagement();
        },
        onOpenSettings: () => {
          this.openSettings();
        }
      })
  }

  @Builder
  homeWithDrawer() {
    QhDrawerHost({ open: this.drawerOpen, canOpen: this.drawerCanOpen(), dark: this.dark,
      anywhere: this.activeSection === MainSection.tasks && !this.showingBoard(),
      onOpenChange: (open: boolean) => { this.drawerOpen = open; },
      panel: () => { this.drawerPanel() }, destination: () => { this.homeDestination() } })
  }

  private async deleteQuickActionTask(task: Task): Promise<void> {
    this.quickActionTask = undefined;
    try {
      if (!await TaskRepository.shared().softDeleteTask(task.repeatSeriesId || task.id)) {
        throw new Error('Task was removed');
      }
      await this.reload();
      this.getUIContext().getPromptAction().showToast({ message: '任务已移至最近删除' });
    } catch (error) {
      this.getUIContext().getPromptAction().showToast({ message: '删除失败，请重试' });
    }
  }

  @Builder
  quickActions() {
    if (this.quickActionTask !== undefined) {
      TaskQuickActionsSheet({
        page: this.childNavigation.route === 'completed' ? 'archive' : this.taskAppearancePage(),
        task: this.quickActionTask,
        dark: this.dark,
        onClose: () => {
          this.quickActionTask = undefined;
        },
        onTogglePinned: () => {
          const task = this.quickActionTask;
          this.quickActionTask = undefined;
          if (task !== undefined) {
            this.toggleTaskPinned(task);
          }
        },
        onEdit: () => {
          const task = this.quickActionTask;
          this.quickActionTask = undefined;
          if (task !== undefined) {
            this.openEditor(task);
          }
        },
        onDelete: (target: Task) => { this.deleteQuickActionTask(target); },
        onSkipOccurrence: () => {
          const task = this.quickActionTask;
          this.quickActionTask = undefined;
          if (task !== undefined) {
            this.skipRepeatOccurrence(task);
          }
        }
      })
    }
  }

  // Stack order is interaction order: drawer/home first, then context filter, quick add,
  // filter sheet, discard dialog and snackbar. onBackPress() unwinds these topmost-first
  // before navigation, and zIndex is reserved for sheets that must outrank a sibling
  // (context filter at 50, editor host at 60).
  @Builder
  mainShell() {
    Stack({ alignContent: Alignment.Center }) {
      this.homeWithDrawer()
      if (this.saveTemplateProject !== undefined) {
        SaveTemplateDialog({ project: this.saveTemplateProject, tasks: this.tasks, dark: this.dark,
          onClose: () => { this.saveTemplateProject = undefined; requestQhFocus(this.getUIContext(), TASK_MENU_TRIGGER); },
          onSaved: () => { this.saveTemplateProject = undefined; this.pathStack.pushPathByName('templates', '', true); } })
      }
      if (this.contextFilterOpen) {
        ContextFilterSheet({
          titleFocusId: CONTEXT_FILTER_HEADING,
          dark: this.dark,
          largeFont: this.largeFont,
          categories: this.categories,
          projects: this.projects,
          tags: this.tags,
          selectedCategoryIds: this.contextFilterTarget === MainSection.calendar
            ? this.calendarCategoryIds
            : this.matrixCategoryIds,
          selectedProjectId: this.contextFilterTarget === MainSection.calendar
            ? this.calendarProjectId
            : this.matrixProjectId,
          selectedTagId: this.contextFilterTarget === MainSection.calendar
            ? this.calendarTagId
            : this.matrixTagId,
          showPriority: this.contextFilterTarget === MainSection.matrix,
          selectedPriority: this.contextFilterTarget === MainSection.matrix ? this.matrixPriority : 'all',
          onClose: () => {
            this.closeContextFilter();
          },
          onApply: (selection: ContextFilterSelection) => {
            this.applyContextFilter(selection);
          }
        })
          .zIndex(50)
      }
      if (this.quickAddOpen) {
        TaskQuickAddSheet({
          onBindBack: (handler: () => void) => { this.quickAddBack = handler; },
          projects: this.projects,
          categories: this.categories,
          tags: this.tags,
          initialDate: this.quickAddInitialDate,
          initialTime: this.quickAddInitialTime,
          initialTitle: this.quickAddInitialTitle,
          initialNote: this.quickAddInitialNote,
          restoredDraft: this.quickAddRestoredDraft,
          defaultProjectId: this.quickAddProjectId(),
          dark: this.dark,
          onClose: () => {
            this.setQuickAddOpen(false);
            this.consumePendingLaunches();
          },
          onSave: (task: Task, draftTags: TaskTag[]) => this.saveQuickTask(task, draftTags),
          onMore: (task: Task, draftTags: TaskTag[], capture: QuickCaptureDraft) => {
            this.openQuickAddEditor(task, draftTags, capture);
          }
        })
      }
      if (this.taskFilterSheetOpen) {
        TaskFilterSheet({
          page: this.taskAppearancePage(),
          dark: this.dark,
          criteria: this.taskFilterCriteria,
          activeFilter: this.activeFilterId.length > 0
            ? this.activeTaskFilter()
            : new SavedTaskFilter('', ''),
          hasActiveFilter: this.activeFilterId.length > 0,
          projects: this.projects,
          categories: this.categories,
          tags: this.tags,
          showApply: this.activeFilterId.length === 0,
          showSave: this.activeFilterId.length > 0,
          inboxOnly: this.activeFilterId.length === 0 && this.selectedView.type === TaskView.inbox,
          initialName: this.activeFilterId.length > 0
            ? this.activeTaskFilter().name
            : '',
          onClose: () => {
            this.setTaskFilterOpen(false);
            this.consumePendingLaunches();
          },
          onApply: (criteria: TaskFilterCriteria) => {
            this.applyTaskFilter(criteria);
          },
          onSave: (name: string, criteria: TaskFilterCriteria) => {
            this.saveTaskFilter(name, criteria);
          },
          onDelete: () => {
            this.deleteActiveTaskFilter();
          }
        })
      }
      if (this.editorDiscardOpen) {
        Stack({ alignContent: Alignment.Center }) {
          QhDialog({
            dark: this.dark,
            page: 'editor',
            title: '放弃未保存的修改？',
            body: '当前编辑内容还没有保存，关闭后会丢失。',
            confirmLabel: '放弃修改',
            cancelLabel: '继续编辑',
            onCancel: () => {
              this.editorDiscardOpen = false;
            },
            onConfirm: () => {
              this.editorDiscardOpen = false;
              this.closeEditor();
            }
          })
        }
        .width('100%')
        .height('100%')
      }
      if (this.snackbarVisible) {
        Column() {
          Blank()
          Column() {
            QhSnackbar({
              page: this.activeAppearancePage(),
              dark: this.dark,
              message: this.snackbarMessage,
              detail: this.snackbarDetail,
              action: this.snackbarAction,
              onAction: () => {
                if (this.snackbarAction === GallerySnackbar.action) {
                  if (this.pendingBoardUndo !== undefined) {
                    this.undoBoardMove();
                  } else if (this.pendingScheduleUndo !== undefined) {
                    this.undoCalendarSchedule();
                  } else if (this.batchUndo !== undefined) {
                    this.undoBatchEdit();
                  } else {
                    this.undoCompletion();
                  }
                } else if (this.snackbarAction === '同步设置') {
                  this.dismissSnackbar();
                  this.settingsFormTrigger = '';
                  this.settingsForm = 'sync';
                } else {
                  this.dismissSnackbar();
                }
              }
            })
          }
          .width('92%')
          .margin({ bottom: QhControl.bottomBarHeight + QhSpacing.sm })
        }
        .width('100%')
        .height('100%')
        .hitTestBehavior(HitTestMode.Transparent)
      }
      if (this.taskSortSheetOpen) {
        QhChoiceDialog({
          page: this.taskAppearancePage(),
          title: '排序方式', closeLabel: '完成',
          titleFocusId: TASK_SORT_HEADING,
          options: TaskSortMode.labels(),
          selectedIndex: TaskSortMode.values().indexOf(this.taskSortMode),
          dark: this.dark,
          onSelect: (index: number) => {
            this.changeTaskSortMode(index);
          },
          onClose: () => {
            this.closeTaskSortSheet();
          }
        })
      }
      if (this.batchAction === TaskBatchAction.reschedule) {
        Stack({ alignContent: Alignment.Center }) {
          QhDatePickerDialog({
            dark: this.dark,
            initialDate: todayIso(),
            showQuickDates: true,
            allowClear: false,
            onDismiss: () => {
              this.batchAction = undefined;
            },
            onSelect: (date: string) => {
              this.proposeTaskBatch(TaskBatchAction.reschedule, date);
            }
          })
        }
        .width('100%')
        .height('100%')
      }
      if (this.batchAction === TaskBatchAction.move) {
        QhChoiceDialog({
          page: this.taskAppearancePage(),
          title: '移动到清单',
          options: this.batchProjects.map((project: TaskProject) => project.name),
          dark: this.dark,
          onClose: () => {
            this.batchAction = undefined;
          },
          onSelect: (index: number) => {
            const project = this.batchProjects[index];
            if (project !== undefined) {
              this.proposeTaskBatch(TaskBatchAction.move, project.id);
            }
          }
        })
      }
      if (this.batchSeriesConfirmation !== undefined) {
        Stack({ alignContent: Alignment.Center }) {
          QhDialog({
            dark: this.dark,
            page: this.taskAppearancePage(),
            title: '修改整个系列？',
            body: `所选包含 ${this.batchSeriesConfirmation?.seriesIds.size ?? 0} 个重复系列。确认后将修改整个系列。所选单次事项仍只修改本次。`,
            confirmLabel: '确认修改',
            cancelLabel: '取消',
            confirmTone: 'primary',
            onCancel: () => {
              this.batchSeriesConfirmation = undefined;
            },
            onConfirm: () => {
              this.confirmTaskBatch();
            }
          })
        }
        .width('100%')
        .height('100%')
      }
      if (this.externalDetail !== undefined) {
        QhExternalEventDialog({ event: this.externalDetail, dark: this.dark,
          onClose: () => { this.externalDetail = undefined; } }).zIndex(45)
      }
      if (this.calendarDatePickerOpen && this.activeSection === MainSection.calendar) {
        Stack({ alignContent: Alignment.Center }) {
          QhDatePickerDialog({
            dark: this.dark,
            titleFocusId: CALENDAR_DATE_HEADING,
            allowClear: false,
            initialDate: this.calendarSelectedDate,
            onDismiss: () => {
              this.closeCalendarDatePicker();
            },
            onSelect: (date: string) => {
              this.closeCalendarDatePicker();
              if (date !== this.calendarSelectedDate) {
                this.anchorCalendarDate(date);
              }
            }
          })
        }
        .width('100%')
        .height('100%')
        .zIndex(40)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(qhColors(this.dark).canvas)
  }

  @Builder
  taskDetail() {
        TaskEditorPage({
          onBindBack: (handler: () => void) => { this.editorBack = handler; },
          taskId: this.editorTaskId,
          closing: this.editorClosing,
          onClosed: () => { this.finishEditorClose(); },
          draftTask: this.editorDraftTask,
          draftTags: this.editorDraftTags,
          draftRequiresDiscard: this.editorDraftRequiresDiscard,
          canReturnToQuickCapture: this.editorQuickCapture !== undefined,
          advancedOpen: this.editorAdvancedOpen,
          dark: this.dark,
          onClose: () => {
            this.closeEditor();
          },
          onReturnToQuickCapture: () => {
            if (this.editorQuickCapture !== undefined && !this.editorClosing) {
              this.returnToQuickCapture = true;
              this.closeEditor();
            }
          },
          onSaved: (task: Task) => {
            this.closeEditor();
            this.reload();
          },
          onDeleted: () => {
            this.closeEditor();
            this.reload();
          },
          onDirtyChange: (dirty: boolean) => {
            this.editorDirty = dirty;
          },
          onAdvancedChange: (open: boolean) => {
            this.editorAdvancedOpen = open;
          }
        })
  }

  @Builder
  pageMap(name: string, param: Object) {
    NavDestination() { this.childContent(name, param) }
        .hideTitleBar(true).mode(NavDestinationMode.STANDARD).backgroundColor(qhColors(this.dark).canvas)
        .systemTransition(NavigationSystemTransitionType.SLIDE_RIGHT)
        .onBackPressed(() => {
          // ArkUI dispatches Back to this destination even with the root editor above it.
          return this.handleEditorBack() || this.childNavigation.dismissLayer(name) || this.appearanceSaving;
        })
  }

  @Builder
  childContent(name: string, param: Object) {
    if (name === 'settings') {
      this.settingsHome(false)
    } else if (name === 'tabs' || name === 'monthDisplay' || name === 'completedOptions' ||
      name === 'recentlyDeletedOptions') {
      SettingsPlaceholderPage({
        section: name,
        dark: this.dark,
        themeMode: this.themeMode,
        themePalette: this.themePalette,
        appTextSize: this.appTextSize,
        dynamicColor: this.dynamicColor,
        completedMode: this.completedMode,
        trashRetentionDays: this.trashRetentionDays,
        calendarMaxTasks: this.calendarMaxTasks,
        calendarTitleChars: this.calendarTitleChars,
        showLunar: this.calendarShowLunar,
        showHolidays: this.calendarShowHolidays,
        showObservances: this.calendarShowObservances,
        mainSections: this.mainSections,
        onClose: () => {
          this.popChildPage();
        },
        onCompletedModeChange: (mode: string) => {
          this.changeCompletedMode(mode);
        },
        onTrashRetentionChange: (days: number) => {
          this.changeTrashRetention(days);
        },
        onCalendarMaxTasksChange: (value: number) => {
          this.calendarMaxTasks = value;
          AppPreferences.shared().setCalendarMaxTasks(value).catch(() => {
            console.error('QH calendar task limit save failed');
          });
        },
        onCalendarTitleCharsChange: (value: number) => {
          this.calendarTitleChars = value;
          AppPreferences.shared().setCalendarTitleChars(value).catch(() => {
            console.error('QH calendar title length save failed');
          });
        },
        onCalendarShowLunarChange: (value: boolean) => {
          this.calendarShowLunar = value;
          AppPreferences.shared().setCalendarShowLunar(value).catch(() => {
            console.error('QH calendar lunar display save failed');
          });
        },
        onCalendarShowHolidaysChange: (value: boolean) => {
          this.calendarShowHolidays = value;
          AppPreferences.shared().setCalendarShowHolidays(value).catch(() => {
            console.error('QH calendar holiday display save failed');
          });
        },
        onCalendarShowObservancesChange: (value: boolean) => {
          this.calendarShowObservances = value;
          AppPreferences.shared().setCalendarShowObservances(value).catch(() => {
            console.error('QH calendar observance display save failed');
          });
        },
        onMainSectionsChange: (sections: string[]) => {
          this.changeMainSections(sections);
        },
        onOpenCompleted: () => {
          this.openCompletedArchive();
        }
      })
    } else if (name === 'appearance') {
      AppearancePage({
        dark: this.dark,
        systemDark: this.resolveDark(ThemeMode.system),
        largeFont: this.largeFont,
        palette: this.themePalette,
        active: this.appliedAppearance,
        onClose: () => { this.popChildPage(); },
        displayContent: () => { this.displayPreferences() },
        onApply: (rules: AppearanceRules): Promise<boolean> => this.applyAppearanceRules(rules)
      })
    } else if (name === 'externalCalendar') {
      ExternalCalendarPage({
        dark: this.dark,
        onClose: () => {
          this.popChildPage();
        }
      })
    } else if (name === 'templates') {
      ListTemplatesPage({
        dark: this.dark,
        onClose: () => { this.popChildPage(); },
        onApplied: (project: TaskProject) => {
          while (this.pathStack.size() > 0) { this.pathStack.pop(false); }
          this.childNavigation.clearRoute();
          this.selectProject(project.id, project.name);
          this.showSnackbar('已用模板创建清单', '');
        }
      })
    } else if (name === 'recentlyDeleted') {
      RecentlyDeletedPage({
        dark: this.dark,
        retentionDays: this.trashRetentionDays,
        onClose: () => { this.popChildPage(); }
      })
    } else if (name === 'weeklyReview') {
      WeeklyReviewPage({ dark: this.dark, onClose: () => { this.popChildPage(); } })
    } else if (name === 'dayPlan') {
      DayPlanPage({
        date: param as string, dark: this.dark, tasks: this.tasks, projects: this.projects,
        onClose: () => { this.popChildPage(); },
        onSaved: () => {
          this.popChildPage();
          this.showSnackbar('今天的计划已保存', '');
        }
      })
    } else if (name === 'management') {
      TaskManagementPage({
        dark: this.dark, hidden: this.hiddenFilters,
        initialSection: param as string,
        onShowFilter: (filter: SavedTaskFilter) => { this.viewManagedFilter(filter); },
        onVisibility: (key: string, visible: boolean) => { this.setFilterVisibility(key, visible); },
        onOpenTemplates: () => { this.pathStack.pushPathByName('templates', '', true); },
        onClose: () => {
          this.closeManagement();
        }
      })
    } else if (name === 'completed') {
      CompletedArchivePage({
        dark: this.dark,
        onToggleTask: (task: Task) => { this.toggleTask(task); },
        onQuickActions: (task: Task) => { this.quickActionTask = task; },
        onClose: () => {
          this.closeCompletedArchive();
        },
        onOpenTask: (task: Task) => {
          this.openEditor(task);
        }
      })
    }
  }

  @Builder
  appNavigation() {
    Navigation(this.pathStack) {
      Column() { this.mainShell() }.width('100%').height('100%')
        .accessibilityLevel(this.childNavigation.route ? 'no-hide-descendants' : 'auto')
    }
    .width('100%')
    .height('100%')
    .padding({
      top: this.cutoutTopInset,
      left: this.cutoutLeftInset,
      right: this.cutoutRightInset
    })
    .hideTitleBar(true)
    .hideToolBar(true)
    .mode(NavigationMode.Stack)
    .navDestination(this.pageMap)
  }

  // The page is a stack of hosts: the navigation shell, a 1x1 hidden WebView running the
  // shared agent runtime, then settings/editor overlays. The WebView must stay mounted so
  // agent conversations survive tab switches, which is why it is not gated by activeSection.
  build() {
    Stack() {
      // Paint a base under transparent system bars without moving safe page content.
      Column().width('100%').height('100%')
        .background(qhColors(this.dark).surface, {
          ignoresLayoutSafeAreaEdges: [LayoutSafeAreaEdge.TOP, LayoutSafeAreaEdge.BOTTOM]
        })
        .hitTestBehavior(HitTestMode.None).accessibilityLevel('no')
      Column() { this.appNavigation() }.width('100%').height('100%')
        .accessibilityLevel(this.settingsForm.length > 0 || this.quickActionTask !== undefined ||
          this.editorOpen ? 'no-hide-descendants' : 'auto')
      Web({ src: $rawfile('agent/index.html'), controller: this.host.controller })
        .width(1)
        .height(1)
        .opacity(0)
        .javaScriptAccess(true)
        .domStorageAccess(true)
        .databaseAccess(true)
        .javaScriptProxy({
          object: this.host,
          name: 'QhHost',
          methodList: ['postMessage', 'callTool', 'approveOperation', 'getConfig', 'getOnline', 'startHttp', 'cancelHttp'],
          controller: this.host.controller
        })
        .onPageEnd(() => {
          const context = this.getUIContext().getHostContext();
          if (context !== undefined) {
            this.host.onPageEnd(context as common.UIAbilityContext);
          }
        })
        .onRenderExited(() => {
          this.host.onRenderExited();
        })
      if (this.settingsForm.length > 0) {
        SyncSettingsPage({ entry: this.settingsForm, dark: this.dark, onClose: () => { this.closeSettingsForm(); } })
      }
      this.quickActions()
      if (this.editorOpen) {
        Stack() {
          this.taskDetail()
        }
        .width('100%')
        .height('100%')
        .zIndex(60)
      }
    }.width('100%').height('100%')
  }
}

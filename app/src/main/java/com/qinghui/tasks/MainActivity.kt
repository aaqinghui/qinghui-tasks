package com.qinghui.tasks

import com.qinghui.tasks.design.qhFabShape
import android.Manifest
import android.content.BroadcastReceiver
import android.content.Intent
import android.content.Context
import android.content.IntentFilter
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import android.widget.Toast
import androidx.activity.ComponentActivity
import androidx.activity.enableEdgeToEdge
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.compose.setContent
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.consumeWindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.viewinterop.AndroidView
import android.widget.FrameLayout
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import com.qinghui.tasks.design.QhIcons as Icons
import com.qinghui.tasks.design.QhAlertDialog as AlertDialog
import com.qinghui.tasks.design.QhButton as Button
import com.qinghui.tasks.appearance.QhAppearanceScene
import com.qinghui.tasks.appearance.QhRole
import com.qinghui.tasks.appearance.qhStyle
import com.qinghui.tasks.design.QhDrawer
import com.qinghui.tasks.design.QhCalendarPageHeader
import com.qinghui.tasks.design.QhEditCategoryDialog
import com.qinghui.tasks.design.QhEditProjectDialog
import com.qinghui.tasks.design.QhNewCategoryDialog
import com.qinghui.tasks.agent.AgentRuntimeHost
import com.qinghui.tasks.design.QhNewProjectDialog
import androidx.compose.material3.ExperimentalMaterial3Api
import com.qinghui.tasks.design.QhFloatingActionButton as FloatingActionButton
import com.qinghui.tasks.design.QhIcon as Icon
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.SnackbarResult
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import com.qinghui.tasks.design.QhTextButton as TextButton
import com.qinghui.tasks.design.QhSnackbarHost
import com.qinghui.tasks.design.QhPullToRefresh
import com.qinghui.tasks.design.showQhSnackbar
import com.qinghui.tasks.interaction.QhControlPolicy
import com.qinghui.tasks.interaction.QhInteractionRules
import androidx.compose.material3.DrawerValue
import androidx.compose.material3.ModalDrawerSheet
import androidx.compose.material3.rememberDrawerState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.saveable.rememberSaveableStateHolder
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.platform.LocalSoftwareKeyboardController
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.content.ContextCompat
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.SavedTaskFilter
import com.qinghui.tasks.data.TaskCategory
import com.qinghui.tasks.data.TaskKanbanStatus
import com.qinghui.tasks.data.TaskFilterCriteria
import com.qinghui.tasks.data.TaskFilterDateScope
import com.qinghui.tasks.data.matches
import com.qinghui.tasks.data.ProjectTag
import com.qinghui.tasks.data.TaskTagIds
import com.qinghui.tasks.data.TaskProject
import com.qinghui.tasks.data.TaskRepository
import com.qinghui.tasks.data.TaskWorkspace
import com.qinghui.tasks.data.ExternalEventOccurrence
import com.qinghui.tasks.data.asCalendarTask
import com.qinghui.tasks.data.isExternalCalendarTask
import com.qinghui.tasks.data.repeatOccurrence
import com.qinghui.tasks.data.supportsRepeatExpansion
import com.qinghui.tasks.commands.TaskCommandCoordinator
import com.qinghui.tasks.design.QhBottomBar
import com.qinghui.tasks.design.QhBottomBarItem
import com.qinghui.tasks.design.QhDatePickerDialog
import com.qinghui.tasks.notifications.NotificationScheduler
import com.qinghui.tasks.sync.S3SettingsStore
import com.qinghui.tasks.sync.HttpSettingsStore
import com.qinghui.tasks.sync.SyncWorkScheduler
import com.qinghui.tasks.sync.SyncController
import com.qinghui.tasks.sync.SyncEvent
import com.qinghui.tasks.sync.TaskCategoryStore
import com.qinghui.tasks.sync.TaskKanbanStatusStore
import com.qinghui.tasks.sync.TaskProjectStore
import com.qinghui.tasks.sync.ProjectFolderStore
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.coroutines.delay
import org.json.JSONArray
import java.time.LocalDate
import java.util.Locale

class MainActivity : ComponentActivity() {
    var pendingTaskId by mutableStateOf<String?>(null)
        private set
    var pendingOccurrenceDate by mutableStateOf("")
        private set
    var pendingTaskSource by mutableStateOf("")
        private set
    var pendingTaskDate by mutableStateOf("")
        private set
    var pendingCalendar by mutableStateOf(false)
        private set
    var pendingCalendarDate by mutableStateOf("")
        private set
    var pendingToday by mutableStateOf(false)
        private set
    var pendingQuickAdd by mutableStateOf(false)
        private set
    var pendingQuickAddTitle by mutableStateOf("")
        private set
    var pendingQuickAddDate by mutableStateOf("")
        private set
    var pendingQuickAddToday by mutableStateOf(false)
        private set
    var pendingQuickAddSource by mutableStateOf("")
        private set
    var resumeVersion by mutableStateOf(0)
        private set

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        updatePendingTask(intent)
        val appPreferences = AppPreferences(applicationContext)
        setContent {
            androidx.compose.runtime.LaunchedEffect(Unit) {
                appPreferences.normalizeCalendarDisplayFlags()
            }
            val loadedSettings = appPreferences.settings.collectAsStateWithLifecycle(initialValue = null)
            val appSettings = loadedSettings.value ?: return@setContent
            QinghuiTheme(
                themeMode = appSettings.themeMode,
                palette = appSettings.themePalette,
                textSize = appSettings.textSize,
                dynamicColor = appSettings.dynamicColor,
                appearance = appSettings.appearance,
            ) {
                Box(Modifier.fillMaxSize()) {
                    QinghuiApp(
                        appPreferences = appPreferences,
                        appSettings = appSettings,
                    )
                    AndroidView(
                        factory = { viewContext ->
                            FrameLayout(viewContext).also {
                                AgentRuntimeHost.shared(viewContext).attach(it)
                            }
                        },
                        modifier = Modifier.size(1.dp).alpha(0f),
                    )
                }
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        updatePendingTask(intent)
    }

    override fun onResume() {
        super.onResume()
        resumeVersion++
    }

    fun clearPendingTaskOpen() {
        pendingTaskId = null
        pendingOccurrenceDate = ""
        pendingTaskSource = ""
        pendingTaskDate = ""
        clearIntentExtras(
            EXTRA_OPEN_TASK_ID,
            EXTRA_OPEN_INSTANCE_DATE,
            EXTRA_OPEN_TASK_SOURCE,
            EXTRA_OPEN_TASK_DATE,
        )
    }

    fun clearPendingCalendarOpen() {
        pendingCalendar = false
        pendingCalendarDate = ""
        clearIntentExtras(EXTRA_OPEN_CALENDAR, EXTRA_OPEN_CALENDAR_DATE)
    }

    fun clearPendingTodayOpen() {
        pendingToday = false
        clearIntentExtras(EXTRA_OPEN_TODAY)
    }

    fun clearPendingQuickAdd() {
        pendingQuickAdd = false
        pendingQuickAddTitle = ""
        pendingQuickAddDate = ""
        pendingQuickAddToday = false
        pendingQuickAddSource = ""
        clearIntentExtras(
            EXTRA_OPEN_QUICK_ADD,
            EXTRA_OPEN_QUICK_ADD_DATE,
            EXTRA_OPEN_QUICK_ADD_TODAY,
            EXTRA_OPEN_QUICK_ADD_SOURCE,
        )
    }

    private fun clearIntentExtras(vararg keys: String) {
        keys.forEach { intent?.removeExtra(it) }
    }

    private fun updatePendingTask(intent: Intent?) {
        pendingTaskId = intent?.getStringExtra(EXTRA_OPEN_TASK_ID)
        pendingOccurrenceDate = intent?.getStringExtra(EXTRA_OPEN_INSTANCE_DATE).orEmpty()
        pendingTaskSource = intent?.getStringExtra(EXTRA_OPEN_TASK_SOURCE).orEmpty()
        pendingTaskDate = intent?.getStringExtra(EXTRA_OPEN_TASK_DATE).orEmpty()
        pendingCalendar = intent?.getBooleanExtra(EXTRA_OPEN_CALENDAR, false) == true
        pendingCalendarDate = intent?.getStringExtra(EXTRA_OPEN_CALENDAR_DATE).orEmpty()
        pendingToday = intent?.getBooleanExtra(EXTRA_OPEN_TODAY, false) == true
        val sharedText = when (intent?.action) {
            Intent.ACTION_SEND -> intent.getCharSequenceExtra(Intent.EXTRA_TEXT)
            Intent.ACTION_PROCESS_TEXT -> intent.getCharSequenceExtra(Intent.EXTRA_PROCESS_TEXT)
            else -> null
        }?.toString()?.trim()?.take(300).orEmpty()
        pendingQuickAddTitle = sharedText
        pendingQuickAdd = intent?.getBooleanExtra(EXTRA_OPEN_QUICK_ADD, false) == true || sharedText.isNotBlank()
        pendingQuickAddDate = intent?.getStringExtra(EXTRA_OPEN_QUICK_ADD_DATE).orEmpty()
        pendingQuickAddToday = intent?.getBooleanExtra(EXTRA_OPEN_QUICK_ADD_TODAY, false) == true
        pendingQuickAddSource = intent?.getStringExtra(EXTRA_OPEN_QUICK_ADD_SOURCE).orEmpty()
    }

    companion object {
        const val ACTION_TASKS_CHANGED = "com.qinghui.tasks.action.TASKS_CHANGED"
        const val ACTION_REMOTE_SYNC_COMPLETED = "com.qinghui.tasks.action.REMOTE_SYNC_COMPLETED"
        const val EXTRA_OPEN_TASK_ID = "open_task_id"
        const val EXTRA_OPEN_INSTANCE_DATE = "open_instance_date"
        const val EXTRA_OPEN_TASK_SOURCE = "open_task_source"
        const val EXTRA_OPEN_TASK_DATE = "open_task_date"
        const val EXTRA_OPEN_QUICK_ADD = "open_quick_add"
        const val EXTRA_OPEN_QUICK_ADD_DATE = "open_quick_add_date"
        const val EXTRA_OPEN_QUICK_ADD_TODAY = "open_quick_add_today"
        const val EXTRA_OPEN_QUICK_ADD_SOURCE = "open_quick_add_source"
        const val EXTRA_OPEN_CALENDAR = "open_calendar"
        const val EXTRA_OPEN_CALENDAR_DATE = "open_calendar_date"
        const val EXTRA_OPEN_TODAY = "open_today"
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun QinghuiApp(
    appPreferences: AppPreferences,
    appSettings: AppSettings,
) {
    val context = LocalContext.current
    val haptic = LocalHapticFeedback.current
    val activity = context as? MainActivity
    val uiStateStore = remember { TaskUiStateStore(context) }
    val workspaceGeneration by TaskWorkspace.generation.collectAsStateWithLifecycle()
    val initialUiState = remember(workspaceGeneration) { uiStateStore.load() }
    var drawerHomeSelected by rememberSaveable(workspaceGeneration) { mutableStateOf(initialUiState.drawerHomeSelected) }
    val repository = remember { TaskRepository(context) }
    val taskCommands = remember(repository) { TaskCommandCoordinator(context, repository) }
    val s3Settings = remember { S3SettingsStore(context) }
    val httpSettings = remember { HttpSettingsStore(context) }
    val categoryStore = remember { TaskCategoryStore(context) }
    val projectStore = remember { TaskProjectStore(context) }
    val projectFolderStore = remember { ProjectFolderStore(context) }
    val taskFilterStore = remember { TaskFilterStore(context) }
    val kanbanStatusStore = remember { TaskKanbanStatusStore(context) }
    val syncController = remember(
        repository,
        s3Settings,
        httpSettings,
        categoryStore,
        projectStore,
        projectFolderStore,
        taskFilterStore,
        kanbanStatusStore,
    ) {
        SyncController(
            context = context,
            repository = repository,
            s3Settings = s3Settings,
            httpSettings = httpSettings,
            categoryStore = categoryStore,
            projectStore = projectStore,
            projectFolderStore = projectFolderStore,
            taskFilterStore = taskFilterStore,
            kanbanStatusStore = kanbanStatusStore,
        )
    }
    val syncUi by syncController.state.collectAsStateWithLifecycle()
    val externalCalendarController = remember { ExternalCalendarController(context) }
    val externalCalendarState by externalCalendarController.state.collectAsStateWithLifecycle()
    val settingsShellState = rememberSettingsShellHostState()
    fun requestSync(manual: Boolean, pull: Boolean = false) = syncController.requestSync(manual, pull)
    val focusManager = LocalFocusManager.current
    val keyboardController = LocalSoftwareKeyboardController.current
    val snackbarHostState = remember { SnackbarHostState() }
    val scope = rememberCoroutineScope()
    val completionFeedback = remember(context) { TaskCompletionFeedbackState(qhCompletionHoldMillis(context)) }
    var tasks by remember { mutableStateOf<List<Task>>(emptyList()) }
    var categories by remember { mutableStateOf(categoryStore.active()) }
    var projects by remember(workspaceGeneration) { mutableStateOf(TaskProject.defaultProjects) }
    var projectsLoaded by remember(workspaceGeneration) { mutableStateOf(false) }
    var organizerRefresh by remember { mutableStateOf(0) }
    var projectFolders by remember { mutableStateOf(projectFolderStore.all()) }
    var savedFilters by remember(workspaceGeneration) { mutableStateOf(taskFilterStore.all()) }
    var hiddenFilterKeys by remember(workspaceGeneration) { mutableStateOf(taskFilterStore.hiddenKeys()) }
    var kanbanStatuses by remember { mutableStateOf(TaskKanbanStatus.defaultStatuses) }
    var conflictTasks by remember { mutableStateOf<List<Task>>(emptyList()) }
    var taskTab by rememberSaveable(workspaceGeneration) {
        mutableStateOf(restoredTaskTab(initialUiState.tab))
    }
    var mainSection by rememberSaveable(workspaceGeneration) {
        mutableStateOf(restoredMainSection(initialUiState.section))
    }
    val visibleMainSections = remember(appSettings.mainTabs) {
        visibleMainSections(appSettings.mainTabs)
    }
    val rootMainSection = rootMainSection(visibleMainSections)
    LaunchedEffect(visibleMainSections, workspaceGeneration) {
        mainSection = normalizedMainSection(mainSection, visibleMainSections, drawerHomeSelected)
    }
    var selectedDate by rememberSaveable { mutableStateOf(initialUiState.selectedDate) }
    var showCalendarDatePicker by remember { mutableStateOf(false) }
    var calendarViewMode by rememberSaveable {
        mutableStateOf(CalendarViewMode.entries.firstOrNull { it.name == initialUiState.calendarViewMode } ?: CalendarViewMode.Month)
    }
    var calendarMonthStyle by rememberSaveable {
        mutableStateOf(
            CalendarMonthStyle.entries.firstOrNull { it.name == initialUiState.calendarMonthStyle }
                ?: CalendarMonthStyle.Schedule,
        )
    }
    var calendarDayExpanded by rememberSaveable { mutableStateOf(false) }
    var calendarWeekGrid by rememberSaveable { mutableStateOf(initialUiState.calendarWeekGrid) }
    var taskSortMode by rememberSaveable {
        mutableStateOf(TaskSortMode.entries.firstOrNull { it.name == initialUiState.taskSortMode && it != TaskSortMode.Manual } ?: TaskSortMode.Date)
    }
    var manualSortProjects by remember(workspaceGeneration) { mutableStateOf(uiStateStore.manualSortProjects()) }
    var calendarModeMenuExpanded by remember { mutableStateOf(false) }
    var showSortOptions by remember { mutableStateOf(false) }
    val drawerState = rememberDrawerState(initialValue = DrawerValue.Closed)
    val drawerNav = rememberDrawerNavigation(drawerState)
    var showQuickAdd by remember { mutableStateOf(false) }
    var quickAddSaving by remember { mutableStateOf(false) }
    var quickAddTitle by rememberSaveable { mutableStateOf("") }
    val editor = remember(workspaceGeneration) { TaskEditorState() }
    val newTaskDefaultDate = when {
        mainSection == MainSection.Calendar -> selectedDate
        mainSection == MainSection.Tasks && taskTab == TaskTab.Today -> Task.today()
        else -> ""
    }
    var repeatEditChoice by remember { mutableStateOf<Task?>(null) }
    var quickActionTask by remember { mutableStateOf<Task?>(null) }
    var taskDeleteCandidate by remember { mutableStateOf<Task?>(null) }
    var deleteWholeSeries by remember { mutableStateOf(false) }
    var showManagement by rememberSaveable(workspaceGeneration) { mutableStateOf(false) }
    var managementStart by rememberSaveable(workspaceGeneration) { mutableStateOf(ManagementSection.Lists) }
    var managedResult by rememberSaveable(workspaceGeneration) { mutableStateOf(false) }
    var showCompletedTasks by rememberSaveable(workspaceGeneration) { mutableStateOf(false) }
    var agentPageOpen by remember { mutableStateOf(false) }
    var showNewProject by remember { mutableStateOf(false) }
    var showNewCategory by remember { mutableStateOf(false) }
    var editingProject by remember { mutableStateOf<TaskProject?>(null) }
    var editingCategory by remember { mutableStateOf<TaskCategory?>(null) }
    var searchOpen by remember(workspaceGeneration) { mutableStateOf(false) }
    var searchText by remember(workspaceGeneration) { mutableStateOf("") }
    val globalSearch = rememberGlobalTaskSearch(workspaceGeneration)
    val searchingAllLists = searchOpen && globalSearch.allLists
    val query = searchText.trim().takeIf { searchOpen && !searchingAllLists }.orEmpty()
    val pagePositions = key(workspaceGeneration) { rememberSaveableStateHolder() }
    var selectedCategory by rememberSaveable(workspaceGeneration) { mutableStateOf(initialUiState.selectedCategory) }
    var selectedTagId by rememberSaveable(workspaceGeneration) { mutableStateOf(initialUiState.selectedTagId) }
    var selectedProjectId by rememberSaveable(workspaceGeneration) { mutableStateOf(initialUiState.selectedProjectId) }
    var selectedFolderId by rememberSaveable(workspaceGeneration) { mutableStateOf(initialUiState.selectedFolderId) }
    var selectedPriority by rememberSaveable(workspaceGeneration) { mutableStateOf(initialUiState.selectedPriority) }
    var selectedDateScope by rememberSaveable(workspaceGeneration) { mutableStateOf(initialUiState.selectedDateScope) }
    var includeCompletedFilter by rememberSaveable(workspaceGeneration) { mutableStateOf(initialUiState.includeCompleted) }
    var activeFilterId by rememberSaveable(workspaceGeneration) { mutableStateOf(initialUiState.activeFilterId) }
    var showTaskFilter by remember { mutableStateOf(false) }
    var showCalendarFilter by remember { mutableStateOf(false) }
    var showNewFilter by remember { mutableStateOf(false) }
    var editingFilter by remember { mutableStateOf<SavedTaskFilter?>(null) }
    var calendarCategoryFilter by rememberSaveable { mutableStateOf(initialUiState.calendarCategoryFilter) }
    var calendarProjectId by rememberSaveable { mutableStateOf(initialUiState.calendarProjectId) }
    var calendarTagId by rememberSaveable { mutableStateOf(initialUiState.calendarTagId) }
    var pendingTaskActionIds by remember { mutableStateOf<Set<String>>(emptySet()) }
    var bulkTaskActionInFlight by remember { mutableStateOf(false) }
    suspend fun refresh() {
        val generation = TaskWorkspace.generation.value
        val data = repository.loadScreenData(projectStore, kanbanStatusStore)
        if (TaskWorkspace.generation.value != generation) return
        tasks = data.tasks
        conflictTasks = data.conflicts
        categories = categoryStore.active()
        projects = data.projects
        projectsLoaded = true
        kanbanStatuses = data.kanbanStatuses
        projectFolders = projectFolderStore.all()
        savedFilters = taskFilterStore.all()
        hiddenFilterKeys = taskFilterStore.hiddenKeys()
        externalCalendarController.refresh()
    }
    val templates = remember(workspaceGeneration) { TemplateNavigation() }
    var boards by rememberSaveable(workspaceGeneration) { mutableStateOf(arrayListOf<String>()) }
    val planning = rememberPlanningUiState(workspaceGeneration, activity?.resumeVersion ?: 0) {
        refresh()
        requestSync(manual = false)
    }

    fun closeWidgetLaunchSurfaces() {
        settingsShellState.dispatch(SettingsNavigationAction.CloseSettings)
        showManagement = false
        showCompletedTasks = false
        drawerNav.close()
        showQuickAdd = false
        editor.close()
        planning.showTodayPlan = false
        planning.showWeeklyReview = false
        planning.showRecentlyDeleted = false
        templates.browsing = false
        templates.sourceProject = null
        quickActionTask = null
        repeatEditChoice = null
        taskDeleteCandidate = null
        showTaskFilter = false
        showCalendarFilter = false
        showNewFilter = false
        editingFilter = null
        showNewProject = false
        showNewCategory = false
        editingProject = null
        editingCategory = null
        showSortOptions = false
        calendarModeMenuExpanded = false
        searchOpen = false
        searchText = ""
    }

    Box(Modifier.fillMaxSize()) {
    LaunchedEffect(
        activity?.pendingQuickAdd,
        activity?.pendingQuickAddTitle,
        activity?.pendingQuickAddDate,
        activity?.pendingQuickAddToday,
        activity?.pendingQuickAddSource,
    ) {
        if (activity?.pendingQuickAdd == true) {
            closeWidgetLaunchSurfaces()
            when (activity.pendingQuickAddSource) {
                "today" -> {
                    mainSection = MainSection.Tasks
                    taskTab = TaskTab.Today
                    selectedDate = Task.today()
                }
                "week" -> {
                    mainSection = MainSection.Calendar
                    selectedDate = runCatching {
                        LocalDate.parse(activity.pendingQuickAddDate)
                    }.getOrNull()?.toString() ?: Task.today()
                    calendarViewMode = CalendarViewMode.Week
                }
            }
            val sharedTitle = activity.pendingQuickAddTitle
            if (sharedTitle.isBlank()) {
                val requestedDate = if (activity.pendingQuickAddToday) {
                    Task.today()
                } else {
                    activity.pendingQuickAddDate.ifBlank { newTaskDefaultDate }
                }
                editor.openAt(requestedDate, "")
            } else {
                quickAddTitle = sharedTitle
                showQuickAdd = true
            }
            activity.clearPendingQuickAdd()
        }
    }

    LaunchedEffect(activity?.pendingCalendar, activity?.pendingCalendarDate) {
        val activity = activity ?: return@LaunchedEffect
        if (!activity.pendingCalendar && activity.pendingCalendarDate.isBlank()) return@LaunchedEffect
        val requestedDate = activity.pendingCalendarDate.ifBlank { Task.today() }
        val parsed = runCatching { LocalDate.parse(requestedDate) }.getOrNull()
        if (parsed == null) {
            activity.clearPendingCalendarOpen()
            return@LaunchedEffect
        }
        closeWidgetLaunchSurfaces()
        mainSection = MainSection.Calendar
        selectedDate = parsed.toString()
        calendarViewMode = if (activity.pendingCalendarDate.isBlank()) {
            CalendarViewMode.Week
        } else {
            CalendarViewMode.Day
        }
        activity.clearPendingCalendarOpen()
    }

    LaunchedEffect(activity?.pendingToday) {
        val activity = activity ?: return@LaunchedEffect
        if (!activity.pendingToday) return@LaunchedEffect
        closeWidgetLaunchSurfaces()
        mainSection = MainSection.Tasks
        taskTab = TaskTab.Today
        selectedDate = Task.today()
        activity.clearPendingTodayOpen()
    }

    LaunchedEffect(
        taskTab,
        mainSection,
        selectedDate,
        calendarViewMode,
        calendarMonthStyle,
        calendarWeekGrid,
        taskSortMode,
        selectedCategory,
        selectedTagId,
        selectedProjectId,
        selectedFolderId,
        activeFilterId,
        calendarCategoryFilter,
        calendarProjectId,
        calendarTagId, selectedPriority, selectedDateScope, includeCompletedFilter,
        drawerHomeSelected, managedResult, globalSearch.origin, workspaceGeneration,
    ) {
        if (managedResult || globalSearch.origin != null) return@LaunchedEffect
        uiStateStore.save(
            TaskUiState(
                tab = taskTab.name,
                section = mainSection.name,
                selectedDate = selectedDate,
                calendarViewMode = calendarViewMode.name,
                calendarMonthStyle = calendarMonthStyle.name,
                calendarWeekGrid = calendarWeekGrid,
                taskSortMode = taskSortMode.name,
                selectedCategory = selectedCategory,
                selectedTagId = selectedTagId,
                selectedProjectId = selectedProjectId,
                selectedFolderId = selectedFolderId,
                calendarCategoryFilter = calendarCategoryFilter,
                calendarProjectId = calendarProjectId,
                calendarTagId = calendarTagId,
                activeFilterId = activeFilterId, selectedPriority = selectedPriority,
                selectedDateScope = selectedDateScope, includeCompleted = includeCompletedFilter,
                drawerHomeSelected = drawerHomeSelected,
            ),
        )
    }

    LaunchedEffect(taskTab, categories, projects, projectsLoaded, projectFolders, selectedCategory, selectedTagId, selectedProjectId, selectedFolderId) {
        if (!projectsLoaded) return@LaunchedEffect
        if (selectedCategory != "全部" && categories.none { it.id == selectedCategory }) selectedCategory = "全部"
        if (selectedProjectId != "全部" && projects.none { it.id == selectedProjectId && !it.archived }) selectedProjectId = "全部"
        if (selectedFolderId !in setOf("全部", "未分组") && projectFolders.none { it.id == selectedFolderId }) {
            selectedFolderId = "全部"
        }
        val availableTagProjects = when {
            taskTab == TaskTab.Inbox -> projects.filter { it.id == "inbox" }
            taskTab == TaskTab.Lists && selectedProjectId == "全部" -> projects
            taskTab == TaskTab.Lists -> projects.filter { it.id == selectedProjectId }
            else -> null
        }
        if (selectedTagId != "全部" && availableTagProjects != null &&
            availableTagProjects.none { project -> project.tags.any { it.id == selectedTagId } }
        ) {
            selectedTagId = "全部"
        }
    }

    val calendarCategoryIds = remember(calendarCategoryFilter) {
        calendarCategoryFilter.split(',').map(String::trim).filter(String::isNotBlank).toSet()
    }
    var matrixPriority by rememberSaveable { mutableStateOf("全部") }
    val calendarFilterActive = calendarCategoryIds.isNotEmpty() ||
        calendarProjectId != "全部" ||
        calendarTagId != "全部"
    LaunchedEffect(categories, projects, projectsLoaded, calendarCategoryFilter, calendarProjectId, calendarTagId) {
        if (!projectsLoaded) return@LaunchedEffect
        val validCategoryIds = categories.mapTo(hashSetOf()) { it.id }
        val normalizedCategories = calendarCategoryIds.filter { it in validCategoryIds }
        if (normalizedCategories.size != calendarCategoryIds.size) {
            calendarCategoryFilter = normalizedCategories.joinToString(",")
        }
        if (calendarProjectId != "全部" && projects.none { it.id == calendarProjectId }) {
            calendarProjectId = "全部"
        }
        val tagProjects = if (calendarProjectId == "全部") projects else projects.filter { it.id == calendarProjectId }
        if (calendarTagId != "全部" && tagProjects.none { project -> project.tags.any { it.id == calendarTagId } }) {
            calendarTagId = "全部"
        }
    }

    LaunchedEffect(planning, organizerRefresh) { planning.refresh() }

    LaunchedEffect(activity?.resumeVersion) {
        if ((activity?.resumeVersion ?: 0) > 1) {
            syncController.clearInvalidatedSessionIfNeeded()
            refresh()
            syncController.requestSync(manual = false)
        }
    }

    LaunchedEffect(workspaceGeneration) {
        syncController.clearInvalidatedSessionIfNeeded()
        refresh()
        SyncWorkScheduler.refresh(context)
        syncController.requestSync(manual = false)
    }
    DisposableEffect(syncController) {
        onDispose { syncController.close() }
    }
    DisposableEffect(externalCalendarController) {
        onDispose { externalCalendarController.close() }
    }
    LaunchedEffect(externalCalendarController) {
        externalCalendarController.events.collect { event ->
            when (event) {
                is ExternalCalendarUiEvent.Message -> Toast.makeText(
                    context,
                    event.text,
                    if (event.long) Toast.LENGTH_LONG else Toast.LENGTH_SHORT,
                ).show()
            }
        }
    }
    DisposableEffect(context, workspaceGeneration) {
        val receiver = object : BroadcastReceiver() {
            override fun onReceive(receiverContext: android.content.Context?, intent: Intent?) {
                scope.launch {
                    syncController.clearInvalidatedSessionIfNeeded()
                    refresh()
                    if (intent?.action == MainActivity.ACTION_REMOTE_SYNC_COMPLETED) {
                        organizerRefresh++
                        syncController.reloadStoredState()
                    }
                }
            }
        }
        val syncActions = IntentFilter(MainActivity.ACTION_TASKS_CHANGED).apply {
            addAction(MainActivity.ACTION_REMOTE_SYNC_COMPLETED)
        }
        ContextCompat.registerReceiver(
            context,
            receiver,
            syncActions,
            ContextCompat.RECEIVER_NOT_EXPORTED,
        )
        onDispose { runCatching { context.unregisterReceiver(receiver) } }
    }

    val alarmSettings = rememberLauncherForActivityResult(ActivityResultContracts.StartActivityForResult()) {
        scope.launch {
            repository.all().forEach { NotificationScheduler.schedule(context, it) }
        }
    }

    fun requestExactAlarmAccess() {
        val alarmManager = context.getSystemService(android.content.Context.ALARM_SERVICE) as android.app.AlarmManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S && !alarmManager.canScheduleExactAlarms()) {
            val intent = Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM).apply {
                data = Uri.parse("package:${context.packageName}")
            }
            runCatching { alarmSettings.launch(intent) }
        }
    }

    val notificationPermission = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { granted ->
        if (granted) {
            scope.launch {
                repository.all().forEach { NotificationScheduler.schedule(context, it) }
                requestExactAlarmAccess()
            }
        }
    }

    fun requestReminderAccess(task: Task) {
        if (!task.hasReminderTimeConfiguration) return
        if (Build.VERSION.SDK_INT >= 33 && ContextCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS) != android.content.pm.PackageManager.PERMISSION_GRANTED) {
            notificationPermission.launch(Manifest.permission.POST_NOTIFICATIONS)
            return
        }
        requestExactAlarmAccess()
    }

    fun requestReminderAccess(tasks: List<Task>) {
        tasks.forEach(::requestReminderAccess)
    }

    LaunchedEffect(syncController, workspaceGeneration) {
        syncController.events.collect { event ->
            when (event) {
                SyncEvent.DataChanged -> {
                    refresh()
                    organizerRefresh++
                }
                is SyncEvent.Message -> {
                    Toast.makeText(
                        context,
                        event.text,
                        if (event.long) Toast.LENGTH_LONG else Toast.LENGTH_SHORT,
                    ).show()
                }
                SyncEvent.TaskPullNeedsAccount -> scope.launch {
                    val result = snackbarHostState.showQhSnackbar(
                        message = "登录清辉服务器后可同步任务。",
                        actionLabel = "同步设置",
                        durationMillis = QhInteractionRules.shortFeedbackMillis,
                    )
                    if (result == SnackbarResult.ActionPerformed) {
                        settingsShellState.dispatch(SettingsNavigationAction.OpenSettings)
                        settingsShellState.dispatch(SettingsNavigationAction.OpenSyncAndBackup)
                        settingsShellState.dispatch(SettingsNavigationAction.OpenHttpServer)
                    }
                }
                is SyncEvent.TaskPullFailed -> scope.launch {
                    snackbarHostState.showQhSnackbar(
                        message = event.text,
                        durationMillis = QhInteractionRules.shortFeedbackMillis,
                    )
                }
                is SyncEvent.BackupDecoded -> Unit
                is SyncEvent.ReminderAccessRequested -> requestReminderAccess(event.task)
                SyncEvent.HttpAuthenticationCompleted ->
                    settingsShellState.dispatch(
                        SettingsNavigationAction.HttpAuthenticationCompleted,
                    )
                SyncEvent.ConflictQueueCleared ->
                    settingsShellState.dispatch(
                        SettingsNavigationAction.ConflictQueueCleared,
                    )
            }
        }
    }

    fun requestTaskEdit(task: Task) {
        if (isExternalCalendarTask(task)) {
            externalCalendarController.selectEventForTask(task.id)
            return
        }
        if (task.repeatSeriesId != null && task.repeatInstanceDate != null) repeatEditChoice = task
        else editor.open(task)
    }

    fun requestTaskQuickActions(task: Task) {
        if (isExternalCalendarTask(task)) {
            requestTaskEdit(task)
        } else {
            quickActionTask = task
        }
    }

    fun toggleTaskPinned(task: Task) {
        val target = task.repeatSeriesId?.let { seriesId -> tasks.firstOrNull { it.id == seriesId } } ?: task
        if (target.id in pendingTaskActionIds) return
        pendingTaskActionIds = pendingTaskActionIds + target.id
        scope.launch {
            try {
                val updated = taskCommands.togglePinned(target)
                refresh()
                requestSync(manual = false)
                Toast.makeText(
                    context,
                    if (updated.pinned) "已置顶「${updated.title}」" else "已取消置顶",
                    Toast.LENGTH_SHORT,
                ).show()
            } catch (error: Exception) {
                Toast.makeText(context, "置顶失败：${error.message ?: "请稍后重试"}", Toast.LENGTH_LONG).show()
            } finally {
                pendingTaskActionIds = pendingTaskActionIds - target.id
            }
        }
    }

    fun toggleProjectArchive(project: TaskProject) {
        val updated = project.copy(archived = !project.archived, modifiedAt = System.currentTimeMillis())
        planning.save(onSaved = {
            if (updated.archived && selectedProjectId == project.id) selectedProjectId = "全部"
            Toast.makeText(context, if (updated.archived) "清单已归档，任务仍保留" else "清单已恢复", Toast.LENGTH_SHORT).show()
        }) { saveProject(workspaceGeneration, updated) }
    }

    fun deleteCategory(category: TaskCategory) {
        if (tasks.any { !it.deleted && it.categoryId == category.id }) {
            Toast.makeText(context, "请先将使用该分类的任务改到其他分类", Toast.LENGTH_LONG).show()
            return
        }
        val now = System.currentTimeMillis()
        val allCategories = categoryStore.all().map {
            if (it.id == category.id) it.copy(updatedAt = now, deletedAt = now) else it
        }
        categoryStore.save(allCategories, markDirty = true)
        categories = categoryStore.active()
        if (selectedCategory == category.id) selectedCategory = "全部"
        requestSync(manual = false)
        Toast.makeText(context, "分类已移除", Toast.LENGTH_SHORT).show()
    }

    fun saveProjectTags(projectId: String, tags: List<ProjectTag>) {
        val existing = projects.firstOrNull { it.id == projectId }?.tags.orEmpty().associateBy { it.id }
        val changed = tags.filter { existing[it.id] != it }
        if (changed.isNotEmpty()) planning.save { saveTags(workspaceGeneration, projectId, changed) }
    }

    fun deleteTag(projectId: String, tagId: String) {
        val tag = projects.firstOrNull { it.id == projectId }?.tags?.firstOrNull { it.id == tagId } ?: return
        planning.save {
            hideTag(workspaceGeneration, projectId, tag)
            val changed = tasks.filter { tagId in it.tagIds }.map {
                it.copy(tagIdsJson = TaskTagIds.encode(it.tagIds - tagId), updatedAt = System.currentTimeMillis(), dirty = true)
            }
            if (changed.isNotEmpty()) repository.upsertAll(changed)
        }
    }

    LaunchedEffect(
        activity?.pendingTaskId,
        activity?.pendingOccurrenceDate,
        activity?.pendingTaskSource,
        activity?.pendingTaskDate,
    ) {
        val taskId = activity?.pendingTaskId ?: return@LaunchedEffect
        closeWidgetLaunchSurfaces()
        when (activity.pendingTaskSource) {
            "today" -> {
                mainSection = MainSection.Tasks
                taskTab = TaskTab.Today
                selectedDate = Task.today()
            }
            "week" -> {
                val sourceDate = runCatching { LocalDate.parse(activity.pendingTaskDate) }.getOrNull()
                if (sourceDate != null) {
                    mainSection = MainSection.Calendar
                    selectedDate = sourceDate.toString()
                    calendarViewMode = CalendarViewMode.Week
                }
            }
        }
        val allTasks = repository.all()
        val embeddedDate = taskId.substringAfter("::", "")
        val seriesId = taskId.substringBefore("::")
        val occurrenceDate = activity.pendingOccurrenceDate.ifBlank { embeddedDate }
        val series = allTasks.firstOrNull { it.id == seriesId }
        val task = if (series != null && occurrenceDate.isNotBlank() && series.supportsRepeatExpansion()) {
            val date = runCatching { LocalDate.parse(occurrenceDate) }.getOrNull()
            date?.let(series::repeatOccurrence) ?: series
        } else {
            allTasks.firstOrNull { it.id == taskId } ?: series
        }
        if (task != null) {
            if (task.repeatInstanceDate != null) selectedDate = task.scheduleDate
            editor.open(task)
        }
        activity.clearPendingTaskOpen()
    }

    val calendarRange = remember(selectedDate, calendarViewMode) { calendarVisibleRange(selectedDate, calendarViewMode) }
    LaunchedEffect(mainSection, calendarRange.first, calendarRange.second) {
        if (mainSection != MainSection.Calendar || !httpSettings.isConfigured()) return@LaunchedEffect
        delay(450)
        runCatching {
            externalCalendarController.syncWindow(
                calendarRange.first.minusMonths(1),
                calendarRange.second.plusMonths(1),
            )
        }
    }
    val externalCalendarTasks = remember(externalCalendarState.events) {
        externalCalendarState.events.map(ExternalEventOccurrence::asCalendarTask)
    }
    val calendarScopedTasks = remember(
        tasks,
        externalCalendarTasks,
        calendarCategoryIds,
        calendarProjectId,
        calendarTagId,
        appSettings.completedTasksMode,
    ) {
        tasks.filter { task ->
            isExternalCalendarTask(task) || (
                (appSettings.completedTasksMode != CompletedTasksMode.Hide || !task.completed) &&
                (calendarCategoryIds.isEmpty() || task.categoryId in calendarCategoryIds) &&
                (calendarProjectId == "全部" || task.projectId == calendarProjectId) &&
                (calendarTagId == "全部" || calendarTagId in task.tagIds)
                )
        } + externalCalendarTasks
    }
    val taskFilterTags = remember(projects) {
        projects.flatMap { it.tags }
            .distinctBy { it.id }
            .sortedBy { it.name.lowercase(Locale.ROOT) }
            .map { it.id to it.name }
    }
    val activeSavedFilter = savedFilters.firstOrNull { taskTab == TaskTab.Lists && it.id == activeFilterId }
    val currentFilterCriteria = activeSavedFilter?.criteria ?: TaskFilterCriteria(
        projectId = selectedProjectId,
        categoryId = selectedCategory,
        tagId = selectedTagId,
        priority = selectedPriority,
        dateScope = selectedDateScope,
        includeCompleted = includeCompletedFilter,
    )
    val manualSortProject = manualSortProjectId(taskTab, selectedProjectId, activeSavedFilter != null)
    val taskPageSort = if (manualSortProject != null && manualSortProject in manualSortProjects) TaskSortMode.Manual else taskSortMode
    val today = planning.today
    val todayPlanTasks = rememberTodayPlanTasks(planning, tasks, taskTab == TaskTab.Today)
    val taskQuery = query.takeIf { mainSection == MainSection.Tasks }.orEmpty()
    val matrixQuery = query.takeIf { mainSection == MainSection.Matrix }.orEmpty()
    val calendarQuery = query.takeIf { mainSection == MainSection.Calendar }.orEmpty()
    val workspaceTasks = tasks
    val workspaceProjects = projects
    val workspaceStatuses = kanbanStatuses
    val calendarFilterProject = calendarProjectId
    val calendarFilterTag = calendarTagId
    fun computeVisibleTasks(
        targetTab: TaskTab,
        pageQuery: String,
        sort: TaskSortMode = TaskSortMode.Date,
        range: Pair<LocalDate, LocalDate> = calendarRange,
    ): List<Task> = visibleTasksForPage(
        targetTab, workspaceTasks, workspaceProjects, workspaceStatuses, currentFilterCriteria, pageQuery, sort,
        range, calendarCategoryIds, calendarFilterProject, calendarFilterTag, externalCalendarTasks, todayPlanTasks,
        actualTodayDate = today,
    )
    val taskPageTasks = remember(
        tasks,
        todayPlanTasks,
        today,
        taskTab,
        taskQuery,
        selectedCategory,
        selectedTagId,
        selectedProjectId,
        selectedPriority,
        selectedDateScope,
        includeCompletedFilter,
        activeSavedFilter,
        taskSortMode,
        taskPageSort,
        projects,
        kanbanStatuses,
    ) {
        if (activeSavedFilter != null) {
            visibleTasksForSavedFilter(tasks, projects, kanbanStatuses, activeSavedFilter.criteria, taskQuery, taskSortMode)
        } else {
            computeVisibleTasks(taskTab, taskQuery, taskPageSort)
        }
    }
    val todayOverdueTasks = if (taskTab != TaskTab.Today) emptyList() else remember(
        tasks,
        today,
        selectedCategory,
        selectedProjectId,
        selectedTagId,
        selectedPriority,
        selectedDateScope,
        activeSavedFilter,
        todayPlanTasks,
    ) {
        val plannedIds = todayPlanTasks.mapTo(hashSetOf()) { it.id }
        overdueTaskOccurrences(tasks, today.toString()).filter { task ->
            task.id !in plannedIds && (selectedCategory == "全部" || task.categoryId == selectedCategory) &&
                (selectedProjectId == "全部" || task.projectId == selectedProjectId) &&
                (selectedTagId == "全部" || selectedTagId in task.tagIds) &&
                (selectedPriority == "全部" || task.priority.wireValue == selectedPriority) &&
                selectedDateScope.matches(task, today) &&
                (activeSavedFilter == null || activeSavedFilter.criteria.matches(task, today))
        }
    }
    val scopedTaskPageTasks = if (taskQuery.isEmpty() || todayOverdueTasks.isEmpty()) taskPageTasks else remember(
        taskPageTasks, todayOverdueTasks, taskQuery, projects, kanbanStatuses,
    ) {
        val projectsById = projects.associateBy { it.id }
        taskPageTasks + todayOverdueTasks.filter { it.matchesTaskQuery(taskQuery, projectsById, kanbanStatuses) }
    }
    val matrixPageTasks = remember(
        tasks,
        matrixQuery,
        projects,
        kanbanStatuses,
        categories,
        calendarCategoryIds,
        calendarProjectId,
        calendarTagId,
        matrixPriority,
    ) {
        computeVisibleTasks(TaskTab.Matrix, matrixQuery).let { visible ->
            if (matrixPriority == "全部") visible else visible.filter { it.priority.wireValue == matrixPriority }
        }
    }
    val calendarPageTasks = remember(
        tasks,
        externalCalendarTasks,
        calendarRange,
        projects,
        kanbanStatuses,
        categories,
        calendarCategoryIds,
        calendarProjectId,
        calendarTagId,
        appSettings.completedTasksMode,
    ) {
        computeVisibleTasks(TaskTab.Calendar, "").filter {
            appSettings.completedTasksMode != CompletedTasksMode.Hide || !it.completed
        }
    }
    val calendarSearchResults = if (calendarQuery.isEmpty()) null else {
        val range = globalSearch.calendarRange ?: calendarRange
        val result = remember(
            calendarQuery, range, tasks, externalCalendarTasks, projects, kanbanStatuses,
            calendarCategoryIds, calendarProjectId, calendarTagId, appSettings.completedTasksMode,
        ) { mutableStateOf<List<Task>?>(null) }
        LaunchedEffect(result) {
            delay(130)
            result.value = withContext(Dispatchers.Default) {
                computeVisibleTasks(TaskTab.Calendar, calendarQuery, range = range).filter {
                    appSettings.completedTasksMode != CompletedTasksMode.Hide || !it.completed
                }
            }
        }
        result.value
    }
    fun toggleTaskCompletion(task: Task, deferCompletionFeedback: Boolean = false) {
        if (isExternalCalendarTask(task)) {
            requestTaskEdit(task)
            return
        }
        if (task.id in pendingTaskActionIds) return
        completionFeedback.begin()
        pendingTaskActionIds = pendingTaskActionIds + task.id
        scope.launch {
            var completedTaskForUndo: Task? = null
            try {
                val outcome = taskCommands.toggleCompletion(task, tasks)
                requestReminderAccess(outcome.reminderAccessTasks)
                completedTaskForUndo = outcome.undoTask
                refresh()
                requestSync(manual = false)
            } catch (error: Exception) {
                Toast.makeText(context, "更新任务失败：${error.message ?: "请稍后重试"}", Toast.LENGTH_LONG).show()
            } finally {
                pendingTaskActionIds = pendingTaskActionIds - task.id
            }
            completedTaskForUndo?.let { completedTask ->
                completionFeedback.show(snackbarHostState, completedTask, deferCompletionFeedback) {
                    scope.launch {
                        val current = runCatching { repository.byId(completedTask.id) }.getOrNull()
                        if (current == null ||
                            current.updatedAt != completedTask.updatedAt ||
                            current.localVersion != completedTask.localVersion
                        ) {
                            snackbarHostState.showQhSnackbar("任务已更新，无法撤销。")
                        } else {
                            toggleTaskCompletion(completedTask)
                        }
                    }
                }
            }
        }
    }

    fun skipRepeatOccurrence(task: Task) {
        if (task.id in pendingTaskActionIds) return
        pendingTaskActionIds = pendingTaskActionIds + task.id
        scope.launch {
            try {
                val outcome = taskCommands.skipRepeatOccurrence(task, tasks)
                if (!outcome.applied) return@launch
                requestReminderAccess(outcome.reminderAccessTasks)
                refresh()
                requestSync(manual = false)
                Toast.makeText(context, "已跳过本次重复任务", Toast.LENGTH_SHORT).show()
            } catch (error: Exception) {
                Toast.makeText(context, "跳过失败：${error.message ?: "请稍后重试"}", Toast.LENGTH_LONG).show()
            } finally {
                pendingTaskActionIds = pendingTaskActionIds - task.id
            }
        }
    }

    fun deleteTaskNow(taskToDelete: Task, deleteSeries: Boolean, closeEditor: Boolean) {
        if (taskToDelete.id in pendingTaskActionIds) return
        pendingTaskActionIds = pendingTaskActionIds + taskToDelete.id
        scope.launch {
            try {
                val outcome = taskCommands.deleteTask(
                    task = taskToDelete,
                    allTasks = tasks,
                    deleteSeries = deleteSeries,
                    preserveDeleted = s3Settings.isConfigured(),
                    generation = workspaceGeneration,
                )
                requestReminderAccess(outcome.reminderAccessTasks)
                if (closeEditor && editor.request?.task?.id == taskToDelete.id) editor.close()
                refresh()
                requestSync(manual = false)
                Toast.makeText(context, outcome.message.orEmpty(), Toast.LENGTH_LONG).show()
            } catch (error: Exception) {
                Toast.makeText(context, "删除失败：${error.message ?: "请稍后重试"}", Toast.LENGTH_LONG).show()
            } finally {
                pendingTaskActionIds = pendingTaskActionIds - taskToDelete.id
            }
        }
    }

    fun moveOverdueTasks(overdueTasks: List<Task>, targetDate: LocalDate) {
        if (bulkTaskActionInFlight) return
        bulkTaskActionInFlight = true
        scope.launch {
            try {
                val outcome = taskCommands.moveOverdueTasks(overdueTasks, tasks, targetDate)
                requestReminderAccess(outcome.reminderAccessTasks)
                refresh()
                requestSync(manual = false)
            } catch (error: Exception) {
                Toast.makeText(context, "顺延任务失败：${error.message ?: "请稍后重试"}", Toast.LENGTH_LONG).show()
            } finally {
                bulkTaskActionInFlight = false
            }
        }
    }

    fun selectCriteria(criteria: TaskFilterCriteria) {
        selectedProjectId = criteria.projectId
        selectedCategory = criteria.categoryId
        selectedTagId = criteria.tagId
        selectedPriority = criteria.priority
        selectedDateScope = criteria.dateScope
        includeCompletedFilter = criteria.includeCompleted
        selectedFolderId = "全部"
    }

    fun restoreTaskView(origin: SearchOrigin) {
        mainSection = origin.section
        taskTab = origin.tab
        selectCriteria(origin.criteria)
        selectedFolderId = origin.folderId
        activeFilterId = origin.filterId
    }

    fun closeSearch() {
        searchOpen = false
        searchText = ""
        globalSearch.close()
        focusManager.clearFocus(force = true)
        keyboardController?.hide()
    }

    fun openSearch() {
        globalSearch.origin?.let { origin ->
            restoreTaskView(origin)
            closeSearch()
        }
        if (mainSection == MainSection.Calendar) {
            globalSearch.calendarRange = calendarSearchRange(calendarRange, calendarViewMode, calendarMonthStyle, calendarDayExpanded)
        }
        searchOpen = true
    }

    fun toggleSearch() {
        if (searchOpen) closeSearch() else openSearch()
    }

    fun updateSearchText(text: String) {
        searchText = text
        globalSearch.updateKeyword(text.trim())
    }

    fun navigateToSection(section: MainSection) {
        val leavingSection = mainSection != section
        if (leavingSection) {
            globalSearch.origin?.let(::restoreTaskView)
            if (managedResult) restoreTaskView(uiStateStore.load().navigationOrigin())
            managedResult = false
        }
        if (searchOpen || (leavingSection && globalSearch.origin != null)) closeSearch()
        mainSection = section
    }

    fun navigateToTaskTab(destination: TaskTab) {
        managedResult = false
        if (searchOpen || globalSearch.origin != null) closeSearch()
        activeFilterId = ""
        if (destination == TaskTab.Today) selectedDate = Task.today()
        taskTab = destination
        mainSection = MainSection.Tasks
    }

    fun selectDrawerHome(select: () -> Unit) = drawerNav.select {
        drawerHomeSelected = true
        select()
    }

    LaunchedEffect(activeFilterId, savedFilters) {
        if (activeFilterId.isNotEmpty() && savedFilters.none { it.id == activeFilterId }) {
            selectCriteria(TaskFilterCriteria())
            activeFilterId = ""
        }
    }

    fun openNamedFilter(filter: SavedTaskFilter) {
        navigateToTaskTab(TaskTab.Lists)
        selectCriteria(filter.criteria)
        activeFilterId = filter.id
    }

    fun returnToFilterManager() {
        restoreTaskView(uiStateStore.load().navigationOrigin())
        managedResult = false
        managementStart = ManagementSection.Filters
        showManagement = true
    }

    fun openList(projectId: String, tagId: String = "全部") {
        selectCriteria(TaskFilterCriteria(projectId = projectId, tagId = tagId))
        navigateToTaskTab(if (projectId == "inbox") TaskTab.Inbox else TaskTab.Lists)
    }

    fun deleteFilter(filter: SavedTaskFilter) {
        taskFilterStore.delete(filter)
        savedFilters = taskFilterStore.all()
        hiddenFilterKeys = taskFilterStore.hiddenKeys()
        if (activeFilterId == filter.id) openList("全部")
        requestSync(manual = false)
    }

    val organization = rememberTaskOrganizationState(taskCommands, snackbarHostState, workspaceGeneration) {
        requestReminderAccess(it)
        refresh()
        requestSync(manual = false)
    }
    val calendarScheduling = rememberCalendarScheduling(
        taskCommands, workspaceGeneration, snackbarHostState, tasks, externalCalendarTasks,
    ) {
        requestReminderAccess(it)
        refresh()
        requestSync(manual = false)
    }
    val boardMove = rememberBoardMove(taskCommands, workspaceGeneration, snackbarHostState) {
        requestReminderAccess(it)
        refresh()
        requestSync(manual = false)
    }
    LaunchedEffect(mainSection, taskTab, selectedProjectId, activeFilterId, query) { organization.exit() }

    val drawerVisible = drawerState.currentValue != DrawerValue.Closed
    val backState = ShellBackState(
        showCompletedTasks = showCompletedTasks,
        settingsNavigation = settingsShellState.navigation,
        showManagement = showManagement,
        searchOpen = searchOpen,
        drawerVisible = drawerVisible,
        taskOpenedFromFilterManager = managedResult,
        mainSection = mainSection,
        rootMainSection = rootMainSection,
    )
    BackHandler(enabled = backState.hasNestedNavigation) {
        when (backState.backAction) {
            ShellBackAction.CloseCompletedTasks -> showCompletedTasks = false
            ShellBackAction.NavigateSettingsBack -> settingsShellState.dispatch(SettingsNavigationAction.Back)
            ShellBackAction.CloseManagement -> showManagement = false
            ShellBackAction.CloseSearch -> closeSearch()
            ShellBackAction.ReturnToFilterManager -> returnToFilterManager()
            ShellBackAction.CloseDrawer -> drawerNav.close()
            ShellBackAction.ReturnToRootSection -> navigateToSection(rootMainSection)
            null -> Unit
        }
    }
    BackHandler(enabled = globalSearch.origin != null && !searchOpen && !drawerVisible &&
        !organization.selecting && !showManagement && !settingsShellState.navigation.isOpen && !showCompletedTasks) {
        globalSearch.origin?.let { origin ->
            restoreTaskView(origin)
            globalSearch.origin = null
            searchOpen = true
        }
    }
    BackHandler(enabled = organization.selecting, onBack = organization::exit)
    val workspaceResults: @Composable () -> Unit = {
        val profileScope = mainSection == MainSection.Profile && !globalSearch.allLists
        WorkspaceSearchResults(
            state = globalSearch, query = searchText, tasks = if (profileScope) taskPageTasks else tasks,
            projects = projects, statuses = kanbanStatuses, includeOrganization = !profileScope,
            onTask = ::requestTaskEdit,
            onProject = { project, tag ->
                val origin = SearchOrigin(mainSection, taskTab, currentFilterCriteria, selectedFolderId, activeFilterId)
                searchOpen = false
                focusManager.clearFocus(force = true)
                keyboardController?.hide()
                openList(project.id, tag?.id ?: "全部")
                globalSearch.origin = origin
            },
        )
    }

    fun sectionScene(section: MainSection): String = when (section) {
        MainSection.Tasks -> when (taskTab) {
            TaskTab.Today -> "today"
            TaskTab.Inbox -> "inbox"
            TaskTab.Upcoming -> "upcoming"
            else -> "work"
        }
        MainSection.Matrix -> "matrix"
        MainSection.Calendar -> "calendar"
        MainSection.Profile -> "settings"
        MainSection.Assistant -> "assistant"
    }
    DrawerNavigationHost(
        navigation = drawerNav,
        gesturesEnabled = !organization.selecting && !searchOpen &&
            !settingsShellState.navigation.isOpen &&
            !showCompletedTasks &&
            !showManagement && !planning.hasOpenPage && !templates.browsing,
        drawerContent = { QhAppearanceScene("drawer") {
            val style = qhStyle(QhRole.Drawer)
            val corner = style.corner(24.dp)
            ModalDrawerSheet(
                modifier = Modifier
                    .width(QhControlPolicy.drawerWidth.dp)
                    .fillMaxHeight(),
                windowInsets = WindowInsets(0, 0, 0, 0),
                drawerContainerColor = style.accent?.soft ?: Surface,
                drawerContentColor = Ink,
                drawerTonalElevation = 0.dp,
                drawerShape = RoundedCornerShape(topEnd = corner, bottomEnd = corner),
            ) {
                Column(
                    Modifier.fillMaxSize().statusBarsPadding().navigationBarsPadding(),
                ) {
                    QhDrawer(
                    tasks = tasks,
                    categories = categories,
                    projects = projects,
                    selectedCategory = selectedCategory,
                    selectedProjectId = selectedProjectId,
                    selectedTab = taskTab,
                    savedFilters = savedFilters,
                    hiddenFilterKeys = hiddenFilterKeys,
                    activeFilterId = activeFilterId,
                    taskRoutesActive = mainSection == MainSection.Tasks,
                    onNavigate = { destination -> selectDrawerHome {
                        selectCriteria(TaskFilterCriteria())
                        navigateToTaskTab(destination)
                    } },
                    onSelectCategory = { categoryId -> selectDrawerHome {
                        selectCriteria(TaskFilterCriteria(categoryId = categoryId))
                        navigateToTaskTab(TaskTab.Lists)
                    } },
                    onSelectProject = { projectId -> selectDrawerHome {
                        openList(projectId)
                    } },
                    onSearch = { drawerNav.select(::openSearch) },
                    onManage = { drawerNav.select {
                        managementStart = ManagementSection.Lists
                        managedResult = false
                        showManagement = true
                    } },
                    onSelectFilter = { filter -> selectDrawerHome {
                        openNamedFilter(filter)
                    } },
                    onShowCompleted = { drawerNav.select {
                        showCompletedTasks = true
                    } },
                    onShowRecentlyDeleted = { drawerNav.select {
                        planning.showRecentlyDeleted = true
                    } },
                    onSettings = { drawerNav.select {
                        settingsShellState.dispatch(SettingsNavigationAction.OpenSettings)
                    } },
                    )
                }
            }
        } },
        overlay = {
            SettingsShellHost(
                state = settingsShellState,
                appSettings = appSettings,
                appPreferences = appPreferences,
                syncController = syncController,
                syncUi = syncUi,
                s3Settings = s3Settings,
                httpSettings = httpSettings,
                conflictTasks = conflictTasks,
                projects = projects,
                externalCalendarController = externalCalendarController,
                coveredByArchive = showCompletedTasks, onOpenCompletedTasks = { showCompletedTasks = true },
                onRefreshConflicts = {
                    conflictTasks = repository.all(includeDeleted = true).filter { it.hasHttpSyncConflict }
                },
            )

            PlanningScreensHost(
                planning, templates, tasks, projects, organizerRefresh, appSettings.trashRetentionDays, taskCommands, repository,
                onOpenProject = { openList(it) }, onReminderAccess = ::requestReminderAccess,
                onSync = { requestSync(manual = true) },
            ) {
                requestReminderAccess(it)
                refresh()
                requestSync(manual = false)
            }
            PageTransition(visible = showManagement, onBack = { showManagement = false }) { QhAppearanceScene("manage") {
                WorkspaceManagementScreen(
                    projects = projects,
                    categories = categories,
                    filters = savedFilters,
                    tasks = tasks,
                    onBack = { showManagement = false },
                    onCreateProject = { showNewProject = true },
                    onEditProject = { editingProject = it },
                    onArchiveProject = ::toggleProjectArchive,
                    onCreateFilter = { showNewFilter = true },
                    onEditFilter = { editingFilter = it },
                    onDeleteFilter = ::deleteFilter,
                    initialSection = managementStart,
                    onViewFilter = { filter ->
                        openNamedFilter(filter)
                        showManagement = false
                        managedResult = true
                    },
                    hiddenFilterKeys = hiddenFilterKeys,
                    onFilterVisibility = { key, visible -> hiddenFilterKeys = taskFilterStore.setVisible(key, visible) },
                    onCreateCategory = { showNewCategory = true },
                    onEditCategory = { editingCategory = it },
                    onDeleteCategory = ::deleteCategory,
                    onAddTag = { projectId, name ->
                        val tags = projects.firstOrNull { it.id == projectId }?.tags.orEmpty()
                        if (tags.none { it.name.equals(name, ignoreCase = true) }) saveProjectTags(projectId, listOf(ProjectTag(name = name)))
                    },
                    onRenameTag = { projectId, id, name ->
                        val tags = projects.firstOrNull { it.id == projectId }?.tags.orEmpty()
                        if (tags.none { it.id != id && it.name.equals(name, ignoreCase = true) }) {
                            tags.firstOrNull { it.id == id }?.let { saveProjectTags(projectId, listOf(it.copy(name = name))) }
                        }
                    },
                    onDeleteTag = ::deleteTag,
                    organizerEdits = planning.overview?.metadataEdits.orEmpty(),
                    organizerError = planning.error,
                    onResolveOrganizer = planning::resolve,
                    onRetryOrganizer = { requestSync(manual = true) },
                )
            } }
            PageTransition(visible = showCompletedTasks, onBack = { showCompletedTasks = false }) { QhAppearanceScene("archive") {
                CompletedTasksArchiveScreen(
                    tasks = tasks.filter { it.completed }.sortedByDescending { it.updatedAt },
                    categories = categories,
                    projects = projects,
                    kanbanStatuses = kanbanStatuses,
                    onBack = { showCompletedTasks = false },
                    onToggle = { task -> toggleTaskCompletion(task) },
                    onEdit = ::requestTaskEdit,
                    onTaskQuickActions = ::requestTaskQuickActions,
                    onSkipOccurrence = ::skipRepeatOccurrence,
                )
            } }
        },
    ) {
    Scaffold(
        modifier = Modifier.qhShellPageParent().hidePlanningPageBackground(
            planning.hasOpenPage || templates.browsing || settingsShellState.navigation.isOpen || showCompletedTasks,
        ),
        containerColor = Canvas,
        contentWindowInsets = if (visibleMainSections.size <= 1) {
            WindowInsets.navigationBars
        } else {
            WindowInsets(0, 0, 0, 0)
        },
        snackbarHost = { QhSnackbarHost(snackbarHostState) },
        bottomBar = {
            if (organization.selecting) {
                TaskOrganizationActions(organization)
            } else if (agentPageOpen && mainSection == MainSection.Assistant) {
                // Assistant child pages are real pages and own the full window.
            } else if (visibleMainSections.size > 1) {
                QhAppearanceScene(sectionScene(mainSection)) { QhBottomBar(
                    items = visibleMainSections.map { section ->
                        QhBottomBarItem(
                            value = section,
                            label = section.title,
                            icon = when (section) {
                                MainSection.Tasks -> Icons.Outlined.Checklist
                                MainSection.Matrix -> Icons.Outlined.GridView
                                MainSection.Calendar -> Icons.Outlined.CalendarMonth
                                MainSection.Profile -> Icons.Outlined.Person
                                MainSection.Assistant -> Icons.Outlined.Assistant
                            },
                            testTag = "nav-${section.name}",
                        )
                    },
                    selected = mainSection,
                    onSelect = { section ->
                        navigateToSection(section)
                    },
                ) }
            }
        },
        floatingActionButton = {
            if (!organization.selecting && mainSection != MainSection.Profile && mainSection != MainSection.Assistant && (mainSection != MainSection.Calendar || !calendarDayExpanded)) {
                QhAppearanceScene(sectionScene(mainSection)) { FloatingActionButton(
                    shape = qhFabShape(mainSection == MainSection.Calendar && calendarViewMode == CalendarViewMode.Month),
                    onClick = {
                        editor.openAt(newTaskDefaultDate, "")
                    },
                ) {
                    Icon(Icons.Filled.Add, contentDescription = "添加任务")
                } }
            }
        },
    ) { innerPadding ->
        Column(Modifier.fillMaxSize().padding(innerPadding)) {
            RetainedPageHost(
                selected = mainSection,
                pages = MainSection.entries,
                preloadPages = visibleMainSections,
                pageKey = { it.name },
                modifier = Modifier.fillMaxSize(),
                interactionsEnabled = !settingsShellState.navigation.isOpen &&
                    !showCompletedTasks &&
                    !showManagement &&
                    !planning.hasOpenPage && !templates.browsing &&
                    !searchOpen &&
                    !drawerVisible,
            ) { activeSection ->
                val showingSearch = searchOpen && mainSection == activeSection && !drawerVisible
                val showWorkspaceResults = showingSearch && globalSearch.allLists
                val currentTasks = when (activeSection) {
                    MainSection.Profile -> emptyList()
                    MainSection.Assistant -> emptyList()
                    MainSection.Tasks -> scopedTaskPageTasks
                    MainSection.Matrix -> matrixPageTasks
                    MainSection.Calendar -> if (calendarQuery.isEmpty()) calendarPageTasks else calendarSearchResults.orEmpty()
                }
                QhAppearanceScene(sectionScene(activeSection)) { when (activeSection) {
                    MainSection.Profile -> if (showingSearch) {
                        Column(Modifier.fillMaxSize()) {
                            PlanningTopBar(MainSection.Profile.title, ::closeSearch)
                            SearchInputAndScope(searchText, globalSearch.allLists, ::updateSearchText) { globalSearch.allLists = it }
                            workspaceResults()
                        }
                    } else SettingsHome(
                        profile = true, sync = syncUi,
                        restoreShortcut = settingsShellState.childMotion.returnedFrom?.takeIf { it.parent == SettingsDestination.Profile }?.child,
                        onFocusRestored = settingsShellState.childMotion::focusRestored,
                        onNavigate = drawerNav::open,
                        onOpen = { settingsShellState.dispatch(SettingsNavigationAction.OpenHomeItem(it, fromProfile = true)) },
                    )
                    MainSection.Assistant -> AgentPage(
                        modifier = Modifier.consumeWindowInsets(innerPadding),
                        onOpenTask = { taskId ->
                            scope.launch {
                                val task = tasks.firstOrNull { it.id == taskId }
                                    ?: repository.all().firstOrNull { it.id == taskId }
                                if (task != null) requestTaskEdit(task)
                            }
                        },
                        onTaskChanged = { syncController.requestSync(manual = false) },
                        onPageOpenChange = { agentPageOpen = it },
                        projectNames = projects.associate { it.id to it.name },
                    )
                    MainSection.Tasks -> {
                    Column(Modifier.fillMaxSize()) {
                        val ordinaryList = taskTab == TaskTab.Lists && !searchOpen && !organization.selecting && activeSavedFilter == null
                        val boardProject = projects.firstOrNull { ordinaryList && it.id == selectedProjectId && !it.archived }
                        val board = boardProject != null && boardProject.id in boards
                        if (organization.selecting) {
                            TaskOrganizationHeader(organization.selected.size, organization::exit)
                        } else {
                            TaskPageHeader(
                                currentTab = taskTab,
                                title = activeSavedFilter?.name
                                    ?: taskPageTitle(taskTab, selectedProjectId, projects, categories.firstOrNull { it.id == selectedCategory }?.name),
                                pendingCount = currentTasks.count { !it.completed } + completionFeedback.pendingCount +
                                    if (taskTab == TaskTab.Today) todayOverdueTasks.size else 0,
                                filterSummary = currentFilterCriteria.summary(projects, categories, taskFilterTags),
                                filterActive = activeSavedFilter != null ||
                                    currentFilterCriteria != TaskFilterCriteria(),
                                query = searchText,
                                searchOpen = showingSearch,
                                sortMode = taskPageSort.takeIf { manualSortProject != null },
                                onOpenDrawer = drawerNav::open,
                                onOpenFilter = { if (activeSavedFilter != null) editingFilter = activeSavedFilter else showTaskFilter = true },
                                namedFilter = activeSavedFilter != null,
                                onPlanToday = { planning.showTodayPlan = true },
                                onWeeklyReview = { planning.showWeeklyReview = true },
                                onBackToManagement = if (managedResult) ::returnToFilterManager else null,
                                onTemplates = if (ordinaryList) ({ templates.browsing = true }) else null,
                                onSaveTemplate = boardProject?.takeUnless { it.id == "inbox" }?.let { project ->
                                    { templates.sourceProject = project }
                                },
                                onToggleSearch = ::toggleSearch,
                                onQueryChange = ::updateSearchText,
                                onShowSort = { showSortOptions = true },
                                allLists = globalSearch.allLists,
                                onSearchScope = { globalSearch.allLists = it },
                                onStartSelection = if (currentTasks.isNotEmpty() ||
                                    (taskTab == TaskTab.Today && todayOverdueTasks.isNotEmpty())
                                ) ({
                                    focusManager.clearFocus(force = true)
                                    keyboardController?.hide()
                                    organization.start()
                                }) else null,
                            )
                        }
                        if (boardProject != null) {
                            ProjectModeControl(board) { show ->
                                boards = ArrayList(if (show) boards + boardProject.id else boards - boardProject.id)
                            }
                        }
                        val listDate = if (taskTab == TaskTab.Today || taskTab == TaskTab.Upcoming) today.toString() else ""
                        val positionKey = listOf(
                            taskTab.name, selectedProjectId, selectedCategory, selectedTagId, selectedFolderId,
                            listDate, activeFilterId, selectedPriority, selectedDateScope.name, query.isNotBlank().toString(),
                        ).joinToString("|")
                        if (showWorkspaceResults) workspaceResults() else if (board) {
                            val pendingColumns = planning.overview?.metadataEdits?.firstOrNull {
                                it.key.kind == com.qinghui.tasks.data.OrganizerKind.BoardColumns && it.key.id == boardProject.id
                            }
                            pagePositions.SaveableStateProvider("board|$positionKey") {
                                ProjectBoard(
                                    boardProject, currentTasks, kanbanStatuses, categories, boardMove, ::requestTaskEdit,
                                    modifier = Modifier.weight(1f), pendingColumns = pendingColumns,
                                    onResolveColumns = { pendingColumns?.let { row -> planning.resolve(row.key, it) } },
                                )
                            }
                        } else pagePositions.SaveableStateProvider("tasks|$positionKey") {
                            QhPullToRefresh(
                                refreshing = syncUi.manualSyncing,
                                onRefresh = { requestSync(manual = true, pull = true) },
                                enabled = !organization.selecting && !organization.saving &&
                                    taskPageSort != TaskSortMode.Manual,
                                modifier = Modifier.weight(1f),
                            ) {
                                TaskPageContent(
                                currentTab = taskTab,
                                currentTasks = currentTasks,
                                overdueTasks = todayOverdueTasks,
                                selectedDate = listDate,
                                categories = categories,
                                projects = projects,
                                kanbanStatuses = kanbanStatuses,
                                query = query,
                                completedMode = appSettings.completedTasksMode,
                                sectionTitleOverride = activeSavedFilter?.name,
                                filterActive = activeSavedFilter != null,
                                onTaskToggle = { task ->
                                    toggleTaskCompletion(task, deferCompletionFeedback = true)
                                },
                                onTaskEdit = ::requestTaskEdit,
                                onTaskQuickActions = ::requestTaskQuickActions,
                                onSkipOccurrence = ::skipRepeatOccurrence,
                                onMoveOverdue = { overdueTasks, targetDate ->
                                    moveOverdueTasks(overdueTasks, LocalDate.parse(targetDate))
                                },
                                completionHoldMillis = completionFeedback.holdMillis,
                                onCompletionTransitionCountChanged = { completionFeedback.pendingCount = it },
                                modifier = Modifier.fillMaxSize(),
                                organization = organization,
                                onManualReorder = (organization::reorder).takeIf {
                                    taskPageSort == TaskSortMode.Manual && !organization.saving
                                },
                                )
                            }
                        }
                    }
                    }
                    MainSection.Matrix -> {
                    Column(Modifier.fillMaxSize()) {
                        MatrixPageHeader(
                            query = searchText,
                            searchOpen = showingSearch,
                            filterActive = calendarFilterActive || matrixPriority != "全部",
                            onOpenDrawer = drawerNav::open,
                            onToggleSearch = ::toggleSearch,
                            onQueryChange = ::updateSearchText,
                            onOpenFilter = { showCalendarFilter = true },
                            allLists = globalSearch.allLists,
                            onSearchScope = { globalSearch.allLists = it },
                        )
                        if (showWorkspaceResults) workspaceResults() else pagePositions.SaveableStateProvider("matrix|${query.isNotBlank()}") {
                            MatrixBoard(
                                tasks = currentTasks,
                                contentKey = "$query|$calendarCategoryFilter|$calendarProjectId|$calendarTagId|$matrixPriority",
                                onTaskClick = { requestTaskEdit(it) },
                                modifier = Modifier.weight(1f),
                            )
                        }
                    }
                    }
                    MainSection.Calendar -> {
                    Column(Modifier.fillMaxSize()) {
                        QhCalendarPageHeader(
                            selectedDate = selectedDate,
                            calendarViewMode = calendarViewMode,
                            calendarMonthStyle = calendarMonthStyle,
                            calendarWeekGrid = calendarWeekGrid,
                            pendingCount = calendarPageTasks.count { !it.completed },
                            searchOpen = showingSearch,
                            filterActive = calendarFilterActive,
                            onPrevious = { selectedDate = calendarStep(selectedDate, calendarViewMode, -1) },
                            onNext = { selectedDate = calendarStep(selectedDate, calendarViewMode, 1) },
                            onToday = { selectedDate = Task.today() },
                            onPickDate = { showCalendarDatePicker = true },
                            onOpenFilter = { showCalendarFilter = true },
                            onSelectMode = { calendarViewMode = it },
                            onSelectMonthStyle = { calendarMonthStyle = it },
                            onToggleWeekGrid = { calendarWeekGrid = !calendarWeekGrid },
                            onOpenDrawer = drawerNav::open,
                            onToggleSearch = ::toggleSearch,
                            searchContent = {
                                SearchInputAndScope(searchText, globalSearch.allLists, ::updateSearchText) { globalSearch.allLists = it }
                            },
                        )
                        if (showWorkspaceResults) workspaceResults() else pagePositions.SaveableStateProvider("calendar|$showingSearch") {
                            CalendarPageContent(
                            currentTasks = currentTasks,
                            calendarScopedTasks = calendarScopedTasks,
                            calendarViewMode = calendarViewMode,
                            calendarMonthStyle = calendarMonthStyle,
                            calendarWeekGrid = calendarWeekGrid,
                            calendarDisplay = appSettings.calendarDisplay,
                            calendarRange = calendarRange,
                            selectedDate = selectedDate,
                            categories = categories,
                            projects = projects,
                            kanbanStatuses = kanbanStatuses,
                            selectedCategoryIds = calendarCategoryIds,
                            selectedProjectId = calendarProjectId,
                            selectedTagId = calendarTagId,
                            query = calendarQuery,
                            searchActive = showingSearch,
                            searchLoading = calendarQuery.isNotEmpty() && calendarSearchResults == null,
                            completedMode = appSettings.completedTasksMode,
                            onDateSelect = { selectedDate = it },
                            onYearMonthSelect = {
                                selectedDate = it
                                calendarViewMode = CalendarViewMode.Month
                            },
                            onTaskToggle = { task -> toggleTaskCompletion(task) },
                            onTaskEdit = ::requestTaskEdit,
                            onTaskQuickActions = ::requestTaskQuickActions,
                            onSkipOccurrence = ::skipRepeatOccurrence,
                            onAddSlot = editor::openAt,
                            onMonthDayExpansionChanged = { calendarDayExpanded = it },
                            modifier = Modifier.weight(1f),
                            scheduling = calendarScheduling,
                            )
                        }
                    }
                    }
                } }
            }
        }
    }
    TaskOrganizationDialogs(organization, taskPageTasks, projects)
    QhAppearanceScene("timeline") { CalendarSchedulingDialogs(calendarScheduling) }
    if (showSortOptions) QhAppearanceScene(sectionScene(MainSection.Tasks)) {
        TaskSortDialog(
            selected = taskPageSort,
            allowManual = manualSortProject != null,
            onSelect = { mode ->
                manualSortProject?.let {
                    manualSortProjects = uiStateStore.rememberManualSort(it, mode == TaskSortMode.Manual)
                }
                if (mode != TaskSortMode.Manual) taskSortMode = mode
            },
            onDismiss = { showSortOptions = false },
        )
    }
    if (showCalendarDatePicker) QhAppearanceScene("calendar") {
        val initial = runCatching { LocalDate.parse(selectedDate) }.getOrElse { LocalDate.now() }
        QhDatePickerDialog(
            initialDate = initial,
            onSelect = {
                selectedDate = it.toString()
                showCalendarDatePicker = false
            },
            onDismiss = { showCalendarDatePicker = false },
            focusOnOpen = true,
        )
    }

    quickActionTask?.let { task ->
        TaskQuickActionsSheet(
            task = task,
            onDismiss = { quickActionTask = null },
            onTogglePinned = {
                quickActionTask = null
                toggleTaskPinned(task)
            },
            onEdit = {
                quickActionTask = null
                requestTaskEdit(task)
            },
            onSkipInstance = task.repeatInstanceDate?.let {
                {
                    quickActionTask = null
                    skipRepeatOccurrence(task)
                }
            },
            onDelete = {
                quickActionTask = null
                deleteWholeSeries = task.repeatInstanceDate != null || task.isRepeating
                taskDeleteCandidate = task
            },
        )
    }

    taskDeleteCandidate?.let { task ->
        AlertDialog(
            onDismissRequest = { taskDeleteCandidate = null },
            title = { Text(if (deleteWholeSeries) "删除重复系列？" else "删除任务？") },
            text = {
                Text(
                    if (deleteWholeSeries) {
                        "这会删除「${task.title}」的整个重复系列，其他日期也不会再出现。"
                    } else {
                        "删除后会从本机列表移除；已同步的任务会在下次同步时从云端清单移除。"
                    },
                )
            },
            confirmButton = {
                TextButton(onClick = {
                    val confirmTask = task
                    val confirmSeries = deleteWholeSeries
                    taskDeleteCandidate = null
                    deleteTaskNow(confirmTask, confirmSeries, closeEditor = false)
                }) {
                    Text("删除", color = HighRed)
                }
            },
            dismissButton = {
                TextButton(onClick = { taskDeleteCandidate = null }) { Text("取消") }
            },
        )
    }

    repeatEditChoice?.let { occurrence ->
        RepeatEditChoiceDialog(
            onDismiss = { repeatEditChoice = null },
            onEditOccurrence = {
                repeatEditChoice = null
                editor.open(occurrence)
            },
            onEditSeries = {
                val series = tasks.firstOrNull { it.id == occurrence.repeatSeriesId }
                repeatEditChoice = null
                editor.open(series)
            },
        )
    }

    if (showQuickAdd) QhAppearanceScene("quick") {
        QuickAddDialog(
            title = quickAddTitle,
            saving = quickAddSaving,
            defaultDate = when {
                mainSection == MainSection.Calendar -> selectedDate
                mainSection == MainSection.Tasks && taskTab == TaskTab.Today -> Task.today()
                else -> ""
            },
            projects = projects.filterNot { it.archived },
            categories = categories,
            defaultProjectId = if (
                mainSection == MainSection.Tasks && taskTab == TaskTab.Lists && selectedProjectId != "全部"
            ) {
                selectedProjectId
            } else {
                "inbox"
            },
            defaultCategoryId = selectedCategory.takeIf {
                mainSection == MainSection.Tasks && taskTab == TaskTab.Inbox && it != "全部"
            } ?: "life",
            defaultTagIdsJson = TaskTagIds.encode(
                selectedTagId.takeIf {
                    mainSection == MainSection.Tasks && taskTab == TaskTab.Inbox && it != "全部"
                }?.let(::listOf).orEmpty(),
            ),
            onTitleChange = { quickAddTitle = it },
            onDismiss = {
                if (!quickAddSaving) {
                    showQuickAdd = false
                }
            },
            onProjectTagsChanged = ::saveProjectTags,
            onQuickAdd = { draft ->
                if (quickAddSaving) return@QuickAddDialog
                quickAddSaving = true
                val task = Task(
                    title = draft.title,
                    note = draft.note,
                    dueDate = draft.dueDate,
                    dueTime = draft.dueTime,
                    endDate = draft.endDate,
                    endTime = draft.endTime,
                    checklistItemsJson = draft.checklistItemsJson,
                    reminderTimesJson = draft.reminderTime.takeIf { it.isNotBlank() }?.let { JSONArray().put(it).toString() }.orEmpty(),
                    repeatJson = draft.repeatJson,
                    categoryId = draft.categoryId,
                    tagIdsJson = draft.tagIdsJson,
                    priority = draft.priority,
                    projectId = draft.projectId,
                )
                scope.launch {
                    try {
                        val outcome = TaskWorkspace.edit(workspaceGeneration) { taskCommands.createTask(task) }
                        requestReminderAccess(outcome.reminderAccessTasks)
                        refresh()
                        requestSync(manual = false)
                        showQuickAdd = false
                        Toast.makeText(context, "已添加任务", Toast.LENGTH_SHORT).show()
                    } catch (error: Exception) {
                        Toast.makeText(context, "添加失败：${error.message ?: "请稍后重试"}", Toast.LENGTH_LONG).show()
                    } finally {
                        quickAddSaving = false
                    }
                }
            },
            onMore = { draft ->
                if (quickAddSaving) return@QuickAddDialog
                showQuickAdd = false
                editor.openDraft(draft)
            },
        )
    }

    TaskEditorHost(
        state = editor, workspaceGeneration = workspaceGeneration,
        fallbackDate = when {
            mainSection == MainSection.Calendar -> selectedDate
            mainSection == MainSection.Tasks && taskTab == TaskTab.Today -> Task.today()
            else -> ""
        },
        fallbackProjectId = selectedProjectId.takeIf {
            mainSection == MainSection.Tasks && taskTab == TaskTab.Lists && it != "全部"
        } ?: "inbox",
        fallbackCategoryId = selectedCategory.takeIf {
            mainSection == MainSection.Tasks && taskTab == TaskTab.Inbox && it != "全部"
        } ?: "life",
        fallbackTags = TaskTagIds.encode(selectedTagId.takeIf {
            mainSection == MainSection.Tasks && taskTab == TaskTab.Inbox && it != "全部"
        }?.let(::listOf).orEmpty()),
        tasks = tasks, projects = projects, categories = categories, kanbanStatuses = kanbanStatuses,
        commands = taskCommands, onProjectTagsChanged = ::saveProjectTags,
        onSave = { outcome ->
            requestReminderAccess(outcome.reminderAccessTasks)
            refresh()
            requestSync(manual = false)
        },
        onDelete = { deleteTaskNow(it, deleteSeries = false, closeEditor = true) },
    )

    if (showTaskFilter || showNewFilter || editingFilter != null) QhAppearanceScene("filter") {
        val original = editingFilter
        val named = original != null || showNewFilter
        fun closeFilter() {
            showTaskFilter = false
            showNewFilter = false
            editingFilter = null
        }
        TaskFilterSheet(
            criteria = original?.criteria ?: if (showNewFilter) TaskFilterCriteria() else currentFilterCriteria,
            activeFilter = original, projects = projects, categories = categories, tagOptions = taskFilterTags,
            showSave = named, inboxOnly = !named && taskTab == TaskTab.Inbox,
            onDismiss = ::closeFilter,
            onApply = { criteria ->
                selectCriteria(criteria)
                closeFilter()
            },
            onSave = { name, criteria ->
                val updated = taskFilterStore.storeDefinition(original, name, criteria)
                savedFilters = taskFilterStore.all()
                if (updated == null) {
                    Toast.makeText(context, "筛选器已变更，请重新打开后编辑。", Toast.LENGTH_LONG).show()
                } else {
                    if (activeFilterId == updated.id) selectCriteria(updated.criteria)
                    requestSync(manual = false)
                }
                closeFilter()
            },
            onDelete = original?.let { { deleteFilter(it); closeFilter() } },
        )
    }
    if (showCalendarFilter) QhAppearanceScene(if (mainSection == MainSection.Matrix) "filter" else "calendar") {
        CalendarFilterSheet(
            categories = categories,
            projects = projects,
            selectedCategoryIds = calendarCategoryIds,
            selectedProjectId = calendarProjectId,
            selectedTagId = calendarTagId,
            matrixPriority = matrixPriority.takeIf { mainSection == MainSection.Matrix },
            onPriorityApplied = { matrixPriority = it },
            onDismiss = { showCalendarFilter = false },
            onApply = { categoryIds, projectId, tagId ->
                val normalizedCategories = if (
                    categories.isNotEmpty() &&
                    categoryIds.containsAll(categories.map(TaskCategory::id))
                ) {
                    emptySet()
                } else {
                    categoryIds
                }
                calendarCategoryFilter = normalizedCategories.joinToString(",")
                calendarProjectId = projectId
                calendarTagId = tagId
                showCalendarFilter = false
            },
        )
    }
    if (showNewProject) {
        QhNewProjectDialog(
            onDismiss = { showNewProject = false },
            onCreate = { name ->
                val project = TaskProject(
                    id = "project_mobile_${System.currentTimeMillis()}_${java.util.UUID.randomUUID().toString().take(8)}",
                    name = name,
                    color = "#5479D4",
                    sort = (projects.filterNot { it.id == "inbox" }.maxOfOrNull { it.sort } ?: 0) + 10,
                    folderId = "",
                    modifiedAt = System.currentTimeMillis(),
                )
                planning.save(onSaved = {
                    showNewProject = false
                }) { saveProject(workspaceGeneration, project) }
            },
        )
    }

    if (showNewCategory) {
        QhNewCategoryDialog(
            onDismiss = { showNewCategory = false },
            onCreate = { name, color, icon ->
                val category = TaskCategory(
                    id = "category_mobile_${System.currentTimeMillis()}_${java.util.UUID.randomUUID().toString().take(8)}",
                    name = name,
                    color = color,
                    icon = icon,
                    updatedAt = System.currentTimeMillis(),
                )
                val updatedCategories = categoryStore.all() + category
                categories = updatedCategories.filter { it.deletedAt == null }
                categoryStore.save(updatedCategories, markDirty = true)
                requestSync(manual = false)
                showNewCategory = false
                Toast.makeText(context, "已创建分类：${category.name}", Toast.LENGTH_SHORT).show()
            },
        )
    }

    editingProject?.let { project ->
        QhEditProjectDialog(
            project = project,
            onDismiss = { editingProject = null },
            onSave = { name, color ->
                val updated = project.copy(
                    name = name,
                    color = color,
                    folderId = project.folderId,
                    modifiedAt = System.currentTimeMillis(),
                )
                planning.save(onSaved = {
                    editingProject = null
                }) { saveProject(workspaceGeneration, updated) }
            },
        )
    }

    editingCategory?.let { category ->
        QhEditCategoryDialog(
            category = category,
            onDismiss = { editingCategory = null },
            onSave = { name, color, icon ->
                val updated = category.copy(name = name, color = color, icon = icon, updatedAt = System.currentTimeMillis())
                val allCategories = categoryStore.all().map { if (it.id == category.id) updated else it }
                categoryStore.save(allCategories, markDirty = true)
                categories = categoryStore.active()
                editingCategory = null
                requestSync(manual = false)
                Toast.makeText(context, "分类已更新", Toast.LENGTH_SHORT).show()
            },
        )
    }

    }
    }
}

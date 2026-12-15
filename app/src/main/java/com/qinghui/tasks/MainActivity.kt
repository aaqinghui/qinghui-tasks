// Android application shell. TaskScreenRefresh coordinates local reads with direct
// metadata edits under docs/USER_SYSTEM.md §3. Keep account changes aligned with
// the task-change listener in HarmonyOS pages/Index.ets.
package com.qinghui.tasks

import com.qinghui.tasks.design.qhFabShape
import android.content.Intent
import android.os.Bundle
import android.widget.Toast
import androidx.activity.ComponentActivity
import androidx.activity.enableEdgeToEdge
import androidx.activity.compose.BackHandler
import androidx.activity.compose.setContent
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.consumeWindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.Alignment
import androidx.compose.ui.viewinterop.AndroidView
import android.widget.FrameLayout
import com.qinghui.tasks.design.QhIcons as Icons
import com.qinghui.tasks.appearance.QhAppearanceScene
import com.qinghui.tasks.design.QhCalendarPageHeader
import com.qinghui.tasks.design.QhCircularProgressIndicator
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
import com.qinghui.tasks.design.QhSnackbarHost
import com.qinghui.tasks.design.showQhSnackbar
import com.qinghui.tasks.design.QhPullToRefresh
import androidx.compose.material3.DrawerValue
import androidx.compose.material3.rememberDrawerState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.saveable.rememberSaveableStateHolder
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.platform.LocalSoftwareKeyboardController
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.ViewModelProvider
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.SavedTaskFilter
import com.qinghui.tasks.data.TaskCategory
import com.qinghui.tasks.data.TaskFilterCriteria
import com.qinghui.tasks.data.matches
import com.qinghui.tasks.data.ProjectTag
import com.qinghui.tasks.data.ManagedTagSave
import com.qinghui.tasks.data.TaskTagIds
import com.qinghui.tasks.data.TaskProject
import com.qinghui.tasks.data.TaskRepository
import com.qinghui.tasks.data.TaskWorkspace
import com.qinghui.tasks.data.ExternalEventOccurrence
import com.qinghui.tasks.data.asCalendarTask
import com.qinghui.tasks.data.isExternalCalendarTask
import com.qinghui.tasks.commands.TaskCommandCoordinator
import com.qinghui.tasks.commands.TaskCommandOutcome
import com.qinghui.tasks.design.QhBottomBar
import com.qinghui.tasks.design.QhBottomBarItem
import com.qinghui.tasks.sync.S3SettingsStore
import com.qinghui.tasks.sync.HttpSettingsStore
import com.qinghui.tasks.sync.SyncController
import com.qinghui.tasks.sync.TaskCategoryStore
import com.qinghui.tasks.sync.TaskKanbanStatusStore
import com.qinghui.tasks.sync.TaskProjectStore
import com.qinghui.tasks.sync.ProjectFolderStore
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.coroutines.delay
import org.json.JSONArray
import java.time.LocalDate
import java.util.Locale

/**
 * Activity shell. Owns launch-intent state (deep links, share/process-text, widgets), the single
 * process-scoped assistant runtime host, and the root Compose shell (drawer, bottom bar, retained
 * sections, dialog/page hosts).
 *
 * Workspace data and feature state live in the composables and stores below. This file is already
 * at its structural size limit: new features must extract logic and pages into their own files
 * instead of growing it. Harmony counterpart: harmony/entry/src/main/ets/pages/Index.ets; shell
 * rules: docs/UI_FOUNDATION.md.
 */
class MainActivity : ComponentActivity() {
    private val taskEditorSessions by lazy { ViewModelProvider(this)[TaskEditorSessionModel::class.java] }

    internal fun editorStateFor(workspace: Long): TaskEditorState = taskEditorSessions.forWorkspace(workspace)

    // Consumed launch state. Each pending* field mirrors one intent extra and is cleared after use.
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
            // Compose starts only after the first settings emission; theme and text scale own the root.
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
                            // Attached to the Activity, not the assistant page, so tab switches keep
                            // the hidden runtime (and its in-flight run) alive.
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
        // Bumped on every resume; planning effects reload today's rows without a process restart.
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
            Intent.EXTRA_TEXT,
            Intent.EXTRA_PROCESS_TEXT,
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
        // Share/process-text becomes a quick-add title; cap it so a huge paste cannot block the UI.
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
    // A workspace switch increments the generation; every remember keyed on it drops stale UI state.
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
    val screen = remember(workspaceGeneration) { TaskScreenState(workspaceGeneration) }
    val tasks by screen::tasks
    val categories by screen::categories
    val projects by screen::projects
    val projectsLoaded by screen::loaded
    var organizerRefresh by remember { mutableStateOf(0) }
    val projectFolders by screen::folders
    val savedFilters by screen::filters
    val kanbanStatuses by screen::statuses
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
    var showQuickAdd by rememberSaveable(workspaceGeneration) { mutableStateOf(false) }
    var quickAddSaving by remember { mutableStateOf(false) }
    var quickAddTitle by rememberSaveable(workspaceGeneration) { mutableStateOf("") }
    val editor = remember(activity, workspaceGeneration) { activity?.editorStateFor(workspaceGeneration) ?: TaskEditorState() }
    val newTaskDefaultDate = when {
        mainSection == MainSection.Calendar -> selectedDate
        mainSection == MainSection.Tasks && taskTab == TaskTab.Today -> Task.today()
        mainSection == MainSection.Tasks && taskTab == TaskTab.Upcoming -> LocalDate.now().plusDays(1).toString()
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
    val agentComposerDrafts = remember(activity, workspaceGeneration) {
        activity?.let { ViewModelProvider(it)[AgentDraftsModel::class.java].forWorkspace(workspaceGeneration) }
            ?: AgentComposerDrafts()
    }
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
    val matrixFilters = rememberMatrixFilters(workspaceGeneration, initialUiState)
    var matrixCategoryFilter by matrixFilters.categories
    var matrixProjectId by matrixFilters.project
    var matrixTagId by matrixFilters.tag
    var matrixPriority by matrixFilters.priority
    var pendingTaskActionIds by remember { mutableStateOf<Set<String>>(emptySet()) }
    var bulkTaskActionInFlight by remember { mutableStateOf(false) }
    suspend fun refresh() {
        val published = screen.reload { repository.loadScreenData(projectStore, kanbanStatusStore) }
        if (!published && screen.readFailed && workspaceGeneration == TaskWorkspace.generation.value &&
            mainSection != MainSection.Tasks
        ) {
            Toast.makeText(context, "任务列表刷新失败，请重试。", Toast.LENGTH_SHORT).show()
        }
        if (published) externalCalendarController.refresh()
    }
    fun retryTaskRead() {
        if (!screen.refreshing) scope.launch { refresh() }
    }
    val templates = remember(workspaceGeneration) { TemplateNavigation() }
    var boards by rememberSaveable(workspaceGeneration) { mutableStateOf(arrayListOf<String>()) }
    val planning = rememberPlanningUiState(workspaceGeneration, activity?.resumeVersion ?: 0) {
        refresh()
        requestSync(manual = false)
    }

    fun closeWidgetLaunchSurfaces(): Boolean {
        // Keep the launch pending until the draft is saved or explicitly dismissed.
        if (editor.request != null || showQuickAdd) return false
        settingsShellState.dispatch(SettingsNavigationAction.CloseSettings)
        showManagement = false
        showCompletedTasks = false
        drawerNav.close()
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
        return true
    }

    Box(Modifier.fillMaxSize()) {
    QinghuiLaunchEffects(
        activity = activity,
        newTaskDefaultDate = newTaskDefaultDate,
        launchBlocked = editor.request != null || showQuickAdd,
        onCloseSurfaces = ::closeWidgetLaunchSurfaces,
        onSection = { mainSection = it },
        onTaskTab = { taskTab = it },
        onSelectedDate = { selectedDate = it },
        onCalendarViewMode = { calendarViewMode = it },
        onOpenEditorAt = { editor.openAt(it, "") },
        onOpenQuickAdd = {
            quickAddTitle = it
            showQuickAdd = true
        },
    )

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
        matrixCategoryFilter, matrixProjectId, matrixTagId, matrixPriority,
        drawerHomeSelected, managedResult, globalSearch.origin, workspaceGeneration,
    ) {
        // Search/management temporarily navigate away; saving now would persist their scratch view.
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
                matrixCategoryFilter = matrixCategoryFilter,
                matrixProjectId = matrixProjectId,
                matrixTagId = matrixTagId,
                matrixPriority = matrixPriority,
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
    val matrixCategoryIds = remember(matrixCategoryFilter) {
        matrixCategoryFilter.split(',').map(String::trim).filter(String::isNotBlank).toSet()
    }
    val matrixFilterActive = matrixCategoryIds.isNotEmpty() || matrixProjectId != "全部" ||
        matrixTagId != "全部" || matrixPriority != "全部"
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
    LaunchedEffect(categories, projects, projectsLoaded, matrixCategoryFilter, matrixProjectId, matrixTagId) {
        if (!projectsLoaded) return@LaunchedEffect
        val validCategoryIds = categories.mapTo(hashSetOf()) { it.id }
        val normalized = matrixCategoryIds.filter { it in validCategoryIds }
        if (normalized.size != matrixCategoryIds.size) matrixCategoryFilter = normalized.joinToString(",")
        if (matrixProjectId != "全部" && projects.none { it.id == matrixProjectId }) matrixProjectId = "全部"
        val tagProjects = if (matrixProjectId == "全部") projects else projects.filter { it.id == matrixProjectId }
        if (matrixTagId != "全部" && tagProjects.none { project -> project.tags.any { it.id == matrixTagId } }) {
            matrixTagId = "全部"
        }
    }

    LaunchedEffect(planning, organizerRefresh) { planning.refresh() }

    val reminderAccess = rememberReminderAccessController(context, repository, activity?.resumeVersion ?: 0)
    fun requestReminderAccess(task: Task) = reminderAccess.request(task)
    fun requestReminderAccess(tasks: List<Task>) = reminderAccess.request(tasks)
    fun afterTaskSaved(outcome: TaskCommandOutcome, successMessage: String? = null) {
        val reminderAccessFailed = runCatching { requestReminderAccess(outcome.reminderAccessTasks) }.isFailure
        val message = outcome.message
            ?: "任务已保存，但无法打开提醒权限设置".takeIf { reminderAccessFailed }
            ?: successMessage
        message?.let {
            Toast.makeText(context, it, if (message == successMessage) Toast.LENGTH_SHORT else Toast.LENGTH_LONG).show()
        }
        scope.launch {
            try {
                requestSync(manual = false)
                refresh()
            } catch (cancelled: CancellationException) {
                throw cancelled
            } catch (_: Exception) {
                Toast.makeText(context, "任务已保存，但列表刷新或同步启动失败。", Toast.LENGTH_SHORT).show()
            }
        }
    }

    QinghuiSyncLifecycleEffects(
        activity = activity,
        context = context,
        scope = scope,
        workspaceGeneration = workspaceGeneration,
        syncController = syncController,
        externalCalendarController = externalCalendarController,
        snackbarHostState = snackbarHostState,
        settingsShellState = settingsShellState,
        onRefresh = { refresh() },
        onOrganizerRefresh = { organizerRefresh++ },
        onReminderAccess = ::requestReminderAccess,
    )

    fun requestTaskEdit(task: Task) {
        if (isExternalCalendarTask(task)) {
            // External rows never enter the task editor; the detail sheet is their only surface.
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
        screen.updateCategories(categoryStore.active())
        if (selectedCategory == category.id) selectedCategory = "全部"
        requestSync(manual = false)
        Toast.makeText(context, "分类已移除", Toast.LENGTH_SHORT).show()
    }

    fun saveProjectTags(projectId: String, tags: List<ProjectTag>) {
        val existing = projects.firstOrNull { it.id == projectId }?.tags.orEmpty().associateBy { it.id }
        val changed = tags.filter { existing[it.id] != it }
        if (changed.isNotEmpty()) planning.save { saveTags(workspaceGeneration, projectId, changed) }
    }

    suspend fun saveManagedTag(projectId: String, tagId: String?, name: String): String? {
        val generation = planning.generation
        val outcome = try {
            planning.repository.saveManagedTag(generation, projectId, tagId, name)
        } catch (cancelled: CancellationException) {
            throw cancelled
        } catch (_: Exception) {
            return "标签保存失败，请重试。"
        }
        return when (outcome) {
            ManagedTagSave.Duplicate -> "这份清单里已有同名标签，请换个名称。"
            ManagedTagSave.Unavailable -> "清单或标签已不可用，请返回后重试。"
            ManagedTagSave.Unchanged -> null
            ManagedTagSave.Saved -> {
                scope.launch {
                    if (generation != TaskWorkspace.generation.value) return@launch
                    try {
                        requestSync(manual = false)
                        refresh()
                        planning.refresh()
                    } catch (cancelled: CancellationException) {
                        throw cancelled
                    } catch (_: Exception) {
                        Toast.makeText(context, "标签已保存，但列表刷新失败。", Toast.LENGTH_SHORT).show()
                    }
                }
                null
            }
        }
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

    QinghuiTaskLaunchEffect(
        activity = activity,
        launchBlocked = editor.request != null || showQuickAdd,
        onCloseSurfaces = ::closeWidgetLaunchSurfaces,
        onSection = { mainSection = it },
        onTaskTab = { taskTab = it },
        onSelectedDate = { selectedDate = it },
        onCalendarViewMode = { calendarViewMode = it },
        onOpenTaskEditor = { editor.open(it) },
        loadTasks = { repository.all() },
    )

    val calendarRange = remember(selectedDate, calendarViewMode) { calendarVisibleRange(selectedDate, calendarViewMode) }
    LaunchedEffect(mainSection, calendarRange.first, calendarRange.second) {
        if (mainSection != MainSection.Calendar || !httpSettings.isConfigured()) return@LaunchedEffect
        // Wait for the page transition before requesting a window; paging must not trigger a sync storm.
        delay(450)
        runCatching {
            externalCalendarController.syncWindow(
                calendarRange.first.minusMonths(1),
                calendarRange.second.plusMonths(1),
            )
        }
    }
    val externalCalendarTasks = remember(externalCalendarState.events) {
        // External occurrences are projected as read-only tasks for calendar layout only; every
        // mutation path routes them back to the read-only detail sheet.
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
    var matrixSnapshot by remember(workspaceGeneration) { mutableStateOf<MatrixProjectionSnapshot?>(null) }
    val needsMatrix = mainSection == MainSection.Matrix
    LaunchedEffect(needsMatrix, tasks, today, workspaceGeneration) {
        if (!needsMatrix) return@LaunchedEffect
        val previous = matrixSnapshot
        if (previous == null || previous.date != today || previous.sourceTasks != tasks) {
            matrixSnapshot = projectMatrixSnapshot(tasks, today, previous)
        }
    }
    val readyMatrix = matrixSnapshot?.takeIf { it.date == today }
    val matrixProjection = if (needsMatrix) readyMatrix?.displayed.orEmpty() else emptyList()
    fun computeVisibleTasks(
        targetTab: TaskTab,
        pageQuery: String,
        sort: TaskSortMode = TaskSortMode.Date,
        range: Pair<LocalDate, LocalDate> = calendarRange,
    ): List<Task> = visibleTasksForPage(
        targetTab, if (targetTab == TaskTab.Matrix) matrixProjection else workspaceTasks,
        workspaceProjects, workspaceStatuses, currentFilterCriteria, pageQuery, sort,
        range,
        if (targetTab == TaskTab.Matrix) matrixCategoryIds else calendarCategoryIds,
        if (targetTab == TaskTab.Matrix) matrixProjectId else calendarFilterProject,
        if (targetTab == TaskTab.Matrix) matrixTagId else calendarFilterTag,
        externalCalendarTasks, todayPlanTasks,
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
        matrixProjection,
        matrixQuery,
        projects,
        kanbanStatuses,
        categories,
        matrixCategoryIds,
        matrixProjectId,
        matrixTagId,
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
            // Calendar search expands repeats over the visible range; debounce and run it off the
            // main thread so typing never blocks the grid.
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
            // External events have no completion state; open the read-only detail instead.
            requestTaskEdit(task)
            return
        }
        if (task.id in pendingTaskActionIds) return
        completionFeedback.begin()
        pendingTaskActionIds = pendingTaskActionIds + task.id
        val toggleGeneration = workspaceGeneration
        scope.launch {
            var completedTaskForUndo: Task? = null
            try {
                val outcome = taskCommands.toggleCompletion(task, toggleGeneration)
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
                        try {
                            val undo = undoCompletedTask(
                                commands = taskCommands,
                                completedTask = completedTask,
                                generation = toggleGeneration,
                            ) {
                                snackbarHostState.showQhSnackbar("任务已更新，无法撤销。")
                            }
                            if (undo != null) {
                                requestReminderAccess(undo.reminderAccessTasks)
                                refresh()
                                requestSync(manual = false)
                            }
                        } catch (error: Exception) {
                            Toast.makeText(context, "撤销失败：${error.message ?: "请稍后重试"}", Toast.LENGTH_LONG).show()
                        }
                    }
                }
            }
        }
    }

    fun skipRepeatOccurrence(task: Task) {
        if (task.id in pendingTaskActionIds) return
        val generation = workspaceGeneration
        pendingTaskActionIds = pendingTaskActionIds + task.id
        scope.launch {
            try {
                val outcome = taskCommands.skipRepeatOccurrence(task, generation)
                if (outcome.applied) {
                    requestReminderAccess(outcome.reminderAccessTasks)
                }
                refresh()
                if (outcome.applied) requestSync(manual = false)
                Toast.makeText(context, outcome.message.orEmpty(), Toast.LENGTH_SHORT).show()
            } catch (error: Exception) {
                Toast.makeText(context, "跳过失败：${error.message ?: "请稍后重试"}", Toast.LENGTH_LONG).show()
            } finally {
                pendingTaskActionIds = pendingTaskActionIds - task.id
            }
        }
    }

    fun deleteTaskNow(taskToDelete: Task, deleteSeries: Boolean, closeEditor: Boolean) {
        if (taskToDelete.id in pendingTaskActionIds) return
        val generation = workspaceGeneration
        pendingTaskActionIds = pendingTaskActionIds + taskToDelete.id
        scope.launch {
            try {
                val outcome = taskCommands.deleteTask(
                    task = taskToDelete,
                    deleteSeries = deleteSeries,
                    preserveDeleted = s3Settings.isConfigured(),
                    generation = generation,
                )
                if (outcome.applied) {
                    requestReminderAccess(outcome.reminderAccessTasks)
                    if (closeEditor && editor.request?.task?.id == taskToDelete.id) editor.close()
                }
                refresh()
                if (outcome.applied) requestSync(manual = false)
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

    LaunchedEffect(activeFilterId, savedFilters, projectsLoaded) {
        if (!projectsLoaded) return@LaunchedEffect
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
        screen.updateFilters(taskFilterStore.all(), taskFilterStore.hiddenKeys())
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
        // Back priority: transient overlays first, then drawer, then the root section.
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
        // Gestures stay off while any overlay owns the back stack, so a swipe cannot open the drawer
        // underneath a dialog or full-screen child page.
        gesturesEnabled = !organization.selecting && !searchOpen && !agentPageOpen &&
            !settingsShellState.navigation.isOpen &&
            (mainSection != MainSection.Calendar || calendarViewMode in setOf(CalendarViewMode.List, CalendarViewMode.Year)) &&
            !showCompletedTasks &&
            !showManagement && !planning.hasOpenPage && !templates.browsing,
        drawerContent = {
            QinghuiDrawerSheet(
                tasks = tasks,
                categories = categories,
                projects = projects,
                selectedCategory = selectedCategory,
                selectedProjectId = selectedProjectId,
                selectedTab = taskTab,
                savedFilters = savedFilters,
                hiddenFilterKeys = screen.hiddenKeys,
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
        },
        overlay = {
            SettingsShellHost(
                state = settingsShellState,
                appSettings = appSettings,
                appPreferences = appPreferences,
                syncController = syncController,
                syncUi = syncUi,
                s3Settings = s3Settings,
                httpSettings = httpSettings,
                conflictTasks = screen.conflicts,
                projects = projects,
                categories = categories,
                kanbanStatuses = kanbanStatuses,
                externalCalendarController = externalCalendarController,
                coveredByArchive = showCompletedTasks, onOpenCompletedTasks = { showCompletedTasks = true },
                onRefreshConflicts = {
                    screen.reloadConflicts { repository.all(includeDeleted = true).filter { it.hasHttpSyncConflict } }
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
                    hiddenFilterKeys = screen.hiddenKeys,
                    onFilterVisibility = { key, visible ->
                        screen.updateFilters(hidden = taskFilterStore.setVisible(key, visible))
                    },
                    onCreateCategory = { showNewCategory = true },
                    onEditCategory = { editingCategory = it },
                    onDeleteCategory = ::deleteCategory,
                    onSaveTag = ::saveManagedTag,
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
        // Single-tab layouts hide the bottom bar, so the Scaffold must consume the navigation-bar
        // inset itself; multi-tab layouts let the bottom bar handle it.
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
            // Retains every visited section composed; only the selected page is placed and drawn.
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
                    MainSection.Assistant -> Box(Modifier.fillMaxSize()) {
                        AgentPage(
                            composerDrafts = agentComposerDrafts,
                            coveredBySearch = showingSearch,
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
                        if (showingSearch) {
                            Column(Modifier.fillMaxSize()) {
                                PlanningTopBar("搜索", ::closeSearch)
                                SearchInputAndScope(searchText, true, ::updateSearchText, onScope = null)
                                workspaceResults()
                            }
                        }
                    }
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
                        val boardTasks = remember(currentTasks) {
                            currentTasks.distinctBy { it.repeatSeriesId ?: it.id }
                        }
                        val positionKey = listOf(
                            taskTab.name, selectedProjectId, selectedCategory, selectedTagId, selectedFolderId,
                            listDate, activeFilterId, selectedPriority, selectedDateScope.name, query.isNotBlank().toString(),
                        ).joinToString("|")
                        if (projectsLoaded && screen.readFailed && !showWorkspaceResults) {
                            TaskListReadFeedback(
                                hasSnapshot = true,
                                failed = true,
                                refreshing = screen.refreshing,
                                onRetry = ::retryTaskRead,
                            )
                        }
                        if (showWorkspaceResults) workspaceResults() else if (!projectsLoaded) {
                            TaskListReadFeedback(
                                hasSnapshot = false,
                                failed = screen.readFailed,
                                refreshing = screen.refreshing,
                                onRetry = ::retryTaskRead,
                                modifier = Modifier.weight(1f),
                            )
                        } else if (board) {
                            val pendingColumns = planning.overview?.metadataEdits?.firstOrNull {
                                it.key.kind == com.qinghui.tasks.data.OrganizerKind.BoardColumns && it.key.id == boardProject.id
                            }
                            pagePositions.SaveableStateProvider("board|$positionKey") {
                                ProjectBoard(
                                    boardProject, boardTasks, kanbanStatuses, categories, boardMove, ::requestTaskEdit,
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
                            filterActive = matrixFilterActive,
                            onOpenDrawer = drawerNav::open,
                            onToggleSearch = ::toggleSearch,
                            onQueryChange = ::updateSearchText,
                            onOpenFilter = { showCalendarFilter = true },
                            allLists = globalSearch.allLists,
                            onSearchScope = { globalSearch.allLists = it },
                        )
                        if (showWorkspaceResults) workspaceResults() else if (readyMatrix == null) {
                            Box(Modifier.weight(1f).fillMaxSize(), contentAlignment = Alignment.Center) {
                                QhCircularProgressIndicator()
                            }
                        } else pagePositions.SaveableStateProvider("matrix|${query.isNotBlank()}") {
                            MatrixBoard(
                                tasks = currentTasks,
                                contentKey = "$query|$matrixCategoryFilter|$matrixProjectId|$matrixTagId|$matrixPriority",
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
    // Overlays and dialogs are hosted outside the retained pages so they never scroll with content
    // and stay above whichever section is visible.
    TaskOrganizationDialogs(organization, taskPageTasks, projects)
    QhAppearanceScene("timeline") { CalendarSchedulingDialogs(calendarScheduling) }
    QinghuiTaskSortDialogHost(
        visible = showSortOptions,
        scene = sectionScene(MainSection.Tasks),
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
    QinghuiCalendarDatePickerHost(
        visible = showCalendarDatePicker,
        selectedDate = selectedDate,
        onSelect = { selectedDate = it },
        onDismiss = { showCalendarDatePicker = false },
    )

    QinghuiQuickActionHost(
        task = quickActionTask,
        onDismiss = { quickActionTask = null },
        onTogglePinned = ::toggleTaskPinned,
        onEdit = ::requestTaskEdit,
        onSkipOccurrence = ::skipRepeatOccurrence,
        onRequestDelete = { task, series ->
            deleteWholeSeries = series
            taskDeleteCandidate = task
        },
    )

    QinghuiTaskDeleteDialog(
        task = taskDeleteCandidate,
        deleteWholeSeries = deleteWholeSeries,
        onDismiss = { taskDeleteCandidate = null },
        onConfirm = { task, series ->
            taskDeleteCandidate = null
            deleteTaskNow(task, series, closeEditor = false)
        },
    )

    QinghuiRepeatEditChoiceHost(
        occurrence = repeatEditChoice,
        allTasks = tasks,
        onDismiss = { repeatEditChoice = null },
        onOpenEditor = { editor.open(it) },
    )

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
            // Quick add inherits list/category/tag only from the Inbox/Lists contexts; other
            // sections fall back to inbox/"life" so a widget launch never guesses a list.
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
                    val outcome = try {
                        TaskWorkspace.edit(workspaceGeneration) { taskCommands.createTask(task, draft.stagedTags) }
                    } catch (cancelled: CancellationException) {
                        throw cancelled
                    } catch (error: Exception) {
                        Toast.makeText(context, "添加失败：${error.message ?: "请稍后重试"}", Toast.LENGTH_LONG).show()
                        return@launch
                    } finally {
                        quickAddSaving = false
                    }
                    showQuickAdd = false
                    afterTaskSaved(outcome, "已添加任务")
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
        fallbackDate = newTaskDefaultDate,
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
        onSave = { afterTaskSaved(it) },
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
                screen.updateFilters(taskFilterStore.all())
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
        val filtersMatrix = mainSection == MainSection.Matrix
        CalendarFilterSheet(
            categories = categories,
            projects = projects,
            selectedCategoryIds = if (filtersMatrix) matrixCategoryIds else calendarCategoryIds,
            selectedProjectId = if (filtersMatrix) matrixProjectId else calendarProjectId,
            selectedTagId = if (filtersMatrix) matrixTagId else calendarTagId,
            matrixPriority = matrixPriority.takeIf { filtersMatrix },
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
                if (filtersMatrix) {
                    matrixCategoryFilter = normalizedCategories.joinToString(",")
                    matrixProjectId = projectId
                    matrixTagId = tagId
                } else {
                    calendarCategoryFilter = normalizedCategories.joinToString(",")
                    calendarProjectId = projectId
                    calendarTagId = tagId
                }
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
                categoryStore.save(updatedCategories, markDirty = true)
                screen.updateCategories(updatedCategories.filter { it.deletedAt == null })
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
                screen.updateCategories(categoryStore.active())
                editingCategory = null
                requestSync(manual = false)
                Toast.makeText(context, "分类已更新", Toast.LENGTH_SHORT).show()
            },
        )
    }

    }
    }
}

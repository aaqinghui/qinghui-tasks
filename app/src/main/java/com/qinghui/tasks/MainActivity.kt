package com.qinghui.tasks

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
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import com.qinghui.tasks.design.QhIcons as Icons
import com.qinghui.tasks.design.QhAlertDialog as AlertDialog
import com.qinghui.tasks.design.QhButton as Button
import com.qinghui.tasks.design.QhDrawer
import com.qinghui.tasks.design.QhCalendarPageHeader
import com.qinghui.tasks.design.QhEditCategoryDialog
import com.qinghui.tasks.design.QhEditProjectDialog
import com.qinghui.tasks.design.QhNewCategoryDialog
import com.qinghui.tasks.design.QhNewProjectDialog
import androidx.compose.material3.ExperimentalMaterial3Api
import com.qinghui.tasks.design.QhFloatingActionButton as FloatingActionButton
import com.qinghui.tasks.design.QhIcon as Icon
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SnackbarDuration
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.SnackbarResult
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import com.qinghui.tasks.design.QhTextButton as TextButton
import com.qinghui.tasks.design.QhSnackbarHost
import androidx.compose.material3.DrawerValue
import androidx.compose.material3.ModalDrawerSheet
import androidx.compose.material3.ModalNavigationDrawer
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
import androidx.compose.ui.graphics.Color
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
import com.qinghui.tasks.data.dayPlanItems
import com.qinghui.tasks.data.SavedTaskFilter
import com.qinghui.tasks.data.TaskCategory
import com.qinghui.tasks.data.TaskKanbanStatus
import com.qinghui.tasks.data.TaskFilterCriteria
import com.qinghui.tasks.data.TaskFilterDateScope
import com.qinghui.tasks.data.matches
import com.qinghui.tasks.data.ProjectTag
import com.qinghui.tasks.data.TaskTagIds
import com.qinghui.tasks.data.TaskPriority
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
import com.qinghui.tasks.sync.SiyuanSettingsStore
import com.qinghui.tasks.sync.S3SettingsStore
import com.qinghui.tasks.sync.HttpSettingsStore
import com.qinghui.tasks.sync.SyncWorkScheduler
import com.qinghui.tasks.sync.SyncController
import com.qinghui.tasks.sync.SyncEvent
import com.qinghui.tasks.sync.TaskCategoryStore
import com.qinghui.tasks.sync.TaskKanbanStatusStore
import com.qinghui.tasks.sync.TaskProjectStore
import com.qinghui.tasks.sync.ProjectFolderStore
import kotlinx.coroutines.launch
import kotlinx.coroutines.delay
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject
import java.time.LocalDate
import java.util.Locale

class MainActivity : ComponentActivity() {
    var pendingTaskId by mutableStateOf<String?>(null)
        private set
    var pendingOccurrenceDate by mutableStateOf("")
        private set
    var pendingQuickAdd by mutableStateOf(false)
        private set
    var pendingQuickAddTitle by mutableStateOf("")
        private set
    var resumeVersion by mutableStateOf(0)
        private set

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        updatePendingTask(intent)
        val appPreferences = AppPreferences(applicationContext)
        setContent {
            val appSettings by appPreferences.settings.collectAsStateWithLifecycle(
                initialValue = AppSettings(),
            )
            QinghuiTheme(
                themeMode = appSettings.themeMode,
                palette = appSettings.themePalette,
                textSize = appSettings.textSize,
                dynamicColor = appSettings.dynamicColor,
            ) {
                QinghuiApp(
                    appPreferences = appPreferences,
                    appSettings = appSettings,
                )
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
    }

    fun clearPendingQuickAdd() {
        pendingQuickAdd = false
        pendingQuickAddTitle = ""
    }

    private fun updatePendingTask(intent: Intent?) {
        pendingTaskId = intent?.getStringExtra(EXTRA_OPEN_TASK_ID)
        pendingOccurrenceDate = intent?.getStringExtra(EXTRA_OPEN_INSTANCE_DATE).orEmpty()
        val sharedText = when (intent?.action) {
            Intent.ACTION_SEND -> intent.getCharSequenceExtra(Intent.EXTRA_TEXT)
            Intent.ACTION_PROCESS_TEXT -> intent.getCharSequenceExtra(Intent.EXTRA_PROCESS_TEXT)
            else -> null
        }?.toString()?.trim()?.take(300).orEmpty()
        pendingQuickAddTitle = sharedText
        pendingQuickAdd = intent?.getBooleanExtra(EXTRA_OPEN_QUICK_ADD, false) == true || sharedText.isNotBlank()
    }

    companion object {
        const val ACTION_TASKS_CHANGED = "com.qinghui.tasks.action.TASKS_CHANGED"
        const val ACTION_REMOTE_SYNC_COMPLETED = "com.qinghui.tasks.action.REMOTE_SYNC_COMPLETED"
        const val EXTRA_OPEN_TASK_ID = "open_task_id"
        const val EXTRA_OPEN_INSTANCE_DATE = "open_instance_date"
        const val EXTRA_OPEN_QUICK_ADD = "open_quick_add"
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
    val initialUiState = remember { uiStateStore.load() }
    val workspaceGeneration by TaskWorkspace.generation.collectAsStateWithLifecycle()
    val repository = remember { TaskRepository(context) }
    val taskCommands = remember(repository) { TaskCommandCoordinator(context, repository) }
    val settings = remember { SiyuanSettingsStore(context) }
    val s3Settings = remember { S3SettingsStore(context) }
    val httpSettings = remember { HttpSettingsStore(context) }
    val categoryStore = remember { TaskCategoryStore(context) }
    val projectStore = remember { TaskProjectStore(context) }
    val projectFolderStore = remember { ProjectFolderStore(context) }
    val taskFilterStore = remember { TaskFilterStore(context) }
    val kanbanStatusStore = remember { TaskKanbanStatusStore(context) }
    val syncController = remember(
        repository,
        settings,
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
            settings = settings,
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
    fun requestSync(manual: Boolean) = syncController.requestSync(manual)
    val focusManager = LocalFocusManager.current
    val keyboardController = LocalSoftwareKeyboardController.current
    val snackbarHostState = remember { SnackbarHostState() }
    val scope = rememberCoroutineScope()
    var tasks by remember { mutableStateOf<List<Task>>(emptyList()) }
    var categories by remember { mutableStateOf(categoryStore.active()) }
    var projects by remember { mutableStateOf(TaskProject.defaultProjects) }
    var organizerRefresh by remember { mutableStateOf(0) }
    var projectFolders by remember { mutableStateOf(projectFolderStore.all()) }
    var savedFilters by remember { mutableStateOf(taskFilterStore.all()) }
    var kanbanStatuses by remember { mutableStateOf(TaskKanbanStatus.defaultStatuses) }
    var conflictTasks by remember { mutableStateOf<List<Task>>(emptyList()) }
    var taskTab by rememberSaveable {
        mutableStateOf(restoredTaskTab(initialUiState.tab))
    }
    var mainSection by rememberSaveable {
        mutableStateOf(restoredMainSection(initialUiState.section))
    }
    val visibleMainSections = remember(appSettings.mainTabs) {
        visibleMainSections(appSettings.mainTabs)
    }
    val rootMainSection = rootMainSection(visibleMainSections)
    LaunchedEffect(visibleMainSections) {
        mainSection = normalizedMainSection(mainSection, visibleMainSections)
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
    var showQuickAdd by remember { mutableStateOf(false) }
    var quickAddSaving by remember { mutableStateOf(false) }
    var quickAddTitle by rememberSaveable { mutableStateOf("") }
    var showEditor by remember { mutableStateOf(false) }
    var editorSaving by remember { mutableStateOf(false) }
    var editingTask by remember { mutableStateOf<Task?>(null) }
    var editorInitialTitle by remember { mutableStateOf("") }
    var editorInitialNote by remember { mutableStateOf("") }
    var editorDefaultDueDate by remember { mutableStateOf("") }
    var editorDefaultDueTime by remember { mutableStateOf("") }
    var editorDefaultEndDate by remember { mutableStateOf("") }
    var editorDefaultEndTime by remember { mutableStateOf("") }
    var editorDefaultRepeatJson by remember { mutableStateOf("") }
    var editorDefaultChecklistItemsJson by remember { mutableStateOf("") }
    var editorDefaultReminderTimesJson by remember { mutableStateOf("") }
    var editorDefaultProjectId by remember { mutableStateOf("") }
    var editorDefaultCategoryId by remember { mutableStateOf("") }
    var editorDefaultTagIdsJson by remember { mutableStateOf("") }
    var editorDefaultPriority by remember { mutableStateOf(TaskPriority.NONE) }
    var editorSession by remember { mutableStateOf(0) }
    var repeatEditChoice by remember { mutableStateOf<Task?>(null) }
    var quickActionTask by remember { mutableStateOf<Task?>(null) }
    var taskDeleteCandidate by remember { mutableStateOf<Task?>(null) }
    var deleteWholeSeries by remember { mutableStateOf(false) }
    var showManagement by remember { mutableStateOf(false) }
    var showCompletedTasks by rememberSaveable { mutableStateOf(false) }
    var showNewProject by remember { mutableStateOf(false) }
    var showNewCategory by remember { mutableStateOf(false) }
    var editingProject by remember { mutableStateOf<TaskProject?>(null) }
    var editingCategory by remember { mutableStateOf<TaskCategory?>(null) }
    var searchOpen by remember(workspaceGeneration) { mutableStateOf(false) }
    var searchText by rememberSaveable(workspaceGeneration) { mutableStateOf("") }
    val globalSearch = rememberGlobalTaskSearch(workspaceGeneration)
    val globalSearchVisible = searchOpen && globalSearch.allLists
    val query = searchText.takeIf { searchOpen && !globalSearchVisible }.orEmpty()
    val pagePositions = key(workspaceGeneration) { rememberSaveableStateHolder() }
    var selectedCategory by rememberSaveable { mutableStateOf(initialUiState.selectedCategory) }
    var selectedTagId by rememberSaveable { mutableStateOf(initialUiState.selectedTagId) }
    var selectedProjectId by rememberSaveable { mutableStateOf(initialUiState.selectedProjectId) }
    var selectedFolderId by rememberSaveable { mutableStateOf(initialUiState.selectedFolderId) }
    var selectedPriority by rememberSaveable { mutableStateOf("全部") }
    var selectedDateScope by rememberSaveable { mutableStateOf(TaskFilterDateScope.All) }
    var includeCompletedFilter by rememberSaveable { mutableStateOf(false) }
    var activeFilterId by rememberSaveable { mutableStateOf("") }
    var showTaskFilter by remember { mutableStateOf(false) }
    var showCalendarFilter by remember { mutableStateOf(false) }
    var showNewFilter by remember { mutableStateOf(false) }
    var editingFilter by remember { mutableStateOf<SavedTaskFilter?>(null) }
    var calendarCategoryFilter by rememberSaveable { mutableStateOf(initialUiState.calendarCategoryFilter) }
    var calendarProjectId by rememberSaveable { mutableStateOf(initialUiState.calendarProjectId) }
    var calendarTagId by rememberSaveable { mutableStateOf(initialUiState.calendarTagId) }
    var pendingTaskActionIds by remember { mutableStateOf<Set<String>>(emptySet()) }
    var bulkTaskActionInFlight by remember { mutableStateOf(false) }

    Box(Modifier.fillMaxSize()) {
    LaunchedEffect(activity?.pendingQuickAdd, activity?.pendingQuickAddTitle) {
        if (activity?.pendingQuickAdd == true) {
            quickAddTitle = activity.pendingQuickAddTitle
            showQuickAdd = true
            activity.clearPendingQuickAdd()
        }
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
        calendarCategoryFilter,
        calendarProjectId,
        calendarTagId,
    ) {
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
            ),
        )
    }

    LaunchedEffect(taskTab, categories, projects, projectFolders, selectedCategory, selectedTagId, selectedProjectId, selectedFolderId) {
        if (selectedCategory != "全部" && categories.none { it.id == selectedCategory }) selectedCategory = "全部"
        if (selectedProjectId != "全部" && projects.none { it.id == selectedProjectId }) selectedProjectId = "全部"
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
    val calendarFilterActive = calendarCategoryIds.isNotEmpty() ||
        calendarProjectId != "全部" ||
        calendarTagId != "全部"
    LaunchedEffect(categories, projects, calendarCategoryFilter, calendarProjectId, calendarTagId) {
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

    suspend fun refresh() {
        val rows = repository.all(includeDeleted = true)
        tasks = rows.filterNot { it.deleted }
        conflictTasks = rows.filter { it.hasAnySyncConflict }
        categories = categoryStore.active()
        val (workProjects, workColumns) = withContext(Dispatchers.IO) { projectStore.all() to kanbanStatusStore.all() }
        projects = workProjects
        kanbanStatuses = workColumns
        projectFolders = projectFolderStore.all()
        savedFilters = taskFilterStore.all()
        externalCalendarController.refresh()
    }

    val templates = remember(workspaceGeneration) { TemplateNavigation() }
    var boards by rememberSaveable(workspaceGeneration) { mutableStateOf(arrayListOf<String>()) }
    val planning = rememberPlanningUiState(workspaceGeneration, activity?.resumeVersion ?: 0) {
        refresh()
        requestSync(manual = false)
    }
    LaunchedEffect(planning, organizerRefresh) { planning.refresh() }

    LaunchedEffect(activity?.resumeVersion) {
        if ((activity?.resumeVersion ?: 0) > 1) {
            syncController.clearInvalidatedSessionIfNeeded()
            refresh()
            syncController.requestSync(manual = false)
        }
    }

    LaunchedEffect(Unit) {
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
    DisposableEffect(context) {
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

    LaunchedEffect(syncController) {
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

    fun openEditor(task: Task?) {
        editorSaving = false
        editingTask = task
        editorInitialTitle = task?.title.orEmpty()
        editorInitialNote = task?.note.orEmpty()
        editorDefaultDueDate = task?.dueDate.orEmpty()
        editorDefaultDueTime = task?.dueTime.orEmpty()
        editorDefaultEndDate = task?.endDate.orEmpty()
        editorDefaultEndTime = task?.endTime.orEmpty()
        editorDefaultRepeatJson = task?.repeatJson.orEmpty()
        editorDefaultChecklistItemsJson = task?.checklistItemsJson.orEmpty()
        editorDefaultReminderTimesJson = ""
        editorDefaultProjectId = ""
        editorDefaultCategoryId = ""
        editorDefaultTagIdsJson = ""
        editorDefaultPriority = TaskPriority.NONE
        editorSession++
        showEditor = true
    }

    fun requestTaskEdit(task: Task) {
        if (isExternalCalendarTask(task)) {
            externalCalendarController.selectEventForTask(task.id)
            return
        }
        if (task.repeatSeriesId != null && task.repeatInstanceDate != null) repeatEditChoice = task
        else openEditor(task)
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
        projects = projects.map { if (it.id == project.id) updated else it }
        projectStore.save(projects)
        if (updated.archived && selectedProjectId == project.id) selectedProjectId = "全部"
        requestSync(manual = false)
        Toast.makeText(context, if (updated.archived) "清单已归档，任务仍保留" else "清单已恢复", Toast.LENGTH_SHORT).show()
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
        categoryStore.save(allCategories)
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

    LaunchedEffect(activity?.pendingTaskId, activity?.pendingOccurrenceDate) {
        val taskId = activity?.pendingTaskId ?: return@LaunchedEffect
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
            openEditor(task)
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
    val activeSavedFilter = savedFilters.firstOrNull { it.id == activeFilterId }
    val currentFilterCriteria = TaskFilterCriteria(
        projectId = selectedProjectId,
        categoryId = selectedCategory,
        tagId = selectedTagId,
        priority = selectedPriority,
        dateScope = selectedDateScope,
        includeCompleted = includeCompletedFilter,
    )
    val manualSortProject = manualSortProjectId(taskTab, selectedProjectId, activeSavedFilter != null)
    val taskPageSort = if (manualSortProject != null && manualSortProject in manualSortProjects) TaskSortMode.Manual else taskSortMode
    val todayPlanData = planning.overview?.dayPlan?.snapshot?.data
    val todayPlanTasks = remember(tasks, todayPlanData) {
        val items = todayPlanData?.let { JSONObject(it).dayPlanItems() }.orEmpty()
        if (items.isEmpty()) emptyList() else {
            val taskById = tasks.associateBy { it.id }
            items.mapNotNull { it.resolve(taskById) }
        }
    }
    fun computeVisibleTasks(targetTab: TaskTab, sort: TaskSortMode = TaskSortMode.Date): List<Task> = visibleTasksForPage(
        targetTab, tasks, projects, kanbanStatuses, currentFilterCriteria, query, sort,
        calendarRange, calendarCategoryIds, calendarProjectId, calendarTagId, externalCalendarTasks, todayPlanTasks,
    )
    val taskPageTasks = remember(
        tasks,
        todayPlanTasks,
        planning.today,
        taskTab,
        query,
        selectedCategory,
        selectedTagId,
        selectedProjectId,
        selectedPriority,
        selectedDateScope,
        includeCompletedFilter,
        activeSavedFilter,
        selectedFolderId,
        selectedDate,
        calendarViewMode,
        taskSortMode,
        taskPageSort,
        projects,
        projectFolders,
        kanbanStatuses,
        categories,
    ) {
        if (activeSavedFilter != null) {
            visibleTasksForSavedFilter(tasks, projects, kanbanStatuses, activeSavedFilter.criteria, query, taskSortMode)
        } else {
            computeVisibleTasks(taskTab, taskPageSort)
        }
    }
    val actualToday = planning.today.toString()
    val todayOverdueTasks = remember(
        tasks,
        actualToday,
        selectedCategory,
        selectedProjectId,
        selectedTagId,
        selectedPriority,
        selectedDateScope,
        activeSavedFilter,
        todayPlanTasks,
    ) {
        val today = LocalDate.parse(actualToday)
        val plannedIds = todayPlanTasks.mapTo(hashSetOf()) { it.id }
        overdueTaskOccurrences(tasks, actualToday).filter { task ->
            task.id !in plannedIds && (selectedCategory == "全部" || task.categoryId == selectedCategory) &&
                (selectedProjectId == "全部" || task.projectId == selectedProjectId) &&
                (selectedTagId == "全部" || selectedTagId in task.tagIds) &&
                (selectedPriority == "全部" || task.priority.wireValue == selectedPriority) &&
                selectedDateScope.matches(task, today) &&
                (activeSavedFilter == null || activeSavedFilter.criteria.matches(task, today))
        }
    }
    val matrixPageTasks = remember(
        tasks,
        query,
        projects,
        kanbanStatuses,
        categories,
        calendarCategoryIds,
        calendarProjectId,
        calendarTagId,
    ) {
        computeVisibleTasks(TaskTab.Matrix)
    }
    val calendarPageTasks = remember(
        tasks,
        externalCalendarTasks,
        query,
        selectedDate,
        calendarViewMode,
        projects,
        kanbanStatuses,
        categories,
        calendarCategoryIds,
        calendarProjectId,
        calendarTagId,
        appSettings.completedTasksMode,
    ) {
        computeVisibleTasks(TaskTab.Calendar).filter {
            appSettings.completedTasksMode != CompletedTasksMode.Hide || !it.completed
        }
    }
    fun toggleTaskCompletion(task: Task) {
        if (isExternalCalendarTask(task)) {
            requestTaskEdit(task)
            return
        }
        if (task.id in pendingTaskActionIds) return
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
                snackbarHostState.currentSnackbarData?.dismiss()
                val result = snackbarHostState.showSnackbar(
                    message = "已完成「${completedTask.title}」",
                    actionLabel = "撤销",
                    withDismissAction = true,
                    duration = SnackbarDuration.Short,
                )
                if (result == SnackbarResult.ActionPerformed) {
                    toggleTaskCompletion(completedTask)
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
                )
                requestReminderAccess(outcome.reminderAccessTasks)
                if (closeEditor && editingTask?.id == taskToDelete.id) {
                    showEditor = false
                    editingTask = null
                    editorInitialNote = ""
                    editorDefaultDueDate = ""
                    editorDefaultDueTime = ""
                    editorDefaultEndDate = ""
                    editorDefaultEndTime = ""
                    editorDefaultRepeatJson = ""
                    editorDefaultChecklistItemsJson = ""
                    editorDefaultReminderTimesJson = ""
                    editorDefaultProjectId = ""
                    editorDefaultCategoryId = ""
                    editorDefaultTagIdsJson = ""
                    editorDefaultPriority = TaskPriority.NONE
                }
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

    fun openNewTaskAt(date: String, time: String) {
        editingTask = null
        editorInitialTitle = ""
        editorInitialNote = ""
        editorDefaultDueDate = date
        editorDefaultDueTime = time
        editorDefaultEndDate = ""
        editorDefaultEndTime = ""
        editorDefaultRepeatJson = ""
        editorDefaultChecklistItemsJson = ""
        editorDefaultReminderTimesJson = ""
        editorDefaultProjectId = ""
        editorDefaultCategoryId = ""
        editorDefaultTagIdsJson = ""
        editorDefaultPriority = TaskPriority.NONE
        editorSession++
        showEditor = true
    }

    fun closeSearch() {
        searchOpen = false
        searchText = ""
        globalSearch.close()
        focusManager.clearFocus(force = true)
        keyboardController?.hide()
    }

    fun navigateToSection(section: MainSection) {
        if (searchOpen) closeSearch()
        mainSection = section
    }

    fun navigateToTaskTab(destination: TaskTab) {
        if (searchOpen) closeSearch()
        activeFilterId = ""
        if (destination == TaskTab.Today) selectedDate = Task.today()
        taskTab = destination
        mainSection = MainSection.Tasks
    }

    fun openList(projectId: String, tagId: String = "全部") {
        selectedProjectId = projectId
        selectedFolderId = "全部"
        selectedCategory = "全部"
        selectedTagId = tagId
        selectedPriority = "全部"
        selectedDateScope = TaskFilterDateScope.All
        includeCompletedFilter = false
        navigateToTaskTab(if (projectId == "inbox") TaskTab.Inbox else TaskTab.Lists)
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
        mainSection = mainSection,
        rootMainSection = rootMainSection,
        taskTab = taskTab,
    )
    BackHandler(enabled = backState.hasNestedNavigation) {
        when (backState.backAction) {
            ShellBackAction.CloseCompletedTasks -> showCompletedTasks = false
            ShellBackAction.NavigateSettingsBack ->
                settingsShellState.dispatch(SettingsNavigationAction.Back)
            ShellBackAction.CloseManagement -> {
                showManagement = false
                scope.launch { drawerState.open() }
            }
            ShellBackAction.CloseSearch -> closeSearch()
            ShellBackAction.CloseDrawer -> scope.launch { drawerState.close() }
            ShellBackAction.ReturnToRootSection -> mainSection = rootMainSection
            ShellBackAction.ResetTaskTab -> taskTab = TaskTab.Today
            null -> Unit
        }
    }
    BackHandler(enabled = globalSearch.origin != null && !searchOpen && !drawerVisible &&
        !organization.selecting && !showManagement && !settingsShellState.navigation.isOpen && !showCompletedTasks) {
        globalSearch.origin?.let { origin ->
            mainSection = origin.section
            taskTab = origin.tab
            selectedProjectId = origin.criteria.projectId
            selectedCategory = origin.criteria.categoryId
            selectedTagId = origin.criteria.tagId
            selectedPriority = origin.criteria.priority
            selectedDateScope = origin.criteria.dateScope
            includeCompletedFilter = origin.criteria.includeCompleted
            selectedFolderId = origin.folderId
            activeFilterId = origin.filterId
            globalSearch.origin = null
            searchOpen = true
        }
    }
    BackHandler(enabled = organization.selecting, onBack = organization::exit)
    ModalNavigationDrawer(
        drawerState = drawerState,
        gesturesEnabled = !organization.selecting && !searchOpen &&
            !settingsShellState.navigation.isOpen &&
            !showCompletedTasks &&
            !showManagement && !planning.showTodayPlan && !templates.browsing,
        drawerContent = {
            ModalDrawerSheet(
                modifier = Modifier
                    .width(328.dp)
                    .fillMaxHeight(),
                windowInsets = WindowInsets(0, 0, 0, 0),
                drawerContainerColor = Surface,
                drawerContentColor = Ink,
                drawerShape = RoundedCornerShape(topEnd = 24.dp, bottomEnd = 24.dp),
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
                    activeFilterId = activeFilterId,
                    taskRoutesActive = mainSection == MainSection.Tasks,
                    onNavigate = { destination ->
                        if (destination == TaskTab.Lists) {
                            selectedProjectId = "全部"
                            selectedFolderId = "全部"
                            selectedCategory = "全部"
                            selectedTagId = "全部"
                            selectedPriority = "全部"
                            selectedDateScope = TaskFilterDateScope.All
                            includeCompletedFilter = false
                        }
                        navigateToTaskTab(destination)
                        scope.launch { drawerState.close() }
                    },
                    onSelectCategory = { categoryId ->
                        selectedCategory = categoryId
                        selectedTagId = "全部"
                        selectedProjectId = "全部"
                        selectedPriority = "全部"
                        selectedDateScope = TaskFilterDateScope.All
                        includeCompletedFilter = false
                        navigateToTaskTab(TaskTab.Inbox)
                        scope.launch { drawerState.close() }
                    },
                    onSelectProject = { projectId ->
                        openList(projectId)
                        scope.launch { drawerState.close() }
                    },
                    onSearch = { searchOpen = true; scope.launch { drawerState.close() } },
                    onManage = {
                        showManagement = true
                        scope.launch { drawerState.close() }
                    },
                    onSelectFilter = { filter ->
                        activeFilterId = filter.id
                        selectedProjectId = filter.criteria.projectId
                        selectedCategory = filter.criteria.categoryId
                        selectedTagId = filter.criteria.tagId
                        selectedPriority = filter.criteria.priority
                        selectedDateScope = filter.criteria.dateScope
                        includeCompletedFilter = filter.criteria.includeCompleted
                        taskTab = TaskTab.Lists
                        mainSection = MainSection.Tasks
                        scope.launch { drawerState.close() }
                    },
                    onShowCompleted = {
                        showCompletedTasks = true
                        scope.launch { drawerState.close() }
                    },
                    onSettings = {
                        settingsShellState.dispatch(SettingsNavigationAction.OpenSettings)
                        scope.launch { drawerState.close() }
                    },
                    )
                }
            }
        },
    ) {
    Scaffold(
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
            } else if (visibleMainSections.size > 1) {
                QhBottomBar(
                    items = visibleMainSections.map { section ->
                        QhBottomBarItem(
                            value = section,
                            label = section.title,
                            icon = when (section) {
                                MainSection.Tasks -> Icons.Outlined.Checklist
                                MainSection.Matrix -> Icons.Outlined.GridView
                                MainSection.Calendar -> Icons.Outlined.CalendarMonth
                            },
                            testTag = "nav-${section.name}",
                        )
                    },
                    selected = mainSection,
                    onSelect = ::navigateToSection,
                )
            }
        },
        floatingActionButton = {
            if (!organization.selecting && (mainSection != MainSection.Calendar || !calendarDayExpanded)) {
                FloatingActionButton(
                    onClick = {
                        quickAddTitle = ""
                        quickAddSaving = false
                        showQuickAdd = true
                    },
                    containerColor = Blue,
                    contentColor = Color.White,
                    shape = CircleShape,
                ) {
                    Icon(Icons.Filled.Add, contentDescription = "添加任务")
                }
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
                    !planning.showTodayPlan && !templates.browsing &&
                    !searchOpen &&
                    !drawerVisible,
            ) { activeSection ->
                val currentTasks = when (activeSection) {
                    MainSection.Tasks -> taskPageTasks
                    MainSection.Matrix -> matrixPageTasks
                    MainSection.Calendar -> calendarPageTasks
                }
                when (activeSection) {
                    MainSection.Tasks -> {
                    Column(Modifier.fillMaxSize()) {
                        if (organization.selecting) {
                            TaskOrganizationHeader(organization.selected.size, organization::exit)
                        } else {
                            TaskPageHeader(
                                currentTab = taskTab,
                                title = if (query.isNotBlank()) {
                                    "搜索"
                                } else {
                                    activeSavedFilter?.name
                                        ?: taskPageTitle(taskTab, selectedProjectId, projects)
                                },
                                pendingCount = currentTasks.count { !it.completed } +
                                    if (taskTab == TaskTab.Today) todayOverdueTasks.size else 0,
                                filterSummary = (activeSavedFilter?.criteria ?: currentFilterCriteria)
                                    .summary(projects, categories, taskFilterTags),
                                filterActive = activeSavedFilter != null ||
                                    currentFilterCriteria != TaskFilterCriteria(),
                                query = query,
                                searchOpen = searchOpen && !globalSearchVisible && mainSection == activeSection && !drawerVisible,
                                sortMode = taskPageSort.takeIf { manualSortProject != null },
                                onOpenDrawer = { scope.launch { drawerState.open() } },
                                onOpenFilter = { showTaskFilter = true },
                                onToggleSearch = {
                                    if (searchOpen) closeSearch() else searchOpen = true
                                },
                                onQueryChange = { searchText = it },
                                onShowSort = { showSortOptions = true },
                                onGlobalSearch = { globalSearch.allLists = true },
                                onStartSelection = if (currentTasks.isNotEmpty() ||
                                    (taskTab == TaskTab.Today && todayOverdueTasks.isNotEmpty())
                                ) ({
                                    focusManager.clearFocus(force = true)
                                    keyboardController?.hide()
                                    organization.start()
                                }) else null,
                            )
                        }
                        if (taskTab == TaskTab.Today && !searchOpen && !organization.selecting) {
                            com.qinghui.tasks.design.QhTextButton(onClick = { planning.showTodayPlan = true }) { Text("安排今天") }
                        }
                        val ordinaryList = taskTab == TaskTab.Lists && !searchOpen && !organization.selecting && activeSavedFilter == null
                        val boardProject = projects.firstOrNull { ordinaryList && it.id == selectedProjectId && !it.archived }
                        val board = boardProject != null && boardProject.id in boards
                        if (ordinaryList) {
                            ListPlanningActions(boardProject, { templates.browsing = true }, { templates.sourceProject = it }) {
                                boardProject?.let { project ->
                                    ProjectModeControl(board) { show ->
                                        boards = ArrayList(if (show) boards + project.id else boards - project.id)
                                    }
                                }
                            }
                        }
                        val positionKey = listOf(
                            taskTab.name, selectedProjectId, selectedCategory, selectedTagId, selectedFolderId,
                            selectedDate, activeFilterId, selectedPriority, selectedDateScope.name, query.isNotBlank().toString(),
                        ).joinToString("|")
                        if (board && boardProject != null) {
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
                            TaskPageContent(
                                currentTab = taskTab,
                                currentTasks = currentTasks,
                                overdueTasks = if (taskTab == TaskTab.Today) todayOverdueTasks else emptyList(),
                                selectedDate = selectedDate,
                                categories = categories,
                                projects = projects,
                                kanbanStatuses = kanbanStatuses,
                                query = query,
                                completedMode = appSettings.completedTasksMode,
                                sectionTitleOverride = activeSavedFilter?.name,
                                filterActive = activeSavedFilter != null,
                                onTaskToggle = ::toggleTaskCompletion,
                                onTaskEdit = ::requestTaskEdit,
                                onTaskQuickActions = ::requestTaskQuickActions,
                                onSkipOccurrence = ::skipRepeatOccurrence,
                                onMoveOverdue = { overdueTasks, targetDate ->
                                    moveOverdueTasks(overdueTasks, LocalDate.parse(targetDate))
                                },
                                modifier = Modifier.weight(1f),
                                organization = organization,
                                onManualReorder = (organization::reorder).takeIf {
                                    taskPageSort == TaskSortMode.Manual && !organization.saving
                                },
                            )
                        }
                    }
                    }
                    MainSection.Matrix -> {
                    Column(Modifier.fillMaxSize()) {
                        MatrixPageHeader(
                            tasks = currentTasks,
                            query = query,
                            searchOpen = searchOpen && !globalSearchVisible && mainSection == activeSection && !drawerVisible,
                            filterActive = calendarFilterActive,
                            onOpenDrawer = { scope.launch { drawerState.open() } },
                            onToggleSearch = {
                                if (searchOpen) closeSearch() else searchOpen = true
                            },
                            onQueryChange = { searchText = it },
                            onOpenFilter = { showCalendarFilter = true },
                            onGlobalSearch = { globalSearch.allLists = true },
                        )
                        pagePositions.SaveableStateProvider("matrix|${query.isNotBlank()}") {
                            MatrixBoard(
                                tasks = currentTasks,
                                contentKey = "$query|$calendarCategoryFilter|$calendarProjectId|$calendarTagId",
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
                            pendingCount = currentTasks.count { !it.completed },
                            searchOpen = searchOpen && !globalSearchVisible && mainSection == activeSection && !drawerVisible,
                            filterActive = calendarFilterActive,
                            onPrevious = { selectedDate = calendarStep(selectedDate, calendarViewMode, -1) },
                            onNext = { selectedDate = calendarStep(selectedDate, calendarViewMode, 1) },
                            onToday = { selectedDate = Task.today() },
                            onPickDate = { showCalendarDatePicker = true },
                            onOpenFilter = { showCalendarFilter = true },
                            onSelectMode = { calendarViewMode = it },
                            onSelectMonthStyle = { calendarMonthStyle = it },
                            onToggleWeekGrid = { calendarWeekGrid = !calendarWeekGrid },
                            onOpenDrawer = { scope.launch { drawerState.open() } },
                            onToggleSearch = {
                                if (searchOpen) closeSearch() else searchOpen = true
                            },
                            searchContent = {
                                HeaderSearchField(
                                    query = query,
                                    onQueryChange = { searchText = it },
                                )
                                SearchScopeControl(allLists = false) { if (it) globalSearch.allLists = true }
                            },
                        )
                        pagePositions.SaveableStateProvider("calendar|${query.isNotBlank()}") {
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
                            query = query,
                            completedMode = appSettings.completedTasksMode,
                            onDateSelect = { selectedDate = it },
                            onYearMonthSelect = {
                                selectedDate = it
                                calendarViewMode = CalendarViewMode.Month
                            },
                            onTaskToggle = ::toggleTaskCompletion,
                            onTaskEdit = ::requestTaskEdit,
                            onTaskQuickActions = ::requestTaskQuickActions,
                            onSkipOccurrence = ::skipRepeatOccurrence,
                            onAddSlot = ::openNewTaskAt,
                            onMonthDayExpansionChanged = { calendarDayExpanded = it },
                            modifier = Modifier.weight(1f),
                            scheduling = calendarScheduling,
                            )
                        }
                    }
                    }
                }
            }
        }
    }
    TaskOrganizationDialogs(organization, taskPageTasks, projects)
    CalendarSchedulingDialogs(calendarScheduling)
    if (showSortOptions) {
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
    if (showCalendarDatePicker) {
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
    }

    if (globalSearchVisible) {
        GlobalTaskSearchScreen(globalSearch, searchText, tasks, projects, kanbanStatuses, { searchText = it }, ::closeSearch,
            onTask = ::requestTaskEdit,
            onProject = { project, tag ->
                val origin = SearchOrigin(mainSection, taskTab, currentFilterCriteria, selectedFolderId, activeFilterId)
                val previousSearch = searchText
                openList(project.id, tag?.id ?: "全部")
                searchText = previousSearch
                globalSearch.allLists = true
                globalSearch.origin = origin
            },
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
                openEditor(occurrence)
            },
            onEditSeries = {
                val series = tasks.firstOrNull { it.id == occurrence.repeatSeriesId }
                repeatEditChoice = null
                openEditor(series)
            },
        )
    }

    if (showQuickAdd) {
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
                        val outcome = taskCommands.createTask(task)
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
                editingTask = null
                editorInitialTitle = draft.title
                editorInitialNote = draft.note
                editorDefaultDueDate = draft.dueDate
                editorDefaultDueTime = draft.dueTime
                editorDefaultEndDate = draft.endDate
                editorDefaultEndTime = draft.endTime
                editorDefaultRepeatJson = draft.repeatJson
                editorDefaultChecklistItemsJson = draft.checklistItemsJson
                editorDefaultReminderTimesJson = draft.reminderTime.takeIf { it.isNotBlank() }?.let { JSONArray().put(it).toString() }.orEmpty()
                editorDefaultProjectId = draft.projectId
                editorDefaultCategoryId = draft.categoryId
                editorDefaultTagIdsJson = draft.tagIdsJson.ifBlank { "[]" }
                editorDefaultPriority = draft.priority
                editorSession++
                showEditor = true
            },
        )
    }

    if (showEditor) key(editorSession) {
        QhTaskEditor(
            initialTask = editingTask,
            saving = editorSaving,
            initialTitle = editorInitialTitle,
            initialNote = editorInitialNote,
            categories = categories,
            kanbanStatuses = kanbanStatuses,
            projects = projects,
            taskOptions = tasks,
            defaultProjectId = editorDefaultProjectId.ifBlank {
                if (mainSection == MainSection.Tasks && taskTab == TaskTab.Lists && selectedProjectId != "全部") {
                    selectedProjectId
                } else {
                    "inbox"
                }
            },
            defaultCategoryId = editorDefaultCategoryId.ifBlank {
                selectedCategory.takeIf {
                    mainSection == MainSection.Tasks && taskTab == TaskTab.Inbox && it != "全部"
                } ?: "life"
            },
            defaultTagIdsJson = editorDefaultTagIdsJson.ifBlank {
                TaskTagIds.encode(
                    selectedTagId.takeIf {
                        mainSection == MainSection.Tasks && taskTab == TaskTab.Inbox && it != "全部"
                    }?.let(::listOf).orEmpty(),
                )
            },
            defaultPriority = editorDefaultPriority,
            defaultDueDate = editorDefaultDueDate.ifBlank {
                when {
                    mainSection == MainSection.Calendar -> selectedDate
                    mainSection == MainSection.Tasks && taskTab == TaskTab.Today -> Task.today()
                    else -> ""
                }
            },
            defaultDueTime = editorDefaultDueTime,
            defaultEndDate = editorDefaultEndDate,
            defaultEndTime = editorDefaultEndTime,
            defaultRepeatJson = editorDefaultRepeatJson,
            defaultChecklistItemsJson = editorDefaultChecklistItemsJson,
            defaultReminderTimesJson = editorDefaultReminderTimesJson,
            onDismiss = {
                if (editorSaving) return@QhTaskEditor
                showEditor = false
                editingTask = null
                editorInitialNote = ""
                editorDefaultDueDate = ""
                editorDefaultDueTime = ""
                editorDefaultEndDate = ""
                editorDefaultEndTime = ""
                editorDefaultRepeatJson = ""
                editorDefaultChecklistItemsJson = ""
                editorDefaultReminderTimesJson = ""
                editorDefaultProjectId = ""
                editorDefaultCategoryId = ""
                editorDefaultTagIdsJson = ""
                editorDefaultPriority = TaskPriority.NONE
            },
            onProjectTagsChanged = ::saveProjectTags,
            onSave = { draft ->
                if (editorSaving) return@QhTaskEditor
                val existing = editingTask
                val hasReminder = draft.time.isNotBlank() || draft.endTime.isNotBlank() ||
                    reminderTimeLabels(draft.reminderTimesJson).isNotEmpty()
                val hasRepeat = runCatching {
                    JSONObject(draft.repeatJson).optBoolean("enabled", false)
                }.getOrDefault(false)
                val taskDate = if (draft.date.isNotBlank()) draft.date else if (hasReminder || hasRepeat) {
                    editorDefaultDueDate.ifBlank { Task.today() }
                } else ""
                val editedTask = existing?.copy(
                    title = draft.title.trim(),
                    note = draft.note.trim(),
                    checklistItemsJson = draft.checklistItemsJson,
                    tagIdsJson = draft.tagIdsJson,
                    dueDate = taskDate,
                    deadlineDate = draft.deadlineDate,
                    dueTime = draft.time,
                    endDate = draft.endDate,
                    endTime = draft.endTime,
                    url = draft.url.trim(),
                    reminderTimesJson = draft.reminderTimesJson,
                    repeatJson = draft.repeatJson,
                    priority = draft.priority,
                    kanbanStatus = draft.kanbanStatus,
                    categoryId = draft.categoryId,
                    projectId = draft.projectId,
                    sortOrder = if (draft.projectId == existing.projectId) existing.sortOrder else 0L,
                    parentId = draft.parentId.takeIf { it.isNotBlank() },
                    completed = draft.completed,
                    updatedAt = System.currentTimeMillis(),
                    dirty = true,
                ) ?: Task(
                    title = draft.title.trim(), note = draft.note.trim(),
                    checklistItemsJson = draft.checklistItemsJson, tagIdsJson = draft.tagIdsJson,
                    dueDate = taskDate, dueTime = draft.time, deadlineDate = draft.deadlineDate,
                    endDate = draft.endDate, endTime = draft.endTime, url = draft.url.trim(),
                    kanbanStatus = draft.kanbanStatus,
                    reminderTimesJson = draft.reminderTimesJson, repeatJson = draft.repeatJson,
                    priority = draft.priority, categoryId = draft.categoryId, projectId = draft.projectId,
                    parentId = draft.parentId.takeIf { it.isNotBlank() },
                    completed = draft.completed,
                )
                var savedTask = if (existing?.repeatSeriesId != null && existing.repeatInstanceDate != null) {
                    val series = tasks.firstOrNull { it.id == existing.repeatSeriesId }
                    series?.withRepeatInstanceEdits(existing.repeatInstanceDate, editedTask)
                } else editedTask
                if (savedTask != null && existing?.repeatInstanceDate != null &&
                    draft.completed != existing.completed
                ) {
                    savedTask = savedTask.withRepeatInstanceCompletion(
                        existing.repeatInstanceDate,
                        draft.completed,
                    )
                }
                if (savedTask == null) {
                    Toast.makeText(context, "找不到重复任务系列，请重新打开任务", Toast.LENGTH_LONG).show()
                } else {
                    editorSaving = true
                    scope.launch {
                        try {
                            val outcome = taskCommands.updateTask(savedTask)
                            requestReminderAccess(outcome.reminderAccessTasks)
                            refresh()
                            requestSync(manual = false)
                            showEditor = false
                            editingTask = null
                            editorInitialNote = ""
                            editorDefaultDueDate = ""
                            editorDefaultDueTime = ""
                            editorDefaultEndDate = ""
                            editorDefaultEndTime = ""
                            editorDefaultRepeatJson = ""
                            editorDefaultChecklistItemsJson = ""
                            editorDefaultReminderTimesJson = ""
                            editorDefaultProjectId = ""
                            editorDefaultCategoryId = ""
                            editorDefaultTagIdsJson = ""
                            editorDefaultPriority = TaskPriority.NONE
                        } catch (error: Exception) {
                            Toast.makeText(context, "保存失败：${error.message ?: "请稍后重试"}", Toast.LENGTH_LONG).show()
                        } finally {
                            editorSaving = false
                        }
                    }
                }
            },
            onDelete = { taskToDelete ->
                if (editorSaving) return@QhTaskEditor
                deleteTaskNow(taskToDelete, deleteSeries = false, closeEditor = true)
            },
        )
    }

    if (showTaskFilter) {
        TaskFilterSheet(
            criteria = currentFilterCriteria,
            activeFilter = activeSavedFilter,
            projects = projects,
            categories = categories,
            tagOptions = taskFilterTags,
            showSave = false,
            onDismiss = { showTaskFilter = false },
            onApply = { criteria ->
                activeFilterId = ""
                selectedProjectId = criteria.projectId
                selectedCategory = criteria.categoryId
                selectedTagId = criteria.tagId
                selectedPriority = criteria.priority
                selectedDateScope = criteria.dateScope
                includeCompletedFilter = criteria.includeCompleted
                showTaskFilter = false
            },
            onSave = { name, criteria ->
                val filter = SavedTaskFilter(name = name, criteria = criteria)
                taskFilterStore.upsert(filter)
                savedFilters = taskFilterStore.all()
                activeFilterId = filter.id
                selectedProjectId = criteria.projectId
                selectedCategory = criteria.categoryId
                selectedTagId = criteria.tagId
                selectedPriority = criteria.priority
                selectedDateScope = criteria.dateScope
                includeCompletedFilter = criteria.includeCompleted
                showTaskFilter = false
            },
            onDelete = activeSavedFilter?.let {
                {
                    taskFilterStore.delete(it)
                    savedFilters = taskFilterStore.all()
                    activeFilterId = ""
                    selectedProjectId = "全部"
                    selectedCategory = "全部"
                    selectedTagId = "全部"
                    selectedPriority = "全部"
                    selectedDateScope = TaskFilterDateScope.All
                    includeCompletedFilter = false
                    showTaskFilter = false
                }
            },
        )
    }
    if (showCalendarFilter) {
        CalendarFilterSheet(
            categories = categories,
            projects = projects,
            selectedCategoryIds = calendarCategoryIds,
            selectedProjectId = calendarProjectId,
            selectedTagId = calendarTagId,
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
    if (showNewFilter) {
        TaskFilterSheet(
            criteria = TaskFilterCriteria(),
            activeFilter = null,
            projects = projects,
            categories = categories,
            tagOptions = taskFilterTags,
            showSave = true,
            onDismiss = { showNewFilter = false },
            onApply = { },
            onSave = { name, criteria ->
                val filter = SavedTaskFilter(name = name, criteria = criteria)
                taskFilterStore.upsert(filter)
                savedFilters = taskFilterStore.all()
                activeFilterId = filter.id
                selectedProjectId = criteria.projectId
                selectedCategory = criteria.categoryId
                selectedTagId = criteria.tagId
                selectedPriority = criteria.priority
                selectedDateScope = criteria.dateScope
                includeCompletedFilter = criteria.includeCompleted
                taskTab = TaskTab.Lists
                mainSection = MainSection.Tasks
                showNewFilter = false
            },
            onDelete = null,
        )
    }
    editingFilter?.let { filter ->
        TaskFilterSheet(
            criteria = filter.criteria,
            activeFilter = filter,
            projects = projects,
            categories = categories,
            tagOptions = taskFilterTags,
            showSave = true,
            onDismiss = { editingFilter = null },
            onApply = { },
            onSave = { name, criteria ->
                val updated = filter.copy(
                    name = name,
                    criteria = criteria,
                    updatedAt = System.currentTimeMillis(),
                    version = filter.version + 1,
                )
                taskFilterStore.upsert(updated)
                savedFilters = taskFilterStore.all()
                if (activeFilterId == filter.id) activeFilterId = updated.id
                editingFilter = null
            },
            onDelete = {
                taskFilterStore.delete(filter)
                savedFilters = taskFilterStore.all()
                if (activeFilterId == filter.id) activeFilterId = ""
                editingFilter = null
            },
        )
    }
    SettingsShellHost(
        state = settingsShellState,
        appSettings = appSettings,
        appPreferences = appPreferences,
        syncController = syncController,
        syncUi = syncUi,
        siyuanSettings = settings,
        s3Settings = s3Settings,
        httpSettings = httpSettings,
        conflictTasks = conflictTasks,
        externalCalendarController = externalCalendarController,
        onOpenCompletedTasks = { showCompletedTasks = true },
        onRefreshConflicts = {
            conflictTasks = repository.all(includeDeleted = true).filter { it.hasAnySyncConflict }
        },
    )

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
                    selectedProjectId = project.id
                    selectedFolderId = "全部"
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
                val updatedCategories = categories + category
                categories = updatedCategories
                categoryStore.save(updatedCategories)
                selectedCategory = category.id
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
                categoryStore.save(allCategories)
                categories = categoryStore.active()
                editingCategory = null
                requestSync(manual = false)
                Toast.makeText(context, "分类已更新", Toast.LENGTH_SHORT).show()
            },
        )
    }

    ListTemplateHost(templates, planning, tasks, { openList(it) }, ::requestReminderAccess) { requestSync(manual = true) }
    PageTransition(visible = planning.showTodayPlan) {
        DayPlanScreen(planning, tasks, projects)
    }
    PageTransition(visible = showManagement) {
        WorkspaceManagementScreen(
            projects = projects,
            categories = categories,
            filters = savedFilters,
            tasks = tasks,
            onBack = {
                showManagement = false
                scope.launch { drawerState.open() }
            },
            onCreateProject = { showNewProject = true },
            onEditProject = { editingProject = it },
            onArchiveProject = ::toggleProjectArchive,
            onCreateFilter = { showNewFilter = true },
            onEditFilter = { editingFilter = it },
            onDeleteFilter = { filter ->
                taskFilterStore.delete(filter)
                savedFilters = taskFilterStore.all()
                if (activeFilterId == filter.id) activeFilterId = ""
            },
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
    }
    PageTransition(visible = showCompletedTasks) {
        CompletedTasksArchiveScreen(
            tasks = tasks.filter { it.completed }.sortedByDescending { it.updatedAt },
            categories = categories,
            projects = projects,
            kanbanStatuses = kanbanStatuses,
            onBack = { showCompletedTasks = false },
            onToggle = ::toggleTaskCompletion,
            onEdit = ::requestTaskEdit,
            onTaskQuickActions = ::requestTaskQuickActions,
            onSkipOccurrence = ::skipRepeatOccurrence,
        )
    }
    }
}

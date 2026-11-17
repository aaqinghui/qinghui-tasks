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
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInHorizontally
import androidx.compose.animation.slideOutHorizontally
import androidx.compose.animation.core.tween
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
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
import com.qinghui.tasks.design.QhS3Settings
import com.qinghui.tasks.design.QhSyncConflictDialog
import com.qinghui.tasks.design.QhSyncServerSettings
import com.qinghui.tasks.design.QhSyncSettings
import androidx.compose.material3.ExperimentalMaterial3Api
import com.qinghui.tasks.design.QhFloatingActionButton as FloatingActionButton
import com.qinghui.tasks.design.QhIcon as Icon
import androidx.compose.material3.MaterialTheme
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
import com.qinghui.tasks.data.SavedTaskFilter
import com.qinghui.tasks.data.TaskBackup
import com.qinghui.tasks.data.TaskBackupPayload
import com.qinghui.tasks.data.TaskCategory
import com.qinghui.tasks.data.TaskFilterCriteria
import com.qinghui.tasks.data.TaskFilterDateScope
import com.qinghui.tasks.data.matches
import com.qinghui.tasks.data.occurrencesFor
import com.qinghui.tasks.data.ProjectTag
import com.qinghui.tasks.data.TaskTagIds
import com.qinghui.tasks.data.TaskPriority
import com.qinghui.tasks.data.TaskProject
import com.qinghui.tasks.data.TaskRepository
import com.qinghui.tasks.data.ExternalCalendarStore
import com.qinghui.tasks.data.ExternalCalendarSubscription
import com.qinghui.tasks.data.ExternalEventOccurrence
import com.qinghui.tasks.data.EXTERNAL_CALENDAR_ID_PREFIX
import com.qinghui.tasks.data.asCalendarTask
import com.qinghui.tasks.data.isExternalCalendarTask
import com.qinghui.tasks.data.repeatOccurrences
import com.qinghui.tasks.data.repeatOccurrence
import com.qinghui.tasks.data.supportsRepeatExpansion
import com.qinghui.tasks.commands.TaskCommandCoordinator
import com.qinghui.tasks.design.QhBottomBar
import com.qinghui.tasks.design.QhBottomBarItem
import com.qinghui.tasks.design.QhBackupMergeDialog
import com.qinghui.tasks.design.QhDatePickerDialog
import com.qinghui.tasks.notifications.NotificationScheduler
import com.qinghui.tasks.sync.SiyuanSettingsStore
import com.qinghui.tasks.sync.S3SettingsStore
import com.qinghui.tasks.sync.HttpSettingsStore
import com.qinghui.tasks.sync.ExternalCalendarSyncClient
import com.qinghui.tasks.sync.SyncWorkScheduler
import com.qinghui.tasks.sync.SyncController
import com.qinghui.tasks.sync.SyncEvent
import com.qinghui.tasks.sync.TaskCategoryStore
import com.qinghui.tasks.sync.TaskKanbanStatusStore
import com.qinghui.tasks.sync.TaskProjectStore
import com.qinghui.tasks.sync.ProjectFolderStore
import kotlinx.coroutines.launch
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject
import java.time.LocalDate
import java.util.Locale

internal enum class TaskTab(val title: String) {
    Inbox("收集箱"), Today("今天"), Upcoming("未来 7 天"), Lists("清单"), Matrix("矩阵"), Calendar("日历")
}
internal enum class CalendarViewMode(val title: String) {
    List("列表"), Year("年"), Month("月"), Week("周"), ThreeDay("3日"), Day("日")
}

internal enum class CalendarMonthStyle(val title: String) {
    Compact("简约"),
    Schedule("日程"),
}

internal enum class TaskSortMode(val title: String) {
    Date("日期"), Priority("优先级"), Created("创建时间"), Title("标题")
}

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
    val repository = remember { TaskRepository(context) }
    val taskCommands = remember(repository) { TaskCommandCoordinator(context, repository) }
    val settings = remember { SiyuanSettingsStore(context) }
    val s3Settings = remember { S3SettingsStore(context) }
    val httpSettings = remember { HttpSettingsStore(context) }
    val externalCalendarStore = remember { ExternalCalendarStore(context) }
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
    fun requestSync(manual: Boolean) = syncController.requestSync(manual)
    val focusManager = LocalFocusManager.current
    val keyboardController = LocalSoftwareKeyboardController.current
    val snackbarHostState = remember { SnackbarHostState() }
    val scope = rememberCoroutineScope()
    var tasks by remember { mutableStateOf<List<Task>>(emptyList()) }
    var categories by remember { mutableStateOf(categoryStore.active()) }
    var projects by remember { mutableStateOf(projectStore.all()) }
    var projectFolders by remember { mutableStateOf(projectFolderStore.all()) }
    var savedFilters by remember { mutableStateOf(taskFilterStore.all()) }
    var kanbanStatuses by remember { mutableStateOf(kanbanStatusStore.all()) }
    var conflictTasks by remember { mutableStateOf<List<Task>>(emptyList()) }
    var externalSubscriptions by remember { mutableStateOf<List<ExternalCalendarSubscription>>(emptyList()) }
    var externalEvents by remember { mutableStateOf<List<ExternalEventOccurrence>>(emptyList()) }
    var selectedExternalEvent by remember { mutableStateOf<ExternalEventOccurrence?>(null) }
    var externalCalendarSyncing by remember { mutableStateOf(false) }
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
        mutableStateOf(TaskSortMode.entries.firstOrNull { it.name == initialUiState.taskSortMode } ?: TaskSortMode.Date)
    }
    var calendarModeMenuExpanded by remember { mutableStateOf(false) }
    var taskMenuExpanded by remember { mutableStateOf(false) }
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
    var showSettings by remember { mutableStateOf(false) }
    var showSettingsPage by rememberSaveable { mutableStateOf(false) }
    var showManagement by remember { mutableStateOf(false) }
    var showCompletedTasks by rememberSaveable { mutableStateOf(false) }
    var showAboutDialog by rememberSaveable { mutableStateOf(false) }
    var showS3Settings by remember { mutableStateOf(false) }
    var showHttpSettings by remember { mutableStateOf(false) }
    var showExternalCalendars by rememberSaveable { mutableStateOf(false) }
    var settingsChildActive by remember { mutableStateOf(false) }
    var showNewProject by remember { mutableStateOf(false) }
    var showNewCategory by remember { mutableStateOf(false) }
    var editingProject by remember { mutableStateOf<TaskProject?>(null) }
    var editingCategory by remember { mutableStateOf<TaskCategory?>(null) }
    var showConflicts by remember { mutableStateOf(false) }
    var pendingBackup by remember { mutableStateOf<TaskBackupPayload?>(null) }
    var searchOpen by remember { mutableStateOf(false) }
    var query by rememberSaveable { mutableStateOf("") }
    var selectedCategory by rememberSaveable { mutableStateOf(initialUiState.selectedCategory) }
    var selectedTagId by rememberSaveable { mutableStateOf(initialUiState.selectedTagId) }
    var selectedProjectId by rememberSaveable { mutableStateOf(initialUiState.selectedProjectId) }
    var selectedFolderId by rememberSaveable { mutableStateOf(initialUiState.selectedFolderId) }
    var selectedPriority by rememberSaveable { mutableStateOf("全部") }
    var selectedDateScope by rememberSaveable { mutableStateOf(TaskFilterDateScope.All) }
    var includeCompletedFilter by rememberSaveable { mutableStateOf(false) }
    var activeFilterId by rememberSaveable { mutableStateOf("") }
    var showTaskFilter by remember { mutableStateOf(false) }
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
        projects = projectStore.all()
        projectFolders = projectFolderStore.all()
        kanbanStatuses = kanbanStatusStore.all()
        savedFilters = taskFilterStore.all()
        externalSubscriptions = externalCalendarStore.subscriptions()
        val today = LocalDate.now()
        externalEvents = externalCalendarStore.events(
            today.minusYears(2).toString(),
            today.plusYears(5).toString(),
        )
    }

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
    DisposableEffect(context) {
        val receiver = object : BroadcastReceiver() {
            override fun onReceive(receiverContext: android.content.Context?, intent: Intent?) {
                scope.launch {
                    syncController.clearInvalidatedSessionIfNeeded()
                    refresh()
                    if (intent?.action == MainActivity.ACTION_REMOTE_SYNC_COMPLETED) {
                        categories = categoryStore.active()
                        projects = projectStore.all()
                        projectFolders = projectFolderStore.all()
                        kanbanStatuses = kanbanStatusStore.all()
                        savedFilters = taskFilterStore.all()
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

    val exportBackupLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.CreateDocument(TaskBackup.MIME_TYPE),
    ) { uri ->
        uri?.let(syncController::exportBackup)
    }

    val importBackupLauncher = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        uri?.let(syncController::importBackup)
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
                SyncEvent.DataChanged -> refresh()
                is SyncEvent.Message -> {
                    Toast.makeText(
                        context,
                        event.text,
                        if (event.long) Toast.LENGTH_LONG else Toast.LENGTH_SHORT,
                    ).show()
                }
                is SyncEvent.BackupDecoded -> pendingBackup = event.payload
                is SyncEvent.ReminderAccessRequested -> requestReminderAccess(event.task)
                SyncEvent.HttpAuthenticationCompleted -> {
                    showHttpSettings = false
                    if (settingsChildActive) {
                        settingsChildActive = false
                        showSettings = true
                    }
                }
                SyncEvent.ConflictQueueCleared -> {
                    showConflicts = false
                    if (settingsChildActive) {
                        settingsChildActive = false
                        showSettings = true
                    }
                }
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
            selectedExternalEvent = externalEvents.firstOrNull {
                task.id == EXTERNAL_CALENDAR_ID_PREFIX + it.id
            }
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

    fun addTag(projectId: String, name: String) {
        val project = projects.firstOrNull { it.id == projectId } ?: return
        if (project.tags.any { it.name.equals(name, ignoreCase = true) }) return
        val tag = ProjectTag(name = name)
        projects = projects.map {
            if (it.id == projectId) it.copy(tags = it.tags + tag) else it
        }
        projectStore.save(projects)
        requestSync(manual = false)
    }

    fun renameTag(projectId: String, tagId: String, name: String) {
        projects = projects.map { project ->
            if (project.id != projectId) project
            else project.copy(tags = project.tags.map { if (it.id == tagId) it.copy(name = name) else it })
        }
        projectStore.save(projects)
        requestSync(manual = false)
    }

    fun deleteTag(projectId: String, tagId: String) {
        projects = projects.map { project ->
            if (project.id != projectId) project
            else project.copy(tags = project.tags.filterNot { it.id == tagId })
        }
        projectStore.save(projects)
        scope.launch {
            val changed = tasks.filter { tagId in it.tagIds }.map {
                it.copy(
                    tagIdsJson = TaskTagIds.encode(it.tagIds - tagId),
                    updatedAt = System.currentTimeMillis(),
                    dirty = true,
                )
            }
            if (changed.isNotEmpty()) repository.upsertAll(changed)
            refresh()
            requestSync(manual = false)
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
            withContext(Dispatchers.IO) {
                ExternalCalendarSyncClient(context).syncWindow(
                    calendarRange.first.minusMonths(1),
                    calendarRange.second.plusMonths(1),
                )
            }
            val today = LocalDate.now()
            externalEvents = externalCalendarStore.events(
                today.minusYears(2).toString(),
                today.plusYears(5).toString(),
            )
        }
    }
    val externalCalendarTasks = remember(externalEvents) {
        externalEvents.map(ExternalEventOccurrence::asCalendarTask)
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
    fun computeVisibleTasks(targetTab: TaskTab): List<Task> {
        val today = Task.today()
        val actualTodayDate = LocalDate.parse(today)
        val upcomingEnd = actualTodayDate.plusDays(7)
        val candidates = when (targetTab) {
            TaskTab.Today -> todayTaskOccurrences(tasks, actualTodayDate)
            TaskTab.Upcoming -> tasks.flatMap { task ->
                if (task.supportsRepeatExpansion()) task.repeatOccurrences(actualTodayDate.plusDays(1), upcomingEnd) else listOf(task)
            }
            TaskTab.Calendar -> tasks.flatMap { task ->
                if (task.supportsRepeatExpansion()) calendarRepeatOccurrences(task, calendarRange.first, calendarRange.second) else listOf(task)
            } + externalCalendarTasks
            else -> tasks
        }
        val taskById = tasks.associateBy { it.id }
        val projectById = projects.associateBy { it.id }
        return candidates.asSequence()
            .filter { task ->
                when (targetTab) {
                    TaskTab.Inbox -> task.projectId == "inbox" &&
                        (selectedCategory == "全部" || task.categoryId == selectedCategory) &&
                        (selectedTagId == "全部" || selectedTagId in task.tagIds)
                    TaskTab.Today -> !task.isAbandoned &&
                        task.scheduleDate.isNotBlank() &&
                        calendarTaskCoversDate(task, actualTodayDate)
                    TaskTab.Upcoming -> !task.isAbandoned &&
                        calendarTaskOverlaps(task, actualTodayDate.plusDays(1), upcomingEnd)
                    TaskTab.Calendar -> {
                        val categoryMatches = isExternalCalendarTask(task) ||
                            calendarCategoryIds.isEmpty() || task.categoryId in calendarCategoryIds
                        val projectMatches = isExternalCalendarTask(task) ||
                            calendarProjectId == "全部" || task.projectId == calendarProjectId
                        val tagMatches = isExternalCalendarTask(task) ||
                            calendarTagId == "全部" || calendarTagId in task.tagIds
                        !task.isAbandoned && categoryMatches && projectMatches && tagMatches &&
                            calendarTaskOverlaps(task, calendarRange.first, calendarRange.second)
                    }
                    TaskTab.Matrix -> {
                        val categoryMatches = calendarCategoryIds.isEmpty() || task.categoryId in calendarCategoryIds
                        val projectMatches = calendarProjectId == "全部" || task.projectId == calendarProjectId
                        val tagMatches = calendarTagId == "全部" || calendarTagId in task.tagIds
                        !task.completed && !task.isAbandoned && categoryMatches && projectMatches && tagMatches
                    }
                    TaskTab.Lists -> {
                        val projectActive = selectedProjectId != "全部" || projectById[task.projectId]?.archived != true
                        projectActive &&
                            (selectedProjectId == "全部" || task.projectId == selectedProjectId) &&
                            (selectedCategory == "全部" || task.categoryId == selectedCategory) &&
                            (selectedTagId == "全部" || selectedTagId in task.tagIds)
                    }
                }
            }
            .filter { task ->
                targetTab !in setOf(TaskTab.Inbox, TaskTab.Lists) ||
                    (
                        (selectedPriority == "全部" || task.priority.wireValue == selectedPriority) &&
                            selectedDateScope.matches(task, actualTodayDate)
                        )
            }
            .filter {
                query.isBlank() || it.title.contains(query, true) || it.note.contains(query, true) || it.url.contains(query, true) ||
                    it.checklistItems.any { checklistItem -> checklistItem.title.contains(query, true) } ||
                    it.tagIds.any { tagId -> projectById[it.projectId]?.tags?.firstOrNull { tag -> tag.id == tagId }?.name?.contains(query, true) == true } ||
                    kanbanStatusLabel(it.kanbanStatus, kanbanStatuses, it.projectId).contains(query, true)
            }
            .toList()
            .sortedWith(
                taskListComparator(
                    if (targetTab in setOf(TaskTab.Inbox, TaskTab.Lists)) taskSortMode else TaskSortMode.Date,
                    taskById,
                ),
            )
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
    val taskPageTasks = remember(
        tasks,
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
        projects,
        projectFolders,
        kanbanStatuses,
        categories,
    ) {
        if (activeSavedFilter != null) {
            val today = LocalDate.now()
            tasks.flatMap { task ->
                activeSavedFilter.criteria.occurrencesFor(task, today)
            }
                .filter { task ->
                    activeSavedFilter.criteria.matches(task, today) &&
                        (
                            query.isBlank() ||
                                task.title.contains(query, true) ||
                                task.note.contains(query, true) ||
                                task.url.contains(query, true) ||
                                task.checklistItems.any { it.title.contains(query, true) } ||
                                task.tagIds.any { tagId ->
                                    projects.firstOrNull { it.id == task.projectId }
                                        ?.tags
                                        ?.firstOrNull { it.id == tagId }
                                        ?.name
                                        ?.contains(query, true) == true
                                } ||
                                kanbanStatusLabel(task.kanbanStatus, kanbanStatuses, task.projectId)
                                    .contains(query, true)
                            )
                }
                .sortedWith(
                    taskListComparator(
                        if (activeSavedFilter.criteria.projectId == "全部") TaskSortMode.Date else taskSortMode,
                        tasks.associateBy { it.id },
                    ),
                )
        } else {
            computeVisibleTasks(taskTab)
        }
    }
    val actualToday = Task.today()
    val todayOverdueTasks = remember(
        tasks,
        actualToday,
        selectedCategory,
        selectedProjectId,
        selectedTagId,
        selectedPriority,
        selectedDateScope,
        activeSavedFilter,
    ) {
        val today = LocalDate.parse(actualToday)
        overdueTaskOccurrences(tasks, actualToday).filter { task ->
            (selectedCategory == "全部" || task.categoryId == selectedCategory) &&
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
        query = ""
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

    val drawerVisible = drawerState.currentValue != DrawerValue.Closed
    val backState = ShellBackState(
        showCompletedTasks = showCompletedTasks,
        showSettingsPage = showSettingsPage,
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
            ShellBackAction.CloseSettings -> showSettingsPage = false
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
    ModalNavigationDrawer(
        drawerState = drawerState,
        gesturesEnabled = !searchOpen && !showSettingsPage && !showCompletedTasks && !showManagement,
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
                        selectedProjectId = projectId
                        selectedFolderId = "全部"
                        selectedCategory = "全部"
                        selectedTagId = "全部"
                        selectedPriority = "全部"
                        selectedDateScope = TaskFilterDateScope.All
                        includeCompletedFilter = false
                        navigateToTaskTab(if (projectId == "inbox") TaskTab.Inbox else TaskTab.Lists)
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
                        showSettingsPage = true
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
            if (visibleMainSections.size > 1) {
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
            if (mainSection != MainSection.Calendar || !calendarDayExpanded) {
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
                interactionsEnabled = !showSettingsPage && !showCompletedTasks && !showManagement && !searchOpen && !drawerVisible,
            ) { activeSection ->
                val currentTasks = when (activeSection) {
                    MainSection.Tasks -> taskPageTasks
                    MainSection.Matrix -> matrixPageTasks
                    MainSection.Calendar -> calendarPageTasks
                }
                when (activeSection) {
                    MainSection.Tasks -> {
                    Column(Modifier.fillMaxSize()) {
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
                            searchOpen = searchOpen && activeSection == mainSection,
                            onOpenDrawer = { scope.launch { drawerState.open() } },
                            onOpenFilter = { showTaskFilter = true },
                            onToggleSearch = {
                                if (searchOpen) closeSearch() else searchOpen = true
                            },
                            onQueryChange = { query = it },
                            onShowSort = { showSortOptions = true },
                        )
                        key(
                            taskTab,
                            selectedProjectId,
                            selectedCategory,
                            selectedTagId,
                            selectedFolderId,
                            selectedDate,
                            query.isNotBlank(),
                        ) {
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
                            )
                        }
                    }
                    }
                    MainSection.Matrix -> {
                    Column(Modifier.fillMaxSize()) {
                        MatrixPageHeader(
                            tasks = currentTasks,
                            categories = categories,
                            projects = projects,
                            selectedCategoryIds = calendarCategoryIds,
                            selectedProjectId = calendarProjectId,
                            selectedTagId = calendarTagId,
                            query = query,
                            searchOpen = searchOpen && activeSection == mainSection,
                            onOpenDrawer = { scope.launch { drawerState.open() } },
                            onToggleSearch = {
                                if (searchOpen) closeSearch() else searchOpen = true
                            },
                            onQueryChange = { query = it },
                            onToggleCategory = { categoryId ->
                                val next = if (categoryId in calendarCategoryIds) {
                                    calendarCategoryIds - categoryId
                                } else {
                                    calendarCategoryIds + categoryId
                                }
                                calendarCategoryFilter = if (next.size == categories.size) "" else next.joinToString(",")
                            },
                            onClearCategories = { calendarCategoryFilter = "" },
                            onSelectProject = { calendarProjectId = it },
                            onSelectTag = { calendarTagId = it },
                        )
                        key(query.isNotBlank()) {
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
                            searchOpen = searchOpen && activeSection == mainSection,
                            onPrevious = { selectedDate = calendarStep(selectedDate, calendarViewMode, -1) },
                            onNext = { selectedDate = calendarStep(selectedDate, calendarViewMode, 1) },
                            onToday = { selectedDate = Task.today() },
                            onPickDate = {
                                showCalendarDatePicker = true
                            },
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
                                    onQueryChange = { query = it },
                                )
                            },
                        )
                        key(query.isNotBlank()) {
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
                            onToggleCategory = { categoryId ->
                                val next = if (categoryId in calendarCategoryIds) {
                                    calendarCategoryIds - categoryId
                                } else {
                                    calendarCategoryIds + categoryId
                                }
                                calendarCategoryFilter = if (next.size == categories.size) "" else next.joinToString(",")
                            },
                            onClearCategories = { calendarCategoryFilter = "" },
                            onSelectProject = { calendarProjectId = it },
                            onSelectTag = { calendarTagId = it },
                            onTaskToggle = ::toggleTaskCompletion,
                            onTaskEdit = ::requestTaskEdit,
                            onTaskQuickActions = ::requestTaskQuickActions,
                            onSkipOccurrence = ::skipRepeatOccurrence,
                            onAddSlot = ::openNewTaskAt,
                            onMonthDayExpansionChanged = { calendarDayExpanded = it },
                            modifier = Modifier.weight(1f),
                            )
                        }
                    }
                    }
                }
            }
        }
    }
    if (showSortOptions) {
        AlertDialog(
            onDismissRequest = { showSortOptions = false },
            title = { Text("排序方式", fontWeight = FontWeight.Bold) },
            text = {
                Column {
                    TaskSortMode.entries.forEach { mode ->
                        Row(
                            modifier = Modifier.fillMaxWidth().clip(RoundedCornerShape(10.dp))
                                .clickable { taskSortMode = mode; showSortOptions = false }
                                .padding(horizontal = 10.dp, vertical = 12.dp),
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            Text(mode.title, color = Ink, modifier = Modifier.weight(1f), fontSize = 14.sp)
                            if (taskSortMode == mode) Icon(Icons.Filled.Check, contentDescription = "当前排序方式", tint = Blue, modifier = Modifier.size(18.dp))
                        }
                    }
                }
            },
            confirmButton = { TextButton(onClick = { showSortOptions = false }) { Text("完成") } },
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
            title = "选择日期",
        )
    }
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
            onProjectTagsChanged = { changedProjectId, tags ->
                val updatedProjects = projects.map { project ->
                    if (project.id == changedProjectId) project.copy(tags = tags) else project
                }
                projects = updatedProjects
                projectStore.save(updatedProjects)
                requestSync(manual = false)
            },
            onQuickAdd = { draft ->
                if (quickAddSaving) return@QuickAddDialog
                quickAddSaving = true
                val task = Task(
                    title = draft.title,
                    note = draft.note,
                    dueDate = draft.dueDate,
                    reminderTimesJson = draft.reminderTime.takeIf { it.isNotBlank() }?.let { JSONArray().put(it).toString() }.orEmpty(),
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
                editorDefaultDueTime = ""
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
            defaultReminderTimesJson = editorDefaultReminderTimesJson,
            onDismiss = {
                if (editorSaving) return@QhTaskEditor
                showEditor = false
                editingTask = null
                editorInitialNote = ""
                editorDefaultDueDate = ""
                editorDefaultDueTime = ""
                editorDefaultReminderTimesJson = ""
                editorDefaultProjectId = ""
                editorDefaultCategoryId = ""
                editorDefaultTagIdsJson = ""
                editorDefaultPriority = TaskPriority.NONE
            },
            onProjectTagsChanged = { changedProjectId, tags ->
                val updatedProjects = projects.map { project ->
                    if (project.id == changedProjectId) project.copy(tags = tags) else project
                }
                projects = updatedProjects
                projectStore.save(updatedProjects)
                requestSync(manual = false)
            },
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
                    parentId = draft.parentId.takeIf { it.isNotBlank() },
                    completed = draft.completed,
                    updatedAt = System.currentTimeMillis(),
                    dirty = true,
                ) ?: Task(
                    title = draft.title.trim(), note = draft.note.trim(),
                    checklistItemsJson = draft.checklistItemsJson, tagIdsJson = draft.tagIdsJson,
                    dueDate = taskDate, dueTime = draft.time,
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
    if (showSettings) {
        QhSyncSettings(
            initialUrl = settings.baseUrl(),
            tokenAlreadySaved = settings.token().isNotBlank(),
            initialAutoSync = settings.autoSyncEnabled(),
            httpConfigured = httpSettings.isConfigured(),
            httpAutoSync = httpSettings.autoSyncEnabled(),
            lastSyncAt = syncUi.lastSyncAt,
            syncStatus = syncUi.syncStatus,
            syncing = syncUi.syncing,
            syncingMessage = syncUi.syncingMessage,
            conflictCount = conflictTasks.size,
            onDismiss = { showSettings = false },
            onOpenHttp = {
                showSettings = false
                settingsChildActive = true
                showHttpSettings = true
            },
            onOpenS3 = {
                showSettings = false
                settingsChildActive = true
                showS3Settings = true
            },
            onOpenConflicts = {
                showSettings = false
                settingsChildActive = true
                scope.launch {
                    conflictTasks = repository.all(includeDeleted = true).filter { it.hasAnySyncConflict }
                    showConflicts = true
                }
            },
            onSave = { url, token ->
                syncController.saveSiyuan(url, token)
            },
            onAutoSyncChanged = { enabled ->
                syncController.setSiyuanAutoSync(enabled)
            },
            onHttpAutoSyncChanged = { enabled ->
                syncController.setHttpAutoSync(enabled)
            },
            onTestConnection = { url, token ->
                syncController.requestSiyuanConnectionTest(url, token)
            },
            onSync = { requestSync(manual = true) },
            onExportBackup = {
                val filename = syncController.suggestedBackupFileName()
                runCatching { exportBackupLauncher.launch(filename) }
                    .onFailure { error ->
                        syncController.reportBackupPickerFailure(
                            export = true,
                            error = error as? Exception ?: Exception(error),
                        )
                    }
            },
            onImportBackup = {
                runCatching { importBackupLauncher.launch(arrayOf(TaskBackup.MIME_TYPE, "text/plain", "*/*")) }
                    .onFailure { error ->
                        syncController.reportBackupPickerFailure(
                            export = false,
                            error = error as? Exception ?: Exception(error),
                        )
                    }
            },
        )
    }

    if (showHttpSettings) {
        QhSyncServerSettings(
            initialUrl = httpSettings.baseUrl(),
            accountEmail = syncUi.accountEmail,
            accountDisplayName = syncUi.accountDisplayName,
            workspaceName = syncUi.workspaceName,
            loggedIn = httpSettings.isConfigured(),
            initialAutoSync = httpSettings.autoSyncEnabled(),
            syncStatus = syncUi.syncStatus,
            syncing = syncUi.syncing,
            syncingMessage = syncUi.syncingMessage,
            onDismiss = {
                showHttpSettings = false
                if (settingsChildActive) {
                    settingsChildActive = false
                    showSettings = true
                }
            },
            onAuthenticate = { url, register, displayName, email, password, autoSync ->
                syncController.authenticateHttp(
                    url,
                    register,
                    displayName,
                    email,
                    password,
                    autoSync,
                )
            },
            onLogout = syncController::logoutHttpAccount,
        )
    }

    if (showS3Settings) {
        QhS3Settings(
            initialEndpoint = s3Settings.endpoint(),
            initialBucket = s3Settings.bucket(),
            initialObjectKey = s3Settings.objectKey(),
            initialRegion = s3Settings.region(),
            initialAccessKeyId = s3Settings.accessKeyId(),
            secretAlreadySaved = s3Settings.hasSecret(),
            syncing = syncUi.syncing,
            syncingMessage = syncUi.syncingMessage,
            syncStatus = syncUi.syncStatus,
            onDismiss = {
                showS3Settings = false
                if (settingsChildActive) {
                    settingsChildActive = false
                    showSettings = true
                }
            },
            onSave = { endpoint, bucket, objectKey, region, accessKeyId, secret ->
                syncController.saveS3(
                    endpoint,
                    bucket,
                    objectKey,
                    region,
                    accessKeyId,
                    secret,
                )
            },
            onTestConnection = syncController::requestS3ConnectionTest,
            onSync = {
                showS3Settings = false
                if (settingsChildActive) {
                    settingsChildActive = false
                    showSettings = true
                }
                requestSync(manual = true)
            },
            onClear = {
                syncController.clearS3()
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
                val updatedProjects = projects + project
                projects = updatedProjects
                projectStore.save(updatedProjects)
                selectedProjectId = project.id
                selectedFolderId = "全部"
                requestSync(manual = false)
                showNewProject = false
                Toast.makeText(context, "已创建清单：${project.name}", Toast.LENGTH_SHORT).show()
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
                projects = projects.map { if (it.id == project.id) updated else it }
                projectStore.save(projects)
                editingProject = null
                requestSync(manual = false)
                Toast.makeText(context, "清单已更新", Toast.LENGTH_SHORT).show()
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

    pendingBackup?.let { backup ->
        QhBackupMergeDialog(
            backup = backup,
            onDismiss = { pendingBackup = null },
            onConfirm = {
                pendingBackup = null
                syncController.mergeBackup(backup)
            },
        )
    }

    if (showConflicts) {
        QhSyncConflictDialog(
            tasks = conflictTasks,
            onDismiss = {
                showConflicts = false
                if (settingsChildActive) {
                    settingsChildActive = false
                    showSettings = true
                }
            },
            onResolve = { conflictedTask, useSiyuanVersion ->
                syncController.resolveConflict(conflictedTask, useSiyuanVersion)
            },
        )
    }
    AnimatedVisibility(
        visible = showSettingsPage,
        modifier = Modifier.fillMaxSize(),
        enter = fadeIn(tween(160)) + slideInHorizontally(tween(220)) { it / 12 },
        exit = fadeOut(tween(100)) + slideOutHorizontally(tween(150)) { -it / 14 },
    ) {
        AppSettingsScreen(
            settings = appSettings,
            onBack = { showSettingsPage = false },
            onThemeModeChanged = { scope.launch { appPreferences.setThemeMode(it) } },
            onPaletteChanged = {
                scope.launch {
                    appPreferences.setThemePalette(it)
                    if (appSettings.dynamicColor) appPreferences.setDynamicColor(false)
                }
            },
            onTextSizeChanged = { scope.launch { appPreferences.setTextSize(it) } },
            onDynamicColorChanged = { scope.launch { appPreferences.setDynamicColor(it) } },
            onMainTabsChanged = { scope.launch { appPreferences.setMainTabs(it) } },
            onCompletedModeChanged = { scope.launch { appPreferences.setCompletedTasksMode(it) } },
            onCalendarMaxTasksChanged = { scope.launch { appPreferences.setCalendarMaxTasksPerDay(it) } },
            onCalendarTitleCharsChanged = { scope.launch { appPreferences.setCalendarTitleChars(it) } },
            onCalendarTaskTextSizeChanged = { scope.launch { appPreferences.setCalendarTaskTextSize(it) } },
            onOpenCompletedTasks = {
                showCompletedTasks = true
            },
            onOpenSync = { showSettings = true },
            onOpenExternalCalendars = { showExternalCalendars = true },
            onOpenAbout = { showAboutDialog = true },
        )
    }
    AnimatedVisibility(
        visible = showExternalCalendars,
        modifier = Modifier.fillMaxSize(),
        enter = fadeIn(tween(160)) + slideInHorizontally(tween(220)) { it / 12 },
        exit = fadeOut(tween(100)) + slideOutHorizontally(tween(150)) { -it / 14 },
    ) {
        ExternalCalendarScreen(
            subscriptions = externalSubscriptions,
            serverConfigured = httpSettings.isConfigured(),
            syncing = externalCalendarSyncing,
            onBack = { showExternalCalendars = false },
            onAdd = { draft ->
                if (!externalCalendarSyncing) {
                    externalCalendarSyncing = true
                    scope.launch {
                        try {
                            val client = ExternalCalendarSyncClient(context)
                            withContext(Dispatchers.IO) {
                                client.createSubscription(
                                    kind = draft.kind,
                                    name = draft.name,
                                    url = draft.url,
                                    username = draft.username,
                                    password = draft.password,
                                )
                                client.syncAll()
                            }
                            refresh()
                            Toast.makeText(context, "外部日历已添加", Toast.LENGTH_SHORT).show()
                        } catch (error: Exception) {
                            Toast.makeText(context, "添加失败：${error.message ?: "请检查地址和凭据"}", Toast.LENGTH_LONG).show()
                        } finally {
                            externalCalendarSyncing = false
                        }
                    }
                }
            },
            onDelete = { subscription ->
                if (!externalCalendarSyncing) {
                    externalCalendarSyncing = true
                    scope.launch {
                        try {
                            val client = ExternalCalendarSyncClient(context)
                            withContext(Dispatchers.IO) {
                                client.deleteSubscription(subscription.id)
                                client.syncAll()
                            }
                            refresh()
                            Toast.makeText(context, "已删除外部日历订阅", Toast.LENGTH_SHORT).show()
                        } catch (error: Exception) {
                            Toast.makeText(context, "删除失败：${error.message ?: "请稍后重试"}", Toast.LENGTH_LONG).show()
                        } finally {
                            externalCalendarSyncing = false
                        }
                    }
                }
            },
            onRefresh = { subscription ->
                if (!externalCalendarSyncing) {
                    externalCalendarSyncing = true
                    scope.launch {
                        try {
                            val client = ExternalCalendarSyncClient(context)
                            withContext(Dispatchers.IO) {
                                client.refreshSubscription(subscription.id)
                                client.syncAll()
                            }
                            refresh()
                            Toast.makeText(context, "外部日历已刷新", Toast.LENGTH_SHORT).show()
                        } catch (error: Exception) {
                            Toast.makeText(context, "刷新失败：${error.message ?: "请稍后重试"}", Toast.LENGTH_LONG).show()
                        } finally {
                            externalCalendarSyncing = false
                        }
                    }
                }
            },
        )
    }
    selectedExternalEvent?.let { event ->
        ExternalEventDetailDialog(
            event = event,
            onDismiss = { selectedExternalEvent = null },
        )
    }
    if (showAboutDialog) {
        AlertDialog(
            onDismissRequest = { showAboutDialog = false },
            title = { Text("关于清辉清单", fontWeight = FontWeight.Bold) },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    Text("版本 ${appVersionLabel(context)}", color = Ink, style = MaterialTheme.typography.titleSmall)
                    Text(
                        "本地优先的多用户任务与日程应用。任务默认保存在本机 SQLite，可在设置中登录自己的清辉服务器，或配置思源、S3 备份。",
                        color = Muted,
                        style = MaterialTheme.typography.bodyMedium,
                    )
                    Text(
                        "数据与凭据不会写入源码或调试日志；服务器 Token 和对象存储密钥使用 Android Keystore 加密保存。",
                        color = Muted,
                        style = MaterialTheme.typography.bodyMedium,
                    )
                }
            },
            confirmButton = {
                TextButton(onClick = { showAboutDialog = false }) {
                    Text("知道了")
                }
            },
        )
    }
    AnimatedVisibility(
        visible = showManagement,
        modifier = Modifier.fillMaxSize(),
        enter = fadeIn(tween(160)) + slideInHorizontally(tween(220)) { it / 12 },
        exit = fadeOut(tween(100)) + slideOutHorizontally(tween(150)) { -it / 14 },
    ) {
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
            onAddTag = ::addTag,
            onRenameTag = ::renameTag,
            onDeleteTag = ::deleteTag,
        )
    }
    AnimatedVisibility(
        visible = showCompletedTasks,
        modifier = Modifier.fillMaxSize(),
        enter = fadeIn(tween(160)) + slideInHorizontally(tween(220)) { it / 12 },
        exit = fadeOut(tween(100)) + slideOutHorizontally(tween(150)) { -it / 14 },
    ) {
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

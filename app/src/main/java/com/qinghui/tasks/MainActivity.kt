package com.qinghui.tasks

import android.Manifest
import android.app.DatePickerDialog
import android.app.TimePickerDialog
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
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.expandVertically
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.shrinkVertically
import androidx.compose.animation.slideInHorizontally
import androidx.compose.animation.slideOutHorizontally
import androidx.compose.animation.togetherWith
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.EventNote
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.CalendarMonth
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.Checklist
import androidx.compose.material.icons.filled.ChevronLeft
import androidx.compose.material.icons.filled.ChevronRight
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.FolderOpen
import androidx.compose.material.icons.filled.FilterAlt
import androidx.compose.material.icons.filled.Inbox
import androidx.compose.material.icons.filled.KeyboardArrowDown
import androidx.compose.material.icons.filled.KeyboardArrowUp
import androidx.compose.material.icons.filled.GridView
import androidx.compose.material.icons.filled.Menu
import androidx.compose.material.icons.filled.MoreVert
import androidx.compose.material.icons.filled.Notifications
import androidx.compose.material.icons.filled.PushPin
import androidx.compose.material.icons.filled.Repeat
import androidx.compose.material.icons.filled.Search
import androidx.compose.material.icons.filled.Settings
import androidx.compose.material.icons.filled.Today
import androidx.compose.material.icons.filled.Tune
import androidx.compose.material.icons.outlined.CalendarMonth
import androidx.compose.material.icons.outlined.Checklist
import androidx.compose.material.icons.outlined.GridView
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.Checkbox
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FloatingActionButton
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SnackbarDuration
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.SnackbarResult
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.FilterChip
import androidx.compose.material3.DrawerValue
import androidx.compose.material3.ModalDrawerSheet
import androidx.compose.material3.ModalNavigationDrawer
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.rememberDrawerState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalSoftwareKeyboardController
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.core.content.ContextCompat
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.SavedTaskFilter
import com.qinghui.tasks.data.TaskChecklistItems
import com.qinghui.tasks.data.TaskBackup
import com.qinghui.tasks.data.TaskBackupPayload
import com.qinghui.tasks.data.TaskCategory
import com.qinghui.tasks.data.TaskEvents
import com.qinghui.tasks.data.TaskFilterCriteria
import com.qinghui.tasks.data.TaskFilterDateScope
import com.qinghui.tasks.data.matches
import com.qinghui.tasks.data.occurrencesFor
import com.qinghui.tasks.data.ProjectTag
import com.qinghui.tasks.data.TaskTagIds
import com.qinghui.tasks.data.TaskKanbanStatus
import com.qinghui.tasks.data.TaskPriority
import com.qinghui.tasks.data.TaskProject
import com.qinghui.tasks.data.ProjectFolder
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
import com.qinghui.tasks.notifications.NotificationScheduler
import com.qinghui.tasks.sync.SiyuanSettingsStore
import com.qinghui.tasks.sync.SiyuanSyncClient
import com.qinghui.tasks.sync.S3SettingsStore
import com.qinghui.tasks.sync.S3SyncClient
import com.qinghui.tasks.sync.HttpSettingsStore
import com.qinghui.tasks.sync.HttpAuthClient
import com.qinghui.tasks.sync.HttpSyncClient
import com.qinghui.tasks.sync.ExternalCalendarSyncClient
import com.qinghui.tasks.sync.SyncWorkScheduler
import com.qinghui.tasks.sync.SyncCoordinator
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
import java.time.LocalTime
import java.time.YearMonth
import java.time.format.DateTimeFormatter
import java.time.temporal.ChronoUnit
import java.text.Collator
import java.util.Calendar
import java.util.Locale
import kotlin.math.abs

private enum class TaskTab(val title: String) {
    Inbox("收集箱"), Today("今天"), Upcoming("未来 7 天"), Lists("清单"), Matrix("矩阵"), Calendar("日历")
}

private enum class MainSection(val title: String, val page: Int) {
    Tasks("任务", 0),
    Matrix("矩阵", 1),
    Calendar("日历", 2),
}

private fun MainTabId.toMainSection(): MainSection = when (this) {
    MainTabId.Tasks -> MainSection.Tasks
    MainTabId.Matrix -> MainSection.Matrix
    MainTabId.Calendar -> MainSection.Calendar
}

private fun MainSection.toMainTabId(): MainTabId = when (this) {
    MainSection.Tasks -> MainTabId.Tasks
    MainSection.Matrix -> MainTabId.Matrix
    MainSection.Calendar -> MainTabId.Calendar
}

private enum class CalendarViewMode(val title: String) {
    List("列表"), Year("年"), Month("月"), Week("周"), ThreeDay("3日"), Day("日")
}

internal enum class CalendarMonthStyle(val title: String) {
    Compact("简约"),
    Schedule("日程"),
}

internal enum class TaskSortMode(val title: String) {
    Date("日期"), Priority("优先级"), Created("创建时间"), Title("标题")
}

private val taskTabs = setOf(TaskTab.Inbox, TaskTab.Today, TaskTab.Upcoming, TaskTab.Lists)

private fun calendarVisibleRange(selectedDate: String, mode: CalendarViewMode): Pair<LocalDate, LocalDate> {
    val selected = runCatching { LocalDate.parse(selectedDate) }.getOrElse { LocalDate.now() }
    return when (mode) {
        CalendarViewMode.List -> selected to selected.plusDays(6)
        CalendarViewMode.Year, CalendarViewMode.Month, CalendarViewMode.Day -> selected to selected
        CalendarViewMode.ThreeDay -> selected to selected.plusDays(2)
        CalendarViewMode.Week -> {
            val start = selected.minusDays((selected.dayOfWeek.value - 1).toLong())
            start to start.plusDays(6)
        }
    }
}

private fun calendarStep(selectedDate: String, mode: CalendarViewMode, direction: Long): String {
    val selected = runCatching { LocalDate.parse(selectedDate) }.getOrElse { LocalDate.now() }
    return when (mode) {
        CalendarViewMode.Year -> selected.plusYears(direction).toString()
        CalendarViewMode.Month -> shiftMonthPreservingDay(selectedDate, direction.toInt())
        CalendarViewMode.Week -> selected.plusWeeks(direction).toString()
        CalendarViewMode.ThreeDay -> selected.plusDays(direction * 3).toString()
        CalendarViewMode.List, CalendarViewMode.Day -> selected.plusDays(direction).toString()
    }
}

internal fun shiftMonthPreservingDay(selectedDate: String, monthOffset: Int): String {
    val selected = runCatching { LocalDate.parse(selectedDate) }.getOrElse { LocalDate.now() }
    val month = YearMonth.from(selected).plusMonths(monthOffset.toLong())
    return month.atDay(selected.dayOfMonth.coerceAtMost(month.lengthOfMonth())).toString()
}

internal fun dateForCalendarMonthPage(
    baseMonth: YearMonth,
    page: Int,
    centerPage: Int,
    selectedDate: String,
): String {
    val targetMonth = baseMonth.plusMonths((page - centerPage).toLong())
    val selected = runCatching { LocalDate.parse(selectedDate) }.getOrElse { LocalDate.now() }
    return targetMonth.atDay(selected.dayOfMonth.coerceAtMost(targetMonth.lengthOfMonth())).toString()
}

private fun calendarPageTitle(selectedDate: String, mode: CalendarViewMode): String {
    val selected = runCatching { LocalDate.parse(selectedDate) }.getOrElse { LocalDate.now() }
    return when (mode) {
        CalendarViewMode.Month -> selected.format(DateTimeFormatter.ofPattern("yyyy年M月", Locale.CHINA))
        CalendarViewMode.Year -> "${selected.year}年"
        CalendarViewMode.Week -> {
            val start = selected.minusDays((selected.dayOfWeek.value - 1).toLong())
            "${start.format(DateTimeFormatter.ofPattern("M月d日", Locale.CHINA))} – ${start.plusDays(6).format(DateTimeFormatter.ofPattern("M月d日", Locale.CHINA))}"
        }
        CalendarViewMode.ThreeDay -> "${selected.format(DateTimeFormatter.ofPattern("M月d日", Locale.CHINA))} · 三日"
        CalendarViewMode.Day -> selected.format(DateTimeFormatter.ofPattern("M月d日 EEEE", Locale.CHINA))
        CalendarViewMode.List -> "${selected.format(DateTimeFormatter.ofPattern("M月d日", Locale.CHINA))} 起"
    }
}

private fun calendarCompactPageTitle(selectedDate: String, mode: CalendarViewMode): String {
    val selected = runCatching { LocalDate.parse(selectedDate) }.getOrElse { LocalDate.now() }
    return when (mode) {
        CalendarViewMode.Month -> "%d.%02d".format(selected.year, selected.monthValue)
        CalendarViewMode.Year -> selected.year.toString()
        CalendarViewMode.Week -> {
            val start = selected.minusDays((selected.dayOfWeek.value - 1).toLong())
            val end = start.plusDays(6)
            "${start.monthValue}.${start.dayOfMonth}–${end.monthValue}.${end.dayOfMonth}"
        }
        CalendarViewMode.ThreeDay -> "${selected.monthValue}.${selected.dayOfMonth} · 3日"
        CalendarViewMode.Day -> "${selected.monthValue}月${selected.dayOfMonth}日"
        CalendarViewMode.List -> "${selected.monthValue}月${selected.dayOfMonth}日"
    }
}

internal fun calendarAgendaDateLabel(date: String): String {
    val parsed = runCatching { LocalDate.parse(date) }.getOrNull() ?: return "未安排日期"
    val today = LocalDate.now()
    return when (parsed) {
        today -> "今天"
        today.plusDays(1) -> "明天"
        else -> parsed.format(DateTimeFormatter.ofPattern("M月d日 EEEE", Locale.CHINA))
    }
}

private fun calendarAgendaDate(task: Task, rangeStart: LocalDate): LocalDate? =
    calendarTaskStart(task)?.let { if (it.isBefore(rangeStart)) rangeStart else it }

internal fun projectDisplayName(project: TaskProject): String =
    if (project.id == "inbox") "收集箱" else project.name

private fun taskPageTitle(
    tab: TaskTab,
    selectedProjectId: String,
    projects: List<TaskProject>,
): String = when {
    tab == TaskTab.Today -> "今天"
    tab == TaskTab.Lists && selectedProjectId != "全部" ->
        projects.firstOrNull { it.id == selectedProjectId }?.let(::projectDisplayName) ?: "清单"
    else -> tab.title
}

internal fun taskListComparator(mode: TaskSortMode, taskById: Map<String, Task>): Comparator<Task> {
    fun root(task: Task): Task = task.parentId?.let { taskById[it] } ?: task
    fun isPinned(task: Task): Boolean =
        task.pinned || task.repeatSeriesId?.let { taskById[it]?.pinned } == true

    val dateOrder = compareBy<Task> { root(it).scheduleDate }
        .thenBy { root(it).scheduleTime }
    val selectedOrder = when (mode) {
        TaskSortMode.Date -> dateOrder
        TaskSortMode.Priority -> compareByDescending<Task> { root(it).priority.ordinal }.thenComparing(dateOrder)
        TaskSortMode.Created -> compareByDescending<Task> { root(it).createdAt }.thenComparing(dateOrder)
        TaskSortMode.Title -> compareBy<Task, String>(Collator.getInstance(Locale.CHINA)) { root(it).title }.thenComparing(dateOrder)
    }
    return compareBy<Task> { it.completed }
        .then(compareByDescending<Task> { isPinned(it) })
        .thenComparing(selectedOrder)
        .thenBy { root(it).id }
        .thenBy { if (it.parentId.isNullOrBlank()) 0 else 1 }
        .thenBy { it.scheduleDate }
        .thenBy { it.scheduleTime }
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
    val settings = remember { SiyuanSettingsStore(context) }
    val s3Settings = remember { S3SettingsStore(context) }
    val httpSettings = remember { HttpSettingsStore(context) }
    val httpAuth = remember { HttpAuthClient(context) }
    val externalCalendarStore = remember { ExternalCalendarStore(context) }
    val categoryStore = remember { TaskCategoryStore(context) }
    val projectStore = remember { TaskProjectStore(context) }
    val projectFolderStore = remember { ProjectFolderStore(context) }
    val taskFilterStore = remember { TaskFilterStore(context) }
    val kanbanStatusStore = remember { TaskKanbanStatusStore(context) }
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
    var httpAccountEmail by remember { mutableStateOf(httpSettings.accountEmail()) }
    var httpAccountDisplayName by remember { mutableStateOf(httpSettings.accountDisplayName()) }
    var httpWorkspaceName by remember { mutableStateOf(httpSettings.workspaceName()) }
    var taskTab by rememberSaveable {
        mutableStateOf(TaskTab.entries.firstOrNull { it.name == initialUiState.tab }?.takeIf { it in taskTabs } ?: TaskTab.Today)
    }
    var mainSection by rememberSaveable {
        mutableStateOf(
            MainSection.entries.firstOrNull { it.name == initialUiState.section } ?: MainSection.Tasks,
        )
    }
    val visibleMainSections = remember(appSettings.mainTabs) {
        appSettings.mainTabs.map(MainTabId::toMainSection)
    }
    val rootMainSection = visibleMainSections.firstOrNull() ?: MainSection.Tasks
    LaunchedEffect(visibleMainSections) {
        if (mainSection !in visibleMainSections) {
            mainSection = visibleMainSections.firstOrNull() ?: MainSection.Tasks
        }
    }
    var selectedDate by rememberSaveable { mutableStateOf(initialUiState.selectedDate) }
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
    var syncing by remember { mutableStateOf(false) }
    var pendingTaskActionIds by remember { mutableStateOf<Set<String>>(emptySet()) }
    var bulkTaskActionInFlight by remember { mutableStateOf(false) }
    var syncingMessage by remember { mutableStateOf("正在同步思源任务…") }
    var syncQueued by remember { mutableStateOf(false) }
    var syncQueuedManual by remember { mutableStateOf(false) }
    var lastSyncAt by remember {
        mutableStateOf(
            if (httpSettings.isConfigured()) httpSettings.lastSyncAt() else settings.lastSyncAt(),
        )
    }
    var syncStatus by rememberSaveable {
        mutableStateOf(
            if (httpSettings.isConfigured()) httpSettings.lastSyncStatus() else settings.lastSyncStatus(),
        )
    }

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

    suspend fun clearLocalAccountData() {
        val localTaskIds = runCatching {
            repository.all(includeDeleted = true).map { it.id }
        }.getOrDefault(emptyList())
        withContext(Dispatchers.IO) {
            runCatching { repository.close() }
            ExternalCalendarStore(context).let { store ->
                runCatching { store.clearAll() }
                runCatching { store.close() }
            }
            listOf(
                "task_categories",
                "task_projects",
                "project_folders",
                "task_kanban_statuses",
                "task_filters",
                "task_ui_state",
            ).forEach { name ->
                context.getSharedPreferences(name, Context.MODE_PRIVATE).edit().clear().commit()
            }
            context.deleteDatabase("qinghui_tasks.db")
        }
        localTaskIds.forEach { NotificationScheduler.cancel(context, it) }
        TaskEvents.notifyChanged(context)
        tasks = emptyList()
        conflictTasks = emptyList()
        categories = categoryStore.active()
        projects = projectStore.all()
        projectFolders = projectFolderStore.all()
        kanbanStatuses = kanbanStatusStore.all()
        savedFilters = taskFilterStore.all()
        externalSubscriptions = emptyList()
        externalEvents = emptyList()
    }

    suspend fun refresh() {
        if (httpSettings.consumeSessionInvalidation()) {
            clearLocalAccountData()
        }
        val rows = repository.all(includeDeleted = true)
        tasks = rows.filterNot { it.deleted }
        conflictTasks = rows.filter { it.hasAnySyncConflict }
        httpAccountEmail = httpSettings.accountEmail()
        httpAccountDisplayName = httpSettings.accountDisplayName()
        httpWorkspaceName = httpSettings.workspaceName()
        externalSubscriptions = externalCalendarStore.subscriptions()
        val today = LocalDate.now()
        externalEvents = externalCalendarStore.events(
            today.minusYears(2).toString(),
            today.plusYears(5).toString(),
        )
    }

    fun requestSync(manual: Boolean) {
        val httpConfigured = httpSettings.isConfigured()
        val siyuanConfigured = settings.baseUrl().isNotBlank() && settings.token().isNotBlank()
        val s3Configured = s3Settings.isConfigured()
        if (!manual && httpConfigured && !httpSettings.autoSyncEnabled()) return
        if (!manual && !httpConfigured && !settings.autoSyncEnabled()) return
        if (!httpConfigured && !siyuanConfigured && !s3Configured) {
            if (manual) Toast.makeText(context, "请先配置清辉服务器同步", Toast.LENGTH_LONG).show()
            return
        }
        if (syncing) {
            syncQueued = true
            syncQueuedManual = syncQueuedManual || manual
            return
        }
        syncing = true
        syncingMessage = "正在同步任务…"
        scope.launch {
            val summaries = mutableListOf<String>()
            val failures = mutableListOf<String>()
            try {
                SyncCoordinator.withLock {
                    if (httpConfigured) {
                        syncingMessage = "正在同步清辉服务器…"
                        try {
                            val result = HttpSyncClient(context).sync()
                            summaries += "服务器拉取 ${result.pulled}、推送 ${result.pushed}、重复 ${result.duplicates}、冲突 ${result.conflicts}"
                        } catch (error: Exception) {
                            failures += "服务器：${error.message ?: "请检查网络和设置"}"
                        }
                        try {
                            val result = ExternalCalendarSyncClient(context).syncAll()
                            summaries += "外部日历 ${result.subscriptions} 个订阅、${result.events} 条日程"
                        } catch (error: Exception) {
                            failures += "外部日历：${error.message ?: "同步失败"}"
                        }
                    } else {
                        if (siyuanConfigured) {
                            syncingMessage = "正在同步思源任务…"
                            try {
                                val result = SiyuanSyncClient(context).sync()
                                result.categories?.let { categoryStore.save(it) }
                                result.projects?.let { projectStore.save(it) }
                                result.projectFolders?.let { projectFolderStore.save(it) }
                                result.kanbanStatuses?.let { kanbanStatusStore.save(it) }
                                summaries += "思源拉取 ${result.pulled}、推送 ${result.pushed}、删除 ${result.deleted}、冲突 ${result.conflicts}"
                            } catch (error: Exception) {
                                failures += "思源：${error.message ?: "请检查网络和设置"}"
                            }
                        }
                        if (s3Configured) {
                            syncingMessage = "正在同步 S3 备份…"
                            try {
                                val result = S3SyncClient(context).sync()
                                summaries += "S3 拉取 ${result.pulled}、推送 ${result.pushed}"
                            } catch (error: Exception) {
                                failures += "S3：${error.message ?: "请检查网络和设置"}"
                            }
                        }
                    }
                    val allSyncedRows = repository.all(includeDeleted = true)
                    allSyncedRows.filter { it.deleted }.forEach { NotificationScheduler.cancel(context, it.id) }
                    val refreshed = allSyncedRows.filterNot { it.deleted }
                    tasks = refreshed
                    conflictTasks = allSyncedRows.filter { it.hasAnySyncConflict }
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
                    refreshed.forEach { NotificationScheduler.schedule(context, it) }
                    lastSyncAt = System.currentTimeMillis()
                    syncStatus = if (failures.isEmpty()) {
                        "同步完成：${summaries.joinToString("；")}"
                    } else {
                        "同步失败：${failures.joinToString("；")}" + if (summaries.isNotEmpty()) "；已完成：${summaries.joinToString("；")}" else ""
                    }
                    if (httpConfigured) {
                        httpSettings.recordSyncStatus(syncStatus, lastSyncAt)
                    } else {
                        settings.recordSyncCompleted(lastSyncAt)
                        settings.recordSyncStatus(syncStatus)
                    }
                    if (manual) Toast.makeText(context, syncStatus, Toast.LENGTH_LONG).show()
                }
            } catch (error: Exception) {
                syncStatus = "同步失败：${error.message ?: "请检查网络和同步设置"}"
                if (httpConfigured) httpSettings.recordSyncStatus(syncStatus) else settings.recordSyncStatus(syncStatus)
                if (manual) Toast.makeText(context, syncStatus, Toast.LENGTH_LONG).show()
            } finally {
                syncing = false
                if (httpSettings.consumeSessionInvalidation()) {
                    clearLocalAccountData()
                }
                httpAccountEmail = httpSettings.accountEmail()
                httpAccountDisplayName = httpSettings.accountDisplayName()
                httpWorkspaceName = httpSettings.workspaceName()
                if (syncQueued) {
                    val queuedManual = syncQueuedManual
                    syncQueued = false
                    syncQueuedManual = false
                    requestSync(queuedManual)
                }
            }
        }
    }

    LaunchedEffect(activity?.resumeVersion) {
        if ((activity?.resumeVersion ?: 0) > 1) {
            refresh()
            requestSync(manual = false)
        }
    }

    fun requestS3ConnectionTest() {
        if (syncing) return
        syncing = true
        syncingMessage = "正在测试 S3 连接…"
        scope.launch {
            try {
                syncStatus = S3SyncClient(context).testConnection()
            } catch (error: Exception) {
                syncStatus = "S3 连接失败：${error.message ?: "请检查网络和设置"}"
            } finally {
                settings.recordSyncStatus(syncStatus)
                syncing = false
                syncingMessage = "正在同步任务…"
            }
        }
    }

    fun requestConnectionTest(url: String, token: String) {
        if (syncing) return
        syncing = true
        syncingMessage = "正在测试思源连接…"
        val effectiveToken = token.ifBlank { settings.token() }
        scope.launch {
            try {
                val result = SiyuanSyncClient(context).testConnection(url, effectiveToken)
                syncStatus = if (result.reminderFileMissing) {
                    "连接成功：reminder.json 尚不存在；清单 ${result.projectCount}，分类 ${result.categoryCount}，看板状态 ${result.kanbanStatusCount}"
                } else {
                    "连接成功：任务 ${result.taskCount}，清单 ${result.projectCount}，分类 ${result.categoryCount}，看板状态 ${result.kanbanStatusCount}"
                }
                settings.recordSyncStatus(syncStatus)
            } catch (error: Exception) {
                syncStatus = "连接失败：${error.message ?: "请检查网络和思源设置"}"
                settings.recordSyncStatus(syncStatus)
            } finally {
                syncing = false
                syncingMessage = "正在同步思源任务…"
            }
        }
    }

    fun authenticateHttp(
        url: String,
        register: Boolean,
        displayName: String,
        email: String,
        password: String,
        autoSync: Boolean,
    ) {
        if (syncing) return
        syncing = true
        syncingMessage = if (register) "正在创建账号…" else "正在登录…"
        var authenticated = false
        var preSyncFailed = false
        scope.launch {
            try {
                SyncCoordinator.withLock {
                    if (httpSettings.isConfigured()) {
                        try {
                            HttpSyncClient(context).sync()
                        } catch (error: Exception) {
                            if (httpSettings.consumeSessionInvalidation()) {
                                clearLocalAccountData()
                            } else {
                                syncStatus = "切换账号前同步失败：${error.message ?: "请稍后重试"}"
                                Toast.makeText(context, syncStatus, Toast.LENGTH_LONG).show()
                                preSyncFailed = true
                            }
                        }
                    }
                    if (!preSyncFailed) {
                        val session = if (register) {
                            httpAuth.register(url, displayName, email, password)
                        } else {
                            httpAuth.login(url, email, password)
                        }
                        val previousEmail = httpSettings.accountEmail()
                        val previousWorkspace = httpSettings.workspaceId()
                        val previousUrl = httpSettings.baseUrl()
                        if (previousEmail.isNotBlank() &&
                            (
                                !previousEmail.equals(session.email, ignoreCase = true) ||
                                    previousWorkspace != session.workspaceId ||
                                    previousUrl.trimEnd('/') != url.trim().trimEnd('/')
                                )
                        ) {
                            clearLocalAccountData()
                        }
                        httpSettings.saveSession(
                            baseUrl = url,
                            token = session.token,
                            email = session.email,
                            displayName = session.displayName,
                            workspaceId = session.workspaceId,
                            workspaceName = session.workspaceName,
                            expiresAt = session.expiresAt,
                        )
                        httpSettings.setAutoSyncEnabled(autoSync)
                        httpAccountEmail = session.email
                        httpAccountDisplayName = session.displayName
                        httpWorkspaceName = session.workspaceName
                        syncStatus = if (register) {
                            "账号已创建：${session.email}"
                        } else {
                            "已登录：${session.email}"
                        }
                        httpSettings.recordSyncStatus(syncStatus)
                        SyncWorkScheduler.refresh(context)
                        authenticated = true
                    }
                }
            } catch (error: Exception) {
                syncStatus = if (register) {
                    "注册失败：${error.message ?: "请检查邮箱、密码和服务器"}"
                } else {
                    "登录失败：${error.message ?: "请检查邮箱、密码和服务器"}"
                }
                if (httpSettings.isConfigured()) httpSettings.recordSyncStatus(syncStatus)
            } finally {
                syncing = false
                syncingMessage = "正在同步任务…"
            }
            if (authenticated) {
                showHttpSettings = false
                if (settingsChildActive) {
                    settingsChildActive = false
                    showSettings = true
                }
                Toast.makeText(context, syncStatus, Toast.LENGTH_SHORT).show()
                requestSync(manual = true)
            }
        }
    }

    fun logoutHttpAccount() {
        if (syncing) return
        val config = httpSettings.config()
        syncing = true
        syncingMessage = "正在退出账号…"
        scope.launch {
            try {
                SyncCoordinator.withLock {
                    if (config != null) {
                        try {
                            HttpSyncClient(context).sync()
                            httpAuth.logout(config)
                        } catch (error: Exception) {
                            if (!httpSettings.consumeSessionInvalidation()) throw error
                        }
                    }
                    httpSettings.clearSession()
                    clearLocalAccountData()
                    httpSettings.consumeSessionInvalidation()
                }
                httpAccountEmail = ""
                httpAccountDisplayName = ""
                httpWorkspaceName = ""
                syncStatus = "已退出服务器账号"
                refresh()
            } catch (error: Exception) {
                syncStatus = "退出失败：${error.message ?: "请先完成同步后重试"}"
                Toast.makeText(context, syncStatus, Toast.LENGTH_LONG).show()
            } finally {
                syncing = false
                syncingMessage = "正在同步任务…"
            }
        }
    }

    LaunchedEffect(Unit) {
        refresh()
        SyncWorkScheduler.refresh(context)
        requestSync(manual = false)
    }
    DisposableEffect(context) {
        val receiver = object : BroadcastReceiver() {
            override fun onReceive(receiverContext: android.content.Context?, intent: Intent?) {
                scope.launch {
                    refresh()
                    if (intent?.action == MainActivity.ACTION_REMOTE_SYNC_COMPLETED) {
                        categories = categoryStore.active()
                        projects = projectStore.all()
                        projectFolders = projectFolderStore.all()
                        kanbanStatuses = kanbanStatusStore.all()
                        savedFilters = taskFilterStore.all()
                        lastSyncAt = if (httpSettings.isConfigured()) httpSettings.lastSyncAt() else settings.lastSyncAt()
                        syncStatus = if (httpSettings.isConfigured()) httpSettings.lastSyncStatus() else settings.lastSyncStatus()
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
        if (uri != null) {
            scope.launch {
                runCatching {
                    withContext(Dispatchers.IO) {
                        val bytes = TaskBackup.encode(
                            repository.all(includeDeleted = true),
                            categoryStore.all(),
                            projectStore.all(),
                            kanbanStatusStore.all(),
                            projectFolderStore.all(),
                            taskFilterStore.all(includeDeleted = true),
                        )
                        val output = context.contentResolver.openOutputStream(uri, "w")
                            ?: error("无法写入所选文件")
                        output.use { it.write(bytes) }
                        bytes.size
                    }
                }.onSuccess { size ->
                    Toast.makeText(context, "备份已导出（${size / 1024} KB）", Toast.LENGTH_LONG).show()
                }.onFailure { error ->
                    Toast.makeText(context, "导出失败：${error.message ?: "无法写入文件"}", Toast.LENGTH_LONG).show()
                }
            }
        }
    }

    val importBackupLauncher = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        if (uri != null) {
            scope.launch {
                runCatching {
                    val bytes = withContext(Dispatchers.IO) {
                        val input = context.contentResolver.openInputStream(uri) ?: error("无法读取所选文件")
                        input.use(TaskBackup::readLimited)
                    }
                    withContext(Dispatchers.IO) { TaskBackup.decode(bytes) }
                }.onSuccess { pendingBackup = it }
                    .onFailure { error ->
                        Toast.makeText(context, "无法导入：${error.message ?: "备份文件无效"}", Toast.LENGTH_LONG).show()
                    }
            }
        }
    }

    fun ensureReminderAccess(task: Task) {
        if (!task.hasReminderTimeConfiguration) return
        if (Build.VERSION.SDK_INT >= 33 && ContextCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS) != android.content.pm.PackageManager.PERMISSION_GRANTED) {
            NotificationScheduler.schedule(context, task)
            notificationPermission.launch(Manifest.permission.POST_NOTIFICATIONS)
            return
        }
        NotificationScheduler.schedule(context, task)
        requestExactAlarmAccess()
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
                val updated = target.withPinned(!target.pinned)
                repository.save(updated)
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
        val willComplete = !task.completed
        scope.launch {
            var completedTaskForUndo: Task? = null
            try {
                val series = task.repeatSeriesId?.let { seriesId -> tasks.firstOrNull { it.id == seriesId } }
                if (series != null && task.repeatInstanceDate != null) {
                    val updated = series.withRepeatInstanceCompletion(task.repeatInstanceDate, !task.completed)
                    repository.save(updated)
                    ensureReminderAccess(updated)
                    if (willComplete) completedTaskForUndo = task.copy(completed = true)
                } else {
                    val updated = task.withCompletion(!task.completed)
                    repository.save(updated)
                    if (updated.completed) NotificationScheduler.cancel(context, task.id) else ensureReminderAccess(updated)
                    if (updated.completed) completedTaskForUndo = updated
                }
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
        val instanceDate = task.repeatInstanceDate ?: return
        val series = task.repeatSeriesId?.let { seriesId -> tasks.firstOrNull { it.id == seriesId } } ?: return
        if (task.id in pendingTaskActionIds) return
        pendingTaskActionIds = pendingTaskActionIds + task.id
        scope.launch {
            try {
                val updated = series.withRepeatInstanceSkipped(instanceDate)
                NotificationScheduler.cancel(context, series.id)
                repository.save(updated)
                if (updated.hasReminderTimeConfiguration) ensureReminderAccess(updated)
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
                val series = taskToDelete.repeatSeriesId?.let { seriesId -> tasks.firstOrNull { it.id == seriesId } }
                val instanceDate = taskToDelete.repeatInstanceDate
                val target = if (deleteSeries && series != null) series else taskToDelete
                val message = if (series != null && instanceDate != null && !deleteSeries) {
                    val updated = series.withRepeatInstanceSkipped(instanceDate)
                    NotificationScheduler.cancel(context, series.id)
                    repository.save(updated)
                    if (updated.hasReminderTimeConfiguration) ensureReminderAccess(updated)
                    "已跳过本次重复任务"
                } else {
                    NotificationScheduler.cancel(context, target.id)
                    repository.delete(target, preserveTombstone = s3Settings.isConfigured())
                    when {
                        target.baselineJson.isNotBlank() -> "已标记删除，下次同步时会从云端清单移除"
                        s3Settings.isConfigured() -> "已删除，将在下次 S3 同步时清除云端副本"
                        else -> "任务已删除"
                    }
                }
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
                Toast.makeText(context, message, Toast.LENGTH_LONG).show()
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
                val updates = linkedMapOf<String, Task>()
                overdueTasks.forEach { overdueTask ->
                    val startDate = calendarTaskStart(overdueTask) ?: return@forEach
                    val dayShift = ChronoUnit.DAYS.between(startDate, targetDate)
                    val shiftedEndDate = if (overdueTask.endDate.isBlank()) {
                        ""
                    } else {
                        val endDate = runCatching { LocalDate.parse(overdueTask.endDate) }.getOrElse { startDate }
                        endDate.plusDays(dayShift).toString()
                    }
                    val movedOccurrence = overdueTask.copy(
                        dueDate = targetDate.toString(),
                        endDate = shiftedEndDate,
                        updatedAt = System.currentTimeMillis(),
                        dirty = true,
                    )
                    val seriesId = overdueTask.repeatSeriesId
                    val instanceDate = overdueTask.repeatInstanceDate
                    if (seriesId != null && instanceDate != null) {
                        val series = updates[seriesId] ?: tasks.firstOrNull { it.id == seriesId } ?: return@forEach
                        updates[seriesId] = series.withRepeatInstanceEdits(instanceDate, movedOccurrence)
                    } else {
                        updates[overdueTask.id] = movedOccurrence
                    }
                }
                updates.values.forEach { updatedTask ->
                    NotificationScheduler.cancel(context, updatedTask.id)
                    repository.save(updatedTask)
                    if (updatedTask.hasReminderTimeConfiguration) ensureReminderAccess(updatedTask)
                }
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
    val canResetTaskTab = mainSection == MainSection.Tasks &&
        mainSection == rootMainSection &&
        taskTab != TaskTab.Today
    val hasNestedNavigation = showCompletedTasks ||
        showSettingsPage ||
        showManagement ||
        searchOpen ||
        drawerVisible ||
        mainSection != rootMainSection ||
        canResetTaskTab
    BackHandler(enabled = hasNestedNavigation) {
        when {
            showCompletedTasks -> showCompletedTasks = false
            showSettingsPage -> showSettingsPage = false
            showManagement -> {
                showManagement = false
                scope.launch { drawerState.open() }
            }
            searchOpen -> closeSearch()
            drawerVisible -> scope.launch { drawerState.close() }
            mainSection != rootMainSection -> mainSection = rootMainSection
            canResetTaskTab -> taskTab = TaskTab.Today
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
            ) {
                Column(
                    Modifier.fillMaxSize().statusBarsPadding().navigationBarsPadding(),
                ) {
                    TaskNavigationDrawer(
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
        snackbarHost = { SnackbarHost(snackbarHostState) },
        bottomBar = {
            if (visibleMainSections.size > 1) {
                NavigationBar(
                    containerColor = Surface,
                    tonalElevation = 0.dp,
                ) {
                    visibleMainSections.forEach { section ->
                        NavigationBarItem(
                            modifier = Modifier.testTag("nav-${section.name}"),
                            selected = mainSection == section,
                            onClick = {
                                haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                                navigateToSection(section)
                            },
                            icon = {
                                Icon(
                                    when (section) {
                                        MainSection.Tasks -> Icons.Outlined.Checklist
                                        MainSection.Matrix -> Icons.Outlined.GridView
                                        MainSection.Calendar -> Icons.Outlined.CalendarMonth
                                    },
                                    contentDescription = null,
                                )
                            },
                            label = { Text(section.title) },
                            colors = navigationItemColors(),
                        )
                    }
                }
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
                        CalendarPageHeader(
                            selectedDate = selectedDate,
                            calendarViewMode = calendarViewMode,
                            calendarMonthStyle = calendarMonthStyle,
                            calendarWeekGrid = calendarWeekGrid,
                            pendingCount = currentTasks.count { !it.completed },
                            query = query,
                            searchOpen = searchOpen && activeSection == mainSection,
                            onPrevious = { selectedDate = calendarStep(selectedDate, calendarViewMode, -1) },
                            onNext = { selectedDate = calendarStep(selectedDate, calendarViewMode, 1) },
                            onToday = { selectedDate = Task.today() },
                            onPickDate = {
                                val initial = runCatching { LocalDate.parse(selectedDate) }.getOrElse { LocalDate.now() }
                                DatePickerDialog(context, { _, year, month, day ->
                                    selectedDate = "%04d-%02d-%02d".format(year, month + 1, day)
                                }, initial.year, initial.monthValue - 1, initial.dayOfMonth).show()
                            },
                            onSelectMode = { calendarViewMode = it },
                            onSelectMonthStyle = { calendarMonthStyle = it },
                            onToggleWeekGrid = { calendarWeekGrid = !calendarWeekGrid },
                            onOpenDrawer = { scope.launch { drawerState.open() } },
                            onToggleSearch = {
                                if (searchOpen) closeSearch() else searchOpen = true
                            },
                            onQueryChange = { query = it },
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
                        repository.save(task)
                        if (task.hasReminderTimeConfiguration) ensureReminderAccess(task)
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
        TaskEditorSheet(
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
                if (editorSaving) return@TaskEditorSheet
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
                if (editorSaving) return@TaskEditorSheet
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
                            NotificationScheduler.cancel(context, savedTask.id)
                            repository.save(savedTask)
                            if (!savedTask.completed) ensureReminderAccess(savedTask)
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
                if (editorSaving) return@TaskEditorSheet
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
        SiyuanSettingsDialog(
            initialUrl = settings.baseUrl(),
            tokenAlreadySaved = settings.token().isNotBlank(),
            initialAutoSync = settings.autoSyncEnabled(),
            httpConfigured = httpSettings.isConfigured(),
            httpAutoSync = httpSettings.autoSyncEnabled(),
            lastSyncAt = lastSyncAt,
            syncStatus = syncStatus,
            syncing = syncing,
            syncingMessage = syncingMessage,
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
                settings.save(url, token)
                SyncWorkScheduler.refresh(context)
                Toast.makeText(context, "思源连接信息已保存", Toast.LENGTH_SHORT).show()
            },
            onAutoSyncChanged = { enabled ->
                settings.setAutoSyncEnabled(enabled)
                SyncWorkScheduler.refresh(context)
                if (enabled) requestSync(manual = false)
            },
            onHttpAutoSyncChanged = { enabled ->
                httpSettings.setAutoSyncEnabled(enabled)
                SyncWorkScheduler.refresh(context)
                if (enabled) requestSync(manual = false)
            },
            onTestConnection = { url, token -> requestConnectionTest(url, token) },
            onSync = { requestSync(manual = true) },
            onExportBackup = {
                val filename = "清辉清单备份-${java.time.LocalDateTime.now().format(DateTimeFormatter.ofPattern("yyyyMMdd-HHmm"))}.json"
                runCatching { exportBackupLauncher.launch(filename) }
                    .onFailure { error -> Toast.makeText(context, "系统没有可用的文件保存器：${error.message ?: "请安装文件管理器"}", Toast.LENGTH_LONG).show() }
            },
            onImportBackup = {
                runCatching { importBackupLauncher.launch(arrayOf(TaskBackup.MIME_TYPE, "text/plain", "*/*")) }
                    .onFailure { error -> Toast.makeText(context, "系统没有可用的文件选择器：${error.message ?: "请安装文件管理器"}", Toast.LENGTH_LONG).show() }
            },
        )
    }

    if (showHttpSettings) {
        HttpSettingsDialog(
            initialUrl = httpSettings.baseUrl(),
            accountEmail = httpAccountEmail,
            accountDisplayName = httpAccountDisplayName,
            workspaceName = httpWorkspaceName,
            loggedIn = httpSettings.isConfigured(),
            initialAutoSync = httpSettings.autoSyncEnabled(),
            syncStatus = syncStatus,
            syncing = syncing,
            syncingMessage = syncingMessage,
            onDismiss = {
                showHttpSettings = false
                if (settingsChildActive) {
                    settingsChildActive = false
                    showSettings = true
                }
            },
            onAuthenticate = { url, register, displayName, email, password, autoSync ->
                authenticateHttp(url, register, displayName, email, password, autoSync)
            },
            onLogout = ::logoutHttpAccount,
        )
    }

    if (showS3Settings) {
        S3SettingsDialog(
            initialEndpoint = s3Settings.endpoint(),
            initialBucket = s3Settings.bucket(),
            initialObjectKey = s3Settings.objectKey(),
            initialRegion = s3Settings.region(),
            initialAccessKeyId = s3Settings.accessKeyId(),
            secretAlreadySaved = s3Settings.hasSecret(),
            syncing = syncing,
            syncingMessage = syncingMessage,
            syncStatus = syncStatus,
            onDismiss = {
                showS3Settings = false
                if (settingsChildActive) {
                    settingsChildActive = false
                    showSettings = true
                }
            },
            onSave = { endpoint, bucket, objectKey, region, accessKeyId, secret ->
                runCatching { s3Settings.save(endpoint, bucket, objectKey, region, accessKeyId, secret) }
                    .onSuccess {
                        SyncWorkScheduler.refresh(context)
                        Toast.makeText(context, "S3 连接信息已保存", Toast.LENGTH_SHORT).show()
                    }
                    .onFailure { error -> Toast.makeText(context, error.message ?: "S3 设置无效", Toast.LENGTH_LONG).show() }
                    .isSuccess
            },
            onTestConnection = { requestS3ConnectionTest() },
            onSync = {
                showS3Settings = false
                if (settingsChildActive) {
                    settingsChildActive = false
                    showSettings = true
                }
                requestSync(manual = true)
            },
            onClear = {
                s3Settings.clear()
                SyncWorkScheduler.refresh(context)
                Toast.makeText(context, "S3 连接信息已清除", Toast.LENGTH_SHORT).show()
            },
        )
    }

    if (showNewProject) {
        NewProjectDialog(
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
        NewCategoryDialog(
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
        EditProjectDialog(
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
        EditCategoryDialog(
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
        AlertDialog(
            onDismissRequest = { pendingBackup = null },
            title = { Text("合并本地备份", fontWeight = FontWeight.Bold) },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text("文件导出时间：${backup.exportedAt.ifBlank { "未知" }}", color = Muted, fontSize = 12.sp)
                    Text("包含任务 ${backup.tasks.size} 条、分类 ${backup.categories.size} 个、清单 ${backup.projects.size} 个、看板状态 ${backup.kanbanStatuses.size} 个、筛选器 ${backup.taskFilters.size} 个。")
                    Text("只补入本机不存在的 ID；已有任务、分类、清单和看板状态保持原样。任务的重复实例状态、删除标记、思源同步基线与冲突信息会随备份恢复。", color = Muted, fontSize = 12.sp)
                }
            },
            confirmButton = {
                TextButton(onClick = {
                    pendingBackup = null
                    scope.launch {
                        runCatching {
                            val existingIds = repository.all(includeDeleted = true).mapTo(mutableSetOf()) { it.id }
                            val newTasks = backup.tasks.filter { it.id !in existingIds }
                            val importedTasks = repository.insertMissing(backup.tasks)
                            val storedCategories = categoryStore.all()
                            val existingCategoryIds = storedCategories.mapTo(mutableSetOf()) { it.id }
                            val newCategories = backup.categories.filter { it.id !in existingCategoryIds }
                            val mergedCategories = storedCategories + newCategories
                            categoryStore.save(mergedCategories)
                            categories = mergedCategories.filter { it.deletedAt == null }
                            val existingProjectIds = projects.mapTo(mutableSetOf()) { it.id }
                            val newProjects = backup.projects.filter { it.id !in existingProjectIds }
                            val mergedProjects = projects + newProjects
                            projectStore.save(mergedProjects)
                            projects = mergedProjects
                            val existingStatusIds = kanbanStatuses.mapTo(mutableSetOf()) { it.projectId to it.id }
                            val newStatuses = backup.kanbanStatuses.filter { (it.projectId to it.id) !in existingStatusIds }
                            val mergedStatuses = (kanbanStatuses + newStatuses).sortedWith(compareBy<TaskKanbanStatus> { it.sort }.thenBy { it.id })
                            kanbanStatusStore.save(mergedStatuses)
                            kanbanStatuses = mergedStatuses
                            val existingFolderIds = projectFolders.mapTo(mutableSetOf()) { it.id }
                            val newFolders = backup.projectFolders.filter { it.id !in existingFolderIds }
                            val mergedFolders = projectFolders + newFolders
                            projectFolderStore.save(mergedFolders)
                            projectFolders = mergedFolders
                            val storedFilters = taskFilterStore.all(includeDeleted = true)
                            val newFilters = backup.taskFilters.filter { filter ->
                                storedFilters.none { it.id == filter.id }
                            }
                            val mergedFilters = com.qinghui.tasks.data.mergeSavedFilters(
                                storedFilters,
                                backup.taskFilters,
                            )
                            taskFilterStore.save(mergedFilters)
                            savedFilters = mergedFilters.filter { !it.deleted }
                            refresh()
                            newTasks.filter { !it.deleted }.forEach { NotificationScheduler.schedule(context, it) }
                            newTasks.firstOrNull { !it.deleted && it.hasReminderTimeConfiguration }?.let(::ensureReminderAccess)
                            requestSync(manual = false)
                            "已补入 $importedTasks 条任务、${newCategories.size} 个分类、${newProjects.size} 个清单、${newStatuses.size} 个看板状态和 ${newFilters.size} 个筛选器；跳过 ${backup.tasks.size - importedTasks} 条已存在任务。"
                        }.onSuccess { message ->
                            Toast.makeText(context, message, Toast.LENGTH_LONG).show()
                        }.onFailure { error ->
                            Toast.makeText(context, "恢复失败：${error.message ?: "写入本机数据失败"}", Toast.LENGTH_LONG).show()
                        }
                    }
                }) { Text("合并恢复") }
            },
            dismissButton = { TextButton(onClick = { pendingBackup = null }) { Text("取消") } },
        )
    }

    if (showConflicts) {
        SyncConflictDialog(
            tasks = conflictTasks,
            onDismiss = {
                showConflicts = false
                if (settingsChildActive) {
                    settingsChildActive = false
                    showSettings = true
                }
            },
            onResolve = { conflictedTask, useSiyuanVersion ->
                scope.launch {
                    runCatching {
                        if (conflictedTask.hasHttpSyncConflict) {
                            if (useSiyuanVersion) {
                                if (conflictedTask.httpConflictRemoteDeleted) {
                                    repository.delete(conflictedTask)
                                } else {
                                    val remote = HttpSyncClient(context).decodeRemoteTask(
                                        conflictedTask.httpConflictRemoteJson,
                                        conflictedTask.serverRevision,
                                    )
                                    repository.save(remote)
                                }
                            } else {
                                val remote = runCatching {
                                    HttpSyncClient(context).decodeRemoteTask(
                                        conflictedTask.httpConflictRemoteJson,
                                        conflictedTask.serverRevision,
                                    )
                                }.getOrNull()
                                repository.save(
                                    conflictedTask.copy(
                                        serverVersion = remote?.serverVersion ?: conflictedTask.serverVersion,
                                        dirty = true,
                                        deleted = false,
                                        httpConflictRemoteJson = "",
                                        httpConflictRemoteDeleted = false,
                                    ),
                                )
                            }
                        } else {
                            repository.resolveConflict(conflictedTask, useSiyuanVersion)
                        }
                    }
                        .onSuccess {
                            NotificationScheduler.cancel(context, conflictedTask.id)
                            refresh()
                            repository.all().forEach { NotificationScheduler.schedule(context, it) }
                            requestSync(manual = false)
                            if (conflictTasks.isEmpty()) {
                                showConflicts = false
                                if (settingsChildActive) {
                                    settingsChildActive = false
                                    showSettings = true
                                }
                            }
                            val choice = if (useSiyuanVersion) "已采用远端版本" else "已保留手机版本，下一次同步会写回"
                            Toast.makeText(context, choice, Toast.LENGTH_LONG).show()
                        }
                        .onFailure { error -> Toast.makeText(context, error.message ?: "解决冲突失败", Toast.LENGTH_LONG).show() }
                }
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
                    Text("版本 1.0.0", color = Ink, style = MaterialTheme.typography.titleSmall)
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

@Composable
private fun TaskPageHeader(
    currentTab: TaskTab,
    title: String,
    pendingCount: Int,
    filterSummary: String,
    filterActive: Boolean,
    query: String,
    searchOpen: Boolean,
    onOpenDrawer: () -> Unit,
    onOpenFilter: () -> Unit,
    onToggleSearch: () -> Unit,
    onQueryChange: (String) -> Unit,
    onShowSort: () -> Unit,
) {
    var menuExpanded by remember { mutableStateOf(false) }
    Column(Modifier.fillMaxWidth().background(Surface).statusBarsPadding()) {
        Row(
            modifier = Modifier.fillMaxWidth().heightIn(min = 56.dp).padding(horizontal = 4.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            IconButton(onClick = onOpenDrawer) {
                Icon(Icons.Filled.Menu, contentDescription = "打开清单导航", tint = Ink)
            }
            Column(Modifier.weight(1f)) {
                Text(
                    title,
                    color = Ink,
                    style = MaterialTheme.typography.headlineSmall,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
            IconButton(onClick = onToggleSearch) {
                Icon(
                    if (searchOpen) Icons.Filled.Close else Icons.Filled.Search,
                    contentDescription = if (searchOpen) "关闭搜索" else "搜索任务",
                    tint = Ink,
                )
            }
            Box {
                IconButton(onClick = { menuExpanded = true }) {
                    Icon(Icons.Filled.MoreVert, contentDescription = "更多操作", tint = Ink)
                }
                DropdownMenu(expanded = menuExpanded, onDismissRequest = { menuExpanded = false }) {
                    if (currentTab == TaskTab.Inbox || currentTab == TaskTab.Lists) {
                        DropdownMenuItem(
                            text = { Text("排序方式") },
                            onClick = { menuExpanded = false; onShowSort() },
                        )
                        HorizontalDivider()
                    }
                    DropdownMenuItem(
                        text = { Text(if (searchOpen) "关闭搜索" else "搜索任务") },
                        onClick = { menuExpanded = false; onToggleSearch() },
                    )
                }
            }
        }
        if (currentTab == TaskTab.Today && query.isBlank()) {
            Row(
                modifier = Modifier.fillMaxWidth().padding(horizontal = 20.dp).padding(bottom = 10.dp),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Text(
                    todayDisplay(Task.today()),
                    color = MutedStrong,
                    style = MaterialTheme.typography.labelLarge,
                )
                Text(
                    "$pendingCount 项待完成",
                    color = Muted,
                    style = MaterialTheme.typography.labelMedium,
                )
            }
        }
        if ((currentTab == TaskTab.Inbox || currentTab == TaskTab.Lists) && query.isBlank()) {
            TaskFilterRail(
                summary = filterSummary,
                filterActive = filterActive,
                onOpenFilter = onOpenFilter,
            )
        }
        if (searchOpen) {
            HeaderSearchField(query = query, onQueryChange = onQueryChange)
        }
        HorizontalDivider(color = Line, thickness = 1.dp)
    }
}

@Composable
private fun MatrixPageHeader(
    tasks: List<Task>,
    categories: List<TaskCategory>,
    projects: List<TaskProject>,
    selectedCategoryIds: Set<String>,
    selectedProjectId: String,
    selectedTagId: String,
    query: String,
    searchOpen: Boolean,
    onOpenDrawer: () -> Unit,
    onToggleSearch: () -> Unit,
    onQueryChange: (String) -> Unit,
    onToggleCategory: (String) -> Unit,
    onClearCategories: () -> Unit,
    onSelectProject: (String) -> Unit,
    onSelectTag: (String) -> Unit,
) {
    Column(Modifier.fillMaxWidth().background(Surface).statusBarsPadding()) {
        Row(
            modifier = Modifier.fillMaxWidth().heightIn(min = 64.dp).padding(start = 4.dp, end = 8.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            IconButton(onClick = onOpenDrawer) {
                Icon(Icons.Filled.Menu, contentDescription = "打开清单导航", tint = Ink)
            }
            Column(Modifier.weight(1f)) {
                Text("矩阵", color = Ink, style = MaterialTheme.typography.headlineSmall)
                Text(
                    "${tasks.size} 项待整理 · 高/中优先级重要 · 3 天内到期紧急",
                    color = Muted,
                    style = MaterialTheme.typography.labelMedium,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
            IconButton(onClick = onToggleSearch) {
                Icon(if (searchOpen) Icons.Filled.Close else Icons.Filled.Search, contentDescription = "搜索", tint = Ink)
            }
        }
        if (searchOpen) {
            HeaderSearchField(query = query, onQueryChange = onQueryChange)
        }
        if (query.isBlank()) {
            CalendarFilterStrip(
                categories = categories,
                projects = projects,
                selectedCategoryIds = selectedCategoryIds,
                selectedProjectId = selectedProjectId,
                selectedTagId = selectedTagId,
                onToggleCategory = onToggleCategory,
                onClearCategories = onClearCategories,
                onSelectProject = onSelectProject,
                onSelectTag = onSelectTag,
            )
        }
        HorizontalDivider(color = Line, thickness = 1.dp)
    }
}

@Composable
private fun CalendarPageHeader(
    selectedDate: String,
    calendarViewMode: CalendarViewMode,
    calendarMonthStyle: CalendarMonthStyle,
    calendarWeekGrid: Boolean,
    pendingCount: Int,
    query: String,
    searchOpen: Boolean,
    onPrevious: () -> Unit,
    onNext: () -> Unit,
    onToday: () -> Unit,
    onPickDate: () -> Unit,
    onSelectMode: (CalendarViewMode) -> Unit,
    onSelectMonthStyle: (CalendarMonthStyle) -> Unit,
    onToggleWeekGrid: () -> Unit,
    onOpenDrawer: () -> Unit,
    onToggleSearch: () -> Unit,
    onQueryChange: (String) -> Unit,
) {
    val largeFont = LocalDensity.current.fontScale >= 1.5f
    val title = if (largeFont) {
        calendarCompactPageTitle(selectedDate, calendarViewMode)
    } else {
        calendarPageTitle(selectedDate, calendarViewMode)
    }
    val subtitle = if (largeFont) {
        "${calendarViewMode.title}视图 · $pendingCount 项"
    } else {
        "${calendarViewMode.title}视图 · $pendingCount 项待完成"
    }
    Column(Modifier.fillMaxWidth().background(Surface).statusBarsPadding()) {
        if (largeFont) {
            Row(
                modifier = Modifier.fillMaxWidth().heightIn(min = 56.dp).padding(horizontal = 4.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                IconButton(onClick = onOpenDrawer) {
                    Icon(Icons.Filled.Menu, contentDescription = "打开清单导航", tint = Ink)
                }
                IconButton(onClick = onPrevious) {
                    Icon(Icons.Filled.ChevronLeft, contentDescription = "上一个时间段", tint = Ink)
                }
                Text(
                    title,
                    modifier = Modifier.weight(1f),
                    color = Ink,
                    style = MaterialTheme.typography.headlineSmall,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    textAlign = androidx.compose.ui.text.style.TextAlign.Center,
                )
                IconButton(onClick = onNext) {
                    Icon(Icons.Filled.ChevronRight, contentDescription = "下一个时间段", tint = Ink)
                }
            }
            Row(
                modifier = Modifier.fillMaxWidth().heightIn(min = 48.dp).padding(start = 20.dp, end = 4.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Text(
                    subtitle,
                    modifier = Modifier.weight(1f),
                    color = Muted,
                    style = MaterialTheme.typography.labelMedium,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
                CalendarOverflowButton(
                    calendarViewMode = calendarViewMode,
                    calendarMonthStyle = calendarMonthStyle,
                    calendarWeekGrid = calendarWeekGrid,
                    searchOpen = searchOpen,
                    onToday = onToday,
                    onPickDate = onPickDate,
                    onToggleSearch = onToggleSearch,
                    onSelectMode = onSelectMode,
                    onSelectMonthStyle = onSelectMonthStyle,
                    onToggleWeekGrid = onToggleWeekGrid,
                )
            }
        } else {
            Row(
                modifier = Modifier.fillMaxWidth().heightIn(min = 64.dp).padding(horizontal = 4.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                IconButton(onClick = onOpenDrawer) {
                    Icon(Icons.Filled.Menu, contentDescription = "打开清单导航", tint = Ink)
                }
                IconButton(onClick = onPrevious) {
                    Icon(Icons.Filled.ChevronLeft, contentDescription = "上一个时间段", tint = Ink)
                }
                Column(Modifier.weight(1f)) {
                    Text(
                        title,
                        color = Ink,
                        style = MaterialTheme.typography.headlineSmall,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                    Text(
                        subtitle,
                        color = Muted,
                        style = MaterialTheme.typography.labelMedium,
                    )
                }
                IconButton(onClick = onNext) {
                    Icon(Icons.Filled.ChevronRight, contentDescription = "下一个时间段", tint = Ink)
                }
                CalendarOverflowButton(
                    calendarViewMode = calendarViewMode,
                    calendarMonthStyle = calendarMonthStyle,
                    calendarWeekGrid = calendarWeekGrid,
                    searchOpen = searchOpen,
                    onToday = onToday,
                    onPickDate = onPickDate,
                    onToggleSearch = onToggleSearch,
                    onSelectMode = onSelectMode,
                    onSelectMonthStyle = onSelectMonthStyle,
                    onToggleWeekGrid = onToggleWeekGrid,
                )
            }
        }
        if (searchOpen) {
            HeaderSearchField(query = query, onQueryChange = onQueryChange)
        }
        HorizontalDivider(color = Line, thickness = 1.dp)
    }
}

@Composable
private fun CalendarOverflowButton(
    calendarViewMode: CalendarViewMode,
    calendarMonthStyle: CalendarMonthStyle,
    calendarWeekGrid: Boolean,
    searchOpen: Boolean,
    onToday: () -> Unit,
    onPickDate: () -> Unit,
    onToggleSearch: () -> Unit,
    onSelectMode: (CalendarViewMode) -> Unit,
    onSelectMonthStyle: (CalendarMonthStyle) -> Unit,
    onToggleWeekGrid: () -> Unit,
) {
    var menuExpanded by remember { mutableStateOf(false) }
    Box {
        IconButton(onClick = { menuExpanded = true }) {
            Icon(Icons.Filled.MoreVert, contentDescription = "日历视图与更多", tint = Ink)
        }
        DropdownMenu(expanded = menuExpanded, onDismissRequest = { menuExpanded = false }) {
            DropdownMenuItem(
                text = { Text("回到今天") },
                onClick = { menuExpanded = false; onToday() },
            )
            DropdownMenuItem(
                text = { Text("选择日期") },
                onClick = { menuExpanded = false; onPickDate() },
            )
            DropdownMenuItem(
                text = { Text(if (searchOpen) "关闭搜索" else "搜索任务") },
                onClick = { menuExpanded = false; onToggleSearch() },
            )
            HorizontalDivider()
            CalendarViewMode.entries.forEach { mode ->
                DropdownMenuItem(
                    text = {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Text("${mode.title}视图", modifier = Modifier.weight(1f))
                            if (calendarViewMode == mode) {
                                Icon(Icons.Filled.Check, contentDescription = null, tint = Blue, modifier = Modifier.size(17.dp))
                            }
                        }
                    },
                    onClick = { menuExpanded = false; onSelectMode(mode) },
                )
            }
            if (calendarViewMode == CalendarViewMode.Month) {
                HorizontalDivider()
                Text(
                    "月历显示",
                    modifier = Modifier.padding(horizontal = 16.dp, vertical = 8.dp),
                    color = Muted,
                    style = MaterialTheme.typography.labelMedium,
                )
                CalendarMonthStyle.entries.forEach { style ->
                    DropdownMenuItem(
                        text = {
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                Text(
                                    if (style == CalendarMonthStyle.Compact) "简约月历" else "日程月历",
                                    modifier = Modifier.weight(1f),
                                )
                                if (calendarMonthStyle == style) {
                                    Icon(Icons.Filled.Check, contentDescription = null, tint = Blue, modifier = Modifier.size(17.dp))
                                }
                            }
                        },
                        onClick = {
                            menuExpanded = false
                            onSelectMonthStyle(style)
                        },
                    )
                }
            }
            if (calendarViewMode == CalendarViewMode.Week) {
                HorizontalDivider()
                DropdownMenuItem(
                    text = { Text(if (calendarWeekGrid) "切换到周列表" else "切换到周网格") },
                    onClick = { menuExpanded = false; onToggleWeekGrid() },
                )
            }
        }
    }
}

@Composable
private fun HeaderSearchField(
    query: String,
    onQueryChange: (String) -> Unit,
) {
    val focusRequester = remember { FocusRequester() }
    val focusManager = LocalFocusManager.current
    val keyboardController = LocalSoftwareKeyboardController.current
    LaunchedEffect(Unit) { focusRequester.requestFocus() }
    DisposableEffect(Unit) {
        onDispose { focusManager.clearFocus(force = true) }
    }
    OutlinedTextField(
        value = query,
        onValueChange = onQueryChange,
        modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 8.dp)
            .focusRequester(focusRequester),
        placeholder = { Text("搜索任务") },
        leadingIcon = { Icon(Icons.Filled.Search, contentDescription = null, tint = Muted) },
        trailingIcon = if (query.isNotBlank()) {
            {
                IconButton(onClick = { onQueryChange("") }) {
                    Icon(Icons.Filled.Close, contentDescription = "清空搜索", tint = Muted)
                }
            }
        } else {
            null
        },
        singleLine = true,
        keyboardOptions = KeyboardOptions(imeAction = ImeAction.Search),
        keyboardActions = KeyboardActions(
            onSearch = {
                focusManager.clearFocus(force = true)
                keyboardController?.hide()
            },
        ),
        shape = RoundedCornerShape(14.dp),
    )
}

@Composable
private fun TaskPageContent(
    currentTab: TaskTab,
    currentTasks: List<Task>,
    overdueTasks: List<Task>,
    selectedDate: String,
    categories: List<TaskCategory>,
    projects: List<TaskProject>,
    kanbanStatuses: List<TaskKanbanStatus>,
    query: String,
    completedMode: CompletedTasksMode,
    sectionTitleOverride: String? = null,
    filterActive: Boolean = false,
    onTaskToggle: (Task) -> Unit,
    onTaskEdit: (Task) -> Unit,
    onTaskQuickActions: (Task) -> Unit,
    onSkipOccurrence: (Task) -> Unit,
    onMoveOverdue: (List<Task>, String) -> Unit,
    modifier: Modifier = Modifier,
) {
    val actualToday = Task.today()
    val active = currentTasks.filterNot { it.completed }
    val completed = currentTasks.filter { it.completed }
    val overdue = if (
        currentTab == TaskTab.Today &&
        query.isBlank()
    ) {
        overdueTasks
    } else {
        emptyList()
    }
    val hasVisibleActiveTask = currentTasks.any { !it.completed }
    if ((currentTasks.isEmpty() && overdue.isEmpty()) || (completedMode == CompletedTasksMode.Hide && !hasVisibleActiveTask && overdue.isEmpty())) {
        EmptyState(
            title = if (query.isNotBlank()) {
                "没有找到匹配任务"
            } else if (filterActive) {
                "没有符合筛选器的任务"
            } else if (currentTasks.isNotEmpty()) {
                "待办都完成了"
            } else {
                when (currentTab) {
                    TaskTab.Today -> "今天还没有安排"
                    TaskTab.Upcoming -> "未来没有待办"
                    TaskTab.Inbox -> "收集箱是空的"
                    TaskTab.Lists -> "这份清单还没有任务"
                    else -> "这里还没有任务"
                }
            },
            subtitle = when {
                query.isNotBlank() -> "换个关键词再试试"
                filterActive -> "调整筛选条件后再试"
                currentTasks.isNotEmpty() -> "已完成任务已收纳，可从侧栏进入归档查看"
                currentTab == TaskTab.Inbox -> "先记下来，稍后再整理到合适的清单"
                else -> "轻触右下角的 +，记下一件要做的事"
            },
            icon = when (currentTab) {
                TaskTab.Inbox -> Icons.Filled.Inbox
                TaskTab.Today -> Icons.Filled.Today
                TaskTab.Upcoming -> Icons.AutoMirrored.Filled.EventNote
                else -> Icons.Filled.Tune
            },
            modifier = modifier,
        )
        return
    }

    val sectionTitle = if (query.isNotBlank()) {
        "搜索结果"
    } else if (!sectionTitleOverride.isNullOrBlank()) {
        sectionTitleOverride
    } else {
        when (currentTab) {
            TaskTab.Today -> "今天"
            TaskTab.Inbox -> "收集箱"
            TaskTab.Upcoming -> "未来 7 天"
            TaskTab.Lists -> "任务"
            else -> "任务"
        }
    }
    val listState = rememberLazyListState()
    var completedExpanded by rememberSaveable(currentTab, selectedDate) {
        mutableStateOf(completedMode == CompletedTasksMode.Show)
    }
    LaunchedEffect(completedMode) {
        completedExpanded = completedMode == CompletedTasksMode.Show
    }
    var previousQuery by rememberSaveable { mutableStateOf(query) }
    LaunchedEffect(query) {
        if (query != previousQuery) {
            if (query.isNotBlank()) listState.scrollToItem(0)
            previousQuery = query
        }
    }
    LazyColumn(
        state = listState,
        modifier = modifier.fillMaxWidth(),
        contentPadding = androidx.compose.foundation.layout.PaddingValues(
            start = 14.dp,
            end = 14.dp,
            top = 8.dp,
            bottom = 100.dp,
        ),
    ) {
        if (currentTab == TaskTab.Today && overdue.isNotEmpty()) {
            item {
                Spacer(Modifier.height(6.dp))
                TaskSectionHeader(
                    title = "已过期",
                    count = overdue.size,
                    accentColor = HighRed,
                    actionLabel = "顺延",
                    onAction = { onMoveOverdue(overdue, actualToday) },
                )
            }
            itemsIndexed(overdue, key = { _, task -> "overdue-${task.id}" }) { index, task ->
                TaskSectionRow(
                    isLast = index == overdue.lastIndex,
                    modifier = Modifier.animateItem(),
                ) {
                    TaskRow(
                        task = task,
                        categories = categories,
                        projects = projects,
                        kanbanStatuses = kanbanStatuses,
                        referenceDate = actualToday,
                        onToggle = { onTaskToggle(task) },
                        onEdit = { onTaskEdit(task) },
                        onSkipInstance = task.repeatInstanceDate?.let { { onSkipOccurrence(task) } },
                        onQuickActions = { onTaskQuickActions(task) },
                        showDivider = index != overdue.lastIndex,
                    )
                }
            }
            item { Spacer(Modifier.height(12.dp)) }
        }
        item {
            TaskSectionHeader(
                title = sectionTitle,
                count = active.size,
                accentColor = Blue,
                hasRowsBelow = active.isNotEmpty(),
            )
        }
        if (active.isEmpty()) {
            item {
                TaskSectionEmptyRow(
                    text = if (currentTab == TaskTab.Today) "这一天没有安排" else "当前没有待办任务",
                )
            }
        }
        itemsIndexed(active, key = { _, task -> task.id }) { index, task ->
            TaskSectionRow(
                isLast = index == active.lastIndex,
                modifier = Modifier.animateItem(),
            ) {
                TaskRow(
                    task = task,
                    categories = categories,
                    projects = projects,
                    kanbanStatuses = kanbanStatuses,
                    referenceDate = actualToday,
                    onToggle = { onTaskToggle(task) },
                    onEdit = { onTaskEdit(task) },
                    onSkipInstance = task.repeatInstanceDate?.let { { onSkipOccurrence(task) } },
                    onQuickActions = { onTaskQuickActions(task) },
                    showDivider = index != active.lastIndex,
                )
            }
        }
        if (completed.isNotEmpty() && completedMode != CompletedTasksMode.Hide) {
            item { Spacer(Modifier.height(12.dp)) }
            val completedCollapsible = completedMode == CompletedTasksMode.Collapse
            val showCompleted = completedExpanded || completedMode == CompletedTasksMode.Show
            item {
                TaskSectionHeader(
                    title = "已完成",
                    count = completed.size,
                    accentColor = Green,
                    expanded = if (completedCollapsible) completedExpanded else null,
                    onToggle = if (completedCollapsible) ({ completedExpanded = !completedExpanded }) else null,
                    hasRowsBelow = showCompleted,
                )
            }
            if (showCompleted) {
                itemsIndexed(completed, key = { _, task -> task.id }) { index, task ->
                    TaskSectionRow(
                        isLast = index == completed.lastIndex,
                        modifier = Modifier.animateItem(),
                    ) {
                        TaskRow(
                            task = task,
                            categories = categories,
                            projects = projects,
                            kanbanStatuses = kanbanStatuses,
                            referenceDate = actualToday,
                            onToggle = { onTaskToggle(task) },
                            onEdit = { onTaskEdit(task) },
                            onSkipInstance = null,
                            onQuickActions = { onTaskQuickActions(task) },
                            showDivider = index != completed.lastIndex,
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun CalendarPageContent(
    currentTasks: List<Task>,
    calendarScopedTasks: List<Task>,
    calendarViewMode: CalendarViewMode,
    calendarMonthStyle: CalendarMonthStyle,
    calendarWeekGrid: Boolean,
    calendarDisplay: CalendarDisplaySettings,
    calendarRange: Pair<LocalDate, LocalDate>,
    selectedDate: String,
    categories: List<TaskCategory>,
    projects: List<TaskProject>,
    kanbanStatuses: List<TaskKanbanStatus>,
    selectedCategoryIds: Set<String>,
    selectedProjectId: String,
    selectedTagId: String,
    query: String,
    completedMode: CompletedTasksMode,
    onDateSelect: (String) -> Unit,
    onYearMonthSelect: (String) -> Unit,
    onToggleCategory: (String) -> Unit,
    onClearCategories: () -> Unit,
    onSelectProject: (String) -> Unit,
    onSelectTag: (String) -> Unit,
    onTaskToggle: (Task) -> Unit,
    onTaskEdit: (Task) -> Unit,
    onTaskQuickActions: (Task) -> Unit,
    onSkipOccurrence: (Task) -> Unit,
    onAddSlot: (String, String) -> Unit,
    onMonthDayExpansionChanged: (Boolean) -> Unit,
    modifier: Modifier = Modifier,
) {
    val haptic = LocalHapticFeedback.current
    val daySwipeThreshold = with(LocalDensity.current) { 48.dp.toPx() }
    val scheduleMonthMode = query.isBlank() &&
        calendarViewMode == CalendarViewMode.Month &&
        calendarMonthStyle == CalendarMonthStyle.Schedule
    val timelineMode = query.isBlank() && (
        calendarViewMode in setOf(CalendarViewMode.Day, CalendarViewMode.ThreeDay) ||
            (calendarViewMode == CalendarViewMode.Week && calendarWeekGrid)
        )
    val agendaListState = rememberLazyListState()
    var completedExpanded by rememberSaveable(calendarViewMode, selectedDate) {
        mutableStateOf(completedMode == CompletedTasksMode.Show)
    }
    LaunchedEffect(completedMode) {
        completedExpanded = completedMode == CompletedTasksMode.Show
    }
    val agendaContentKey = "$selectedProjectId|$selectedTagId|${selectedCategoryIds.sorted()}|$calendarRange|$query"
    var previousAgendaContentKey by rememberSaveable { mutableStateOf(agendaContentKey) }
    LaunchedEffect(agendaContentKey) {
        if (agendaContentKey != previousAgendaContentKey) {
            agendaListState.scrollToItem(0)
            previousAgendaContentKey = agendaContentKey
        }
    }
    Column(modifier.fillMaxSize()) {
        if (query.isBlank()) {
            CalendarFilterStrip(
                categories = categories,
                projects = projects,
                selectedCategoryIds = selectedCategoryIds,
                selectedProjectId = selectedProjectId,
                selectedTagId = selectedTagId,
                onToggleCategory = onToggleCategory,
                onClearCategories = onClearCategories,
                onSelectProject = onSelectProject,
                onSelectTag = onSelectTag,
            )
            when (calendarViewMode) {
                CalendarViewMode.Month -> CalendarMonthPager(
                    selectedDate = selectedDate,
                    tasks = calendarScopedTasks,
                    categories = categories,
                    projects = projects,
                    kanbanStatuses = kanbanStatuses,
                    monthStyle = calendarMonthStyle,
                    calendarDisplay = calendarDisplay,
                    completedMode = completedMode,
                    modifier = if (scheduleMonthMode) Modifier.weight(1f) else Modifier,
                    onAddTask = onAddSlot,
                    onExpansionChanged = onMonthDayExpansionChanged,
                    onSelect = onDateSelect,
                    onTaskToggle = onTaskToggle,
                    onTaskEdit = onTaskEdit,
                    onTaskQuickActions = onTaskQuickActions,
                    onSkipOccurrence = onSkipOccurrence,
                )
                CalendarViewMode.Year -> AnimatedContent(
                    targetState = selectedDate.take(4),
                    transitionSpec = {
                        val direction = if (targetState >= initialState) 1 else -1
                        (
                            slideInHorizontally(tween(240)) { width -> width * direction / 5 } +
                                fadeIn(tween(140))
                            ) togetherWith (
                            slideOutHorizontally(tween(200)) { width -> -width * direction / 6 } +
                                fadeOut(tween(90))
                            )
                    },
                    label = "calendar-year",
                ) { yearKey ->
                    CalendarYearGrid(selectedDate, yearKey, calendarScopedTasks, onYearMonthSelect)
                }
                CalendarViewMode.Day -> Unit
                else -> CalendarDateStrip(
                    selectedDate = selectedDate,
                    mode = calendarViewMode,
                    tasks = calendarScopedTasks,
                    onSwipeRange = { direction ->
                        onDateSelect(calendarStep(selectedDate, calendarViewMode, direction.toLong()))
                    },
                    onSelect = onDateSelect,
                )
            }
            HorizontalDivider(color = Line.copy(alpha = 0.7f))
        }

        if (!scheduleMonthMode) {
            Box(Modifier.weight(1f).fillMaxWidth()) {
            if (timelineMode) {
                CalendarTimeline(
                    startDate = calendarRange.first,
                    dayCount = when (calendarViewMode) {
                        CalendarViewMode.Day -> 1
                        CalendarViewMode.ThreeDay -> 3
                        else -> 7
                    },
                    tasks = currentTasks,
                    onTaskClick = onTaskEdit,
                    onAddSlot = onAddSlot,
                    modifier = Modifier.fillMaxSize().then(
                        if (calendarViewMode == CalendarViewMode.Day) {
                            Modifier.pointerInput(selectedDate) {
                                var dragTotal = 0f
                                detectHorizontalDragGestures(
                                    onDragStart = { dragTotal = 0f },
                                    onHorizontalDrag = { change, amount ->
                                        dragTotal += amount
                                        change.consume()
                                    },
                                    onDragEnd = {
                                        if (abs(dragTotal) >= daySwipeThreshold) {
                                            haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                                            onDateSelect(calendarStep(selectedDate, CalendarViewMode.Day, if (dragTotal < 0f) 1 else -1))
                                        }
                                    },
                                )
                            }
                        } else {
                            Modifier
                        },
                    ),
                )
            } else if (currentTasks.isEmpty()) {
                EmptyState(
                    title = if (query.isNotBlank()) "没有找到匹配任务" else when (calendarViewMode) {
                        CalendarViewMode.Month, CalendarViewMode.Day -> "这一天没有安排"
                        else -> "这段时间没有安排"
                    },
                    subtitle = if (query.isNotBlank()) "换个关键词再试试" else "轻触右下角的 +，为日程留出时间",
                    icon = Icons.Filled.CalendarMonth,
                    modifier = Modifier.fillMaxSize(),
                )
            } else {
                val agendaMode = calendarViewMode == CalendarViewMode.List ||
                    (calendarViewMode == CalendarViewMode.Week && !calendarWeekGrid) ||
                    query.isNotBlank()
                val active = currentTasks.filterNot { it.completed }.sortedWith(
                    compareByDescending<Task> { it.pinned }
                        .thenBy { calendarAgendaDate(it, calendarRange.first) ?: LocalDate.MAX }
                        .thenBy { it.scheduleTime }
                        .thenBy { if (it.parentId.isNullOrBlank()) 0 else 1 },
                )
                val completed = currentTasks.filter { it.completed }
                val counts = active.groupingBy {
                    calendarAgendaDate(it, calendarRange.first)?.toString().orEmpty()
                }.eachCount()
                LazyColumn(
                    state = agendaListState,
                    modifier = Modifier.fillMaxSize(),
                    contentPadding = androidx.compose.foundation.layout.PaddingValues(
                        start = 14.dp,
                        end = 14.dp,
                        top = 8.dp,
                        bottom = 100.dp,
                    ),
                ) {
                    if (!agendaMode && active.isNotEmpty()) {
                        item { SectionHeading(calendarAgendaDateLabel(selectedDate), active.size, Blue) }
                    }
                    itemsIndexed(active, key = { _, task -> task.id }) { index, task ->
                        if (agendaMode) {
                            val agendaDate = calendarAgendaDate(task, calendarRange.first)?.toString().orEmpty()
                            val previousDate = active.getOrNull(index - 1)?.let {
                                calendarAgendaDate(it, calendarRange.first)?.toString().orEmpty()
                            }
                            if (agendaDate != previousDate) {
                                SectionHeading(calendarAgendaDateLabel(agendaDate), counts[agendaDate] ?: 0, Blue)
                            }
                        }
                        TaskRow(
                            task = task,
                            categories = categories,
                            projects = projects,
                            kanbanStatuses = kanbanStatuses,
                            referenceDate = Task.today(),
                            onToggle = { onTaskToggle(task) },
                            onEdit = { onTaskEdit(task) },
                            onSkipInstance = task.repeatInstanceDate?.let { { onSkipOccurrence(task) } },
                            onQuickActions = { onTaskQuickActions(task) },
                            modifier = Modifier.animateItem(),
                        )
                    }
                    if (completed.isNotEmpty() && completedMode != CompletedTasksMode.Hide) {
                        item {
                            CompletedSectionHeader(
                                count = completed.size,
                                expanded = completedExpanded,
                                collapsible = completedMode == CompletedTasksMode.Collapse,
                                onToggle = { completedExpanded = !completedExpanded },
                            )
                        }
                        if (completedExpanded || completedMode == CompletedTasksMode.Show) {
                            items(completed, key = { it.id }) { task ->
                                TaskRow(
                                    task = task,
                                    categories = categories,
                                    projects = projects,
                                    kanbanStatuses = kanbanStatuses,
                                    referenceDate = Task.today(),
                                    onToggle = { onTaskToggle(task) },
                                    onEdit = { onTaskEdit(task) },
                                    onSkipInstance = null,
                                    onQuickActions = { onTaskQuickActions(task) },
                                    modifier = Modifier.animateItem(),
                                )
                            }
                        }
                    }
                }
            }
            }
        }
    }
}

@Composable
private fun CalendarFilterStrip(
    categories: List<TaskCategory>,
    projects: List<TaskProject>,
    selectedCategoryIds: Set<String>,
    selectedProjectId: String,
    selectedTagId: String,
    onToggleCategory: (String) -> Unit,
    onClearCategories: () -> Unit,
    onSelectProject: (String) -> Unit,
    onSelectTag: (String) -> Unit,
) {
    var projectMenuExpanded by remember { mutableStateOf(false) }
    var tagMenuExpanded by remember { mutableStateOf(false) }
    val tagProjects = remember(projects, selectedProjectId) {
        if (selectedProjectId == "全部") projects else projects.filter { it.id == selectedProjectId }
    }
    val tagOptions = remember(tagProjects) {
        tagProjects.flatMap { it.tags }.distinctBy { it.id }.sortedBy { it.name.lowercase(Locale.ROOT) }
    }
    val selectedProject = projects.firstOrNull { it.id == selectedProjectId }
    val selectedTag = tagOptions.firstOrNull { it.id == selectedTagId }
    LazyRow(
        modifier = Modifier.fillMaxWidth().background(Surface),
        contentPadding = androidx.compose.foundation.layout.PaddingValues(horizontal = 13.dp, vertical = 5.dp),
        horizontalArrangement = Arrangement.spacedBy(7.dp),
    ) {
        item {
            CategoryChip("全部来源", selectedCategoryIds.isEmpty()) { onClearCategories() }
        }
        items(categories, key = { it.id }) { category ->
            CategoryChip(category.name, category.id in selectedCategoryIds) {
                onToggleCategory(category.id)
            }
        }
        item {
            Box {
                CategoryChip(
                    selectedProject?.let(::projectDisplayName) ?: "全部清单",
                    selectedProjectId != "全部",
                ) { projectMenuExpanded = true }
                DropdownMenu(
                    expanded = projectMenuExpanded,
                    onDismissRequest = { projectMenuExpanded = false },
                    modifier = Modifier.heightIn(max = 360.dp),
                ) {
                    DropdownMenuItem(
                        text = { Text("全部清单") },
                        onClick = {
                            onSelectProject("全部")
                            projectMenuExpanded = false
                        },
                    )
                    projects.filterNot { it.archived }.forEach { project ->
                        DropdownMenuItem(
                            text = {
                                Row(verticalAlignment = Alignment.CenterVertically) {
                                    Text(projectDisplayName(project), modifier = Modifier.weight(1f))
                                    if (selectedProjectId == project.id) {
                                        Icon(Icons.Filled.Check, contentDescription = null, tint = Blue, modifier = Modifier.size(16.dp))
                                    }
                                }
                            },
                            onClick = {
                                onSelectProject(project.id)
                                projectMenuExpanded = false
                            },
                        )
                    }
                }
            }
        }
        if (tagOptions.isNotEmpty()) {
            item {
                Box {
                    CategoryChip(
                        selectedTag?.let { "#${it.name}" } ?: "全部标签",
                        selectedTagId != "全部",
                    ) { tagMenuExpanded = true }
                    DropdownMenu(
                        expanded = tagMenuExpanded,
                        onDismissRequest = { tagMenuExpanded = false },
                        modifier = Modifier.heightIn(max = 360.dp),
                    ) {
                        DropdownMenuItem(
                            text = { Text("全部标签") },
                            onClick = {
                                onSelectTag("全部")
                                tagMenuExpanded = false
                            },
                        )
                        tagOptions.forEach { tag ->
                            DropdownMenuItem(
                                text = {
                                    Row(verticalAlignment = Alignment.CenterVertically) {
                                        Text("#${tag.name}", modifier = Modifier.weight(1f))
                                        if (selectedTagId == tag.id) {
                                            Icon(Icons.Filled.Check, contentDescription = null, tint = Blue, modifier = Modifier.size(16.dp))
                                        }
                                    }
                                },
                                onClick = {
                                    onSelectTag(tag.id)
                                    tagMenuExpanded = false
                                },
                            )
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun CalendarYearGrid(
    selectedDate: String,
    displayedYear: String,
    tasks: List<Task>,
    onSelectMonth: (String) -> Unit,
) {
    val selected = runCatching { LocalDate.parse(selectedDate) }.getOrElse { LocalDate.now() }
    val year = displayedYear.toIntOrNull() ?: selected.year
    val monthCounts = remember(year, tasks) {
        val first = LocalDate.of(year, 1, 1)
        val last = LocalDate.of(year, 12, 31)
        val counts = IntArray(13)
        tasks.flatMap { task ->
            if (task.supportsRepeatExpansion()) calendarRepeatOccurrences(task, first, last) else listOf(task)
        }.forEach { task ->
            if (task.completed || task.isAbandoned) return@forEach
            val start = calendarTaskStart(task) ?: return@forEach
            val end = calendarTaskEnd(task, start)
            if (end.year < year || start.year > year) return@forEach
            val from = maxOf(YearMonth.from(start), YearMonth.of(year, 1))
            val to = minOf(YearMonth.from(end), YearMonth.of(year, 12))
            var month = from
            while (month <= to) {
                counts[month.monthValue]++
                month = month.plusMonths(1)
            }
        }
        counts
    }
    Column(Modifier.fillMaxWidth().background(Surface).padding(horizontal = 13.dp, vertical = 7.dp)) {
        (1..12).chunked(3).forEach { rowMonths ->
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(7.dp)) {
                rowMonths.forEach { month ->
                    val monthStart = LocalDate.of(year, month, 1)
                    val monthEnd = monthStart.plusMonths(1).minusDays(1)
                    val count = monthCounts[month]
                    Surface(
                        modifier = Modifier.weight(1f).padding(vertical = 3.dp).clip(RoundedCornerShape(11.dp))
                            .clickable { onSelectMonth(monthStart.toString()) },
                        color = if (year == selected.year && month == selected.monthValue) Blue.copy(alpha = 0.10f) else Canvas,
                        shape = RoundedCornerShape(11.dp),
                    ) {
                        Column(Modifier.padding(vertical = 8.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                            Text("${month}月", color = if (year == selected.year && month == selected.monthValue) Blue else Ink, fontSize = 13.sp, fontWeight = FontWeight.SemiBold)
                            Text("$count 项", color = Muted, fontSize = 11.sp)
                        }
                    }
                }
                repeat(3 - rowMonths.size) { Spacer(Modifier.weight(1f)) }
            }
        }
    }
}

@Composable
private fun CalendarDateStrip(
    selectedDate: String,
    mode: CalendarViewMode,
    tasks: List<Task>,
    onSwipeRange: (Int) -> Unit,
    onSelect: (String) -> Unit,
) {
    val selected = runCatching { LocalDate.parse(selectedDate) }.getOrElse { LocalDate.now() }
    val start = if (mode == CalendarViewMode.Week) selected.minusDays((selected.dayOfWeek.value - 1).toLong()) else selected
    val count = when (mode) {
        CalendarViewMode.Day -> 1
        CalendarViewMode.ThreeDay -> 3
        else -> 7
    }
    val rangeEnd = start.plusDays((count - 1).toLong())
    val expandedTasks = remember(start, count, tasks) {
        tasks.flatMap { task -> if (task.supportsRepeatExpansion()) calendarRepeatOccurrences(task, start, rangeEnd) else listOf(task) }
    }
    val weekdays = listOf("一", "二", "三", "四", "五", "六", "日")
    val swipeThreshold = with(LocalDensity.current) { 46.dp.toPx() }
    val haptic = LocalHapticFeedback.current
    Row(
        modifier = Modifier.fillMaxWidth().background(Surface).padding(horizontal = 12.dp, vertical = 4.dp)
            .pointerInput(selectedDate, mode) {
                var dragTotal = 0f
                detectHorizontalDragGestures(
                    onDragStart = { dragTotal = 0f },
                    onHorizontalDrag = { change, amount ->
                        dragTotal += amount
                        change.consume()
                    },
                    onDragEnd = {
                        if (abs(dragTotal) >= swipeThreshold) {
                            haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                            onSwipeRange(if (dragTotal < 0f) 1 else -1)
                        }
                    },
                )
            },
        horizontalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        (0 until count).forEach { offset ->
            val date = start.plusDays(offset.toLong())
            val active = date == selected
            val hasTasks = expandedTasks.any { !it.isAbandoned && calendarTaskCoversDate(it, date) }
            val background by animateColorAsState(
                targetValue = if (active) Blue else Color.Transparent,
                animationSpec = tween(180),
                label = "calendar-strip-${date}",
            )
            val dot by animateColorAsState(
                targetValue = when {
                    !hasTasks -> Color.Transparent
                    active -> Color.White
                    else -> Blue
                },
                animationSpec = tween(180),
                label = "calendar-strip-dot-${date}",
            )
            val interactionSource = remember(date) { MutableInteractionSource() }
            Column(
                modifier = Modifier.weight(1f)
                    .heightIn(min = 52.dp)
                    .clip(RoundedCornerShape(16.dp))
                    .background(background)
                    .pressScale(interactionSource, pressedScale = 0.94f)
                    .selectable(
                        selected = active,
                        interactionSource = interactionSource,
                        indication = null,
                        role = Role.Button,
                    ) {
                        haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                        onSelect(date.toString())
                    }
                    .padding(vertical = 4.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(1.dp),
            ) {
                Text(weekdays[date.dayOfWeek.value - 1], color = if (active) Color.White.copy(alpha = 0.8f) else Muted, fontSize = 11.sp)
                Text(date.dayOfMonth.toString(), color = if (active) Color.White else Ink, fontSize = 14.sp, fontWeight = FontWeight.SemiBold)
                Box(Modifier.size(3.dp).clip(CircleShape).background(dot))
            }
        }
    }
}

@Composable
private fun CalendarTimeline(
    startDate: LocalDate,
    dayCount: Int,
    tasks: List<Task>,
    onTaskClick: (Task) -> Unit,
    onAddSlot: (String, String) -> Unit,
    modifier: Modifier = Modifier,
) {
    val dates = (0 until dayCount).map { startDate.plusDays(it.toLong()) }
    val today = LocalDate.now()
    val now by produceState(initialValue = LocalTime.now()) {
        while (true) {
            delay(30_000)
            value = LocalTime.now()
        }
    }
    var showFullDay by rememberSaveable(startDate.toString(), dayCount) { mutableStateOf(false) }
    val hours = if (showFullDay) 0..23 else 7..20
    val columnWidth = when (dayCount) {
        1 -> 350.dp
        3 -> 120.dp
        else -> 84.dp
    }
    val fitColumns = dayCount <= 3
    val horizontalScrollState = rememberScrollState()
    val verticalScrollState = rememberScrollState()
    val showNowIndicator = today in dates && now.hour in hours
    val timelineRed = HighRed
    val timelineLine = Line
    val currentTimeOffset = if (showNowIndicator) {
        (if (dayCount > 1) 32.dp else 0.dp) +
            76.dp +
            ((now.hour - hours.first) * 54).dp +
            (now.minute / 60f * 54f).dp
    } else {
        0.dp
    }
    val density = LocalDensity.current
    LaunchedEffect(startDate, dayCount, showNowIndicator) {
        if (showNowIndicator) {
            val targetOffset = with(density) {
                (currentTimeOffset - 120.dp).coerceAtLeast(0.dp).roundToPx()
            }
            verticalScrollState.scrollTo(targetOffset)
        }
    }
    Column(modifier.fillMaxSize().background(Surface).verticalScroll(verticalScrollState)) {
        Row(Modifier.fillMaxWidth()) {
            Column(Modifier.width(54.dp)) {
                if (dayCount > 1) Spacer(Modifier.height(32.dp))
                Box(Modifier.fillMaxWidth().height(76.dp), contentAlignment = Alignment.Center) {
                    Text("全天", color = Muted, style = MaterialTheme.typography.labelSmall)
                }
                hours.forEach { hour ->
                    Box(
                        Modifier.fillMaxWidth().height(54.dp).padding(top = 4.dp, end = 7.dp),
                        contentAlignment = Alignment.TopEnd,
                    ) {
                        Text("%02d:00".format(hour), color = Muted, style = MaterialTheme.typography.labelSmall)
                    }
                }
            }
            Row(
                Modifier.weight(1f).then(
                    if (fitColumns) Modifier else Modifier.horizontalScroll(horizontalScrollState),
                ).then(
                    if (showNowIndicator) {
                        Modifier.drawBehind {
                            val y = currentTimeOffset.toPx()
                            drawLine(timelineRed, Offset(0f, y), Offset(size.width, y), 1.2.dp.toPx())
                            drawCircle(timelineRed, radius = 3.5.dp.toPx(), center = Offset(3.5.dp.toPx(), y))
                        }
                    } else {
                        Modifier
                    },
                ),
            ) {
                dates.forEach { date ->
                    val dateText = date.toString()
                    val dateTasks = tasks.filter { !it.isAbandoned && calendarTaskCoversDate(it, date) }.map { task ->
                        if (task.scheduleDate == dateText) task else task.copy(dueTime = "", endTime = "")
                    }
                    Column(if (fitColumns) Modifier.weight(1f) else Modifier.width(columnWidth)) {
                        if (dayCount > 1) {
                            Column(Modifier.fillMaxWidth().height(32.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                                Text(
                                    "${date.monthValue}/${date.dayOfMonth}",
                                    color = if (date == today) HighRed else Ink,
                                    style = MaterialTheme.typography.labelMedium,
                                    fontWeight = FontWeight.SemiBold,
                                )
                            }
                        }
                        Column(
                            Modifier.fillMaxWidth().height(76.dp)
                                .drawBehind {
                                    drawLine(timelineLine, Offset(0f, 0f), Offset(size.width, 0f), 1.dp.toPx())
                                    if (dayCount > 1) drawLine(timelineLine, Offset(size.width, 0f), Offset(size.width, size.height), 1.dp.toPx())
                                }
                                .padding(horizontal = 4.dp, vertical = 3.dp),
                            verticalArrangement = Arrangement.spacedBy(2.dp),
                        ) {
                            dateTasks.filter { it.scheduleTime.isBlank() }.take(2).forEach { task ->
                                CalendarTaskChip(task, columnWidth, onTaskClick)
                            }
                            val hiddenAllDayCount = (dateTasks.count { it.scheduleTime.isBlank() } - 2).coerceAtLeast(0)
                            if (hiddenAllDayCount > 0) Text("+$hiddenAllDayCount", color = Muted, fontSize = 11.sp)
                        }
                        hours.forEach { hour ->
                            val hourTasks = dateTasks.filter { task ->
                                task.scheduleTime.substringBefore(':').toIntOrNull() == hour
                            }
                            Box(
                                Modifier.fillMaxWidth().height(54.dp)
                                    .drawBehind {
                                        drawLine(timelineLine, Offset(0f, 0f), Offset(size.width, 0f), 0.8.dp.toPx())
                                        if (dayCount > 1) drawLine(timelineLine, Offset(size.width, 0f), Offset(size.width, size.height), 0.8.dp.toPx())
                                    }
                                    .clickable(
                                        interactionSource = remember { MutableInteractionSource() },
                                        indication = null,
                                    ) { onAddSlot(dateText, "%02d:00".format(hour)) },
                                contentAlignment = Alignment.TopStart,
                            ) {
                                Column(Modifier.fillMaxWidth().padding(horizontal = 4.dp, vertical = 2.dp), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                                    hourTasks.take(2).forEach { task -> CalendarTaskChip(task, columnWidth, onTaskClick) }
                                }
                            }
                        }
                    }
                }
            }
        }
        Row(Modifier.fillMaxWidth().padding(end = 8.dp, bottom = 6.dp), horizontalArrangement = Arrangement.End) {
            TextButton(onClick = { showFullDay = !showFullDay }) {
                Text(if (showFullDay) "收起夜间时段" else "显示全天时段", fontSize = 11.sp)
            }
        }
    }
}

@Composable
private fun CalendarTaskChip(task: Task, columnWidth: androidx.compose.ui.unit.Dp, onClick: (Task) -> Unit) {
    val color = if (isExternalCalendarTask(task)) Blue else when (task.priority) {
        TaskPriority.HIGH -> HighRed
        TaskPriority.MEDIUM -> Amber
        TaskPriority.LOW -> Blue
        TaskPriority.NONE -> Green
    }
    Text(
        task.title,
        modifier = Modifier.fillMaxWidth().clip(RoundedCornerShape(7.dp)).background(color.copy(alpha = 0.14f))
            .clickable { onClick(task) }.padding(horizontal = 5.dp, vertical = 4.dp),
        color = Ink,
        fontSize = 11.sp,
        lineHeight = 13.sp,
        maxLines = 1,
        overflow = TextOverflow.Ellipsis,
    )
}

@Composable
private fun TaskNavigationDrawer(
    tasks: List<Task>,
    categories: List<TaskCategory>,
    projects: List<TaskProject>,
    selectedCategory: String,
    selectedProjectId: String,
    selectedTab: TaskTab,
    savedFilters: List<SavedTaskFilter>,
    activeFilterId: String,
    taskRoutesActive: Boolean,
    onNavigate: (TaskTab) -> Unit,
    onSelectCategory: (String) -> Unit,
    onSelectProject: (String) -> Unit,
    onSearch: () -> Unit,
    onManage: () -> Unit,
    onSelectFilter: (SavedTaskFilter) -> Unit,
    onShowCompleted: () -> Unit,
    onSettings: () -> Unit,
) {
    val today = Task.today()
    val todayDate = remember(today) { LocalDate.parse(today) }
    val activeTasks = tasks.filter { !it.completed && !it.isAbandoned }
    val inboxCount = activeTasks.count { it.projectId == "inbox" }
    val todayCount = activeTasks.count { it.scheduleDate.isNotBlank() && it.scheduleDate <= today }
    val upcomingStart = todayDate.plusDays(1)
    val upcomingEnd = todayDate.plusDays(7)
    val upcomingCount = tasks.filter { !it.completed && !it.deleted && !it.isAbandoned }.flatMap { task ->
        if (task.supportsRepeatExpansion()) task.repeatOccurrences(upcomingStart, upcomingEnd) else listOf(task)
    }.count { calendarTaskOverlaps(it, upcomingStart, upcomingEnd) }
    val largeFont = LocalDensity.current.fontScale >= 1.5f
    val shortcutWidth = if (largeFont) 104.dp else 68.dp
    val shortcutHeight = if (largeFont) 92.dp else 72.dp
    Column(Modifier.fillMaxSize().background(Surface)) {
        Column(
            Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(horizontal = 17.dp, vertical = 8.dp),
            verticalArrangement = Arrangement.spacedBy(7.dp),
        ) {
            Row(Modifier.fillMaxWidth().padding(vertical = 10.dp), verticalAlignment = Alignment.CenterVertically) {
                Box(
                    Modifier.size(44.dp).clip(RoundedCornerShape(14.dp)).background(Blue),
                    contentAlignment = Alignment.Center,
                ) {
                    Text("清", color = Color.White, style = MaterialTheme.typography.titleLarge)
                }
                Spacer(Modifier.width(12.dp))
                Column(Modifier.weight(1f)) {
                    Text("清辉清单", color = Ink, style = MaterialTheme.typography.titleLarge)
                    Text("任务与日程", color = Muted, style = MaterialTheme.typography.bodySmall)
                }
                IconButton(onClick = onSearch, modifier = Modifier.size(42.dp)) {
                    Icon(Icons.Filled.Search, contentDescription = "搜索", tint = Muted, modifier = Modifier.size(21.dp))
                }
                IconButton(onClick = onSettings, modifier = Modifier.size(42.dp)) {
                    Icon(Icons.Filled.Settings, contentDescription = "设置", tint = Muted, modifier = Modifier.size(21.dp))
                }
            }
            LazyRow(
                modifier = Modifier.fillMaxWidth().height(shortcutHeight),
                horizontalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                items(categories, key = { "drawer-category-${it.id}" }) { category ->
                    DrawerCategoryShortcut(
                        category = category,
                        selected = taskRoutesActive && selectedCategory == category.id,
                        width = shortcutWidth,
                        onClick = { onSelectCategory(category.id) },
                    )
                }
                item {
                    Surface(
                        modifier = Modifier.width(shortcutWidth).fillMaxHeight().clip(RoundedCornerShape(14.dp))
                            .clickable { onNavigate(TaskTab.Lists) },
                        color = if (taskRoutesActive && selectedTab == TaskTab.Lists && selectedProjectId == "全部") {
                            BlueSoft
                        } else {
                            MaterialTheme.colorScheme.surfaceVariant
                        },
                        shape = RoundedCornerShape(14.dp),
                    ) {
                        Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.Center) {
                            Icon(Icons.Filled.Tune, contentDescription = null, tint = Blue, modifier = Modifier.size(21.dp))
                            Spacer(Modifier.height(4.dp))
                            Text(
                                "所有任务",
                                color = Ink,
                                style = MaterialTheme.typography.labelSmall,
                                maxLines = 2,
                                textAlign = androidx.compose.ui.text.style.TextAlign.Center,
                            )
                        }
                    }
                }
            }
            HorizontalDivider(Modifier.padding(vertical = 6.dp), color = Line)
            DrawerRouteItem("收集箱", Icons.Filled.Inbox, taskRoutesActive && selectedTab == TaskTab.Inbox, onClick = { onSelectProject("inbox") }, count = inboxCount)
            DrawerRouteItem("今天", Icons.Filled.Today, taskRoutesActive && selectedTab == TaskTab.Today, onClick = { onNavigate(TaskTab.Today) }, count = todayCount)
            DrawerRouteItem("未来 7 天", Icons.AutoMirrored.Filled.EventNote, taskRoutesActive && selectedTab == TaskTab.Upcoming, onClick = { onNavigate(TaskTab.Upcoming) }, count = upcomingCount)
            DrawerRouteItem(
                "已完成",
                Icons.Filled.CheckCircle,
                selected = false,
                onClick = onShowCompleted,
                count = tasks.count { it.completed },
            )
            HorizontalDivider(Modifier.padding(vertical = 6.dp), color = Line)
            if (savedFilters.isNotEmpty()) {
                Text(
                    "我的筛选器",
                    color = Muted,
                    style = MaterialTheme.typography.labelMedium,
                    modifier = Modifier.padding(start = 11.dp, top = 2.dp),
                )
                savedFilters.forEach { filter ->
                    DrawerRouteItem(
                        label = filter.name,
                        icon = Icons.Filled.FilterAlt,
                        selected = activeFilterId == filter.id && taskRoutesActive,
                        onClick = { onSelectFilter(filter) },
                        count = activeTasks.count { filter.criteria.matches(it, todayDate) },
                    )
                }
                HorizontalDivider(Modifier.padding(vertical = 6.dp), color = Line)
            }
            Text("我的清单", color = Muted, style = MaterialTheme.typography.labelMedium, modifier = Modifier.padding(start = 11.dp, top = 2.dp))
            projects.filter { it.id != "inbox" && !it.archived }.forEach { project ->
                DrawerProjectItem(project, taskRoutesActive && selectedProjectId == project.id, activeTasks.count { it.projectId == project.id }) {
                    onSelectProject(project.id)
                }
            }
            if (projects.none { it.id != "inbox" && !it.archived }) {
                Text(
                    "暂无自定义清单",
                    color = Muted,
                    style = MaterialTheme.typography.bodySmall,
                    modifier = Modifier.padding(start = 13.dp, top = 4.dp, bottom = 8.dp),
                )
            }
        }
        HorizontalDivider(color = Line)
        Row(
            Modifier.fillMaxWidth().height(58.dp).padding(horizontal = 12.dp, vertical = 4.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            TextButton(onClick = onManage, modifier = Modifier.weight(1f)) {
                Icon(Icons.Filled.Tune, contentDescription = null, modifier = Modifier.size(18.dp))
                Spacer(Modifier.width(7.dp))
                Text("管理")
            }
        }
    }
}

@Composable
private fun DrawerCategoryShortcut(
    category: TaskCategory,
    selected: Boolean,
    width: androidx.compose.ui.unit.Dp,
    onClick: () -> Unit,
) {
    val color = runCatching { Color(android.graphics.Color.parseColor(category.color)) }.getOrDefault(Blue)
    Surface(
        modifier = Modifier.width(width).fillMaxHeight().clip(RoundedCornerShape(14.dp)).clickable(onClick = onClick),
        color = if (selected) color.copy(alpha = 0.13f) else MaterialTheme.colorScheme.surfaceVariant,
        shape = RoundedCornerShape(14.dp),
    ) {
        Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.Center) {
            Text(category.icon.ifBlank { "•" }, color = color, fontSize = 24.sp, maxLines = 1)
            Spacer(Modifier.height(4.dp))
            Text(
                category.name,
                color = if (selected) color else Ink,
                style = MaterialTheme.typography.labelSmall,
                maxLines = 2,
                overflow = TextOverflow.Ellipsis,
                textAlign = androidx.compose.ui.text.style.TextAlign.Center,
            )
        }
    }
}

@Composable
private fun DrawerRouteItem(
    label: String,
    icon: ImageVector,
    selected: Boolean,
    onClick: () -> Unit,
    count: Int? = null,
) {
    Row(
        Modifier.fillMaxWidth().heightIn(min = 48.dp).clip(RoundedCornerShape(12.dp))
            .background(if (selected) Blue.copy(alpha = 0.11f) else Color.Transparent)
            .clickable(onClick = onClick).padding(horizontal = 13.dp, vertical = 11.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        Icon(icon, contentDescription = null, tint = if (selected) Blue else Muted, modifier = Modifier.size(20.dp))
        Text(label, modifier = Modifier.weight(1f), color = if (selected) Blue else Ink, fontSize = 14.sp, fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Normal)
        if (count != null && count > 0) Text(count.toString(), color = Muted, fontSize = 12.sp)
    }
}

@Composable
private fun DrawerProjectItem(project: TaskProject, selected: Boolean, count: Int, onClick: () -> Unit) {
    val color = runCatching { Color(android.graphics.Color.parseColor(project.color)) }.getOrDefault(Blue)
    Row(
        Modifier.fillMaxWidth().heightIn(min = 48.dp).clip(RoundedCornerShape(12.dp))
            .background(if (selected) color.copy(alpha = 0.10f) else Color.Transparent)
            .clickable(onClick = onClick).padding(horizontal = 14.dp, vertical = 11.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        Box(Modifier.size(9.dp).clip(CircleShape).background(color))
        Text(project.name, modifier = Modifier.weight(1f), color = if (selected) color else Ink, fontSize = 14.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
        if (count > 0) Text(count.toString(), color = Muted, fontSize = 12.sp)
    }
}

@Composable
private fun NewProjectDialog(
    onDismiss: () -> Unit,
    onCreate: (String) -> Unit,
) {
    var name by rememberSaveable { mutableStateOf("") }
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text("新建清单", fontWeight = FontWeight.Bold) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                OutlinedTextField(
                    value = name,
                    onValueChange = { name = it.take(60) },
                    label = { Text("清单名称") },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth(),
                )
            }
        },
        confirmButton = {
            TextButton(enabled = name.isNotBlank(), onClick = { onCreate(name.trim()) }) { Text("创建") }
        },
        dismissButton = { TextButton(onClick = onDismiss) { Text("取消") } },
    )
}

@Composable
private fun NewCategoryDialog(
    onDismiss: () -> Unit,
    onCreate: (String, String, String) -> Unit,
) {
    var name by rememberSaveable { mutableStateOf("") }
    var color by rememberSaveable { mutableStateOf("#27AE60") }
    var icon by rememberSaveable { mutableStateOf("🏷️") }
    val colors = listOf("#E26D68", "#E3A645", "#5479D4", "#61B69E", "#8A6FD1", "#27AE60")
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text("新建分类", fontWeight = FontWeight.Bold) },
        text = {
            Column(
                modifier = Modifier.fillMaxWidth().heightIn(max = 520.dp).verticalScroll(rememberScrollState()),
                verticalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                OutlinedTextField(
                    value = name,
                    onValueChange = { name = it.take(40) },
                    label = { Text("分类名称") },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth(),
                )
                Text("颜色", color = Muted, fontSize = 12.sp)
                Row(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) {
                    colors.forEach { option ->
                        val tint = runCatching { Color(android.graphics.Color.parseColor(option)) }.getOrDefault(Green)
                        Box(
                            Modifier.size(if (color == option) 30.dp else 24.dp)
                                .clip(CircleShape)
                                .background(tint)
                                .border(if (color == option) 2.dp else 0.dp, if (color == option) Ink else Color.Transparent, CircleShape)
                                .clickable { color = option },
                        )
                    }
                }
                Text("图标", color = Muted, fontSize = 12.sp)
                CategoryIconPicker(
                    selectedIcon = icon,
                    onSelect = { icon = it },
                )
            }
        },
        confirmButton = {
            TextButton(enabled = name.isNotBlank(), onClick = { onCreate(name.trim(), color, icon) }) { Text("创建") }
        },
        dismissButton = { TextButton(onClick = onDismiss) { Text("取消") } },
    )
}

@Composable
private fun EditProjectDialog(
    project: TaskProject,
    onDismiss: () -> Unit,
    onSave: (String, String) -> Unit,
) {
    var name by rememberSaveable(project.id) { mutableStateOf(project.name) }
    var color by rememberSaveable(project.id) { mutableStateOf(project.color) }
    val colors = listOf("#5479D4", "#61B69E", "#E26D68", "#E3A645", "#8A6FD1", "#3A9C8E")
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text("编辑清单", fontWeight = FontWeight.Bold) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                OutlinedTextField(name, { name = it.take(60) }, label = { Text("清单名称") }, singleLine = true, modifier = Modifier.fillMaxWidth())
                Text("颜色", color = Muted, fontSize = 12.sp)
                Row(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) {
                    colors.forEach { option ->
                        val tint = runCatching { Color(android.graphics.Color.parseColor(option)) }.getOrDefault(Blue)
                        Box(
                            Modifier.size(if (color == option) 30.dp else 24.dp)
                                .clip(CircleShape).background(tint)
                                .border(if (color == option) 2.dp else 0.dp, if (color == option) Ink else Color.Transparent, CircleShape)
                                .clickable { color = option },
                        )
                    }
                }
            }
        },
        confirmButton = {
            TextButton(enabled = name.isNotBlank(), onClick = { onSave(name.trim(), color) }) { Text("保存") }
        },
        dismissButton = { TextButton(onClick = onDismiss) { Text("取消") } },
    )
}

@Composable
private fun EditCategoryDialog(
    category: TaskCategory,
    onDismiss: () -> Unit,
    onSave: (String, String, String) -> Unit,
) {
    var name by rememberSaveable(category.id) { mutableStateOf(category.name) }
    var color by rememberSaveable(category.id) { mutableStateOf(category.color) }
    var icon by rememberSaveable(category.id) { mutableStateOf(category.icon) }
    val colors = listOf("#E26D68", "#E3A645", "#5479D4", "#61B69E", "#8A6FD1", "#27AE60")
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text("编辑分类", fontWeight = FontWeight.Bold) },
        text = {
            Column(
                modifier = Modifier.fillMaxWidth().heightIn(max = 520.dp).verticalScroll(rememberScrollState()),
                verticalArrangement = Arrangement.spacedBy(10.dp),
            ) {
                OutlinedTextField(name, { name = it.take(40) }, label = { Text("分类名称") }, singleLine = true, modifier = Modifier.fillMaxWidth())
                Text("颜色", color = Muted, fontSize = 12.sp)
                Row(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) {
                    colors.forEach { option ->
                        val tint = runCatching { Color(android.graphics.Color.parseColor(option)) }.getOrDefault(Green)
                        Box(
                            Modifier.size(if (color.equals(option, ignoreCase = true)) 30.dp else 24.dp)
                                .clip(CircleShape).background(tint)
                                .border(if (color.equals(option, ignoreCase = true)) 2.dp else 0.dp, if (color.equals(option, ignoreCase = true)) Ink else Color.Transparent, CircleShape)
                                .clickable { color = option },
                        )
                    }
                }
                Text("图标", color = Muted, fontSize = 12.sp)
                CategoryIconPicker(
                    selectedIcon = icon,
                    onSelect = { icon = it },
                )
            }
        },
        confirmButton = { TextButton(enabled = name.isNotBlank(), onClick = { onSave(name.trim(), color, icon) }) { Text("保存") } },
        dismissButton = { TextButton(onClick = onDismiss) { Text("取消") } },
    )
}

@Composable
internal fun CategoryChip(label: String, active: Boolean, enabled: Boolean = true, onClick: () -> Unit) {
    val interactionSource = remember { MutableInteractionSource() }
    val haptic = LocalHapticFeedback.current
    Surface(
        modifier = Modifier
            .heightIn(min = 48.dp)
            .clip(RoundedCornerShape(20.dp))
            .pressScale(interactionSource, pressedScale = 0.96f, enabled = enabled)
            .clickable(
                enabled = enabled,
                interactionSource = interactionSource,
                indication = null,
            ) {
                haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                onClick()
            },
        color = if (active) BlueSoft else MaterialTheme.colorScheme.surfaceVariant,
        shape = RoundedCornerShape(20.dp),
    ) {
        Box(Modifier.padding(horizontal = 14.dp), contentAlignment = Alignment.Center) {
            Text(
                label,
                color = if (active) Blue else MutedStrong,
                style = MaterialTheme.typography.labelLarge,
                maxLines = 1,
            )
        }
    }
}

@Composable
private fun SectionHeading(title: String, count: Int, color: Color) {
    Row(
        Modifier.fillMaxWidth().padding(start = 7.dp, top = 20.dp, bottom = 7.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(Modifier.size(7.dp).clip(CircleShape).background(color))
        Spacer(Modifier.width(8.dp))
        Text(title, color = Ink, style = MaterialTheme.typography.titleSmall)
        Spacer(Modifier.width(6.dp))
        Text(count.toString(), color = Muted, style = MaterialTheme.typography.labelMedium)
    }
}

@Composable
internal fun CompletedSectionHeader(
    count: Int,
    expanded: Boolean,
    collapsible: Boolean,
    onToggle: () -> Unit,
) {
    Row(
        modifier = Modifier.fillMaxWidth()
            .clip(RoundedCornerShape(12.dp))
            .clickable(enabled = collapsible, onClick = onToggle)
            .padding(start = 7.dp, top = 20.dp, bottom = 7.dp, end = 10.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(Modifier.size(7.dp).clip(CircleShape).background(Green))
        Spacer(Modifier.width(8.dp))
        Text("已完成", color = Ink, style = MaterialTheme.typography.titleSmall)
        Spacer(Modifier.width(6.dp))
        Text(count.toString(), color = Muted, style = MaterialTheme.typography.labelMedium)
        Spacer(Modifier.weight(1f))
        if (collapsible) {
            Text(
                if (expanded) "收起" else "展开",
                color = Muted,
                style = MaterialTheme.typography.labelMedium,
            )
            Icon(
                if (expanded) Icons.Filled.KeyboardArrowUp else Icons.Filled.KeyboardArrowDown,
                contentDescription = if (expanded) "收起已完成任务" else "展开已完成任务",
                tint = Muted,
                modifier = Modifier.size(18.dp),
            )
        }
    }
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
internal fun TaskRow(
    task: Task,
    categories: List<TaskCategory>,
    projects: List<TaskProject>,
    kanbanStatuses: List<TaskKanbanStatus>,
    referenceDate: String,
    onToggle: () -> Unit,
    onEdit: () -> Unit,
    onSkipInstance: (() -> Unit)?,
    onQuickActions: (() -> Unit)? = null,
    modifier: Modifier = Modifier,
    showDivider: Boolean = true,
) {
    val context = LocalContext.current
    val haptic = LocalHapticFeedback.current
    val externalEvent = isExternalCalendarTask(task)
    val checklistItems = remember(task.checklistItemsJson) { task.checklistItems }
    val taskTags = remember(task.projectId, task.tagIdsJson, projects) {
        val projectTags = projects.firstOrNull { it.id == task.projectId }?.tags.orEmpty().associateBy { it.id }
        task.tagIds.map { projectTags[it]?.name ?: it }
    }
    var actionsExpanded by remember(task.id) { mutableStateOf(false) }
    val rowInteraction = remember { MutableInteractionSource() }
    val rowPressed by rowInteraction.collectIsPressedAsState()
    val rowBackground by animateColorAsState(
        targetValue = if (rowPressed) BlueSoft.copy(alpha = 0.72f) else Color.Transparent,
        animationSpec = tween(120),
        label = "task-row-press",
    )
    Column(modifier.fillMaxWidth().padding(start = if (task.parentId.isNullOrBlank()) 0.dp else 20.dp)) {
        Row(
            modifier = Modifier.fillMaxWidth().heightIn(min = 52.dp)
                .clip(RoundedCornerShape(14.dp))
                .background(rowBackground)
                .combinedClickable(
                    interactionSource = rowInteraction,
                    indication = null,
                    onClick = {
                        haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                        onEdit()
                    },
                    onLongClickLabel = "任务快捷操作",
                    onLongClick = onQuickActions?.let {
                        {
                            haptic.performHapticFeedback(HapticFeedbackType.LongPress)
                            it()
                        }
                    },
                )
                .padding(horizontal = 12.dp, vertical = 12.dp),
            verticalAlignment = Alignment.Top,
        ) {
            Box(Modifier.padding(top = 1.dp)) {
                if (externalEvent) {
                    Box(
                        Modifier.size(40.dp).clip(CircleShape)
                            .background(BlueSoft),
                        contentAlignment = Alignment.Center,
                    ) {
                        Icon(
                            Icons.Filled.CalendarMonth,
                            contentDescription = "外部日程",
                            tint = Blue,
                            modifier = Modifier.size(20.dp),
                        )
                    }
                } else {
                    TaskCheckCircle(
                        checked = task.completed,
                        tint = Green,
                        onToggle = onToggle,
                        outerSize = 40.dp,
                        innerSize = 21.dp,
                    )
                }
            }
            if (!task.parentId.isNullOrBlank()) {
                Spacer(Modifier.width(2.dp))
                Text("↳", color = Muted, fontSize = 15.sp)
            }
            Spacer(Modifier.width(5.dp))
            Column(Modifier.weight(1f)) {
                Text(
                    task.title,
                    color = if (task.completed) Muted else Ink,
                    style = MaterialTheme.typography.bodyLarge,
                    fontWeight = FontWeight.Medium,
                    textDecoration = if (task.completed) TextDecoration.LineThrough else TextDecoration.None,
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis,
                )
                if (task.note.isNotBlank()) {
                    Spacer(Modifier.height(3.dp))
                    Text(
                        task.note,
                        color = Muted,
                        style = MaterialTheme.typography.bodySmall,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                }
                if (task.pinned || task.scheduleDate.isNotBlank() || task.endDate.isNotBlank() || task.priority != TaskPriority.NONE || task.reminderTimesJson.isNotBlank() || task.isRepeating || task.url.isNotBlank() || task.kanbanStatus.isNotBlank() || checklistItems.isNotEmpty() || taskTags.isNotEmpty()) {
                    Spacer(Modifier.height(3.dp))
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(7.dp),
                    ) {
                        if (task.pinned) {
                            Icon(
                                Icons.Filled.PushPin,
                                contentDescription = "已置顶",
                                tint = Blue,
                                modifier = Modifier.size(12.dp),
                            )
                        }
                        if (task.scheduleDate.isNotBlank()) {
                            val deadline = task.endDate.ifBlank { task.scheduleDate }
                            Text(
                                taskScheduleLabel(task, referenceDate),
                                color = if (!externalEvent && deadline < referenceDate && !task.completed) HighRed else Muted,
                                style = MaterialTheme.typography.labelSmall,
                                maxLines = 1,
                            )
                        }
                        if (task.priority != TaskPriority.NONE) {
                            val color = when (task.priority) { TaskPriority.HIGH -> HighRed; TaskPriority.MEDIUM -> Amber; TaskPriority.LOW -> Blue; else -> Muted }
                            Text("◆ ${task.priority.label}", color = color, style = MaterialTheme.typography.labelSmall, maxLines = 1)
                        }
                        val extraReminderTimes = reminderTimeLabels(task.reminderTimesJson)
                        if (extraReminderTimes.isNotEmpty() || task.scheduleTime.isNotBlank()) {
                            Text("◷", color = Muted, style = MaterialTheme.typography.labelSmall, maxLines = 1)
                        }
                        if (task.isRepeating) Text("↻", color = Blue, style = MaterialTheme.typography.labelSmall, maxLines = 1)
                        if (task.kanbanStatus.isNotBlank()) {
                            Text(
                                kanbanStatusLabel(task.kanbanStatus, kanbanStatuses, task.projectId),
                                color = kanbanStatusColor(task.kanbanStatus, kanbanStatuses, task.projectId),
                                style = MaterialTheme.typography.labelSmall,
                                maxLines = 1,
                            )
                        }
                        if (checklistItems.isNotEmpty()) {
                            val completedCount = checklistItems.count { it.completed }
                            Text("☑ $completedCount/${checklistItems.size}", color = Muted, style = MaterialTheme.typography.labelSmall, maxLines = 1)
                        }
                        taskTags.firstOrNull()?.let { firstTag ->
                            val moreTags = taskTags.size - 1
                            Text("#$firstTag${if (moreTags > 0) " +$moreTags" else ""}", color = Blue, style = MaterialTheme.typography.labelSmall, maxLines = 1, overflow = TextOverflow.Ellipsis)
                        }
                        if (task.url.isNotBlank()) {
                            Text("↗", modifier = Modifier.clip(CircleShape).clickable { openTaskUrl(context, task.url) }.padding(4.dp), color = Blue, style = MaterialTheme.typography.labelLarge, maxLines = 1)
                        }
                    }
                }
            }
            Spacer(Modifier.width(8.dp))
            if (!externalEvent) {
                Box(Modifier.padding(top = 6.dp)) {
                    TaskCategoryBadge(task.categoryId, categories)
                }
            }
            if (onSkipInstance != null) {
                Box(Modifier.padding(top = 1.dp)) {
                    IconButton(onClick = { actionsExpanded = true }, modifier = Modifier.size(34.dp)) {
                        Icon(Icons.Filled.MoreVert, contentDescription = "重复任务操作", tint = Muted, modifier = Modifier.size(19.dp))
                    }
                    DropdownMenu(expanded = actionsExpanded, onDismissRequest = { actionsExpanded = false }) {
                        DropdownMenuItem(
                            text = { Text("跳过本次") },
                            onClick = { actionsExpanded = false; onSkipInstance() },
                        )
                    }
                }
            }
        }
        if (showDivider) {
            HorizontalDivider(
                modifier = Modifier.padding(start = 52.dp, end = 12.dp),
                color = Line.copy(alpha = 0.58f),
                thickness = 0.7.dp,
            )
        }
    }
}

@Composable
private fun TaskCheckCircle(
    checked: Boolean,
    tint: Color,
    onToggle: () -> Unit,
    outerSize: androidx.compose.ui.unit.Dp,
    innerSize: androidx.compose.ui.unit.Dp,
) {
    val interactionSource = remember { MutableInteractionSource() }
    val haptic = LocalHapticFeedback.current
    Box(
        modifier = Modifier
            .size(outerSize)
            .pressScale(interactionSource, pressedScale = 0.82f)
            .clip(CircleShape)
            .toggleable(
                value = checked,
                interactionSource = interactionSource,
                indication = null,
                role = Role.Checkbox,
            ) {
                haptic.performHapticFeedback(HapticFeedbackType.LongPress)
                onToggle()
            },
        contentAlignment = Alignment.Center,
    ) {
        Box(
            modifier = Modifier.size(innerSize).clip(CircleShape)
                .background(if (checked) tint else Color.Transparent)
                .border(1.5.dp, if (checked) tint else MaterialTheme.colorScheme.outlineVariant, CircleShape),
            contentAlignment = Alignment.Center,
        ) {
            if (checked) {
                Icon(
                    Icons.Filled.Check,
                    contentDescription = "取消完成",
                    tint = Color.White,
                    modifier = Modifier.size(innerSize * 0.64f),
                )
            }
        }
    }
}

@Composable
private fun categoryColor(categoryId: String, categories: List<TaskCategory>): Color =
    categories.firstOrNull { it.id == categoryId }?.let { category ->
        runCatching { Color(android.graphics.Color.parseColor(category.color)) }.getOrNull()
    } ?: Green

@Composable
private fun EmptyState(
    title: String,
    subtitle: String,
    icon: ImageVector,
    modifier: Modifier = Modifier,
) {
    Column(
        modifier.fillMaxSize().padding(start = 36.dp, end = 36.dp, bottom = 96.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.Center,
    ) {
        Box(Modifier.size(124.dp), contentAlignment = Alignment.Center) {
            Box(
                Modifier.size(104.dp).clip(CircleShape)
                    .background(Brush.radialGradient(listOf(BlueSoft, MaterialTheme.colorScheme.surfaceVariant))),
            )
            Box(
                Modifier.size(44.dp).align(Alignment.Center).clip(CircleShape)
                    .background(MaterialTheme.colorScheme.surface.copy(alpha = 0.92f)),
            )
            Icon(icon, contentDescription = null, tint = Blue, modifier = Modifier.size(44.dp))
            Box(
                Modifier.size(10.dp).align(Alignment.TopEnd).offset(x = (-18).dp, y = 18.dp)
                    .clip(CircleShape).background(Blue.copy(alpha = 0.18f)),
            )
        }
        Spacer(Modifier.height(12.dp))
        Text(title, color = Ink, style = MaterialTheme.typography.titleMedium)
        Spacer(Modifier.height(5.dp))
        Text(
            subtitle,
            modifier = Modifier.padding(horizontal = 16.dp),
            color = Muted,
            style = MaterialTheme.typography.bodyMedium,
            textAlign = androidx.compose.ui.text.style.TextAlign.Center,
        )
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun QuickDatePickerSheet(
    selectedDate: String,
    onDismiss: () -> Unit,
    onSelect: (String) -> Unit,
    onChooseRange: () -> Unit,
) {
    val initialDate = selectedDate.ifBlank { Task.today() }
    var visibleMonth by rememberSaveable(selectedDate) { mutableStateOf(initialDate) }
    var pickedDate by rememberSaveable(selectedDate) { mutableStateOf(initialDate) }
    val monthDate = runCatching { LocalDate.parse(visibleMonth) }.getOrElse { LocalDate.now() }
    val today = LocalDate.now()
    val nextMonday = today.plusDays(((8 - today.dayOfWeek.value) % 7).let { if (it == 0) 7 else it }.toLong())
    val presets = listOf("今天" to today, "明天" to today.plusDays(1), "下周一" to nextMonday)
    val sheetInteraction = remember { MutableInteractionSource() }
    val scrimInteraction = remember { MutableInteractionSource() }

    Dialog(onDismissRequest = onDismiss, properties = DialogProperties(usePlatformDefaultWidth = false)) {
        Box(
            Modifier.fillMaxSize().background(Color(0x55000000)).clickable(
                interactionSource = scrimInteraction,
                indication = null,
                onClick = onDismiss,
            ),
            contentAlignment = Alignment.BottomCenter,
        ) {
            Surface(
                modifier = Modifier.fillMaxWidth().padding(horizontal = 10.dp, vertical = 8.dp).heightIn(max = 640.dp)
                    .clickable(interactionSource = sheetInteraction, indication = null, onClick = {}),
                shape = RoundedCornerShape(28.dp),
                color = Surface,
                shadowElevation = 2.dp,
            ) {
                Column(
                    Modifier.fillMaxWidth().verticalScroll(rememberScrollState()).padding(horizontal = 16.dp, vertical = 12.dp),
                    verticalArrangement = Arrangement.spacedBy(7.dp),
                ) {
                    Box(
                        Modifier.align(Alignment.CenterHorizontally).width(38.dp).height(4.dp)
                            .clip(RoundedCornerShape(2.dp)).background(Line),
                    )
                    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                        Text("选择日期", color = Ink, style = MaterialTheme.typography.titleLarge, modifier = Modifier.weight(1f))
                        IconButton(onClick = onDismiss) {
                            Icon(Icons.Filled.Close, contentDescription = "关闭日期选择", tint = Muted)
                        }
                    }
                    FlowRow(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.spacedBy(8.dp),
                        verticalArrangement = Arrangement.spacedBy(8.dp),
                        maxItemsInEachRow = 3,
                    ) {
                        CategoryChip("日期", true, enabled = false) { }
                        CategoryChip("时间段", false) { onChooseRange() }
                        presets.forEach { (label, date) ->
                            CategoryChip(label, pickedDate == date.toString()) {
                                pickedDate = date.toString()
                                visibleMonth = date.toString()
                            }
                        }
                    }
                    Row(Modifier.fillMaxWidth().padding(top = 2.dp), verticalAlignment = Alignment.CenterVertically) {
                        IconButton(onClick = {
                            val previousMonth = monthDate.minusMonths(1).toString()
                            visibleMonth = previousMonth
                            pickedDate = previousMonth
                        }) {
                            Icon(Icons.Filled.ChevronLeft, contentDescription = "上个月", tint = Ink)
                        }
                        Text(
                            monthDate.format(DateTimeFormatter.ofPattern("yyyy年M月", Locale.CHINA)),
                            modifier = Modifier.weight(1f),
                            color = Ink,
                            style = MaterialTheme.typography.titleMedium,
                            textAlign = androidx.compose.ui.text.style.TextAlign.Center,
                        )
                        IconButton(onClick = {
                            val nextMonth = monthDate.plusMonths(1).toString()
                            visibleMonth = nextMonth
                            pickedDate = nextMonth
                        }) {
                            Icon(Icons.Filled.ChevronRight, contentDescription = "下个月", tint = Ink)
                        }
                    }
                    DatePickerMonthGrid(
                        selectedDate = visibleMonth,
                        displayedMonth = visibleMonth.take(7),
                        tasks = emptyList(),
                        onSwipeMonth = { direction ->
                            val nextMonth = monthDate.plusMonths(direction.toLong()).toString()
                            visibleMonth = nextMonth
                            pickedDate = nextMonth
                        },
                    ) { date ->
                        pickedDate = date
                        visibleMonth = date
                    }
                    Row(Modifier.fillMaxWidth().padding(top = 3.dp), horizontalArrangement = Arrangement.End, verticalAlignment = Alignment.CenterVertically) {
                        TextButton(onClick = { onSelect("") }) { Text("不设日期") }
                        Button(onClick = { onSelect(pickedDate) }, enabled = pickedDate.isNotBlank()) { Text("完成") }
                    }
                }
            }
        }
    }
}

@Composable
private fun RepeatEditChoiceDialog(
    onDismiss: () -> Unit,
    onEditOccurrence: () -> Unit,
    onEditSeries: () -> Unit,
) {
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text("编辑重复任务") },
        text = { Text("只修改这一次，还是修改整个重复系列？", color = Muted) },
        confirmButton = { TextButton(onClick = onEditOccurrence) { Text("只修改本次") } },
        dismissButton = {
            Row {
                TextButton(onClick = onEditSeries) { Text("修改整个系列") }
                TextButton(onClick = onDismiss) { Text("取消") }
            }
        },
    )
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun TaskEditorDialog(
    initialTask: Task?,
    saving: Boolean,
    initialTitle: String,
    initialNote: String,
    categories: List<TaskCategory>,
    kanbanStatuses: List<TaskKanbanStatus>,
    projects: List<TaskProject>,
    taskOptions: List<Task>,
    defaultProjectId: String,
    defaultCategoryId: String,
    defaultTagIdsJson: String,
    defaultPriority: TaskPriority,
    defaultDueDate: String,
    defaultDueTime: String,
    defaultReminderTimesJson: String,
    onDismiss: () -> Unit,
    onProjectTagsChanged: (String, List<ProjectTag>) -> Unit,
    onSave: (String, String, String, String, String, String, TaskPriority, String, String, String, String, String, String, String, String, String) -> Unit,
    onDelete: (Task) -> Unit,
) {
    val context = LocalContext.current
    var title by rememberSaveable(initialTask?.id) { mutableStateOf(initialTask?.title ?: initialTitle) }
    var note by rememberSaveable(initialTask?.id) { mutableStateOf(initialTask?.note ?: initialNote) }
    var checklistItemsJson by rememberSaveable(initialTask?.id) { mutableStateOf(initialTask?.checklistItemsJson.orEmpty()) }
    var checklistInput by rememberSaveable(initialTask?.id) { mutableStateOf("") }
    var tagIdsJson by rememberSaveable(initialTask?.id) { mutableStateOf(initialTask?.tagIdsJson ?: defaultTagIdsJson) }
    var tagInput by rememberSaveable(initialTask?.id) { mutableStateOf("") }
    var date by rememberSaveable(initialTask?.id) { mutableStateOf(initialTask?.dueDate ?: defaultDueDate) }
    var time by rememberSaveable(initialTask?.id) { mutableStateOf(initialTask?.dueTime ?: defaultDueTime) }
    var endDate by rememberSaveable(initialTask?.id) { mutableStateOf(initialTask?.endDate.orEmpty()) }
    var endTime by rememberSaveable(initialTask?.id) { mutableStateOf(initialTask?.endTime.orEmpty()) }
    var url by rememberSaveable(initialTask?.id) { mutableStateOf(initialTask?.url.orEmpty()) }
    var reminderTimesJson by rememberSaveable(initialTask?.id) {
        mutableStateOf(initialTask?.reminderTimesJson ?: defaultReminderTimesJson)
    }
    var repeatJson by rememberSaveable(initialTask?.id) { mutableStateOf(initialTask?.repeatJson.orEmpty()) }
    var parentId by rememberSaveable(initialTask?.id) { mutableStateOf(initialTask?.parentId.orEmpty()) }
    var priority by rememberSaveable(initialTask?.id) { mutableStateOf(initialTask?.priority ?: defaultPriority) }
    var category by rememberSaveable(initialTask?.id) { mutableStateOf(initialTask?.categoryId ?: defaultCategoryId) }
    var kanbanStatus by rememberSaveable(initialTask?.id) { mutableStateOf(initialTask?.kanbanStatus.orEmpty()) }
    var projectId by rememberSaveable(initialTask?.id) { mutableStateOf(initialTask?.projectId ?: defaultProjectId) }
    var showDeleteConfirmation by remember { mutableStateOf(false) }
    var showRepeatSettings by remember { mutableStateOf(false) }
    var parentMenuExpanded by remember { mutableStateOf(false) }
    var kanbanStatusMenuExpanded by remember { mutableStateOf(false) }
    var projectMenuExpanded by remember { mutableStateOf(false) }
    var categoryMenuExpanded by remember { mutableStateOf(false) }
    var showAdvanced by rememberSaveable(initialTask?.id) { mutableStateOf(false) }
    val titleFocusRequester = remember { FocusRequester() }
    LaunchedEffect(initialTask?.id) {
        if (initialTask == null) titleFocusRequester.requestFocus()
    }
    val checklistItems = remember(checklistItemsJson) { TaskChecklistItems.decode(checklistItemsJson) }
    val tagIds = remember(tagIdsJson) { TaskTagIds.decode(tagIdsJson) }
    fun updateChecklist(items: List<com.qinghui.tasks.data.TaskChecklistItem>) {
        checklistItemsJson = TaskChecklistItems.encode(items)
    }
    fun updateTagIds(ids: List<String>) {
        tagIdsJson = TaskTagIds.encode(ids)
    }
    val categoryChoices = if (categories.any { it.id == category }) categories else {
        listOf(TaskCategory(category, category, "#27AE60")) + categories
    }
    val activeProjects = projects.filterNot { it.archived }
    val projectChoices = if (activeProjects.any { it.id == projectId }) activeProjects else {
        listOf(TaskProject(projectId, projectId, "#5479D4")) + activeProjects
    }
    val selectedProjectLabel = projectChoices.firstOrNull { it.id == projectId }
        ?.let(::projectDisplayName)
        ?: "收集箱"
    val selectedCategoryLabel = categoryChoices.firstOrNull { it.id == category }?.name ?: "生活"
    val parentChoices = taskOptions.filter {
        !it.deleted && it.parentId.isNullOrBlank() && it.id != initialTask?.id && it.repeatSeriesId == null
    }.distinctBy { it.id }
    val parentLabel = parentChoices.firstOrNull { it.id == parentId }?.title ?: if (parentId.isBlank()) "无" else "上级任务不可用"
    val isSingleOccurrence = initialTask?.repeatSeriesId != null && initialTask.repeatInstanceDate != null
    val extraReminderTimes = remember(reminderTimesJson) { reminderTimeLabels(reminderTimesJson) }
    val currentRepeatLabel = repeatRuleLabel(repeatJson)
    val repeatConfig = remember(repeatJson) { runCatching { JSONObject(repeatJson) }.getOrElse { JSONObject() } }
    val repeatEnabled = repeatConfig.optBoolean("enabled", false)
    val validRepeatConfig = !repeatEnabled || runCatching {
        val interval = repeatConfig.optInt("interval", 1)
        interval in 1..99 && when (repeatConfig.optString("endType", "never")) {
            "date" -> LocalDate.parse(repeatConfig.optString("endDate")) >=
                LocalDate.parse(date.ifBlank { Task.today() })
            "count" -> repeatConfig.optInt("endCount", 0) in 1..9999
            else -> true
        }
    }.getOrDefault(false)
    val validRepeatEnd = if (isSingleOccurrence) date.isNotBlank() else validRepeatConfig
    val validDateRange = date.isBlank() || endDate.isBlank() || runCatching { LocalDate.parse(endDate) >= LocalDate.parse(date) }.getOrDefault(false)

    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(usePlatformDefaultWidth = false),
    ) {
        Box(
            Modifier.fillMaxSize().background(MaterialTheme.colorScheme.surface),
            contentAlignment = Alignment.Center,
        ) {
            Surface(
                modifier = Modifier.fillMaxSize().imePadding(),
                shape = RoundedCornerShape(0.dp),
                color = MaterialTheme.colorScheme.surface,
                shadowElevation = 0.dp,
            ) {
                Column(Modifier.fillMaxSize()) {
                    Row(
                        Modifier.fillMaxWidth().background(Surface).padding(start = 20.dp, end = 12.dp, top = 10.dp, bottom = 10.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Text(
                            when {
                                initialTask == null -> "新建任务"
                                isSingleOccurrence -> "编辑本次重复任务"
                                else -> "编辑任务"
                            },
                            modifier = Modifier.weight(1f),
                            color = Ink,
                            style = MaterialTheme.typography.titleLarge,
                        )
                        IconButton(
                            onClick = onDismiss,
                            enabled = !saving,
                            modifier = Modifier.size(40.dp).clip(CircleShape).background(MaterialTheme.colorScheme.surfaceVariant),
                        ) {
                            Icon(Icons.Filled.Close, contentDescription = "关闭编辑", tint = MutedStrong, modifier = Modifier.size(20.dp))
                        }
                    }
                    HorizontalDivider(color = Line)
                    Column(
                        modifier = Modifier.weight(1f).fillMaxWidth().verticalScroll(rememberScrollState())
                            .padding(horizontal = 18.dp, vertical = 14.dp),
                        verticalArrangement = Arrangement.spacedBy(10.dp),
                    ) {
                if (isSingleOccurrence) {
                    Surface(color = BlueSoft, shape = RoundedCornerShape(12.dp)) {
                        Text(
                            "只修改这一次，系列的其他日期保持不变。",
                            modifier = Modifier.padding(horizontal = 12.dp, vertical = 8.dp),
                            color = BluePressed,
                            style = MaterialTheme.typography.bodySmall,
                        )
                    }
                }
                FlowRow(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                    verticalArrangement = Arrangement.spacedBy(8.dp),
                    maxItemsInEachRow = 3,
                ) {
                    QuickAddActionChip(
                        label = if (date.isBlank()) "设日期" else date,
                        selected = date.isNotBlank(),
                        icon = Icons.Filled.CalendarMonth,
                    ) {
                        val initial = runCatching { LocalDate.parse(date) }.getOrElse { runCatching { LocalDate.parse(defaultDueDate) }.getOrElse { LocalDate.now() } }
                        DatePickerDialog(context, { _, year, month, day -> date = "%04d-%02d-%02d".format(year, month + 1, day) }, initial.year, initial.monthValue - 1, initial.dayOfMonth).show()
                    }
                    QuickAddActionChip(
                        label = if (time.isBlank()) "设时间" else time,
                        selected = time.isNotBlank(),
                        icon = Icons.Filled.Notifications,
                    ) {
                        val pieces = time.split(":")
                        val hour = pieces.getOrNull(0)?.toIntOrNull() ?: 9
                        val minute = pieces.getOrNull(1)?.toIntOrNull() ?: 0
                        TimePickerDialog(context, { _, h, m -> time = "%02d:%02d".format(h, m) }, hour, minute, true).show()
                    }
                    QuickAddActionChip(
                        label = if (extraReminderTimes.isEmpty()) "提醒" else "提醒 ${extraReminderTimes.size}",
                        selected = extraReminderTimes.isNotEmpty(),
                        icon = Icons.Filled.Notifications,
                    ) {
                        val pieces = time.split(":")
                        val hour = pieces.getOrNull(0)?.toIntOrNull() ?: 9
                        val minute = pieces.getOrNull(1)?.toIntOrNull() ?: 0
                        TimePickerDialog(context, { _, h, m ->
                            reminderTimesJson = appendReminderTime(reminderTimesJson, "%02d:%02d".format(h, m))
                        }, hour, minute, true).show()
                    }
                    if (!isSingleOccurrence) {
                        QuickAddActionChip(
                            label = currentRepeatLabel,
                            selected = repeatEnabled,
                            icon = Icons.Filled.Repeat,
                        ) {
                            showRepeatSettings = true
                        }
                    }
                }
                BasicTextField(
                    value = title,
                    onValueChange = { title = it.take(200) },
                    modifier = Modifier.fillMaxWidth().padding(vertical = 5.dp)
                        .focusRequester(titleFocusRequester),
                    textStyle = MaterialTheme.typography.titleLarge.copy(color = Ink),
                    cursorBrush = SolidColor(Blue),
                    minLines = 1,
                    maxLines = 4,
                    decorationBox = { innerTextField ->
                        Box(Modifier.fillMaxWidth()) {
                            if (title.isBlank()) Text("准备做什么？", color = Muted, style = MaterialTheme.typography.titleLarge)
                            innerTextField()
                        }
                    },
                )
                BasicTextField(
                    value = note,
                    onValueChange = { note = it.take(1000) },
                    modifier = Modifier.fillMaxWidth().padding(vertical = 5.dp),
                    textStyle = MaterialTheme.typography.bodyMedium.copy(color = Ink),
                    cursorBrush = SolidColor(Blue),
                    minLines = 2,
                    maxLines = 5,
                    decorationBox = { innerTextField ->
                        Box(Modifier.fillMaxWidth().heightIn(min = 42.dp)) {
                            if (note.isBlank()) Text("描述（可选）", color = Muted, style = MaterialTheme.typography.bodyMedium)
                            innerTextField()
                        }
                    },
                )
                FlowRow(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                    verticalArrangement = Arrangement.spacedBy(8.dp),
                    maxItemsInEachRow = 2,
                ) {
                    Box {
                        QuickAddActionChip(
                            label = selectedProjectLabel,
                            selected = projectId != "inbox",
                            icon = Icons.Filled.FolderOpen,
                        ) { projectMenuExpanded = true }
                        DropdownMenu(
                            expanded = projectMenuExpanded,
                            onDismissRequest = { projectMenuExpanded = false },
                            modifier = Modifier.heightIn(max = 360.dp),
                        ) {
                            projectChoices.forEach { item ->
                                DropdownMenuItem(
                                    text = { Text(projectDisplayName(item)) },
                                    onClick = {
                                        projectId = item.id
                                        val availableIds = item.tags.mapTo(mutableSetOf()) { it.id }
                                        updateTagIds(tagIds.filter { it in availableIds })
                                        projectMenuExpanded = false
                                    },
                                )
                            }
                        }
                    }
                    Box {
                        QuickAddActionChip(
                            label = selectedCategoryLabel,
                            selected = category != "life",
                            icon = Icons.Filled.Tune,
                        ) { categoryMenuExpanded = true }
                        DropdownMenu(
                            expanded = categoryMenuExpanded,
                            onDismissRequest = { categoryMenuExpanded = false },
                            modifier = Modifier.heightIn(max = 360.dp),
                        ) {
                            categoryChoices.forEach { item ->
                                DropdownMenuItem(
                                    text = { Text(item.name) },
                                    onClick = {
                                        category = item.id
                                        categoryMenuExpanded = false
                                    },
                                )
                            }
                        }
                    }
                }
                val advancedSummary = buildList {
                    if (checklistItems.isNotEmpty()) add("检查清单 ${checklistItems.size}")
                    if (url.isNotBlank()) add("网页链接")
                    if (tagIds.isNotEmpty()) add("标签 ${tagIds.size}")
                    if (priority != TaskPriority.NONE) add("${priority.label}优先级")
                    if (kanbanStatus.isNotBlank()) add("看板")
                    if (endDate.isNotBlank() || endTime.isNotBlank()) add("结束时间")
                    if (extraReminderTimes.isNotEmpty()) add("额外提醒 ${extraReminderTimes.size}")
                    if (parentId.isNotBlank()) add("上级任务")
                }.joinToString(" · ").ifBlank { "检查清单、链接、标签、看板等" }
                Surface(
                    modifier = Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp))
                        .clickable { showAdvanced = !showAdvanced },
                    color = MaterialTheme.colorScheme.surfaceVariant,
                    shape = RoundedCornerShape(16.dp),
                ) {
                    Row(
                        modifier = Modifier.padding(horizontal = 14.dp, vertical = 11.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Icon(Icons.Filled.Tune, contentDescription = null, tint = MutedStrong, modifier = Modifier.size(18.dp))
                        Spacer(Modifier.width(9.dp))
                        Column(Modifier.weight(1f)) {
                            Text("更多设置", color = Ink, style = MaterialTheme.typography.titleSmall)
                            Text(
                                advancedSummary,
                                color = Muted,
                                style = MaterialTheme.typography.labelMedium,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                            )
                        }
                        Icon(
                            if (showAdvanced) Icons.Filled.KeyboardArrowUp else Icons.Filled.KeyboardArrowDown,
                            contentDescription = if (showAdvanced) "收起更多设置" else "展开更多设置",
                            tint = Muted,
                            modifier = Modifier.size(22.dp),
                        )
                    }
                }
                AnimatedVisibility(
                    visible = showAdvanced,
                    enter = fadeIn(tween(120)) + expandVertically(tween(180)),
                    exit = fadeOut(tween(100)) + shrinkVertically(tween(160)),
                ) {
                    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text("检查清单", color = Ink, style = MaterialTheme.typography.titleSmall)
                        Spacer(Modifier.width(8.dp))
                        if (checklistItems.isNotEmpty()) {
                            Text("${checklistItems.count { it.completed }}/${checklistItems.size}", color = Muted, style = MaterialTheme.typography.labelMedium)
                        }
                    }
                    checklistItems.forEach { item ->
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Checkbox(
                                checked = item.completed,
                                onCheckedChange = { checked ->
                                    updateChecklist(checklistItems.map { if (it.id == item.id) it.copy(completed = checked) else it })
                                },
                                modifier = Modifier.size(42.dp),
                            )
                            Text(
                                item.title,
                                modifier = Modifier.weight(1f),
                                color = if (item.completed) Muted else Ink,
                                style = MaterialTheme.typography.bodyMedium,
                                textDecoration = if (item.completed) TextDecoration.LineThrough else TextDecoration.None,
                            )
                            IconButton(
                                onClick = { updateChecklist(checklistItems.filterNot { it.id == item.id }) },
                                modifier = Modifier.size(36.dp),
                            ) {
                                Icon(Icons.Filled.Close, contentDescription = "删除检查项", tint = Muted, modifier = Modifier.size(17.dp))
                            }
                        }
                    }
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        OutlinedTextField(
                            value = checklistInput,
                            onValueChange = { checklistInput = it },
                            label = { Text("添加一项") },
                            singleLine = true,
                            shape = RoundedCornerShape(14.dp),
                            modifier = Modifier.weight(1f),
                        )
                        IconButton(
                            onClick = {
                                val value = checklistInput.trim()
                                if (value.isNotBlank()) {
                                    updateChecklist(checklistItems + com.qinghui.tasks.data.TaskChecklistItem(title = value))
                                    checklistInput = ""
                                }
                            },
                            enabled = checklistInput.isNotBlank(),
                        ) {
                            Icon(Icons.Filled.Add, contentDescription = "添加检查项", tint = if (checklistInput.isNotBlank()) Blue else Muted)
                        }
                    }
                }
                OutlinedTextField(
                    value = url,
                    onValueChange = { url = it },
                    label = { Text("网页链接（可选）") },
                    placeholder = { Text("https://example.com") },
                    singleLine = true,
                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Uri),
                    shape = RoundedCornerShape(14.dp),
                    modifier = Modifier.fillMaxWidth(),
                )
                if (!isSingleOccurrence) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text("上级任务", color = Muted, fontSize = 12.sp)
                        Box {
                            TextButton(onClick = { parentMenuExpanded = true }) { Text(parentLabel, color = Blue, fontSize = 12.sp, maxLines = 1) }
                            DropdownMenu(
                                expanded = parentMenuExpanded,
                                onDismissRequest = { parentMenuExpanded = false },
                                modifier = Modifier.heightIn(max = 360.dp),
                            ) {
                                DropdownMenuItem(
                                    text = { Text("无上级任务") },
                                    onClick = { parentId = ""; parentMenuExpanded = false },
                                )
                                parentChoices.forEach { candidate ->
                                    DropdownMenuItem(
                                        text = { Text(candidate.title, maxLines = 1, overflow = TextOverflow.Ellipsis) },
                                        onClick = { parentId = candidate.id; parentMenuExpanded = false },
                                    )
                                }
                            }
                        }
                    }
                }
                Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    Text("标签", color = Ink, fontSize = 13.sp, fontWeight = FontWeight.SemiBold)
                    if (projectChoices.firstOrNull { it.id == projectId }?.tags.orEmpty().isNotEmpty()) {
                        LazyRow(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                            items(projectChoices.first { it.id == projectId }.tags, key = { it.id }) { tag ->
                                CategoryChip("#${tag.name}", tag.id in tagIds) {
                                    updateTagIds(if (tag.id in tagIds) tagIds - tag.id else tagIds + tag.id)
                                }
                            }
                        }
                    } else {
                        Text("当前清单还没有标签，可以在下方新建。", color = Muted, fontSize = 11.sp)
                    }
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        OutlinedTextField(
                            value = tagInput,
                            onValueChange = { tagInput = it.take(40) },
                            label = { Text("新建标签") },
                            singleLine = true,
                            shape = RoundedCornerShape(14.dp),
                            modifier = Modifier.weight(1f),
                        )
                        IconButton(
                            onClick = {
                                val name = tagInput.trim()
                                if (name.isNotBlank()) {
                                    val projectTags = projectChoices.firstOrNull { it.id == projectId }?.tags.orEmpty()
                                    val existingTag = projectTags.firstOrNull { it.name.equals(name, ignoreCase = true) }
                                    val tag = existingTag ?: ProjectTag(name = name)
                                    if (existingTag == null) onProjectTagsChanged(projectId, projectTags + tag)
                                    updateTagIds((tagIds + tag.id).distinct())
                                    tagInput = ""
                                }
                            },
                            enabled = tagInput.isNotBlank(),
                        ) {
                            Icon(Icons.Filled.Add, contentDescription = "新建标签", tint = if (tagInput.isNotBlank()) Blue else Muted)
                        }
                    }
                }
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                    QuickAddActionChip(
                        label = if (endDate.isBlank()) "设结束日期" else "至 $endDate",
                        selected = endDate.isNotBlank(),
                        icon = Icons.Filled.CalendarMonth,
                    ) {
                        val fallbackDate = endDate.ifBlank { date.ifBlank { defaultDueDate } }
                        val initial = runCatching { LocalDate.parse(fallbackDate) }.getOrElse { LocalDate.now() }
                        DatePickerDialog(context, { _, year, month, day -> endDate = "%04d-%02d-%02d".format(year, month + 1, day) }, initial.year, initial.monthValue - 1, initial.dayOfMonth).show()
                    }
                    QuickAddActionChip(
                        label = if (endTime.isBlank()) "结束时间" else endTime,
                        selected = endTime.isNotBlank(),
                        icon = Icons.Filled.Notifications,
                    ) {
                        val pieces = endTime.split(":")
                        val hour = pieces.getOrNull(0)?.toIntOrNull() ?: 17
                        val minute = pieces.getOrNull(1)?.toIntOrNull() ?: 0
                        TimePickerDialog(context, { _, h, m -> endTime = "%02d:%02d".format(h, m) }, hour, minute, true).show()
                    }
                    if (endDate.isNotBlank() || endTime.isNotBlank()) {
                        TextButton(onClick = { endDate = ""; endTime = "" }) { Text("清除") }
                    }
                }
                if (!validDateRange) Text("结束日期不能早于开始日期。", color = HighRed, fontSize = 11.sp)
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text("额外提醒", color = Muted, fontSize = 12.sp)
                    LazyRow(horizontalArrangement = Arrangement.spacedBy(2.dp), modifier = Modifier.weight(1f)) {
                        items(extraReminderTimes.indices.toList(), key = { it }) { index ->
                            TextButton(onClick = { reminderTimesJson = removeReminderTimeAt(reminderTimesJson, index) }) {
                                Text("${extraReminderTimes[index]} ×", color = Blue, fontSize = 11.sp, maxLines = 1)
                            }
                        }
                    }
                    TextButton(onClick = {
                        val pieces = time.split(":")
                        val hour = pieces.getOrNull(0)?.toIntOrNull() ?: 9
                        val minute = pieces.getOrNull(1)?.toIntOrNull() ?: 0
                        TimePickerDialog(context, { _, h, m ->
                            val reminderTime = "%02d:%02d".format(h, m)
                            reminderTimesJson = appendReminderTime(reminderTimesJson, reminderTime)
                        }, hour, minute, true).show()
                    }) { Text("添加") }
                }
                Row(horizontalArrangement = Arrangement.spacedBy(4.dp), verticalAlignment = Alignment.CenterVertically) {
                    Text("优先级", color = Muted, fontSize = 12.sp)
                    TaskPriority.entries.forEach { item ->
                        TextButton(onClick = { priority = item }) {
                            Text(item.label, color = if (priority == item) Blue else Muted, fontSize = 12.sp, fontWeight = if (priority == item) FontWeight.Bold else FontWeight.Normal)
                        }
                    }
                }
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text("思源看板", color = Muted, fontSize = 12.sp)
                    Box {
                        TextButton(onClick = { kanbanStatusMenuExpanded = true }) {
                            Text(kanbanStatusLabel(kanbanStatus, kanbanStatuses, projectId), color = if (kanbanStatus.isBlank()) Muted else kanbanStatusColor(kanbanStatus, kanbanStatuses, projectId), fontSize = 12.sp)
                        }
                        DropdownMenu(expanded = kanbanStatusMenuExpanded, onDismissRequest = { kanbanStatusMenuExpanded = false }) {
                            kanbanStatusChoices(kanbanStatus, kanbanStatuses, projectId).forEach { (value, label) ->
                                DropdownMenuItem(
                                    text = { Text(label) },
                                    onClick = { kanbanStatus = value; kanbanStatusMenuExpanded = false },
                                )
                            }
                        }
                    }
                }
                    if (time.isNotBlank() || reminderTimesJson.isNotBlank() || (!isSingleOccurrence && date.isNotBlank())) {
                        TextButton(
                            onClick = {
                                time = ""
                                reminderTimesJson = ""
                                if (!isSingleOccurrence) date = ""
                            },
                            modifier = Modifier.align(Alignment.Start),
                        ) { Text("清除日期与提醒", color = HighRed) }
                    }
                    }
                }
            }
                    HorizontalDivider(color = Line)
                    Row(
                        Modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 8.dp),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            if (initialTask != null) {
                                TextButton(
                                    enabled = !saving,
                                    onClick = { showDeleteConfirmation = true },
                                ) {
                                    Text(if (isSingleOccurrence) "跳过本次" else "删除", color = HighRed)
                                }
                            }
                            TextButton(enabled = !saving, onClick = onDismiss) { Text("取消") }
                        }
                        Button(
                            onClick = {
                                if (title.isNotBlank()) onSave(title, note, date, time, reminderTimesJson, repeatJson, priority, category, projectId, parentId, endDate, endTime, url, kanbanStatus, checklistItemsJson, tagIdsJson)
                            },
                            enabled = title.isNotBlank() && validRepeatEnd && validDateRange && !saving,
                            shape = RoundedCornerShape(16.dp),
                        ) {
                            Text(
                                if (saving) {
                                    "保存中…"
                                } else {
                                    if (initialTask == null) "添加" else if (isSingleOccurrence) "保存本次" else "保存"
                                },
                            )
                        }
                    }
                }
            }
        }
    }

    if (showRepeatSettings) {
        RepeatSettingsSheet(
            currentJson = repeatJson,
            baseDate = date.ifBlank { defaultDueDate.ifBlank { Task.today() } },
            onDismiss = { showRepeatSettings = false },
            onApply = {
                repeatJson = it
                showRepeatSettings = false
            },
        )
    }

    if (showDeleteConfirmation && initialTask != null) {
        AlertDialog(
            onDismissRequest = { showDeleteConfirmation = false },
            title = { Text(if (isSingleOccurrence) "跳过本次？" else "删除任务？") },
            text = {
                Text(
                    if (isSingleOccurrence) "这只会跳过当前日期的一次重复任务，其他日期不受影响。"
                    else "删除后会从本机列表移除；已同步的任务会在下次同步时从云端清单移除。",
                )
            },
            confirmButton = {
                TextButton(onClick = { showDeleteConfirmation = false; onDelete(initialTask) }) {
                    Text(if (isSingleOccurrence) "跳过本次" else "删除", color = HighRed)
                }
            },
            dismissButton = { TextButton(onClick = { showDeleteConfirmation = false }) { Text("取消") } },
        )
    }
}

@Composable
private fun SyncConflictDialog(
    tasks: List<Task>,
    onDismiss: () -> Unit,
    onResolve: (Task, Boolean) -> Unit,
) {
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text("同步冲突（${tasks.size}）") },
        text = {
            if (tasks.isEmpty()) {
                Text("没有待处理冲突。", color = Muted)
            } else {
                Column(
                    modifier = Modifier.fillMaxWidth().heightIn(max = 420.dp).verticalScroll(rememberScrollState()),
                    verticalArrangement = Arrangement.spacedBy(10.dp),
                ) {
                    tasks.forEach { task ->
                        val isHttpConflict = task.hasHttpSyncConflict
                        val remoteDeleted = if (isHttpConflict) task.httpConflictRemoteDeleted else task.conflictRemoteDeleted
                        val remoteJson = if (isHttpConflict) task.httpConflictRemoteJson else task.conflictRemoteJson
                        val remoteLabel = if (isHttpConflict) "服务器" else "思源"
                        val remoteTitle = if (remoteDeleted) {
                            "$remoteLabel 已删除这项任务"
                        } else {
                            runCatching { JSONObject(remoteJson).optString("title", "$remoteLabel 版本") }
                                .getOrDefault("$remoteLabel 版本")
                        }
                        Column(
                            modifier = Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp)).background(Canvas).padding(12.dp),
                            verticalArrangement = Arrangement.spacedBy(6.dp),
                        ) {
                            Text(task.title, color = Ink, fontWeight = FontWeight.SemiBold)
                            Text(if (task.deleted) "手机：准备删除" else "手机：${task.title}", color = Muted, fontSize = 12.sp)
                            Text("$remoteLabel：$remoteTitle", color = Muted, fontSize = 12.sp)
                            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.End) {
                                TextButton(onClick = { onResolve(task, false) }) {
                                    Text(if (task.deleted) "保留手机删除" else "保留手机版")
                                }
                                TextButton(onClick = { onResolve(task, true) }) {
                                    Text(if (remoteDeleted) "采用远端删除" else "采用远端版")
                                }
                            }
                        }
                    }
                }
            }
        },
        confirmButton = { TextButton(onClick = onDismiss) { Text("完成") } },
    )
}

@Composable
internal fun HttpSettingsDialog(
    initialUrl: String,
    accountEmail: String,
    accountDisplayName: String,
    workspaceName: String,
    loggedIn: Boolean,
    initialAutoSync: Boolean,
    syncStatus: String,
    syncing: Boolean,
    syncingMessage: String,
    onDismiss: () -> Unit,
    onAuthenticate: (String, Boolean, String, String, String, Boolean) -> Unit,
    onLogout: () -> Unit,
) {
    var url by rememberSaveable { mutableStateOf(initialUrl) }
    var email by rememberSaveable { mutableStateOf(accountEmail) }
    var displayName by rememberSaveable { mutableStateOf(accountDisplayName) }
    var password by remember { mutableStateOf("") }
    var register by rememberSaveable { mutableStateOf(false) }
    var showForm by rememberSaveable { mutableStateOf(!loggedIn) }
    var autoSync by rememberSaveable { mutableStateOf(initialAutoSync) }
    val validForm = url.trim().let { it.startsWith("https://") || it.startsWith("http://") } &&
        email.contains("@") && password.length >= 8 &&
        (!register || displayName.isNotBlank())
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text("清辉服务器", fontWeight = FontWeight.Bold) },
        text = {
            Column(
                modifier = Modifier.fillMaxWidth().heightIn(max = 500.dp).verticalScroll(rememberScrollState()),
                verticalArrangement = Arrangement.spacedBy(10.dp),
            ) {
                Text(
                    "Android、CLI、微信/Harmony Agent 通过同一个 API 写入任务。服务器是主同步链路，S3 仅保留为可选举措。",
                    color = Muted,
                    fontSize = 12.sp,
                )
                if (loggedIn && !showForm) {
                    Surface(color = BlueSoft, shape = RoundedCornerShape(14.dp)) {
                        Column(Modifier.fillMaxWidth().padding(14.dp)) {
                            Text(
                                accountDisplayName.ifBlank { accountEmail },
                                color = Ink,
                                fontWeight = FontWeight.SemiBold,
                            )
                            Text(accountEmail, color = Muted, fontSize = 12.sp)
                            if (workspaceName.isNotBlank()) {
                                Text("工作区：$workspaceName", color = Muted, fontSize = 12.sp)
                            }
                        }
                    }
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.End,
                    ) {
                        TextButton(
                            enabled = !syncing,
                            onClick = { showForm = true },
                        ) { Text("切换账号") }
                        TextButton(
                            enabled = !syncing,
                            onClick = onLogout,
                        ) { Text("退出登录", color = HighRed) }
                    }
                } else {
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        FilterChip(
                            selected = !register,
                            onClick = { register = false },
                            label = { Text("登录") },
                        )
                        FilterChip(
                            selected = register,
                            onClick = { register = true },
                            label = { Text("注册") },
                        )
                    }
                    OutlinedTextField(
                        value = url,
                        onValueChange = { url = it },
                        label = { Text("服务器地址") },
                        placeholder = { Text("https://tasks.example.com") },
                        singleLine = true,
                        modifier = Modifier.fillMaxWidth(),
                    )
                    if (register) {
                        OutlinedTextField(
                            value = displayName,
                            onValueChange = { displayName = it.take(120) },
                            label = { Text("显示名称") },
                            singleLine = true,
                            modifier = Modifier.fillMaxWidth(),
                        )
                    }
                    OutlinedTextField(
                        value = email,
                        onValueChange = { email = it.trim() },
                        label = { Text("邮箱") },
                        singleLine = true,
                        modifier = Modifier.fillMaxWidth(),
                    )
                    OutlinedTextField(
                        value = password,
                        onValueChange = { password = it },
                        label = { Text("密码") },
                        supportingText = { Text("至少 8 个字符") },
                        singleLine = true,
                        modifier = Modifier.fillMaxWidth(),
                        visualTransformation = PasswordVisualTransformation(),
                    )
                    Text(
                        "密码只用于向你的清辉服务器登录；登录令牌使用 Android Keystore 加密保存。",
                        color = Muted,
                        fontSize = 11.sp,
                    )
                    if (loggedIn) {
                        TextButton(
                            enabled = !syncing,
                            onClick = { showForm = false },
                        ) { Text("取消切换") }
                    }
                }
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Column(Modifier.weight(1f)) {
                        Text("自动同步", color = Ink, fontSize = 13.sp, fontWeight = FontWeight.Medium)
                        Text("启动、任务变更和后台联网时同步", color = Muted, fontSize = 11.sp)
                    }
                    Switch(checked = autoSync, onCheckedChange = { autoSync = it })
                }
                if (syncing) {
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        CircularProgressIndicator(modifier = Modifier.size(16.dp), strokeWidth = 2.dp)
                        Text(syncingMessage, color = Blue, fontSize = 12.sp)
                    }
                } else if (syncStatus.isNotBlank()) {
                    Text(
                        syncStatus,
                        color = if (
                            syncStatus.startsWith("服务器连接失败") ||
                            syncStatus.startsWith("同步失败") ||
                            syncStatus.startsWith("登录失败") ||
                            syncStatus.startsWith("注册失败")
                        ) HighRed else Muted,
                        fontSize = 11.sp,
                    )
                }
            }
        },
        confirmButton = {
            if (!loggedIn || showForm) {
                Button(
                    enabled = validForm && !syncing,
                    onClick = {
                        onAuthenticate(url, register, displayName, email, password, autoSync)
                    },
                ) {
                    Text(
                        when {
                            syncing -> if (register) "注册中…" else "登录中…"
                            register -> "注册并同步"
                            else -> "登录并同步"
                        },
                    )
                }
            } else {
                Button(
                    enabled = !syncing,
                    onClick = onDismiss,
                ) { Text("完成") }
            }
        },
        dismissButton = { TextButton(onClick = onDismiss) { Text("取消") } },
    )
}

@Composable
private fun SiyuanSettingsDialog(
    initialUrl: String,
    tokenAlreadySaved: Boolean,
    initialAutoSync: Boolean,
    httpConfigured: Boolean,
    httpAutoSync: Boolean,
    lastSyncAt: Long,
    syncStatus: String,
    syncing: Boolean,
    syncingMessage: String,
    conflictCount: Int,
    onDismiss: () -> Unit,
    onOpenHttp: () -> Unit,
    onOpenS3: () -> Unit,
    onOpenConflicts: () -> Unit,
    onSave: (String, String) -> Unit,
    onAutoSyncChanged: (Boolean) -> Unit,
    onHttpAutoSyncChanged: (Boolean) -> Unit,
    onTestConnection: (String, String) -> Unit,
    onSync: () -> Unit,
    onExportBackup: () -> Unit,
    onImportBackup: () -> Unit,
) {
    var url by rememberSaveable { mutableStateOf(initialUrl) }
    var token by rememberSaveable { mutableStateOf("") }
    var autoSync by rememberSaveable { mutableStateOf(initialAutoSync) }
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text("同步与备份", fontWeight = FontWeight.Bold) },
        text = {
            Column(
                modifier = Modifier.fillMaxWidth().heightIn(max = 520.dp).verticalScroll(rememberScrollState()),
                verticalArrangement = Arrangement.spacedBy(10.dp),
            ) {
                Text("清辉服务器", color = Ink, fontSize = 14.sp, fontWeight = FontWeight.SemiBold)
                Text(
                    if (httpConfigured) "已作为主同步链路；Android、CLI 和 Agent 共用任务数据。" else "推荐配置自己的服务器，供 Android、CLI 和微信/Harmony Agent 共用。",
                    color = Muted,
                    fontSize = 12.sp,
                )
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Column(Modifier.weight(1f)) {
                        Text(if (httpConfigured) "服务器已配置" else "尚未配置服务器", color = if (httpConfigured) Green else HighRed, fontSize = 13.sp)
                        Text("服务器模式会替代思源/S3 作为主同步。", color = Muted, fontSize = 11.sp)
                    }
                    TextButton(onClick = onOpenHttp) { Text(if (httpConfigured) "管理" else "配置") }
                }
                if (httpConfigured) {
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        Text("启动与任务变更时自动同步", modifier = Modifier.weight(1f), color = Ink, fontSize = 12.sp)
                        Switch(checked = httpAutoSync, onCheckedChange = onHttpAutoSyncChanged)
                    }
                }
                HorizontalDivider()
                Text("思源兼容同步（可选）", color = Ink, fontSize = 14.sp, fontWeight = FontWeight.SemiBold)
                Text("连接思源服务器，同步 reminder.json、清单和分类。配置清辉服务器后，该链路不会自动覆盖主数据。", color = Muted, fontSize = 12.sp)
                OutlinedTextField(url, { url = it }, label = { Text("思源服务器地址") }, placeholder = { Text("https://notes.example.com") }, singleLine = true, modifier = Modifier.fillMaxWidth())
                OutlinedTextField(
                    token,
                    { token = it },
                    label = { Text("API Token${if (tokenAlreadySaved) "（留空保留已保存值）" else ""}") },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth(),
                    visualTransformation = PasswordVisualTransformation(),
                )
                Text("建议使用 HTTPS；Token 使用 Android Keystore 加密保存。", color = Muted, fontSize = 11.sp)
                TextButton(onClick = onOpenS3, modifier = Modifier.align(Alignment.Start)) { Text("配置 S3 兼容存储同步") }
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Column(Modifier.weight(1f)) {
                        Text("自动同步", color = Ink, fontSize = 13.sp, fontWeight = FontWeight.Medium)
                        Text("应用启动和本机任务变更时同步", color = Muted, fontSize = 11.sp)
                    }
                    Switch(
                        checked = autoSync,
                        onCheckedChange = {
                            autoSync = it
                            onAutoSyncChanged(it)
                        },
                    )
                }
                if (syncing) {
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        CircularProgressIndicator(modifier = Modifier.size(16.dp), strokeWidth = 2.dp)
                        Text(syncingMessage, color = Blue, fontSize = 12.sp)
                    }
                } else if (syncStatus.isNotBlank()) {
                    Text(syncStatus, color = if (syncStatus.startsWith("同步失败")) HighRed else Muted, fontSize = 11.sp)
                } else if (lastSyncAt > 0L) {
                    Text("上次同步：${DateTimeFormatter.ofPattern("M月d日 HH:mm", Locale.CHINA).format(java.time.Instant.ofEpochMilli(lastSyncAt).atZone(java.time.ZoneId.systemDefault()))}", color = Muted, fontSize = 11.sp)
                } else {
                    Text("尚未同步", color = Muted, fontSize = 11.sp)
                }
                TextButton(
                    enabled = !syncing,
                    onClick = { onTestConnection(url, token) },
                    modifier = Modifier.align(Alignment.Start),
                ) { Text("测试连接") }
                HorizontalDivider()
                Text("本地 JSON 备份", color = Ink, fontSize = 13.sp, fontWeight = FontWeight.SemiBold)
                Text("备份任务、分类、项目及思源同步状态，不包含服务器地址和 Token。恢复时只添加本机没有的数据。", color = Muted, fontSize = 11.sp)
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    TextButton(onClick = onExportBackup) { Text("导出备份") }
                    TextButton(onClick = onImportBackup) { Text("导入备份") }
                }
                if (conflictCount > 0) {
                    TextButton(onClick = onOpenConflicts) { Text("处理同步冲突（$conflictCount）") }
                }
            }
        },
        confirmButton = {
            Button(
                enabled = !syncing,
                onClick = {
                    onSave(url, token)
                    onSync()
                },
            ) {
                Text(if (syncing) "同步中…" else "保存并同步")
            }
        },
        dismissButton = { TextButton(onClick = onDismiss) { Text("关闭") } },
    )
}

@Composable
private fun S3SettingsDialog(
    initialEndpoint: String,
    initialBucket: String,
    initialObjectKey: String,
    initialRegion: String,
    initialAccessKeyId: String,
    secretAlreadySaved: Boolean,
    syncing: Boolean,
    syncingMessage: String,
    syncStatus: String,
    onDismiss: () -> Unit,
    onSave: (String, String, String, String, String, String) -> Boolean,
    onTestConnection: () -> Unit,
    onSync: () -> Unit,
    onClear: () -> Unit,
) {
    var endpoint by rememberSaveable { mutableStateOf(initialEndpoint) }
    var bucket by rememberSaveable { mutableStateOf(initialBucket) }
    var objectKey by rememberSaveable { mutableStateOf(initialObjectKey) }
    var region by rememberSaveable { mutableStateOf(initialRegion) }
    var accessKeyId by rememberSaveable { mutableStateOf(initialAccessKeyId) }
    var secret by rememberSaveable { mutableStateOf("") }
    var savedSecretAvailable by rememberSaveable { mutableStateOf(secretAlreadySaved) }
    var confirmClear by remember { mutableStateOf(false) }
    fun save(): Boolean {
        val saved = onSave(endpoint, bucket, objectKey, region, accessKeyId, secret)
        if (saved && secret.isNotBlank()) savedSecretAvailable = true
        return saved
    }
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text("S3 兼容存储", fontWeight = FontWeight.Bold) },
        text = {
            Column(
                modifier = Modifier.fillMaxWidth().heightIn(max = 570.dp).verticalScroll(rememberScrollState()),
                verticalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                Text("将任务、分类、清单和看板状态保存为一个 JSON 对象。兼容 AWS S3、MinIO 等支持 SigV4 条件写入的服务。", color = Muted, fontSize = 12.sp)
                OutlinedTextField(endpoint, { endpoint = it }, label = { Text("Endpoint") }, placeholder = { Text("https://s3.example.com") }, singleLine = true, modifier = Modifier.fillMaxWidth())
                OutlinedTextField(bucket, { bucket = it }, label = { Text("Bucket") }, singleLine = true, modifier = Modifier.fillMaxWidth())
                OutlinedTextField(objectKey, { objectKey = it }, label = { Text("对象路径") }, placeholder = { Text("qinghui/tasks.json") }, singleLine = true, modifier = Modifier.fillMaxWidth())
                OutlinedTextField(region, { region = it }, label = { Text("Region") }, singleLine = true, modifier = Modifier.fillMaxWidth())
                OutlinedTextField(accessKeyId, { accessKeyId = it }, label = { Text("Access Key ID") }, singleLine = true, modifier = Modifier.fillMaxWidth())
                OutlinedTextField(
                    secret,
                    { secret = it },
                    label = { Text(if (savedSecretAvailable) "Secret Access Key（留空保留已保存值）" else "Secret Access Key") },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth(),
                    visualTransformation = PasswordVisualTransformation(),
                )
                Text("密钥使用 Android Keystore 加密保存。自动同步开关在思源同步设置中；HTTP 仅建议用于本地 MinIO。", color = Muted, fontSize = 11.sp)
                if (syncing) {
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        CircularProgressIndicator(modifier = Modifier.size(16.dp), strokeWidth = 2.dp)
                        Text(syncingMessage, color = Blue, fontSize = 12.sp)
                    }
                } else if (syncStatus.isNotBlank()) {
                    Text(syncStatus, color = if (syncStatus.startsWith("同步失败") || syncStatus.startsWith("S3 连接失败")) HighRed else Muted, fontSize = 11.sp)
                }
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    TextButton(
                        onClick = { confirmClear = true },
                    ) { Text("清除配置", color = HighRed) }
                    TextButton(
                        enabled = !syncing,
                        onClick = { if (save()) onTestConnection() },
                    ) { Text("测试连接") }
                }
            }
        },
        confirmButton = {
            Button(
                enabled = !syncing,
                onClick = { if (save()) onSync() },
            ) {
                Text(if (syncing) "同步中…" else "保存并同步")
            }
        },
        dismissButton = { TextButton(onClick = onDismiss) { Text("关闭") } },
    )
    if (confirmClear) {
        AlertDialog(
            onDismissRequest = { confirmClear = false },
            title = { Text("清除 S3 配置？") },
            text = { Text("将删除本机保存的 Endpoint、Bucket、Access Key 和加密密钥。已上传的云端对象不会被删除。") },
            confirmButton = {
                TextButton(onClick = {
                    onClear()
                    endpoint = ""
                    bucket = ""
                    objectKey = "qinghui/tasks.json"
                    region = "us-east-1"
                    accessKeyId = ""
                    secret = ""
                    savedSecretAvailable = false
                    confirmClear = false
                }) { Text("清除", color = HighRed) }
            },
            dismissButton = { TextButton(onClick = { confirmClear = false }) { Text("取消") } },
        )
    }
}

internal fun todayDisplay(date: String): String = runCatching {
    LocalDate.parse(date).format(DateTimeFormatter.ofPattern("M月d日 EEEE", Locale.CHINA))
}.getOrDefault("")

private fun dueText(task: Task, referenceDate: String): String {
    val date = runCatching { LocalDate.parse(task.dueDate) }.getOrNull() ?: return task.dueDate
    val reference = runCatching { LocalDate.parse(referenceDate) }.getOrElse { LocalDate.now() }
    val label = when (date) {
        reference -> "今天"
        reference.plusDays(1) -> "明天"
        else -> date.format(DateTimeFormatter.ofPattern("M月d日"))
    }
    return if (task.dueTime.isBlank()) label else "$label ${task.dueTime}"
}

internal fun taskScheduleLabel(task: Task, referenceDate: String): String {
    if (task.dueDate.isBlank()) {
        return if (task.endDate.isBlank()) "" else dueText(task.copy(dueDate = task.endDate, dueTime = task.endTime), referenceDate)
    }
    val start = dueText(task, referenceDate)
    if (task.endDate.isBlank() || task.endDate == task.dueDate) {
        return if (task.endTime.isBlank() || task.endTime == task.dueTime) start else "$start–${task.endTime}"
    }
    val end = dueText(task.copy(dueDate = task.endDate, dueTime = task.endTime), referenceDate)
    return "$start – $end"
}

private fun statusesForProject(statuses: List<TaskKanbanStatus>, projectId: String): List<TaskKanbanStatus> {
    val applicable = statuses.filter { it.projectId.isBlank() || it.projectId == projectId }
    if (applicable.isEmpty()) return TaskKanbanStatus.defaultStatuses
    val byId = linkedMapOf<String, TaskKanbanStatus>()
    applicable.filter { it.projectId.isBlank() }.forEach { byId[it.id] = it }
    applicable.filter { it.projectId == projectId && it.projectId.isNotBlank() }.forEach { byId[it.id] = it }
    return byId.values.sortedWith(compareBy<TaskKanbanStatus> { it.sort }.thenBy { it.id })
}

internal fun kanbanStatusLabel(status: String, statuses: List<TaskKanbanStatus>, projectId: String): String {
    val applicable = statusesForProject(statuses, projectId)
    if (status.isBlank()) return "默认（${applicable.firstOrNull { it.id == "doing" }?.name ?: "进行中"}）"
    return applicable.firstOrNull { it.id == status }?.name ?: when (status) {
        "doing" -> "进行中"
        "short_term" -> "短期"
        "long_term" -> "长期"
        "completed" -> "看板已完成"
        "abandoned" -> "放弃"
        else -> status
    }
}

@Composable
internal fun kanbanStatusColor(status: String, statuses: List<TaskKanbanStatus>, projectId: String): Color {
    val id = status.ifBlank { "doing" }
    val raw = statusesForProject(statuses, projectId).firstOrNull { it.id == id }?.color ?: if (id == "abandoned") "#7F8C8D" else "#5479D4"
    return runCatching { Color(android.graphics.Color.parseColor(raw)) }.getOrDefault(Blue)
}

internal fun kanbanStatusChoices(current: String, statuses: List<TaskKanbanStatus>, projectId: String): List<Pair<String, String>> {
    val applicable = statusesForProject(statuses, projectId)
    val defaultLabel = "默认（${applicable.firstOrNull { it.id == "doing" }?.name ?: "进行中"}）"
    val choices = listOf("" to defaultLabel) + applicable
        .filter { it.id != "completed" }
        .sortedWith(compareBy<TaskKanbanStatus> { it.sort }.thenBy { it.id })
        .map { it.id to it.name }
    return if (current.isBlank() || choices.any { it.first == current }) choices else choices + (current to kanbanStatusLabel(current, statuses, projectId))
}

private fun openTaskUrl(context: android.content.Context, rawUrl: String) {
    val value = rawUrl.trim()
    if (value.isBlank()) return
    val normalized = if (Regex("^https?://", RegexOption.IGNORE_CASE).containsMatchIn(value)) value else "https://$value"
    val uri = runCatching { Uri.parse(normalized) }.getOrNull()
    if (uri == null || uri.scheme !in setOf("http", "https") || uri.host.isNullOrBlank()) {
        Toast.makeText(context, "请输入有效的网页链接", Toast.LENGTH_SHORT).show()
        return
    }
    runCatching { context.startActivity(Intent(Intent.ACTION_VIEW, uri)) }
        .onFailure { Toast.makeText(context, "没有可打开此链接的应用", Toast.LENGTH_SHORT).show() }
}

internal fun reminderTimeLabels(raw: String): List<String> = runCatching {
    val array = JSONArray(raw)
    buildList {
        for (index in 0 until array.length()) {
            when (val item = array.opt(index)) {
                is String -> if (item.isNotBlank()) add(item)
                is JSONObject -> item.optString("time", "").takeIf { it.isNotBlank() }?.let(::add)
            }
        }
    }
}.getOrDefault(emptyList())

internal fun repeatRuleLabel(raw: String): String {
    if (raw.isBlank()) return "不重复"
    val config = runCatching { JSONObject(raw) }.getOrNull() ?: return "自定义规则"
    if (!config.optBoolean("enabled", false)) return "不重复"
    val interval = config.optInt("interval", 1).coerceAtLeast(1)
    val rule = when (config.optString("type")) {
        "daily" -> if (interval == 1) "每天" else "每 $interval 天"
        "weekly" -> {
            val days = config.optJSONArray("weekDays")?.let { array ->
                (0 until array.length()).map { array.optInt(it) }.filter { it in 0..6 }.distinct().sorted()
            }.orEmpty()
            val daysText = days.joinToString("、") { listOf("周日", "周一", "周二", "周三", "周四", "周五", "周六")[it] }
            (if (interval == 1) "每周" else "每 $interval 周") + if (daysText.isBlank()) "" else " $daysText"
        }
        "monthly" -> {
            val days = config.optJSONArray("monthDays")?.let { array ->
                (0 until array.length()).map { array.optInt(it) }.filter { it in 1..31 }.distinct().sorted()
            }.orEmpty()
            (if (interval == 1) "每月" else "每 $interval 月") + if (days.isEmpty()) "" else " ${days.joinToString("、")}日"
        }
        "yearly" -> {
            val months = config.optJSONArray("months")
            val days = config.optJSONArray("monthDays")
            if (months != null && months.length() == 1 && days != null && days.length() == 1) {
                "每年 ${months.optInt(0)}月${days.optInt(0)}日"
            } else if (interval == 1) "每年" else "每 $interval 年"
        }
        else -> "其他重复规则"
    }
    val ending = when (config.optString("endType", "never")) {
        "date" -> config.optString("endDate").takeIf { it.isNotBlank() }?.let { "，至 $it" }.orEmpty()
        "count" -> config.optInt("endCount").takeIf { it > 0 }?.let { "，共 $it 次" }.orEmpty()
        else -> ""
    }
    return rule + ending
}

internal fun simpleRepeatConfig(type: String, date: String, previousJson: String): String {
    if (type.isBlank()) return ""
    val baseDate = runCatching { LocalDate.parse(date) }.getOrElse { LocalDate.now() }
    val config = runCatching { JSONObject(previousJson) }.getOrElse { JSONObject() }
        .put("enabled", true)
        .put("type", type)
        .put("interval", 1)
        .put("endType", "never")
    listOf(
        "weekDays", "monthDays", "months", "monthlyRepeatMode", "monthlyWeekRules",
        "monthlyWeekOrder", "monthlyWeekday", "endDate", "endCount", "ebbinghausPattern", "lunarDay", "lunarMonth",
    ).forEach { key -> config.remove(key) }
    when (type) {
        "weekly" -> config.put("weekDays", JSONArray().put(baseDate.dayOfWeek.value % 7))
        "monthly" -> config.put("monthDays", JSONArray().put(baseDate.dayOfMonth))
        "yearly" -> {
            config.put("months", JSONArray().put(baseDate.monthValue))
            config.put("monthDays", JSONArray().put(baseDate.dayOfMonth))
        }
    }
    return config.toString()
}

internal fun appendReminderTime(raw: String, time: String): String {
    val array = runCatching { JSONArray(raw) }.getOrElse { JSONArray() }
    if (reminderTimeLabels(raw).contains(time)) return raw
    array.put(time)
    return array.toString()
}

internal fun removeReminderTimeAt(raw: String, removeIndex: Int): String {
    val source = runCatching { JSONArray(raw) }.getOrElse { return "" }
    if (removeIndex !in 0 until source.length()) return raw
    val remaining = JSONArray()
    for (index in 0 until source.length()) {
        if (index != removeIndex) remaining.put(source.opt(index))
    }
    return if (remaining.length() == 0) "" else remaining.toString()
}

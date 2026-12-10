package com.qinghui.tasks.design

import androidx.activity.compose.BackHandler
import androidx.compose.animation.core.tween
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.PagerDefaults
import androidx.compose.foundation.pager.PagerSnapDistance
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.unit.dp
import com.qinghui.tasks.CalendarDisplaySettings
import com.qinghui.tasks.CalendarMonthStyle
import com.qinghui.tasks.CompletedTasksMode
import com.qinghui.tasks.LocalMainPageActive
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskCategory
import com.qinghui.tasks.data.TaskKanbanStatus
import com.qinghui.tasks.data.TaskProject
import com.qinghui.tasks.interaction.QhInteractionRules
import com.qinghui.tasks.dateForCalendarMonthPage
import com.qinghui.tasks.projectMonthTasks
import com.qinghui.tasks.interaction.QhControlPolicy
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.withContext
import java.time.LocalDate
import java.time.YearMonth
import java.time.temporal.ChronoUnit
import kotlin.math.abs

@Composable
internal fun QhCalendarMonthPager(
    selectedDate: String,
    tasks: List<Task>,
    categories: List<TaskCategory>,
    projects: List<TaskProject>,
    kanbanStatuses: List<TaskKanbanStatus>,
    monthStyle: CalendarMonthStyle,
    calendarDisplay: CalendarDisplaySettings = CalendarDisplaySettings(),
    completedMode: CompletedTasksMode,
    modifier: Modifier = Modifier,
    onAddTask: (String, String) -> Unit,
    onExpansionChanged: (Boolean) -> Unit,
    onSelect: (String) -> Unit,
    onTaskToggle: (Task) -> Unit,
    onTaskEdit: (Task) -> Unit,
    onTaskQuickActions: (Task) -> Unit,
    onSkipOccurrence: (Task) -> Unit,
) {
    val selected = remember(selectedDate) {
        runCatching { LocalDate.parse(selectedDate) }.getOrElse { LocalDate.now() }
    }
    val baseMonthText by rememberSaveable { mutableStateOf(YearMonth.from(selected).toString()) }
    val baseMonth = remember(baseMonthText) { YearMonth.parse(baseMonthText) }
    val center = 2400
    val pageCount = 4801
    val targetPage = (
        center + ChronoUnit.MONTHS.between(baseMonth, YearMonth.from(selected)).toInt()
        ).coerceIn(0, pageCount - 1)
    val pager = rememberPagerState(initialPage = targetPage, pageCount = { pageCount })
    val active = LocalMainPageActive.current
    val currentActive by rememberUpdatedState(active)
    val currentSelected by rememberUpdatedState(selectedDate)
    val currentSelect by rememberUpdatedState(onSelect)
    var expandedDate by rememberSaveable { mutableStateOf<String?>(null) }
    var anchorDate by rememberSaveable { mutableStateOf<String?>(null) }
    val cache = remember(tasks, completedMode) {
        MonthProjectionCache(tasks, completedMode == CompletedTasksMode.Hide)
    }

    LaunchedEffect(expandedDate, active) { onExpansionChanged(active && expandedDate != null) }
    BackHandler(enabled = active && expandedDate != null) { expandedDate = null }
    LaunchedEffect(targetPage, active) {
        if (active && !pager.isScrollInProgress && pager.settledPage != targetPage) {
            expandedDate = null
            if (abs(pager.settledPage - targetPage) <= 1) {
                pager.animateScrollToPage(targetPage, animationSpec = tween(220))
            } else {
                pager.scrollToPage(targetPage)
            }
        }
    }
    LaunchedEffect(pager, baseMonth) {
        snapshotFlow { pager.settledPage }.distinctUntilChanged().collect { page ->
            if (currentActive && page != center + ChronoUnit.MONTHS.between(
                    baseMonth,
                    YearMonth.from(LocalDate.parse(currentSelected)),
                ).toInt()
            ) {
                expandedDate = null
                currentSelect(dateForCalendarMonthPage(baseMonth, page, center, currentSelected))
            }
        }
    }
    LaunchedEffect(monthStyle) {
        if (monthStyle == CalendarMonthStyle.Compact) expandedDate = null
    }
    LaunchedEffect(active) {
        if (!active) expandedDate = null
    }
    LaunchedEffect(selectedDate, active) {
        if (active && expandedDate != null && expandedDate != selectedDate) expandedDate = null
    }
    val fontScale = LocalDensity.current.fontScale
    val annotationsEnabled = calendarDisplay.showLunar || calendarDisplay.showHolidays
    Box(
        modifier = if (monthStyle == CalendarMonthStyle.Schedule) {
            modifier.fillMaxWidth()
        } else {
            modifier.fillMaxWidth().height(
                when {
                    annotationsEnabled && fontScale >= QhControlPolicy.largeFontScale -> 460.dp
                    annotationsEnabled -> 380.dp
                    fontScale >= QhControlPolicy.largeFontScale -> 400.dp
                    else -> 320.dp
                },
            )
        },
    ) {
        HorizontalPager(
            state = pager,
            modifier = Modifier.fillMaxSize().testTag("calendar-month-pager"),
            beyondViewportPageCount = 1,
            userScrollEnabled = active && expandedDate == null,
            flingBehavior = PagerDefaults.flingBehavior(
                pager,
                pagerSnapDistance = PagerSnapDistance.atMost(1),
            ),
            key = { it },
        ) { page ->
            val month = remember(baseMonth, page) { baseMonth.plusMonths((page - center).toLong()) }
            val dayTasks by produceState<Map<LocalDate, List<Task>>>(emptyMap(), cache, month) {
                value = cache.get(month)
            }
            QhCalendarMonthPage(
                month = month,
                selectedDate = selectedDate,
                tasksByDate = dayTasks,
                categories = categories,
                schedule = monthStyle == CalendarMonthStyle.Schedule,
                display = calendarDisplay,
                expandedDate = expandedDate?.takeIf {
                    YearMonth.from(LocalDate.parse(it)) == month
                },
                anchorDate = anchorDate,
                onDateSelect = { date ->
                    val current = expandedDate.orEmpty()
                    val next = QhInteractionRules.expandedMonthDate(
                        month.toString(),
                        current,
                        date,
                        monthStyle == CalendarMonthStyle.Schedule,
                    )
                    anchorDate = QhInteractionRules.monthExpansionAnchor(anchorDate.orEmpty(), current, next)
                        .ifEmpty { null }
                    expandedDate = next.ifEmpty { null }
                    onSelect(date)
                },
                dayPanel = { date ->
                    QhCalendarSelectedDayTasks(
                        date = date,
                        tasks = dayTasks[date].orEmpty(),
                        categories = categories,
                        projects = projects,
                        kanbanStatuses = kanbanStatuses,
                        completedMode = completedMode,
                        onAdd = { onAddTask(date.toString(), "") },
                        onClose = { expandedDate = null },
                        onTaskToggle = onTaskToggle,
                        onTaskEdit = onTaskEdit,
                        onTaskQuickActions = onTaskQuickActions,
                        onSkipOccurrence = onSkipOccurrence,
                    )
                },
            )
        }
    }
}

private class MonthProjectionCache(
    private val tasks: List<Task>,
    private val hideCompleted: Boolean,
) {
    private val entries = LinkedHashMap<YearMonth, Map<LocalDate, List<Task>>>(8, 0.75f, true)

    suspend fun get(month: YearMonth): Map<LocalDate, List<Task>> = withContext(Dispatchers.Default) {
        synchronized(entries) { entries[month] } ?: projectMonthTasks(
            month,
            tasks,
            hideCompleted,
        ).also { result ->
            synchronized(entries) {
                entries[month] = result
                while (entries.size > 7) entries.remove(entries.keys.first())
            }
        }
    }
}

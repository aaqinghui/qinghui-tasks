package com.qinghui.tasks

import com.qinghui.tasks.appearance.QhRole
import com.qinghui.tasks.appearance.qhOrder
import com.qinghui.tasks.appearance.qhStyle
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInHorizontally
import androidx.compose.animation.slideOutHorizontally
import androidx.compose.animation.togetherWith
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.itemsIndexed
import com.qinghui.tasks.design.QhIcons as Icons
import com.qinghui.tasks.design.QhCalendarAgenda
import com.qinghui.tasks.design.QhCalendarDateStrip
import com.qinghui.tasks.design.QhCalendarListView
import com.qinghui.tasks.design.QhCalendarMonthPager
import com.qinghui.tasks.design.QhCalendarYearView
import com.qinghui.tasks.design.QhTaskRow
import com.qinghui.tasks.design.QhHorizontalDivider as HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.unit.dp
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskCategory
import com.qinghui.tasks.data.TaskKanbanStatus
import com.qinghui.tasks.data.TaskProject
import com.qinghui.tasks.data.isExternalCalendarTask
import com.qinghui.tasks.data.supportsRepeatExpansion
import java.time.LocalDate

@Composable
internal fun CalendarPageContent(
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
    onTaskToggle: (Task) -> Unit,
    onTaskEdit: (Task) -> Unit,
    onTaskQuickActions: (Task) -> Unit,
    onSkipOccurrence: (Task) -> Unit,
    onAddSlot: (String, String) -> Unit,
    onMonthDayExpansionChanged: (Boolean) -> Unit,
    modifier: Modifier = Modifier,
    scheduling: CalendarSchedulingState? = null,
    searchActive: Boolean = false,
    searchLoading: Boolean = false,
) {
    if (searchActive && query.isBlank()) {
        Text("输入任务名称", color = MutedStrong, modifier = modifier.padding(16.dp))
        return
    }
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
    val monthOrder = qhOrder("calendar", listOf("summary", "grid"))
    val agendaOrder = qhOrder("agenda", listOf("thursday", "friday"))
    Column(modifier.fillMaxSize()) {
        if (query.isBlank()) {
            when (calendarViewMode) {
                CalendarViewMode.Month -> for (slot in monthOrder) {
                    androidx.compose.runtime.key(slot) {
                        if (slot == "summary" && monthOrder.first() != "summary") {
                            val pending = remember(currentTasks) { currentTasks.count { !it.completed } }
                            val style = qhStyle(QhRole.Heading)
                            Text(
                                (if (scheduleMonthMode) "日程月历" else "简约月历") + " · $pending 项待完成",
                                modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = style.space(6.dp)),
                                color = style.accent?.emphasis ?: MutedStrong,
                                style = MaterialTheme.typography.labelMedium,
                            )
                        } else if (slot == "grid") {
                            QhCalendarMonthPager(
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
                        }
                    }
                }
                CalendarViewMode.Year -> AnimatedContent(
                    targetState = selectedDate.take(4),
                    modifier = Modifier.weight(1f),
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
                    QhCalendarYearView(
                        selectedDate = selectedDate,
                        displayedYear = yearKey,
                        tasks = calendarScopedTasks,
                        onSelectMonth = onYearMonthSelect,
                        modifier = Modifier.fillMaxSize(),
                    )
                }
                CalendarViewMode.Day -> Unit
                else -> if (!timelineMode) {
                    QhCalendarDateStrip(
                        selectedDate = selectedDate,
                        mode = calendarViewMode,
                        tasks = calendarScopedTasks,
                        onSwipeRange = { direction ->
                            onDateSelect(calendarStep(selectedDate, calendarViewMode, direction.toLong()))
                        },
                        onSelect = onDateSelect,
                    )
                }
            }
            HorizontalDivider(color = Line.copy(alpha = 0.7f))
        }

        if (!scheduleMonthMode && (calendarViewMode != CalendarViewMode.Year || query.isNotBlank())) {
            Box(Modifier.weight(1f).fillMaxWidth()) {
            if (timelineMode) {
                val scheduleEnabled = scheduling.takeIf { calendarViewMode != CalendarViewMode.ThreeDay }
                val waiting = remember(scheduleEnabled, calendarScopedTasks, currentTasks, projects) {
                    if (scheduleEnabled == null) emptyList() else {
                        val activeProjects = projects.filterNot { it.archived }.mapTo(hashSetOf()) { it.id }
                        (calendarScopedTasks.filterNot { it.supportsRepeatExpansion() } + currentTasks)
                            .filter { !it.completed && !it.isAbandoned && !isExternalCalendarTask(it) &&
                                it.scheduleTime.isBlank() && it.projectId in activeProjects }
                            .distinctBy { it.id }
                    }
                }
                QhCalendarAgenda(
                    selectedDate = selectedDate,
                    mode = calendarViewMode,
                    tasks = currentTasks,
                    onSelectDate = onDateSelect,
                    onSwipeRange = { direction ->
                        onDateSelect(calendarStep(selectedDate, calendarViewMode, direction.toLong()))
                    },
                    onTaskClick = onTaskEdit,
                    onAddSlot = onAddSlot,
                    modifier = Modifier.fillMaxSize(),
                    scheduling = scheduleEnabled,
                    unscheduled = waiting,
                )
            } else if (searchLoading) {
                Text("正在查找…", color = MutedStrong, modifier = Modifier.padding(16.dp))
            } else if (currentTasks.isEmpty()) {
                EmptyState(
                    title = if (query.isNotBlank()) "没有找到匹配任务" else when (calendarViewMode) {
                        CalendarViewMode.Month, CalendarViewMode.Day -> "这一天没有安排"
                        else -> "这段时间没有安排"
                    },
                    subtitle = if (query.isNotBlank()) "换个关键词再试试" else "",
                    icon = Icons.Filled.CalendarMonth,
                    modifier = Modifier.fillMaxSize(),
                )
            } else {
                val agendaMode = calendarViewMode == CalendarViewMode.List ||
                    (calendarViewMode == CalendarViewMode.Week && !calendarWeekGrid) ||
                    query.isNotBlank()
                if (agendaMode) {
                    QhCalendarListView(
                        tasks = currentTasks,
                        rangeStart = calendarRange.first,
                        selectedDate = selectedDate,
                        categories = categories,
                        projects = projects,
                        kanbanStatuses = kanbanStatuses,
                        completedMode = completedMode,
                        onTaskToggle = onTaskToggle,
                        onTaskEdit = onTaskEdit,
                        onTaskQuickActions = onTaskQuickActions,
                        onSkipOccurrence = onSkipOccurrence,
                    )
                } else {
                val (active, completed, counts) = remember(currentTasks, calendarRange.first) {
                    val activeTasks = currentTasks.filterNot { it.completed }.sortedWith(
                        compareByDescending<Task> { it.pinned }
                            .thenBy { calendarAgendaDate(it, calendarRange.first) ?: LocalDate.MAX }
                            .thenBy { it.scheduleTime }
                            .thenBy { if (it.parentId.isNullOrBlank()) 0 else 1 },
                    )
                    Triple(
                        activeTasks,
                        currentTasks.filter { it.completed },
                        activeTasks.groupingBy {
                            calendarAgendaDate(it, calendarRange.first)?.toString().orEmpty()
                        }.eachCount(),
                    )
                }
                val shownActive = remember(active, agendaOrder, agendaMode, selectedDate, calendarRange.first) {
                    if (!agendaMode || agendaOrder.first() == "thursday") active
                    else {
                        val (selected, other) = active.partition {
                            calendarAgendaDate(it, calendarRange.first)?.toString() == selectedDate
                        }
                        other + selected
                    }
                }
                LazyColumn(
                    state = agendaListState,
                    modifier = Modifier.fillMaxSize().background(Surface),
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
                    itemsIndexed(shownActive, key = { _, task -> task.id }) { index, task ->
                        if (agendaMode) {
                            val agendaDate = calendarAgendaDate(task, calendarRange.first)?.toString().orEmpty()
                            val previousDate = shownActive.getOrNull(index - 1)?.let {
                                calendarAgendaDate(it, calendarRange.first)?.toString().orEmpty()
                            }
                            if (agendaDate != previousDate) {
                                SectionHeading(calendarAgendaDateLabel(agendaDate), counts[agendaDate] ?: 0, Blue)
                            }
                        }
                        QhTaskRow(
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
                                QhTaskRow(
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
}

internal fun calendarAgendaDate(task: Task, rangeStart: LocalDate): LocalDate? =
    calendarTaskStart(task)?.let { if (it.isBefore(rangeStart)) rangeStart else it }

package com.qinghui.tasks

import androidx.activity.compose.BackHandler
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.PagerDefaults
import androidx.compose.foundation.pager.PagerSnapDistance
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Outline
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.drawText
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.unit.*
import com.qinghui.tasks.data.*
import com.qinghui.tasks.design.QhCalendarMonthGrid
import com.qinghui.tasks.design.QhCalendarWeekRow
import com.qinghui.tasks.design.QhCalendarWeekdayHeader
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.withContext
import java.time.LocalDate
import java.time.YearMonth
import java.time.temporal.ChronoUnit
import kotlin.math.abs
import kotlin.math.roundToInt

@Composable
internal fun CalendarMonthPager(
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
    val selected = remember(selectedDate) { runCatching { LocalDate.parse(selectedDate) }.getOrElse { LocalDate.now() } }
    val baseMonthText by rememberSaveable { mutableStateOf(YearMonth.from(selected).toString()) }
    val baseMonth = remember(baseMonthText) { YearMonth.parse(baseMonthText) }
    val center = 2400
    val pageCount = 4801
    val targetPage = (center + ChronoUnit.MONTHS.between(baseMonth, YearMonth.from(selected)).toInt())
        .coerceIn(0, pageCount - 1)
    val pager = rememberPagerState(initialPage = targetPage, pageCount = { pageCount })
    val active = LocalMainPageActive.current
    val currentActive by rememberUpdatedState(active)
    val currentSelected by rememberUpdatedState(selectedDate)
    val currentSelect by rememberUpdatedState(onSelect)
    var expandedDate by rememberSaveable { mutableStateOf<String?>(null) }
    var anchorDate by rememberSaveable { mutableStateOf<String?>(null) }
    val cache = remember(tasks, completedMode) { MonthProjectionCache(tasks, completedMode == CompletedTasksMode.Hide) }

    LaunchedEffect(expandedDate, active) { onExpansionChanged(active && expandedDate != null) }
    BackHandler(enabled = active && expandedDate != null) { expandedDate = null }
    LaunchedEffect(targetPage, active) {
        if (active && !pager.isScrollInProgress && pager.settledPage != targetPage) {
            expandedDate = null
            if (abs(pager.settledPage - targetPage) <= 1) pager.animateScrollToPage(targetPage, animationSpec = tween(220))
            else pager.scrollToPage(targetPage)
        }
    }
    LaunchedEffect(pager, baseMonth) {
        snapshotFlow { pager.settledPage }.distinctUntilChanged().collect { page ->
            if (currentActive && page != center + ChronoUnit.MONTHS.between(
                    baseMonth, YearMonth.from(LocalDate.parse(currentSelected)),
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
    Box(
        modifier = if (monthStyle == CalendarMonthStyle.Schedule) modifier.fillMaxWidth()
        else modifier.fillMaxWidth().height(if (fontScale >= 1.5f) 400.dp else 320.dp),
    ) {
        HorizontalPager(
            state = pager,
            modifier = Modifier.fillMaxSize().testTag("calendar-month-pager"),
            beyondViewportPageCount = 1,
            userScrollEnabled = active && expandedDate == null,
            flingBehavior = PagerDefaults.flingBehavior(pager, pagerSnapDistance = PagerSnapDistance.atMost(1)),
            key = { it },
        ) { page ->
            val month = remember(baseMonth, page) { baseMonth.plusMonths((page - center).toLong()) }
            val dayTasks by produceState<Map<LocalDate, List<Task>>>(emptyMap(), cache, month) {
                value = cache.get(month)
            }
            AnimatedMonthPage(
                month = month,
                selectedDate = selectedDate,
                tasksByDate = dayTasks,
                categories = categories,
                schedule = monthStyle == CalendarMonthStyle.Schedule,
                display = calendarDisplay,
                expandedDate = expandedDate?.takeIf { YearMonth.from(LocalDate.parse(it)) == month },
                anchorDate = anchorDate,
                onDateSelect = { date ->
                    val parsed = LocalDate.parse(date)
                    if (monthStyle == CalendarMonthStyle.Schedule && YearMonth.from(parsed) == month) {
                        if (expandedDate == date) expandedDate = null
                        else {
                            if (expandedDate == null) anchorDate = date
                            expandedDate = date
                        }
                    } else expandedDate = null
                    onSelect(date)
                },
                dayPanel = { date ->
                    MonthDayTaskPanel(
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

private class MonthProjectionCache(private val tasks: List<Task>, private val hideCompleted: Boolean) {
    private val entries = LinkedHashMap<YearMonth, Map<LocalDate, List<Task>>>(8, 0.75f, true)

    suspend fun get(month: YearMonth): Map<LocalDate, List<Task>> = withContext(Dispatchers.Default) {
        synchronized(entries) { entries[month] } ?: projectMonthTasks(month, tasks, hideCompleted).also { result ->
            synchronized(entries) {
                entries[month] = result
                while (entries.size > 7) entries.remove(entries.keys.first())
            }
        }
    }
}

@Composable
internal fun AnimatedMonthPage(
    month: YearMonth,
    selectedDate: String,
    tasksByDate: Map<LocalDate, List<Task>>,
    categories: List<TaskCategory>,
    schedule: Boolean,
    display: CalendarDisplaySettings = CalendarDisplaySettings(),
    expandedDate: String?,
    anchorDate: String?,
    onDateSelect: (String) -> Unit,
    dayPanel: @Composable (LocalDate) -> Unit,
) {
    val dates = remember(month) { monthGridDates(month) }
    val weeks = remember(dates) { dates.chunked(7) }
    var panelDate by remember(month) { mutableStateOf<LocalDate?>(null) }
    val date = expandedDate?.let { LocalDate.parse(it) }
    SideEffect { if (date != null) panelDate = date }
    val anchor = anchorDate?.let { runCatching { LocalDate.parse(it) }.getOrNull() }
    val anchorRow = dates.indexOf(anchor).let { if (it < 0) -1 else it / 7 }
    val progress = animateFloatAsState(if (date != null && schedule) 1f else 0f, tween(QinghuiMotion.Emphasized), label = "month-expansion")
    val density = LocalDensity.current
    val headingHeight = if (density.fontScale >= 1.5f) 44.dp else 32.dp
    Layout(
        modifier = Modifier.fillMaxSize().background(Surface).clipToBounds().testTag("month-grid"),
        content = {
            QhCalendarWeekdayHeader()
            weeks.forEach { week ->
                QhCalendarWeekRow(
                    month = month,
                    week = week,
                    selectedDate = selectedDate,
                    tasksByDate = tasksByDate,
                    categories = categories,
                    schedule = schedule,
                    display = display,
                    expansion = progress,
                    headingHeight = headingHeight,
                    onDateSelect = onDateSelect,
                    modifier = Modifier.fillMaxWidth(),
                )
            }
            Box(Modifier.fillMaxSize()) { panelDate?.let { date -> key(date) { dayPanel(date) } } }
        },
    ) { measurables, constraints ->
        val width = constraints.maxWidth
        val height = constraints.maxHeight
        val weekdaysHeight = 28.dp.roundToPx()
        val contentHeight = (height - weekdaysHeight).coerceAtLeast(0)
        val rowHeight = contentHeight / weeks.size
        val compactHeight = minOf(76.dp.roundToPx(), rowHeight)
        val retainedRows = if (anchorRow + 1 < weeks.size) 2 else 1
        val panelHeight = (contentHeight - compactHeight * retainedRows).coerceAtLeast(0)
        val weekdays = measurables[0].measure(Constraints.fixed(width, weekdaysHeight))
        // These constraints stay fixed for the entire animation, including the LazyColumn.
        val rows = weeks.indices.map { measurables[it + 1].measure(Constraints.fixed(width, rowHeight)) }
        val panel = measurables.last().measure(Constraints.fixed(width, panelHeight))
        layout(width, height) {
            val fraction = progress.value
            weekdays.placeRelative(0, 0)
            rows.forEachIndexed { index, row ->
                val retained = index == anchorRow || index == anchorRow + 1
                if (fraction < 1f || retained || anchorRow < 0) {
                    val normalY = weekdaysHeight + index * rowHeight
                    val expandedY = when {
                        index < anchorRow -> weekdaysHeight - (anchorRow - index) * rowHeight
                        index == anchorRow -> weekdaysHeight
                        index == anchorRow + 1 -> weekdaysHeight + compactHeight + panelHeight
                        else -> height + (index - anchorRow - 2) * rowHeight
                    }
                    val y = if (anchorRow < 0) normalY else mix(normalY.toFloat(), expandedY.toFloat(), fraction).roundToInt()
                    row.placeRelativeWithLayer(0, y) {
                        alpha = if (retained || anchorRow < 0) 1f else 1f - fraction
                        clip = true
                        shape = HeightClip(if (retained) mix(rowHeight.toFloat(), compactHeight.toFloat(), fraction) else rowHeight.toFloat())
                    }
                }
            }
            if (anchorRow >= 0 && fraction > 0f) {
                val normalY = weekdaysHeight + (anchorRow + 1) * rowHeight
                val finalY = weekdaysHeight + compactHeight
                panel.placeRelativeWithLayer(0, mix(normalY.toFloat(), finalY.toFloat(), fraction).roundToInt()) {
                    alpha = fraction
                    clip = true
                    shape = HeightClip(panelHeight * fraction)
                }
            }
        }
    }
}

private class HeightClip(private val height: Float) : Shape {
    override fun createOutline(size: Size, layoutDirection: LayoutDirection, density: Density): Outline =
        Outline.Rectangle(Rect(0f, 0f, size.width, height.coerceIn(0f, size.height)))
}

internal fun monthCellVisibleTaskCount(
    availableHeightPx: Float,
    barHeightPx: Float,
    gapPx: Float,
    maximum: Int,
): Int {
    if (availableHeightPx <= 0f || barHeightPx <= 0f || maximum <= 0) return 0
    val rowHeight = barHeightPx + gapPx.coerceAtLeast(0f)
    return ((availableHeightPx + gapPx.coerceAtLeast(0f)) / rowHeight)
        .toInt()
        .coerceIn(0, maximum)
}

private fun mix(start: Float, end: Float, fraction: Float): Float = start + (end - start) * fraction

@Composable
internal fun DatePickerMonthGrid(
    selectedDate: String,
    displayedMonth: String,
    tasks: List<Task>,
    onSwipeMonth: (Int) -> Unit,
    onSelect: (String) -> Unit,
) {
    val month = remember(displayedMonth) { YearMonth.parse(displayedMonth.take(7)) }
    val dates = remember(month) { monthGridDates(month) }
    val tasksByDate = remember(tasks, dates) {
        dates.associateWith { date -> tasks.filter { calendarTaskCoversDate(it, date) } }
    }
    val still = remember { mutableFloatStateOf(0f) }
    val threshold = with(LocalDensity.current) { 52.dp.toPx() }
    val currentSwipe by rememberUpdatedState(onSwipeMonth)
    Column(
        Modifier.fillMaxWidth().pointerInput(month) {
            var delta = 0f
            detectHorizontalDragGestures(
                onDragStart = { delta = 0f },
                onHorizontalDrag = { change, amount -> delta += amount; change.consume() },
                onDragEnd = { if (abs(delta) >= threshold) currentSwipe(if (delta < 0) 1 else -1) },
            )
        },
    ) {
        QhCalendarMonthGrid(
            month = month,
            selectedDate = selectedDate,
            tasksByDate = tasksByDate,
            categories = emptyList(),
            schedule = false,
            display = CalendarDisplaySettings(maxTasksPerDay = 3),
            expansion = still,
            headingHeight = 36.dp,
            rowHeight = if (LocalDensity.current.fontScale >= 1.5f) 60.dp else 48.dp,
            onDateSelect = onSelect,
            modifier = Modifier.fillMaxWidth(),
        )
    }
}

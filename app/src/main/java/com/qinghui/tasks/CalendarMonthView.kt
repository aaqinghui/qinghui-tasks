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
    val today = LocalDate.now()
    val lineColor = Line.copy(alpha = 0.65f)
    Layout(
        modifier = Modifier.fillMaxSize().background(Surface).clipToBounds().testTag("month-grid"),
        content = {
            Row(Modifier.fillMaxWidth()) {
                listOf("一", "二", "三", "四", "五", "六", "日").forEach { label ->
                    Box(Modifier.weight(1f).height(28.dp), contentAlignment = Alignment.Center) {
                        Text(label, color = MutedStrong, style = MaterialTheme.typography.labelSmall)
                    }
                }
            }
            weeks.forEach { week ->
                Row(
                    Modifier.fillMaxWidth().drawWithCache {
                        onDrawBehind { drawLine(lineColor, Offset.Zero, Offset(size.width, 0f), 0.5.dp.toPx()) }
                    },
                ) {
                    week.forEach { day ->
                        MonthDateCell(
                            date = day,
                            selected = day.toString() == selectedDate,
                            today = day == today,
                            inMonth = YearMonth.from(day) == month,
                            tasks = tasksByDate[day].orEmpty(),
                            categories = categories,
                            schedule = schedule,
                            display = display,
                            expansion = progress,
                            headingHeight = headingHeight,
                            modifier = Modifier.weight(1f).fillMaxHeight(),
                            onSelect = onDateSelect,
                        )
                    }
                }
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

@Composable
private fun MonthDateCell(
    date: LocalDate,
    selected: Boolean,
    today: Boolean,
    inMonth: Boolean,
    tasks: List<Task>,
    categories: List<TaskCategory>,
    schedule: Boolean,
    display: CalendarDisplaySettings,
    expansion: State<Float>,
    headingHeight: Dp,
    modifier: Modifier,
    onSelect: (String) -> Unit,
) {
    val primary = Blue
    val isSelected = selected
    val foreground = if (selected) Color.White else if (inMonth) Ink else Muted.copy(alpha = 0.55f)
    Column(
        modifier.testTag("month-day-$date").semantics(mergeDescendants = true) {
            this.selected = isSelected
            contentDescription = "$date，${tasks.size}项日程" + tasks.take(6).joinToString(prefix = "，") { it.title }
        }.clickable(
            interactionSource = remember { MutableInteractionSource() },
            indication = null,
            role = Role.Button,
            onClick = { onSelect(date.toString()) },
        ),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Box(Modifier.fillMaxWidth().height(headingHeight), contentAlignment = Alignment.Center) {
            Box(
                Modifier.size(if (headingHeight > 40.dp) 40.dp else 30.dp).drawWithCache {
                    onDrawBehind {
                        if (selected) drawCircle(primary)
                        else if (today) drawCircle(primary, style = androidx.compose.ui.graphics.drawscope.Stroke(1.25.dp.toPx()))
                    }
                },
                contentAlignment = Alignment.Center,
            ) {
                Text(date.dayOfMonth.toString(), color = foreground, style = MaterialTheme.typography.labelLarge,
                    fontWeight = if (selected || today) FontWeight.SemiBold else FontWeight.Normal)
            }
        }
        MonthEventMarks(
            tasks = tasks,
            categories = categories,
            schedule = schedule && inMonth,
            display = display,
            expansion = expansion,
            headingHeight = headingHeight,
            modifier = Modifier.fillMaxWidth().weight(1f),
        )
    }
}

@Composable
private fun MonthEventMarks(
    tasks: List<Task>,
    categories: List<TaskCategory>,
    schedule: Boolean,
    display: CalendarDisplaySettings,
    expansion: State<Float>,
    headingHeight: Dp,
    modifier: Modifier,
) {
    val textMeasurer = rememberTextMeasurer()
    val density = LocalDensity.current
    val ink = Ink
    val muted = MutedStrong
    val fallback = Green
    val colors = remember(tasks, categories, fallback) {
        val categoryColors = categories.associate { category ->
            category.id to runCatching { Color(android.graphics.Color.parseColor(category.color)) }.getOrDefault(fallback)
        }
        tasks.map { categoryColors[it.categoryId] ?: fallback }
    }
    Box(modifier.drawWithCache {
        val gap = 0.75.dp.toPx()
        val left = 1.dp.toPx()
        val barWidth = (size.width - 2 * left).coerceAtLeast(1f)
        val textSize = display.taskTextSize.sp.sp
        val barHeight = with(density) { textSize.toPx() } + 3.dp.toPx()
        val count = monthCellVisibleTaskCount(
            availableHeightPx = size.height,
            barHeightPx = barHeight,
            gapPx = gap,
            maximum = display.maxTasksPerDay,
        )
        val rendered = tasks.take(count).map { task ->
            textMeasurer.measure(
                calendarTaskDisplayTitle(task.title, display.maxTitleChars),
                TextStyle(
                    color = if (task.completed) muted else ink,
                    fontSize = textSize,
                    lineHeight = (display.taskTextSize.sp + 1.5f).sp,
                    letterSpacing = (-0.1).sp,
                    textDecoration = if (task.completed) TextDecoration.LineThrough else TextDecoration.None,
                ),
                maxLines = 1, overflow = TextOverflow.Clip,
                constraints = Constraints(maxWidth = (barWidth - 4.dp.toPx()).toInt().coerceAtLeast(1)),
            )
        }
        val more = (tasks.size - count).coerceAtLeast(0).takeIf { it > 0 }?.let {
            textMeasurer.measure("+$it", TextStyle(color = muted, fontSize = textSize))
        }
        onDrawBehind {
            val fraction = if (schedule) expansion.value else 1f
            clipRect {
                repeat(if (schedule) maxOf(rendered.size, minOf(3, tasks.size)) else minOf(3, tasks.size)) { index ->
                    val tint = colors[index]
                    val dot = 5.dp.toPx()
                    val dotX = size.width / 2 + (index - (minOf(3, tasks.size) - 1) / 2f) * 9.dp.toPx() - dot / 2
                    val x = mix(left, dotX, fraction)
                    val y = mix(index * (barHeight + gap), 5.dp.toPx(), fraction)
                    val width = mix(barWidth, dot, fraction)
                    val height = mix(barHeight, dot, fraction)
                    val opacity = when {
                        index >= rendered.size && schedule -> fraction
                        index < 3 -> 1f
                        else -> 1f - fraction
                    }
                    drawRoundRect(tint.copy(alpha = mix(0.13f, 1f, fraction) * opacity), Offset(x, y), Size(width, height), CornerRadius(3.dp.toPx()))
                    if (fraction < 1f && index < rendered.size) {
                        drawRoundRect(tint.copy(alpha = (1f - fraction) * opacity), Offset(x, y), Size(2.dp.toPx(), height), CornerRadius(1.dp.toPx()))
                        clipRect(
                            left = x + 3.dp.toPx(),
                            top = y,
                            right = x + width,
                            bottom = y + height,
                        ) {
                            drawText(
                                rendered[index],
                                topLeft = Offset(x + 3.dp.toPx(), y + (height - rendered[index].size.height) / 2),
                                alpha = (1f - fraction) * opacity,
                            )
                        }
                    }
                }
            }
            if (schedule && more != null && fraction < 1f) {
                val chipPadding = 2.5.dp.toPx()
                val chipHeight = more.size.height + chipPadding * 2
                val chipX = (size.width - more.size.width - chipPadding * 2 - 0.5.dp.toPx()).coerceAtLeast(0f)
                val chipY = -chipHeight - 0.5.dp.toPx()
                drawRoundRect(
                    color = muted.copy(alpha = 0.13f),
                    topLeft = Offset(chipX, chipY),
                    size = Size(more.size.width + chipPadding * 2, chipHeight),
                    cornerRadius = CornerRadius(4.dp.toPx()),
                )
                drawText(more, topLeft = Offset(chipX + chipPadding, chipY + chipPadding), alpha = 1f - fraction)
            }
        }
    })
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
        Row {
            listOf("一", "二", "三", "四", "五", "六", "日").forEach { label ->
                Box(Modifier.weight(1f).height(28.dp), contentAlignment = Alignment.Center) {
                    Text(label, style = MaterialTheme.typography.labelSmall, color = MutedStrong)
                }
            }
        }
        dates.chunked(7).forEach { week ->
            Row(Modifier.height(if (LocalDensity.current.fontScale >= 1.5f) 60.dp else 48.dp)) {
                week.forEach { date ->
                    MonthDateCell(
                        date = date,
                        selected = date.toString() == selectedDate,
                        today = date == LocalDate.now(),
                        inMonth = YearMonth.from(date) == month,
                        tasks = tasks.filter { calendarTaskCoversDate(it, date) },
                        categories = emptyList(),
                        schedule = false,
                        display = CalendarDisplaySettings(maxTasksPerDay = 3),
                        expansion = still,
                        headingHeight = 36.dp,
                        modifier = Modifier.weight(1f).fillMaxHeight(),
                        onSelect = onSelect,
                    )
                }
            }
        }
    }
}

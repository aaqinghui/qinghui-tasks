// Calendar agenda: date strip, all-day rows and the hour timeline with positioned task chips.
// Horizontal drag is owned by the date strip/timeline; vertical scrolling stays with the list.
package com.qinghui.tasks.design

import com.qinghui.tasks.Line
import com.qinghui.tasks.appearance.QhLayout
import com.qinghui.tasks.appearance.QhRole
import com.qinghui.tasks.appearance.qhLayout
import com.qinghui.tasks.appearance.qhStyle
import com.qinghui.tasks.interaction.QhControlPolicy
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.gestures.scrollBy
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.compositeOver
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.boundsInRoot
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInRoot
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.qinghui.tasks.Amber
import com.qinghui.tasks.Blue
import com.qinghui.tasks.CalendarSchedulingState
import com.qinghui.tasks.CalendarViewMode
import com.qinghui.tasks.PlanningDrag
import com.qinghui.tasks.planningDrag
import com.qinghui.tasks.commands.scheduleClock
import com.qinghui.tasks.Green
import com.qinghui.tasks.HighRed
import com.qinghui.tasks.Ink
import com.qinghui.tasks.Muted
import com.qinghui.tasks.MutedStrong
import com.qinghui.tasks.Surface
import com.qinghui.tasks.calendarRepeatOccurrences
import com.qinghui.tasks.calendarTaskCoversDate
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskPriority
import com.qinghui.tasks.data.isExternalCalendarTask
import com.qinghui.tasks.data.supportsRepeatExpansion
import com.qinghui.tasks.pressScale
import kotlinx.coroutines.delay
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.LocalTime
import kotlin.math.abs
import kotlin.math.roundToInt

@Composable
internal fun QhCalendarAgenda(
    selectedDate: String,
    mode: CalendarViewMode,
    tasks: List<Task>,
    onSelectDate: (String) -> Unit,
    onSwipeRange: (Int) -> Unit,
    onTaskClick: (Task) -> Unit,
    onAddSlot: (String, String) -> Unit,
    modifier: Modifier = Modifier,
    scheduling: CalendarSchedulingState? = null,
    unscheduled: List<Task> = emptyList(),
) {
    val selected = runCatching { LocalDate.parse(selectedDate) }.getOrElse { LocalDate.now() }
    val dayCount = when (mode) {
        CalendarViewMode.Day -> 1
        CalendarViewMode.ThreeDay -> 3
        else -> 7
    }
    val rangeStart = if (mode == CalendarViewMode.Week) {
        selected.minusDays((selected.dayOfWeek.value - 1).toLong())
    } else {
        selected
    }
    val swipeThreshold = with(LocalDensity.current) { QhControlPolicy.calendarSwipe.dp.toPx() }
    val haptic = LocalHapticFeedback.current
    val drag = remember { PlanningDrag() }
    val drop = remember(rangeStart, dayCount) { TimelineDropTarget() }
    var showWaiting by rememberSaveable { mutableStateOf(false) }
    var pickTiming by rememberSaveable { mutableStateOf(false) }
    val dropTask: ((Task, Offset) -> Unit)? = scheduling?.let { state ->
        { task, point -> drop.slotAt(point)?.let { state.propose(task, it) } }
    }
    Column(modifier.fillMaxSize().background(Surface)) {
        if (mode != CalendarViewMode.Day) {
            QhCalendarDateStrip(
                selectedDate = selectedDate,
                mode = mode,
                tasks = tasks,
                onSwipeRange = onSwipeRange,
                onSelect = onSelectDate,
            )
        }
        if (scheduling != null) {
            Row(
                Modifier.fillMaxWidth().padding(horizontal = QhSpacing.xs, vertical = QhSpacing.xxs),
                horizontalArrangement = Arrangement.spacedBy(QhSpacing.xs),
            ) {
                QhButton(
                    onClick = { showWaiting = !showWaiting },
                    modifier = Modifier.weight(1f),
                    variant = QhButtonVariant.Secondary,
                ) {
                    Text(if (showWaiting) "收起待安排" else "待安排")
                }
                QhButton(
                    onClick = { pickTiming = !pickTiming },
                    modifier = Modifier.weight(1f),
                    variant = QhButtonVariant.Secondary,
                ) {
                    Text(if (pickTiming) "完成调整" else "调整排期")
                }
            }
            if (showWaiting) {
                if (unscheduled.isEmpty()) {
                    Text("没有待安排的任务", color = Muted, modifier = Modifier.padding(horizontal = QhSpacing.sm))
                } else {
                    LazyRow(
                        contentPadding = PaddingValues(horizontal = QhSpacing.xs),
                        horizontalArrangement = Arrangement.spacedBy(QhSpacing.xs),
                    ) {
                        items(unscheduled, key = { it.id }) { task ->
                            QhChip(
                                label = task.title,
                                selected = false,
                                onClick = { scheduling.choose(task, selected) },
                                modifier = Modifier.width(180.dp).testTag("waiting-task-${task.id}")
                                    .planningDrag(task, drag, dropTask),
                            )
                        }
                    }
                }
            }
            if (pickTiming) Text(
                "点任务选择时段，也可以长按拖动。",
                color = Muted, style = MaterialTheme.typography.bodySmall,
                modifier = Modifier.padding(horizontal = QhSpacing.sm),
            )
        }
        Box(Modifier.weight(1f)) {
        QhCalendarTimeline(
            startDate = rangeStart,
            dayCount = dayCount,
            tasks = tasks,
            onTaskClick = { task ->
                if (pickTiming && scheduling != null && !isExternalCalendarTask(task)) scheduling.choose(task, selected)
                else onTaskClick(task)
            },
            onAddSlot = onAddSlot,
            onDrop = dropTask,
            drag = drag,
            drop = drop,
            modifier = Modifier.fillMaxSize().then(
                if (mode == CalendarViewMode.Day) {
                    Modifier.pointerInput(selectedDate) {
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
                    }
                } else {
                    Modifier
                },
            ),
        )
        CalendarDropPreview(drag, drop, Modifier.align(Alignment.BottomStart))
        }
    }
}

@Composable
internal fun QhCalendarDateStrip(
    selectedDate: String,
    mode: CalendarViewMode,
    tasks: List<Task>,
    onSwipeRange: (Int) -> Unit,
    onSelect: (String) -> Unit,
) {
    val selected = runCatching { LocalDate.parse(selectedDate) }.getOrElse { LocalDate.now() }
    val start = if (mode == CalendarViewMode.Week) {
        selected.minusDays((selected.dayOfWeek.value - 1).toLong())
    } else {
        selected
    }
    val count = when (mode) {
        CalendarViewMode.Day -> 1
        CalendarViewMode.ThreeDay -> 3
        else -> 7
    }
    val rangeEnd = start.plusDays((count - 1).toLong())
    val expandedTasks = remember(start, count, tasks) {
        tasks.flatMap { task ->
            if (task.supportsRepeatExpansion()) calendarRepeatOccurrences(task, start, rangeEnd) else listOf(task)
        }
    }
    val selectedInk = qhAccentContentColor(Blue)
    val weekdays = listOf("一", "二", "三", "四", "五", "六", "日")
    val largeFont = LocalDensity.current.fontScale >= QhControlPolicy.largeFontScale
    val swipeThreshold = with(LocalDensity.current) { QhControlPolicy.calendarSwipe.dp.toPx() }
    val haptic = LocalHapticFeedback.current
    Row(
        modifier = Modifier.fillMaxWidth().background(Surface).padding(horizontal = QhSpacing.sm, vertical = QhSpacing.xxs)
            .testTag("agenda-date-strip")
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
                animationSpec = tween(QhMotion.Standard),
                label = "calendar-strip-${date}",
            )
            val dot by animateColorAsState(
                targetValue = when {
                    !hasTasks -> Color.Transparent
                    active -> selectedInk
                    else -> Blue
                },
                animationSpec = tween(QhMotion.Standard),
                label = "calendar-strip-dot-${date}",
            )
            val interactionSource = remember(date) { MutableInteractionSource() }
            Column(
                modifier = Modifier.weight(1f)
                    .heightIn(min = if (largeFont) 68.dp else 52.dp)
                    .clip(RoundedCornerShape(QhRadius.lg))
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
                    .padding(vertical = QhSpacing.xxs),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(1.dp),
            ) {
                Text(
                    weekdays[date.dayOfWeek.value - 1],
                    color = if (active) selectedInk else MutedStrong,
                    style = MaterialTheme.typography.labelMedium,
                    maxLines = 1,
                )
                Text(
                    date.dayOfMonth.toString(),
                    color = if (active) selectedInk else Ink,
                    fontSize = 14.sp,
                    fontWeight = FontWeight.SemiBold,
                    maxLines = 1,
                )
                Box(Modifier.size(3.dp).clip(CircleShape).background(dot))
            }
        }
    }
}

@Composable
private fun QhCalendarTimeline(
    startDate: LocalDate,
    dayCount: Int,
    tasks: List<Task>,
    onTaskClick: (Task) -> Unit,
    onAddSlot: (String, String) -> Unit,
    onDrop: ((Task, Offset) -> Unit)?,
    drag: PlanningDrag,
    drop: TimelineDropTarget,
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
    val largeFont = LocalDensity.current.fontScale >= QhControlPolicy.largeFontScale
    var showFullDay by rememberSaveable(startDate.toString(), dayCount) {
        mutableStateOf(LocalTime.now().hour !in 7..20)
    }
    val hours = if (showFullDay) 0..23 else 7..20
    val timeStyle = qhStyle(QhRole.Time)
    val hourHeight = qhTimelineHourHeight(largeFont)
    val allDayHeight = if (largeFont) 120.dp else 76.dp
    val dateHeaderHeight = if (largeFont) 44.dp else 32.dp
    val labelWidth = if (largeFont) 70.dp else 54.dp
    val columnWidth = when {
        dayCount == 1 -> 350.dp
        dayCount == 3 -> if (largeFont) 150.dp else 120.dp
        else -> if (largeFont) 112.dp else 84.dp
    }
    val fitColumns = dayCount <= 3
    val horizontalScrollState = rememberScrollState()
    val verticalScrollState = rememberScrollState()
    val showNowIndicator = today in dates && now.hour in hours
    val timelineRed = timeStyle.accent?.emphasis ?: HighRed
    val timelineLine = qhStyle(QhRole.Line).accent?.emphasis?.copy(alpha = 0.4f) ?: Line
    val currentTimeOffset = if (showNowIndicator) {
        (if (dayCount > 1) dateHeaderHeight else 0.dp) +
            allDayHeight +
            (hourHeight * (now.hour - hours.first)) +
            (hourHeight * (now.minute / 60f))
    } else {
        0.dp
    }
    val density = LocalDensity.current
    LaunchedEffect(startDate, dayCount, showNowIndicator, hourHeight) {
        if (showNowIndicator) {
            val targetOffset = with(density) {
                (currentTimeOffset - 120.dp).coerceAtLeast(0.dp).roundToPx()
            }
            verticalScrollState.scrollTo(targetOffset)
        }
    }
    val dragging by remember(drag) { derivedStateOf { drag.point != null } }
    val scrollEdge = with(density) { QhControlPolicy.agendaEdge.dp.toPx() }
    val scrollStep = with(density) { QhControlPolicy.agendaStep.dp.toPx() }
    LaunchedEffect(dragging, fitColumns) {
        if (!dragging) return@LaunchedEffect
        while (true) {
            delay(16)
            val point = drag.point ?: break
            val viewport = drop.viewport ?: continue
            if (point.x in viewport.left..viewport.right) {
                val vertical = edgeScroll(point.y, viewport.top, viewport.bottom, scrollEdge, scrollStep)
                if (vertical != 0f) verticalScrollState.scrollBy(vertical)
            }
            if (!fitColumns && point.y in viewport.top..viewport.bottom) {
                val horizontal = edgeScroll(point.x, viewport.left, viewport.right, scrollEdge, scrollStep)
                if (horizontal != 0f) horizontalScrollState.scrollBy(horizontal)
            }
        }
    }
    val tasksByDate = remember(tasks, startDate, dayCount) {
        dates.associateWith { date -> tasks.filter { !it.isAbandoned && calendarTaskCoversDate(it, date) } }
    }
    Column(
        modifier.fillMaxSize().background(Surface)
            .then(if (onDrop == null) Modifier else Modifier.onGloballyPositioned { drop.viewport = it.boundsInRoot() })
            .verticalScroll(verticalScrollState)
            .testTag("agenda-timeline"),
    ) {
        Row(Modifier.fillMaxWidth()) {
            Column(Modifier.width(labelWidth)) {
                if (dayCount > 1) Spacer(Modifier.height(dateHeaderHeight))
                Box(Modifier.fillMaxWidth().height(allDayHeight), contentAlignment = Alignment.Center) {
                    Text("全天", color = MutedStrong, style = MaterialTheme.typography.labelSmall)
                }
                hours.forEach { hour ->
                    Box(
                        Modifier.fillMaxWidth().height(hourHeight)
                            .padding(top = 4.dp, end = 7.dp),
                        contentAlignment = Alignment.TopEnd,
                    ) {
                        Text("%02d:00".format(hour), color = timeStyle.accent?.emphasis ?: MutedStrong, style = MaterialTheme.typography.labelSmall)
                    }
                }
            }
            Row(
                Modifier.weight(1f).then(
                    if (fitColumns) Modifier else Modifier.horizontalScroll(horizontalScrollState),
                ).then(
                    if (showNowIndicator) {
                        Modifier.drawWithContent {
                            drawContent()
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
                    val dateTasks = tasksByDate[date].orEmpty()
                    val (allDayTasks, timedTasks) = remember(dateTasks, dateText) {
                        dateTasks.partition { it.scheduleTime.isBlank() || it.scheduleDate != dateText }
                    }
                    val columnModifier = if (fitColumns) Modifier.weight(1f) else Modifier.width(columnWidth)
                    Column(columnModifier.drawBehind {
                        val width = QhBorder.hairline.toPx()
                        val start = if (layoutDirection == LayoutDirection.Ltr) width / 2f else size.width - width / 2f
                        drawLine(timelineLine, Offset(start, 0f), Offset(start, size.height), width)
                    }) {
                        if (dayCount > 1) {
                            Column(
                                Modifier.fillMaxWidth().height(dateHeaderHeight),
                                horizontalAlignment = Alignment.CenterHorizontally,
                            ) {
                                Text(
                                    "${date.monthValue}/${date.dayOfMonth}",
                                    color = if (date == today) HighRed else Ink,
                                    style = MaterialTheme.typography.labelMedium,
                                    fontWeight = FontWeight.SemiBold,
                                    maxLines = 1,
                                )
                            }
                        }
                        Column(
                            Modifier.fillMaxWidth().height(allDayHeight)
                                .timelineRowDivider(timelineLine)
                                .padding(horizontal = 4.dp, vertical = 3.dp),
                            verticalArrangement = Arrangement.spacedBy(2.dp),
                        ) {
                            allDayTasks.take(2).forEach { task ->
                                QhCalendarTaskChip(task, largeFont, onTaskClick, drag, onDrop)
                            }
                            val hiddenAllDayCount = (allDayTasks.size - 2).coerceAtLeast(0)
                            if (hiddenAllDayCount > 0) {
                                Text("+$hiddenAllDayCount", color = Muted, style = MaterialTheme.typography.labelSmall)
                            }
                        }
                        Box(
                            Modifier.fillMaxWidth().height(hourHeight * hours.count())
                                .then(if (onDrop == null) Modifier else Modifier.onGloballyPositioned {
                                    drop.columns[date] = TimelineColumn(
                                        it.positionInRoot(),
                                        it.size.width,
                                        with(density) { hourHeight.toPx() },
                                        hours,
                                    )
                                }),
                        ) {
                            Column(Modifier.fillMaxSize()) {
                                hours.forEach { hour ->
                                    Box(
                                        Modifier.fillMaxWidth().height(hourHeight)
                                            .testTag("agenda-slot-$dateText-%02d".format(hour))
                                            .timelineRowDivider(timelineLine)
                                            .clickable(
                                                interactionSource = remember { MutableInteractionSource() },
                                                indication = null,
                                            ) { onAddSlot(dateText, "%02d:00".format(hour)) },
                                    )
                                }
                            }
                            timedTasks.forEach { task ->
                                timedTaskWindow(task, hours.first, hours.last)?.let { window ->
                                    QhCalendarTaskChip(
                                        task = task,
                                        largeFont = largeFont,
                                        onClick = onTaskClick,
                                        drag = drag,
                                        onDrop = onDrop,
                                        modifier = Modifier
                                            .padding(horizontal = 4.dp)
                                            .offset(y = hourHeight * window.startWithinRange / 60f)
                                            .height(hourHeight * window.duration / 60f),
                                    )
                                }
                            }
                        }
                    }
                }
            }
        }
        Row(
            Modifier.fillMaxWidth().padding(end = QhSpacing.xs, bottom = 6.dp),
            horizontalArrangement = Arrangement.End,
        ) {
            QhTextButton(onClick = { showFullDay = !showFullDay }) {
                Text(
                    if (showFullDay) "收起夜间时段" else "显示全天时段",
                    style = MaterialTheme.typography.labelSmall,
                )
            }
        }
    }
}

private fun Modifier.timelineRowDivider(color: Color) = drawBehind {
    val width = QhBorder.hairline.toPx()
    val top = width / 2f
    drawLine(color, Offset(0f, top), Offset(size.width, top), width)
}

@Composable
private fun QhCalendarTaskChip(
    task: Task,
    largeFont: Boolean,
    onClick: (Task) -> Unit,
    drag: PlanningDrag,
    onDrop: ((Task, Offset) -> Unit)?,
    modifier: Modifier = Modifier,
) {
    val external = isExternalCalendarTask(task)
    val color = if (external) task.qhExternalAccent() else when (task.priority) {
        TaskPriority.HIGH -> HighRed
        TaskPriority.MEDIUM -> Amber
        TaskPriority.LOW -> Blue
        TaskPriority.NONE -> Green
    }
    val style = qhStyle(QhRole.Event)
    val tint = if (external) color else style.accent?.fill ?: color
    val shape = style.shape(QhRadius.sm)
    val background = tint.copy(alpha = 0.14f).compositeOver(Surface)
    Text(
        task.title,
        modifier = modifier.fillMaxWidth().clip(shape)
            .testTag("timeline-task-${task.id}")
            .planningDrag(task, drag, onDrop.takeUnless { external })
            .background(background)
            .drawBehind {
                val start = if (layoutDirection == LayoutDirection.Ltr) 1.dp.toPx() else size.width - 1.dp.toPx()
                drawLine(tint, Offset(start, 0f), Offset(start, size.height), 2.dp.toPx())
            }
            .qhKeyboardFocusRing(shape, background)
            .clickable { onClick(task) }
            .padding(horizontal = style.space(5.dp), vertical = 4.dp),
        color = Ink,
        fontSize = if (largeFont) 12.sp else 11.sp,
        lineHeight = if (largeFont) 16.sp else 13.sp,
        maxLines = if (largeFont) 4 else 1,
        overflow = if (largeFont) TextOverflow.Clip else TextOverflow.Ellipsis,
    )
}

internal data class TimedTaskWindow(
    val startWithinRange: Int,
    val duration: Int,
)

internal fun timedTaskWindow(
    task: Task,
    firstHour: Int,
    lastHour: Int,
): TimedTaskWindow? {
    fun minutes(value: String): Int? {
        val parts = value.split(':')
        if (parts.size != 2) return null
        val hour = parts[0].toIntOrNull() ?: return null
        val minute = parts[1].toIntOrNull() ?: return null
        if (hour !in 0..23 || minute !in 0..59) return null
        return hour * 60 + minute
    }

    val start = minutes(task.scheduleTime) ?: return null
    val parsedEnd = minutes(task.endTime)
    val end = when {
        parsedEnd != null && parsedEnd > start -> parsedEnd
        else -> minOf(24 * 60, start + 30)
    }
    val rangeStart = firstHour * 60
    val rangeEnd = (lastHour + 1) * 60
    val visibleStart = maxOf(start, rangeStart)
    val visibleEnd = minOf(end, rangeEnd)
    if (visibleEnd <= visibleStart) return null
    return TimedTaskWindow(
        startWithinRange = visibleStart - rangeStart,
        duration = visibleEnd - visibleStart,
    )
}


private data class TimelineColumn(val origin: Offset, val width: Int, val hourHeight: Float, val hours: IntRange)

private class TimelineDropTarget {
    var viewport: Rect? = null
    val columns = mutableMapOf<LocalDate, TimelineColumn>()

    fun slotAt(point: Offset): LocalDateTime? {
        if (viewport?.contains(point) != true) return null
        val (date, column) = columns.entries.firstOrNull { (_, column) ->
            point.x >= column.origin.x && point.x < column.origin.x + column.width &&
                point.y >= column.origin.y && point.y < column.origin.y + column.hourHeight * column.hours.count()
        } ?: return null
        val minutes = ((point.y - column.origin.y) / column.hourHeight * 4).roundToInt() * 15
        val bounded = minutes.coerceIn(0, column.hours.count() * 60 - 15)
        return date.atTime(column.hours.first, 0).plusMinutes(bounded.toLong())
    }
}

private fun edgeScroll(point: Float, start: Float, end: Float, edge: Float, step: Float): Float = when {
    point in start..(start + edge) -> -step
    point in (end - edge)..end -> step
    else -> 0f
}

@Composable
private fun CalendarDropPreview(drag: PlanningDrag, target: TimelineDropTarget, modifier: Modifier) {
    val destination = drag.point?.let(target::slotAt) ?: return
    androidx.compose.material3.Surface(
        color = Surface,
        shape = RoundedCornerShape(QhRadius.sm),
        modifier = modifier.padding(QhSpacing.sm),
    ) {
        Text(
            "安排到 ${destination.toLocalDate()} ${destination.format(scheduleClock)}",
            color = Blue, modifier = Modifier.padding(QhSpacing.sm),
        )
    }
}

@Composable
internal fun qhTimelineHourHeight(largeFont: Boolean): androidx.compose.ui.unit.Dp {
    val dense = qhLayout(QhLayout.Timeline) == "dense"
    return when {
        largeFont && dense -> 76.dp
        largeFont -> 96.dp
        dense -> 48.dp
        else -> 60.dp
    }
}

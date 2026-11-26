package com.qinghui.tasks.design

import com.qinghui.tasks.appearance.QhLayout
import com.qinghui.tasks.appearance.QhRole
import com.qinghui.tasks.appearance.qhLayout
import com.qinghui.tasks.appearance.qhStyle
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.padding
import androidx.compose.ui.draw.clip
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.State
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.clipRect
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
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.qinghui.tasks.Blue
import com.qinghui.tasks.CalendarDisplaySettings
import com.qinghui.tasks.Green
import com.qinghui.tasks.Ink
import com.qinghui.tasks.Muted
import com.qinghui.tasks.MutedStrong
import com.qinghui.tasks.calendarTaskDisplayTitle
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskCategory
import com.qinghui.tasks.monthCellVisibleTaskCount
import com.qinghui.tasks.monthGridDates
import java.time.LocalDate
import java.time.YearMonth

@Composable
internal fun QhCalendarMonthGrid(
    month: YearMonth,
    selectedDate: String,
    tasksByDate: Map<LocalDate, List<Task>>,
    categories: List<TaskCategory>,
    schedule: Boolean,
    display: CalendarDisplaySettings,
    expansion: State<Float>,
    headingHeight: Dp,
    rowHeight: Dp,
    onDateSelect: (String) -> Unit,
    modifier: Modifier = Modifier,
    showWeekDivider: Boolean = false,
) {
    val dates = remember(month) { monthGridDates(month) }
    Column(modifier.fillMaxWidth()) {
        QhCalendarWeekdayHeader()
        dates.chunked(7).forEach { week ->
            QhCalendarWeekRow(
                month = month,
                week = week,
                selectedDate = selectedDate,
                tasksByDate = tasksByDate,
                categories = categories,
                schedule = schedule,
                display = display,
                expansion = expansion,
                headingHeight = headingHeight,
                onDateSelect = onDateSelect,
                modifier = Modifier.fillMaxWidth().height(rowHeight),
                showTopDivider = showWeekDivider,
            )
        }
    }
}

@Composable
internal fun QhCalendarWeekRow(
    month: YearMonth,
    week: List<LocalDate>,
    selectedDate: String,
    tasksByDate: Map<LocalDate, List<Task>>,
    categories: List<TaskCategory>,
    schedule: Boolean,
    display: CalendarDisplaySettings,
    expansion: State<Float>,
    headingHeight: Dp,
    onDateSelect: (String) -> Unit,
    modifier: Modifier = Modifier,
    showTopDivider: Boolean = true,
) {
    val lineColor = qhStyle(QhRole.Line).accent?.emphasis?.copy(alpha = 0.34f) ?: com.qinghui.tasks.Line
    Row(
        modifier.fillMaxWidth().drawWithCache {
            val lineWidth = QhBorder.hairline.toPx()
            onDrawBehind {
                if (showTopDivider) {
                    val top = lineWidth / 2f
                    drawLine(lineColor, Offset(0f, top), Offset(size.width, top), lineWidth)
                }
                if (schedule) {
                    for (column in 1 until week.size) {
                        val x = size.width * column / week.size
                        drawLine(lineColor, Offset(x, 0f), Offset(x, size.height), lineWidth)
                    }
                }
            }
        },
    ) {
        week.forEach { day ->
            QhCalendarDayCell(
                date = day,
                selected = day.toString() == selectedDate,
                today = day == LocalDate.now(),
                inMonth = YearMonth.from(day) == month,
                tasks = tasksByDate[day].orEmpty(),
                categories = categories,
                schedule = schedule,
                display = display,
                expansion = expansion,
                headingHeight = headingHeight,
                modifier = Modifier.weight(1f).fillMaxHeight(),
                onSelect = onDateSelect,
            )
        }
    }
}

@Composable
internal fun QhCalendarWeekdayHeader() {
    Row(Modifier.fillMaxWidth()) {
        listOf("一", "二", "三", "四", "五", "六", "日").forEach { label ->
            Box(Modifier.weight(1f).height(28.dp), contentAlignment = Alignment.Center) {
                Text(label, color = MutedStrong, style = MaterialTheme.typography.labelSmall)
            }
        }
    }
}

@Composable
internal fun QhCalendarDayCell(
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
    val dateStyle = qhStyle(QhRole.Date)
    val left = qhLayout(QhLayout.Month) == "left"
    val primary = dateStyle.accent?.fill ?: Blue
    val pill = dateStyle.shape(24.dp)
    val foreground = if (selected) qhAccentContentColor(primary) else if (inMonth) Ink else MutedStrong
    Column(
        modifier.testTag("month-day-$date").semantics(mergeDescendants = true) {
            this.selected = selected
            contentDescription = "$date，${tasks.size}项日程" +
                tasks.take(6).joinToString(prefix = "，") { it.title }
        }.clickable(
            interactionSource = remember { MutableInteractionSource() },
            indication = null,
            role = Role.Button,
            onClick = { onSelect(date.toString()) },
        ),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Box(
            Modifier.fillMaxWidth().height(headingHeight).padding(start = if (left) QhSpacing.xxs else 0.dp),
            contentAlignment = if (left) Alignment.CenterStart else Alignment.Center,
        ) {
            Box(
                Modifier.size(dateStyle.space(if (headingHeight > 40.dp) 40.dp else 30.dp))
                    .clip(pill)
                    .then(when {
                        selected -> Modifier.background(primary)
                        today -> Modifier.border(QhBorder.focus, dateStyle.accent?.emphasis ?: Blue, pill)
                        else -> Modifier
                    }),
                contentAlignment = Alignment.Center,
            ) {
                Text(
                    date.dayOfMonth.toString(),
                    color = foreground,
                    style = MaterialTheme.typography.labelLarge,
                    fontWeight = if (selected || today) FontWeight.SemiBold else FontWeight.Normal,
                )
            }
        }
        QhCalendarTaskMarks(
            tasks = tasks,
            categories = categories,
            schedule = schedule && inMonth,
            display = display,
            expansion = expansion,
            modifier = Modifier.fillMaxWidth().weight(1f),
        )
    }
}

@Composable
internal fun QhCalendarTaskMarks(
    tasks: List<Task>,
    categories: List<TaskCategory>,
    schedule: Boolean,
    display: CalendarDisplaySettings,
    expansion: State<Float>,
    modifier: Modifier,
) {
    val textMeasurer = rememberTextMeasurer()
    val density = LocalDensity.current
    val largeFont = density.fontScale >= 1.5f
    val ink = Ink
    val muted = MutedStrong
    val eventStyle = qhStyle(QhRole.Event)
    val leftAligned = qhLayout(QhLayout.Month) == "left"
    val fallback = eventStyle.accent?.fill ?: Green
    val colors = remember(tasks, categories, fallback, eventStyle.accent) {
        val categoryColors = categories.associate { category ->
            category.id to runCatching {
                Color(android.graphics.Color.parseColor(category.color))
            }.getOrDefault(fallback)
        }
        tasks.map { eventStyle.accent?.fill ?: categoryColors[it.categoryId] ?: fallback }
    }
    Box(modifier.clipToBounds().drawWithCache {
        val gap = eventStyle.space(QhSpacing.xxs).toPx() * 0.3f
        val left = (if (leftAligned) QhSpacing.xxs else 1.dp).toPx()
        val barWidth = (size.width - 2 * left).coerceAtLeast(1f)
        val textSize = display.taskTextSize.sp.sp
        val lineHeight = (display.taskTextSize.sp + 1.5f).sp
        val lineCount = if (largeFont) 2 else 1
        val textHeightPx = with(density) { lineHeight.toPx() } * lineCount
        val barHeight = textHeightPx + 3.dp.toPx()
        val count = monthCellVisibleTaskCount(
            availableHeightPx = size.height,
            barHeightPx = barHeight,
            gapPx = gap,
            maximum = display.maxTasksPerDay,
        )
        val rendered = tasks.take(count).map { task ->
            textMeasurer.measure(
                if (largeFont) task.title else calendarTaskDisplayTitle(task.title, display.maxTitleChars),
                TextStyle(
                    color = if (task.completed) muted else ink,
                    fontSize = textSize,
                    lineHeight = lineHeight,
                    letterSpacing = (-0.1).sp,
                    textDecoration = if (task.completed) TextDecoration.LineThrough else TextDecoration.None,
                ),
                maxLines = lineCount,
                overflow = TextOverflow.Clip,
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
                    val dotX = if (leftAligned) left + index * 9.dp.toPx() else size.width / 2 +
                        (index - (minOf(3, tasks.size) - 1) / 2f) * 9.dp.toPx() -
                        dot / 2
                    val x = mix(left, dotX, fraction)
                    val y = mix(index * (barHeight + gap), 5.dp.toPx(), fraction)
                    val width = mix(barWidth, dot, fraction)
                    val height = mix(barHeight, dot, fraction)
                    val opacity = when {
                        index >= rendered.size && schedule -> fraction
                        index < 3 -> 1f
                        else -> 1f - fraction
                    }
                    drawRoundRect(
                        tint.copy(alpha = mix(0.13f, 1f, fraction) * opacity),
                        Offset(x, y),
                        Size(width, height),
                        CornerRadius(eventStyle.corner(3.dp).toPx()),
                    )
                    if (fraction < 1f && index < rendered.size) {
                        drawRoundRect(
                            tint.copy(alpha = (1f - fraction) * opacity),
                            Offset(x, y),
                            Size(2.dp.toPx(), height),
                            CornerRadius(1.dp.toPx()),
                        )
                        clipRect(
                            left = x + 3.dp.toPx(),
                            top = y,
                            right = x + width,
                            bottom = y + height,
                        ) {
                            drawText(
                                rendered[index],
                                topLeft = Offset(
                                    x + 3.dp.toPx(),
                                    y + (height - rendered[index].size.height) / 2,
                                ),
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
                drawText(
                    more,
                    topLeft = Offset(chipX + chipPadding, chipY + chipPadding),
                    alpha = 1f - fraction,
                )
            }
        }
    })
}

private fun mix(start: Float, end: Float, fraction: Float): Float = start + (end - start) * fraction

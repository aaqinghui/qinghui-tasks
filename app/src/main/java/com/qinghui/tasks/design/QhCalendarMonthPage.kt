package com.qinghui.tasks.design

import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Outline
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import com.qinghui.tasks.CalendarDisplaySettings
import com.qinghui.tasks.QinghuiMotion
import com.qinghui.tasks.Surface
import com.qinghui.tasks.data.LunarCalendar
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskCategory
import com.qinghui.tasks.monthGridDates
import com.qinghui.tasks.interaction.QhControlPolicy
import kotlinx.coroutines.delay
import java.time.LocalDate
import java.time.YearMonth
import kotlin.math.roundToInt

@Composable
internal fun QhCalendarMonthPage(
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
    val annotations = remember(
        month,
        display.showLunar,
        display.showHolidays,
        display.showObservances,
    ) {
        LunarCalendar.annotations(
            dates,
            display.showLunar,
            display.showHolidays,
            display.showObservances,
        )
    }
    val annotationsVisible = display.showLunar || display.showHolidays
    var panelDate by remember(month) { mutableStateOf<LocalDate?>(null) }
    val date = expandedDate?.let { LocalDate.parse(it) }
    SideEffect { if (date != null) panelDate = date }
    LaunchedEffect(date) {
        if (date == null) {
            delay(QinghuiMotion.Emphasized.toLong())
            panelDate = null
        }
    }
    val anchor = anchorDate?.let { runCatching { LocalDate.parse(it) }.getOrNull() }
    val anchorRow = dates.indexOf(anchor).let { if (it < 0) -1 else it / 7 }
    val progress = animateFloatAsState(
        if (date != null && schedule) 1f else 0f,
        tween(QinghuiMotion.Emphasized),
        label = "month-expansion",
    )
    val density = LocalDensity.current
    val headingHeight = when {
        annotationsVisible && density.fontScale >= QhControlPolicy.largeFontScale -> 56.dp
        annotationsVisible -> 47.dp
        density.fontScale >= QhControlPolicy.largeFontScale -> 44.dp
        else -> 32.dp
    }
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
                    annotations = annotations,
                    annotatedHeading = annotationsVisible,
                    expansion = progress,
                    headingHeight = headingHeight,
                    onDateSelect = onDateSelect,
                    modifier = Modifier.fillMaxWidth(),
                )
            }
            Box(Modifier.fillMaxSize()) {
                panelDate?.let { date -> key(date) { dayPanel(date) } }
            }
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
        val rows = weeks.indices.map {
            measurables[it + 1].measure(Constraints.fixed(width, rowHeight))
        }
        val panel = measurables.last().measure(Constraints.fixed(width, panelHeight))
        layout(width, height) {
            val fraction = progress.value
            weekdays.placeRelative(0, 0)
            if (anchorRow < 0 || fraction <= 0f) {
                rows.forEachIndexed { index, row ->
                    row.placeRelative(0, weekdaysHeight + index * rowHeight)
                }
            } else {
                rows.forEachIndexed { index, row ->
                    val retained = index == anchorRow || index == anchorRow + 1
                    if (fraction < 1f || retained) {
                        val normalY = weekdaysHeight + index * rowHeight
                        val expandedY = when {
                            index < anchorRow -> weekdaysHeight - (anchorRow - index) * rowHeight
                            index == anchorRow -> weekdaysHeight
                            index == anchorRow + 1 -> weekdaysHeight + compactHeight + panelHeight
                            else -> height + (index - anchorRow - 2) * rowHeight
                        }
                        val y = mix(normalY.toFloat(), expandedY.toFloat(), fraction).roundToInt()
                        row.placeRelativeWithLayer(0, y) {
                            alpha = if (retained) 1f else 1f - fraction
                            clip = true
                            shape = HeightClip(
                                if (retained) {
                                    mix(rowHeight.toFloat(), compactHeight.toFloat(), fraction)
                                } else {
                                    rowHeight.toFloat()
                                },
                            )
                        }
                    }
                }
                if (fraction > 0f) {
                    val normalY = weekdaysHeight + (anchorRow + 1) * rowHeight
                    val finalY = weekdaysHeight + compactHeight
                    panel.placeRelativeWithLayer(
                        0,
                        mix(normalY.toFloat(), finalY.toFloat(), fraction).roundToInt(),
                    ) {
                        alpha = fraction
                        clip = true
                        shape = HeightClip(panelHeight * fraction)
                    }
                }
            }
        }
    }
}

private class HeightClip(private val height: Float) : Shape {
    override fun createOutline(
        size: Size,
        layoutDirection: LayoutDirection,
        density: Density,
    ): Outline = Outline.Rectangle(
        Rect(0f, 0f, size.width, height.coerceIn(0f, size.height)),
    )
}

private fun mix(start: Float, end: Float, fraction: Float): Float =
    start + (end - start) * fraction

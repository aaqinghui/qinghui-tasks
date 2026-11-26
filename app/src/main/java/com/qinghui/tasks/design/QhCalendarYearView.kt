package com.qinghui.tasks.design

import com.qinghui.tasks.appearance.qhYearColumns
import com.qinghui.tasks.appearance.QhLayout
import com.qinghui.tasks.appearance.QhRole
import com.qinghui.tasks.appearance.qhLayout
import com.qinghui.tasks.appearance.qhStyle
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.qinghui.tasks.Blue
import com.qinghui.tasks.BlueSoft
import com.qinghui.tasks.Canvas as QinghuiCanvas
import com.qinghui.tasks.Surface as QinghuiSurface
import com.qinghui.tasks.Ink
import com.qinghui.tasks.Line
import com.qinghui.tasks.MutedStrong
import com.qinghui.tasks.calendarRepeatOccurrences
import com.qinghui.tasks.calendarTaskEnd
import com.qinghui.tasks.calendarTaskStart
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.supportsRepeatExpansion
import com.qinghui.tasks.monthGridDates
import java.time.LocalDate
import java.time.YearMonth

private data class QhYearProjection(
    val monthCounts: IntArray,
    val dayTaskCounts: Map<LocalDate, Int>,
)

@Composable
internal fun QhCalendarYearView(
    selectedDate: String,
    displayedYear: String,
    tasks: List<Task>,
    onSelectMonth: (String) -> Unit,
    modifier: Modifier = Modifier,
) {
    val selected = remember(selectedDate) {
        runCatching { LocalDate.parse(selectedDate) }.getOrElse { LocalDate.now() }
    }
    val year = remember(displayedYear, selected) {
        displayedYear.toIntOrNull() ?: selected.year
    }
    val projection = remember(year, tasks) { projectYear(year, tasks) }
    val largeFont = LocalDensity.current.fontScale >= 1.5f
    val dateStyle = qhStyle(QhRole.Date)
    val left = qhLayout(QhLayout.Month) == "left"
    LazyVerticalGrid(
        columns = GridCells.Fixed(qhYearColumns()),
        modifier = modifier.fillMaxSize().testTag("calendar-year-view"),
        contentPadding = PaddingValues(horizontal = 13.dp, vertical = dateStyle.space(7.dp)),
        horizontalArrangement = Arrangement.spacedBy(7.dp),
        verticalArrangement = Arrangement.spacedBy(7.dp),
    ) {
        items((1..12).toList(), key = { it }) { month ->
            val monthValue = YearMonth.of(year, month)
            val selectedMonth = selected.year == year && selected.monthValue == month
            val monthBackground = if (selectedMonth) dateStyle.accent?.soft ?: BlueSoft else QinghuiSurface
            Surface(
                modifier = Modifier
                    .fillMaxWidth()
                    .testTag("calendar-year-month-$month")
                    .semantics {
                        contentDescription = "${year}年${month}月，${projection.monthCounts[month]} 项"
                    }
                    .clickable(role = Role.Button) {
                        onSelectMonth(
                            monthValue.atDay(
                                selected.dayOfMonth.coerceAtMost(monthValue.lengthOfMonth()),
                            ).toString(),
                        )
                    },
                color = monthBackground,
                shape = dateStyle.shape(QhRadius.button),
                border = BorderStroke(QhBorder.hairline, qhControlOutline(monthBackground, QinghuiCanvas)),
                tonalElevation = 0.dp,
            ) {
                Column(
                    Modifier.fillMaxWidth().padding(horizontal = 9.dp, vertical = dateStyle.space(7.dp)),
                    verticalArrangement = Arrangement.spacedBy(3.dp),
                    horizontalAlignment = if (left) androidx.compose.ui.Alignment.Start else androidx.compose.ui.Alignment.CenterHorizontally,
                ) {
                    Text(
                        "${month}月",
                        color = if (selectedMonth) qhReadableContentColor(dateStyle.accent?.emphasis ?: Blue, monthBackground) else Ink,
                        style = MaterialTheme.typography.titleSmall,
                        fontWeight = FontWeight.SemiBold,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                    Text(
                        "${projection.monthCounts[month]} 项",
                        color = if (selectedMonth) qhReadableContentColor(dateStyle.accent?.emphasis ?: Blue, monthBackground) else MutedStrong,
                        style = MaterialTheme.typography.labelSmall,
                        maxLines = 1,
                    )
                    QhYearMonthDots(
                        month = monthValue,
                        selectedDate = selected.takeIf { selectedMonth },
                        dayTaskCounts = projection.dayTaskCounts,
                        modifier = Modifier.fillMaxWidth().height(if (largeFont) 34.dp else 25.dp),
                    )
                }
            }
        }
    }
}

@Composable
private fun QhYearMonthDots(
    month: YearMonth,
    selectedDate: LocalDate?,
    dayTaskCounts: Map<LocalDate, Int>,
    modifier: Modifier = Modifier,
) {
    val dates = remember(month) { monthGridDates(month) }
    val blue = Blue
    val line = Line
    Canvas(modifier) {
        val columns = 7
        val rows = 6
        val cellWidth = size.width / columns
        val cellHeight = size.height / rows
        val baseRadius = 0.8.dp.toPx()
        val taskRadius = 1.7.dp.toPx()
        val selectedRadius = 2.3.dp.toPx()
        dates.forEachIndexed { index, date ->
            if (YearMonth.from(date) != month) return@forEachIndexed
            val centerX = (index % columns + 0.5f) * cellWidth
            val centerY = (index / columns + 0.5f) * cellHeight
            val taskCount = dayTaskCounts[date] ?: 0
            when {
                date == selectedDate -> {
                    drawCircle(blue, selectedRadius, androidx.compose.ui.geometry.Offset(centerX, centerY))
                    drawCircle(
                        color = blue,
                        radius = selectedRadius + 1.dp.toPx(),
                        center = androidx.compose.ui.geometry.Offset(centerX, centerY),
                        style = Stroke(width = 1.dp.toPx()),
                    )
                }
                taskCount > 0 -> drawCircle(
                    blue,
                    taskRadius,
                    androidx.compose.ui.geometry.Offset(centerX, centerY),
                )
                else -> drawCircle(
                    line,
                    baseRadius,
                    androidx.compose.ui.geometry.Offset(centerX, centerY),
                )
            }
        }
    }
}

private fun projectYear(year: Int, tasks: List<Task>): QhYearProjection {
    val first = LocalDate.of(year, 1, 1)
    val last = LocalDate.of(year, 12, 31)
    val monthCounts = IntArray(13)
    val dayTaskCounts = mutableMapOf<LocalDate, Int>()
    tasks.flatMap { task ->
        if (task.supportsRepeatExpansion()) {
            calendarRepeatOccurrences(task, first, last)
        } else {
            listOf(task)
        }
    }.forEach { task ->
        if (task.completed || task.isAbandoned) return@forEach
        val start = calendarTaskStart(task) ?: return@forEach
        val end = calendarTaskEnd(task, start)
        if (end.year < year || start.year > year) return@forEach
        val visibleStart = maxOf(start, first)
        val visibleEnd = minOf(end, last)

        var month = YearMonth.from(visibleStart)
        val finalMonth = YearMonth.from(visibleEnd)
        while (month <= finalMonth) {
            monthCounts[month.monthValue]++
            month = month.plusMonths(1)
        }
        var day = visibleStart
        while (!day.isAfter(visibleEnd)) {
            dayTaskCounts[day] = (dayTaskCounts[day] ?: 0) + 1
            day = day.plusDays(1)
        }
    }
    return QhYearProjection(monthCounts, dayTaskCounts)
}

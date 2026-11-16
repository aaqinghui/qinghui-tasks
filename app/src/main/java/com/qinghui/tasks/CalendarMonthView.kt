package com.qinghui.tasks

import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.ui.Modifier
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.dp
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.design.QhCalendarMonthGrid
import java.time.YearMonth
import kotlin.math.abs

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
                onHorizontalDrag = { change, amount ->
                    delta += amount
                    change.consume()
                },
                onDragEnd = {
                    if (abs(delta) >= threshold) currentSwipe(if (delta < 0) 1 else -1)
                },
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

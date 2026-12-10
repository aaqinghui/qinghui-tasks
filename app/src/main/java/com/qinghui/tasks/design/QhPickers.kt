// Shared date and time pickers (single date, time, time range). Dialogs return a value or
// null on cancel; callers must not persist partial selections.
package com.qinghui.tasks.design

import com.qinghui.tasks.appearance.QhAppearanceScene
import com.qinghui.tasks.appearance.QhRole
import com.qinghui.tasks.appearance.qhStyle
import com.qinghui.tasks.appearance.QhLayout
import com.qinghui.tasks.appearance.qhLayout
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.pager.PageSize
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.PagerDefaults
import androidx.compose.foundation.pager.PagerSnapDistance
import androidx.compose.foundation.pager.VerticalPager
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusProperties
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import java.time.LocalDate
import java.time.YearMonth
import java.time.temporal.ChronoUnit
import java.util.Locale
import kotlinx.coroutines.launch
import com.qinghui.tasks.Blue
import com.qinghui.tasks.BlueSoft
import com.qinghui.tasks.Ink
import com.qinghui.tasks.Line
import com.qinghui.tasks.Muted
import com.qinghui.tasks.MutedStrong
import com.qinghui.tasks.Surface as QinghuiSurface

internal data class QhDateShortcut(
    val label: String,
    val date: LocalDate,
)

@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun QhDatePickerDialog(
    initialDate: LocalDate,
    onSelect: (LocalDate) -> Unit,
    onDismiss: () -> Unit,
    title: String = "选择日期",
    allowClear: Boolean = false,
    onClear: () -> Unit = {},
    shortcuts: List<QhDateShortcut> = emptyList(),
    focusOnOpen: Boolean = false,
) = QhAppearanceScene("date") {
    val style = qhStyle(QhRole.Date)
    val shape = style.shape(QhRadius.xl)
    var selected by remember(initialDate) { mutableStateOf(initialDate) }

    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(usePlatformDefaultWidth = false),
    ) {
        val closeFocus = remember { FocusRequester() }
        LaunchedEffect(focusOnOpen) { if (focusOnOpen) closeFocus.requestFocus() }
        Surface(
            modifier = Modifier.fillMaxWidth(0.94f).heightIn(max = 760.dp)
                .clip(shape),
            color = style.accent?.soft ?: QinghuiSurface,
            shape = shape,
            tonalElevation = 0.dp,
        ) {
            Column(
                Modifier.verticalScroll(rememberScrollState()).padding(QhSpacing.lg),
                verticalArrangement = Arrangement.spacedBy(style.space(QhSpacing.sm)),
            ) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(
                        title,
                        modifier = Modifier.weight(1f),
                        color = Ink,
                        style = MaterialTheme.typography.titleLarge,
                    )
                    QhIconButton(
                        onClick = onDismiss,
                        modifier = if (focusOnOpen) {
                            Modifier.focusRequester(closeFocus).focusProperties { canFocus = true }
                        } else {
                            Modifier
                        },
                    ) {
                        QhIcon(QhIcons.Filled.Close, contentDescription = "关闭")
                    }
                }
                QhDateCalendarPanel(
                    initialDate = initialDate,
                    selectedDate = selected,
                    onSelect = { selected = it },
                    shortcuts = shortcuts,
                )
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(QhSpacing.xs),
                ) {
                    if (allowClear) {
                        QhTextButton(
                            onClick = {
                                onClear()
                                onDismiss()
                            },
                        ) { Text("不设日期") }
                    }
                    Spacer(Modifier.weight(1f))
                    QhTextButton(onClick = onDismiss) { Text("取消") }
                    QhButton(onClick = { onSelect(selected) }) { Text("完成") }
                }
            }
        }
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun QhDateCalendarPanel(
    initialDate: LocalDate,
    selectedDate: LocalDate,
    onSelect: (LocalDate) -> Unit,
    shortcuts: List<QhDateShortcut> = emptyList(),
    modifier: Modifier = Modifier,
) {
    var monthPickerOpen by remember { mutableStateOf(false) }
    val centerPage = 2400
    val pageCount = 4801
    val baseMonth = remember(initialDate) {
        YearMonth.from(initialDate).minusMonths(centerPage.toLong())
    }
    val pager = rememberPagerState(initialPage = centerPage) { pageCount }
    val visibleMonth = baseMonth.plusMonths(pager.currentPage.toLong())
    val today = LocalDate.now()
    val scope = rememberCoroutineScope()

    fun pageFor(month: YearMonth): Int =
        ChronoUnit.MONTHS.between(baseMonth, month).toInt()

    Column(modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(QhSpacing.sm)) {
        if (shortcuts.isNotEmpty()) {
            FlowRow(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(QhSpacing.xs),
                verticalArrangement = Arrangement.spacedBy(QhSpacing.xxs),
                maxItemsInEachRow = 3,
            ) {
                shortcuts.forEachIndexed { index, shortcut ->
                    QhChip(
                        label = shortcut.label,
                        selected = selectedDate == shortcut.date,
                        onClick = {
                            onSelect(shortcut.date)
                            scope.launch {
                                pager.animateScrollToPage(
                                    pageFor(YearMonth.from(shortcut.date)),
                                )
                            }
                        },
                        modifier = Modifier.testTag("date-shortcut-$index"),
                    )
                }
            }
        }
        Row(verticalAlignment = Alignment.CenterVertically) {
            QhIconButton(
                onClick = {
                    scope.launch {
                        pager.animateScrollToPage((pager.currentPage - 1).coerceAtLeast(0))
                    }
                },
                enabled = !monthPickerOpen && pager.currentPage > 0,
            ) {
                QhIcon(QhIcons.Filled.ChevronLeft, contentDescription = "上个月")
            }
            QhTextButton(
                onClick = { monthPickerOpen = !monthPickerOpen },
                modifier = Modifier.weight(1f).testTag("date-picker-month-title"),
            ) {
                Text(
                    "${visibleMonth.year}年${visibleMonth.monthValue}月",
                    color = Ink,
                    style = MaterialTheme.typography.titleMedium,
                )
            }
            QhIconButton(
                onClick = {
                    scope.launch {
                        pager.animateScrollToPage(
                            (pager.currentPage + 1).coerceAtMost(pageCount - 1),
                        )
                    }
                },
                enabled = !monthPickerOpen && pager.currentPage < pageCount - 1,
            ) {
                QhIcon(QhIcons.Filled.ChevronRight, contentDescription = "下个月")
            }
        }
        if (monthPickerOpen) {
            DatePickerYearMonthPanel(
                month = visibleMonth,
                onMonthSelected = { target ->
                    monthPickerOpen = false
                    scope.launch {
                        pager.scrollToPage(pageFor(target))
                    }
                },
            )
        } else {
            Row(Modifier.fillMaxWidth().height(24.dp)) {
                listOf("一", "二", "三", "四", "五", "六", "日").forEach { weekday ->
                    Text(
                        weekday,
                        modifier = Modifier.weight(1f),
                        color = Muted,
                        textAlign = TextAlign.Center,
                        style = MaterialTheme.typography.labelMedium,
                    )
                }
            }
            HorizontalPager(
                state = pager,
                modifier = Modifier.fillMaxWidth().height(264.dp)
                    .testTag("date-picker-month-pager"),
                beyondViewportPageCount = 1,
                key = { it },
                flingBehavior = PagerDefaults.flingBehavior(
                    pager,
                    pagerSnapDistance = PagerSnapDistance.atMost(1),
                ),
            ) { page ->
                DatePickerMonthPage(
                    month = baseMonth.plusMonths(page.toLong()),
                    selected = selectedDate,
                    today = today,
                    onSelect = onSelect,
                )
            }
        }
    }
}

@Composable
private fun DatePickerMonthPage(
    month: YearMonth,
    selected: LocalDate,
    today: LocalDate,
    onSelect: (LocalDate) -> Unit,
) {    val style = qhStyle(QhRole.Date)
    val left = qhLayout(QhLayout.Month) == "left"

    val firstDayOffset = month.atDay(1).dayOfWeek.value - 1
    val daysInMonth = month.lengthOfMonth()
    Column(Modifier.fillMaxWidth().testTag("date-picker-month-$month")) {
        repeat(6) { row ->
            Row(Modifier.fillMaxWidth().height(44.dp)) {
                repeat(7) { column ->
                    val day = row * 7 + column - firstDayOffset + 1
                    Box(
                        modifier = Modifier.weight(1f).height(44.dp),
                        contentAlignment = if (left) Alignment.CenterStart else Alignment.Center,
                    ) {
                        if (day in 1..daysInMonth) {
                            val date = month.atDay(day)
                            val selectedDay = date == selected
                            val isToday = date == today
                            Box(
                                modifier = Modifier
                                    .width(38.dp)
                                    .height(38.dp)
                                    .clip(CircleShape)
                                    .background(if (selectedDay) Blue else Color.Transparent)
                                    .then(
                                        if (isToday && !selectedDay) {
                                            Modifier.border(1.dp, Blue, CircleShape)
                                        } else {
                                            Modifier
                                        },
                                    )
                                    .clickable { onSelect(date) }
                                    .testTag("date-picker-day-$date"),
                                contentAlignment = Alignment.Center,
                            ) {
                                Text(
                                    day.toString(),
                                    color = if (selectedDay) qhAccentContentColor(Blue) else Ink,
                                    style = MaterialTheme.typography.bodyMedium,
                                    fontWeight = if (selectedDay) FontWeight.SemiBold else FontWeight.Normal,
                                )
                            }
                        }
                    }
                }
            }
        }
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun DatePickerYearMonthPanel(
    month: YearMonth,
    onMonthSelected: (YearMonth) -> Unit,
) {
    var year by remember(month.year) { mutableStateOf(month.year) }
    val years = remember { (1900..2100).toList() }
    val yearListState = rememberLazyListState(
        initialFirstVisibleItemIndex = (month.year - years.first()).coerceIn(0, years.lastIndex),
    )
    Column(
        modifier = Modifier.fillMaxWidth().testTag("date-picker-month-picker"),
        verticalArrangement = Arrangement.spacedBy(QhSpacing.sm),
    ) {
        Text("选择年月", color = Muted, style = MaterialTheme.typography.labelLarge)
        LazyRow(
            state = yearListState,
            modifier = Modifier.fillMaxWidth().height(56.dp).testTag("date-picker-year-list"),
            horizontalArrangement = Arrangement.spacedBy(QhSpacing.xs),
        ) {
            items(years, key = { it }) { itemYear ->
                QhChip(
                    label = "${itemYear}年",
                    selected = itemYear == year,
                    onClick = { year = itemYear },
                    modifier = Modifier.testTag("date-picker-year-$itemYear"),
                )
            }
        }
        Column(verticalArrangement = Arrangement.spacedBy(QhSpacing.xs)) {
            repeat(3) { row ->
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(QhSpacing.xs),
                ) {
                    repeat(4) { column ->
                        val itemMonth = row * 4 + column + 1
                        QhChip(
                            label = "${itemMonth}月",
                            selected = year == month.year && itemMonth == month.monthValue,
                            onClick = { onMonthSelected(YearMonth.of(year, itemMonth)) },
                            modifier = Modifier.weight(1f)
                                .testTag("date-picker-month-$itemMonth"),
                        )
                    }
                }
            }
        }
    }
}

@Composable
internal fun QhTimePickerDialog(
    initialHour: Int,
    initialMinute: Int,
    onSelect: (hour: Int, minute: Int) -> Unit,
    onDismiss: () -> Unit,
    title: String = "选择时间",
) = QhAppearanceScene("time") {
    var hour by remember { mutableStateOf(initialHour.coerceIn(0, 23)) }
    var minute by remember { mutableStateOf(initialMinute.coerceIn(0, 59)) }
    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(usePlatformDefaultWidth = false),
    ) {
        Surface(
            modifier = Modifier.fillMaxWidth(0.78f).clip(RoundedCornerShape(QhRadius.xl)),
            color = QinghuiSurface,
            shape = RoundedCornerShape(QhRadius.xl),
            tonalElevation = 0.dp,
        ) {
            Column(
                modifier = Modifier.padding(QhSpacing.lg),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(QhSpacing.md),
            ) {
                Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                    Text(
                        title,
                        modifier = Modifier.weight(1f),
                        color = Ink,
                        style = MaterialTheme.typography.titleLarge,
                    )
                    QhIconButton(onClick = onDismiss) {
                        QhIcon(QhIcons.Filled.Close, contentDescription = "关闭")
                    }
                }
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.Center,
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    QhWheelPicker(
                        values = (0..23).toList(),
                        initial = hour,
                        modifier = Modifier.width(86.dp).testTag("time-wheel-hour"),
                        onValueChange = { hour = it },
                    )
                    Text(
                        ":",
                        modifier = Modifier.padding(horizontal = QhSpacing.sm),
                        color = Ink,
                        style = MaterialTheme.typography.headlineMedium,
                    )
                    QhWheelPicker(
                        values = (0..59).toList(),
                        initial = minute,
                        modifier = Modifier.width(86.dp).testTag("time-wheel-minute"),
                        onValueChange = { minute = it },
                    )
                }
                Text(
                    "%02d:%02d".format(Locale.ROOT, hour, minute),
                    color = Blue,
                    style = MaterialTheme.typography.titleLarge,
                )
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.End,
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    QhTextButton(onClick = onDismiss) { Text("取消") }
                    QhButton(onClick = { onSelect(hour, minute) }) { Text("完成") }
                }
            }
        }
    }
}

@Composable
internal fun QhTimeRangePickerDialog(
    initialStartHour: Int,
    initialStartMinute: Int,
    initialEndHour: Int,
    initialEndMinute: Int,
    daySpan: Long = 0,
    onSelect: (startHour: Int, startMinute: Int, endHour: Int, endMinute: Int) -> Unit,
    onDismiss: () -> Unit,
) = QhAppearanceScene("time") {
    var startHour by remember { mutableStateOf(initialStartHour.coerceIn(0, 23)) }
    var startMinute by remember { mutableStateOf(initialStartMinute.coerceIn(0, 59)) }
    var endHour by remember { mutableStateOf(initialEndHour.coerceIn(0, 23)) }
    var endMinute by remember { mutableStateOf(initialEndMinute.coerceIn(0, 59)) }
    val startTotal = startHour * 60 + startMinute
    val endTotal = endHour * 60 + endMinute
    val duration = daySpan * 1440 + endTotal - startTotal
    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(usePlatformDefaultWidth = false),
    ) {
        Surface(
            modifier = Modifier.fillMaxWidth(0.9f).clip(RoundedCornerShape(QhRadius.xl))
                .testTag("time-range-dialog"),
            color = QinghuiSurface,
            shape = RoundedCornerShape(QhRadius.xl),
            tonalElevation = 0.dp,
        ) {
            Column(
                modifier = Modifier.padding(QhSpacing.lg),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(QhSpacing.sm),
            ) {
                Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                    Text(
                        "选择时间段",
                        modifier = Modifier.weight(1f),
                        color = Ink,
                        style = MaterialTheme.typography.titleLarge,
                    )
                    QhIconButton(onClick = onDismiss) {
                        QhIcon(QhIcons.Filled.Close, contentDescription = "关闭")
                    }
                }
                TimeRangeRow(
                    label = "开始",
                    hour = startHour,
                    minute = startMinute,
                    tag = "time-range-start",
                    onHourChange = { startHour = it },
                    onMinuteChange = { startMinute = it },
                )
                TimeRangeRow(
                    label = "结束",
                    hour = endHour,
                    minute = endMinute,
                    tag = "time-range-end",
                    onHourChange = { endHour = it },
                    onMinuteChange = { endMinute = it },
                )
                Text(
                    if (duration > 0) {
                        "%02d:%02d - %02d:%02d · %d小时%d分钟".format(
                            Locale.ROOT,
                            startHour,
                            startMinute,
                            endHour,
                            endMinute,
                            duration / 60,
                            duration % 60,
                        )
                    } else {
                        "结束时间需晚于开始时间"
                    },
                    color = if (duration > 0) Blue else Muted,
                    style = MaterialTheme.typography.titleMedium,
                )
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.End,
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    QhTextButton(onClick = onDismiss) { Text("取消") }
                    QhButton(
                        enabled = duration > 0,
                        onClick = { onSelect(startHour, startMinute, endHour, endMinute) },
                    ) { Text("完成") }
                }
            }
        }
    }
}

@Composable
private fun TimeRangeRow(
    label: String,
    hour: Int,
    minute: Int,
    tag: String,
    onHourChange: (Int) -> Unit,
    onMinuteChange: (Int) -> Unit,
) {
    Column(horizontalAlignment = Alignment.CenterHorizontally) {
        Text(label, color = MutedStrong, style = MaterialTheme.typography.labelLarge)
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.Center,
            verticalAlignment = Alignment.CenterVertically,
        ) {
            QhWheelPicker(
                values = (0..23).toList(),
                initial = hour,
                modifier = Modifier.width(58.dp).testTag("$tag-hour"),
                onValueChange = onHourChange,
            )
            Text(
                ":",
                modifier = Modifier.padding(horizontal = QhSpacing.xs),
                color = Ink,
                style = MaterialTheme.typography.headlineSmall,
            )
            QhWheelPicker(
                values = (0..59).toList(),
                initial = minute,
                modifier = Modifier.width(58.dp).testTag("$tag-minute"),
                onValueChange = onMinuteChange,
            )
        }
    }
}

@Composable
internal fun QhWheelPicker(
    values: List<Int>,
    initial: Int,
    onValueChange: (Int) -> Unit,
    modifier: Modifier = Modifier,
) {
    val style = qhStyle(QhRole.Time)
    val itemHeight = style.space(48.dp).coerceAtLeast(QhControl.minTouch)
    val viewport = itemHeight * 5
    val initialPage = values.indexOf(initial).coerceAtLeast(0)
    val cycleCount = 2001
    val pageCount = values.size * cycleCount
    val centeredPage = values.size * (cycleCount / 2) + initialPage
    val state = rememberPagerState(initialPage = centeredPage) { pageCount }
    LaunchedEffect(state.currentPage) {
        values.getOrNull(state.currentPage % values.size)?.let(onValueChange)
    }
    Box(
        modifier = modifier.height(viewport),
        contentAlignment = Alignment.Center,
    ) {
        Box(
            Modifier.fillMaxWidth().height(itemHeight).clip(style.shape(QhRadius.md))
                .background(style.accent?.soft ?: BlueSoft.copy(alpha = 0.7f)),
        )
        VerticalPager(
            state = state,
            modifier = Modifier.fillMaxSize(),
            contentPadding = PaddingValues(vertical = (viewport - itemHeight) / 2),
            pageSize = PageSize.Fixed(itemHeight),
            pageSpacing = 0.dp,
            beyondViewportPageCount = 1,
            flingBehavior = PagerDefaults.flingBehavior(
                state,
                pagerSnapDistance = PagerSnapDistance.atMost(values.size.coerceIn(24, 64)),
            ),
        ) { page ->
            val valueIndex = page % values.size
            Box(Modifier.fillMaxWidth().height(itemHeight), contentAlignment = Alignment.Center) {
                Text(
                    values.getOrNull(valueIndex)?.toString()?.padStart(2, '0').orEmpty(),
                    color = if (page == state.currentPage) style.accent?.emphasis ?: Ink else Ink,
                    style = MaterialTheme.typography.titleMedium,
                )
            }
        }
    }
}

package com.qinghui.tasks.design

import com.qinghui.tasks.appearance.qhOrder
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.qinghui.tasks.CalendarMonthStyle
import com.qinghui.tasks.CalendarViewMode
import com.qinghui.tasks.Ink
import com.qinghui.tasks.Muted
import com.qinghui.tasks.interaction.QhControlPolicy
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.util.Locale

@Composable
internal fun QhCalendarPageHeader(
    selectedDate: String,
    calendarViewMode: CalendarViewMode,
    calendarMonthStyle: CalendarMonthStyle,
    calendarWeekGrid: Boolean,
    pendingCount: Int,
    searchOpen: Boolean,
    filterActive: Boolean,
    onPrevious: () -> Unit,
    onNext: () -> Unit,
    onToday: () -> Unit,
    onPickDate: () -> Unit,
    onOpenFilter: () -> Unit,
    onSelectMode: (CalendarViewMode) -> Unit,
    onSelectMonthStyle: (CalendarMonthStyle) -> Unit,
    onToggleWeekGrid: () -> Unit,
    onOpenDrawer: () -> Unit,
    onToggleSearch: () -> Unit,
    searchContent: @Composable () -> Unit = {},
) {
    val largeFont = LocalDensity.current.fontScale >= QhControlPolicy.largeFontScale
    val title = if (largeFont) {
        compactCalendarPageTitle(selectedDate, calendarViewMode)
    } else {
        calendarPageTitle(selectedDate, calendarViewMode)
    }
    val inlineSummary = calendarViewMode != CalendarViewMode.Month ||
        qhOrder("calendar", listOf("summary", "grid")).first() == "summary"
    val subtitle = if (largeFont) {
        "${calendarViewMode.title}视图 · $pendingCount 项"
    } else {
        "${calendarViewMode.title}视图 · $pendingCount 项待完成"
    }
    QhPageHeader(modifier = Modifier.testTag("calendar-page-header")) {
        if (largeFont) {
            Row(
                modifier = Modifier.fillMaxWidth().heightIn(min = 56.dp).padding(horizontal = 4.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                QhIconButton(onClick = onOpenDrawer) {
                    QhIcon(
                        QhIcons.Filled.Menu,
                        contentDescription = "打开清单导航",
                        tint = Ink,
                    )
                }
                QhIconButton(onClick = onPrevious, enabled = !searchOpen) {
                    QhIcon(
                        QhIcons.Filled.ChevronLeft,
                        contentDescription = "上一个时间段",
                        tint = Ink,
                    )
                }
                Text(
                    title,
                    modifier = Modifier.weight(1f),
                    color = qhTopTitleColor(),
                    style = MaterialTheme.typography.headlineSmall,
                    maxLines = if (calendarViewMode == CalendarViewMode.Week) 2 else 1,
                    overflow = TextOverflow.Clip,
                    textAlign = qhTopTitleAlign(),
                )
                QhIconButton(onClick = onNext, enabled = !searchOpen) {
                    QhIcon(
                        QhIcons.Filled.ChevronRight,
                        contentDescription = "下一个时间段",
                        tint = Ink,
                    )
                }
            }
            Row(
                modifier = Modifier.fillMaxWidth().heightIn(min = 48.dp).padding(start = 20.dp, end = 4.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                if (inlineSummary) Text(
                    subtitle,
                    modifier = Modifier.weight(1f),
                    color = Muted,
                    style = MaterialTheme.typography.labelMedium,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
                QhCalendarOverflowMenu(
                    calendarViewMode = calendarViewMode,
                    calendarMonthStyle = calendarMonthStyle,
                    calendarWeekGrid = calendarWeekGrid,
                    searchOpen = searchOpen,
                    filterActive = filterActive,
                    onToday = onToday,
                    onPickDate = onPickDate,
                    onToggleSearch = onToggleSearch,
                    onOpenFilter = onOpenFilter,
                    onSelectMode = onSelectMode,
                    onSelectMonthStyle = onSelectMonthStyle,
                    onToggleWeekGrid = onToggleWeekGrid,
                )
            }
        } else {
            Row(
                modifier = Modifier.fillMaxWidth().heightIn(min = 64.dp).padding(horizontal = 4.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                QhIconButton(onClick = onOpenDrawer) {
                    QhIcon(
                        QhIcons.Filled.Menu,
                        contentDescription = "打开清单导航",
                        tint = Ink,
                    )
                }
                QhIconButton(onClick = onPrevious, enabled = !searchOpen) {
                    QhIcon(
                        QhIcons.Filled.ChevronLeft,
                        contentDescription = "上一个时间段",
                        tint = Ink,
                    )
                }
                Column(Modifier.weight(1f)) {
                    Text(
                        title,
                        color = qhTopTitleColor(),
                        modifier = Modifier.fillMaxWidth(),
                        textAlign = qhTopTitleAlign(),
                        style = MaterialTheme.typography.headlineSmall,
                        maxLines = if (calendarViewMode == CalendarViewMode.Week) 2 else 1,
                        overflow = TextOverflow.Clip,
                    )
                    if (inlineSummary) Text(
                        subtitle,
                        color = Muted,
                        style = MaterialTheme.typography.labelMedium,
                    )
                }
                QhIconButton(onClick = onNext, enabled = !searchOpen) {
                    QhIcon(
                        QhIcons.Filled.ChevronRight,
                        contentDescription = "下一个时间段",
                        tint = Ink,
                    )
                }
                QhCalendarOverflowMenu(
                    calendarViewMode = calendarViewMode,
                    calendarMonthStyle = calendarMonthStyle,
                    calendarWeekGrid = calendarWeekGrid,
                    searchOpen = searchOpen,
                    filterActive = filterActive,
                    onToday = onToday,
                    onPickDate = onPickDate,
                    onToggleSearch = onToggleSearch,
                    onOpenFilter = onOpenFilter,
                    onSelectMode = onSelectMode,
                    onSelectMonthStyle = onSelectMonthStyle,
                    onToggleWeekGrid = onToggleWeekGrid,
                )
            }
        }
        if (searchOpen) searchContent()
    }
}

private fun calendarPageTitle(selectedDate: String, mode: CalendarViewMode): String {
    val selected = runCatching { LocalDate.parse(selectedDate) }.getOrElse { LocalDate.now() }
    return when (mode) {
        CalendarViewMode.Month -> selected.format(DateTimeFormatter.ofPattern("yyyy年M月", Locale.CHINA))
        CalendarViewMode.Year -> "${selected.year}年"
        CalendarViewMode.Week -> {
            val start = selected.minusDays((selected.dayOfWeek.value - 1).toLong())
            "${start.format(DateTimeFormatter.ofPattern("M月d日", Locale.CHINA))} – " +
                start.plusDays(6).format(DateTimeFormatter.ofPattern("M月d日", Locale.CHINA))
        }
        CalendarViewMode.ThreeDay -> "${selected.format(DateTimeFormatter.ofPattern("M月d日", Locale.CHINA))} · 三日"
        CalendarViewMode.Day -> selected.format(DateTimeFormatter.ofPattern("M月d日 EEEE", Locale.CHINA))
        CalendarViewMode.List -> "${selected.format(DateTimeFormatter.ofPattern("M月d日", Locale.CHINA))} 起"
    }
}

private fun compactCalendarPageTitle(selectedDate: String, mode: CalendarViewMode): String {
    val selected = runCatching { LocalDate.parse(selectedDate) }.getOrElse { LocalDate.now() }
    return when (mode) {
        CalendarViewMode.Month -> "%d.%02d".format(selected.year, selected.monthValue)
        CalendarViewMode.Year -> selected.year.toString()
        CalendarViewMode.Week -> {
            val start = selected.minusDays((selected.dayOfWeek.value - 1).toLong())
            val end = start.plusDays(6)
            "${start.monthValue}.${start.dayOfMonth}–${end.monthValue}.${end.dayOfMonth}"
        }
        CalendarViewMode.ThreeDay -> "${selected.monthValue}.${selected.dayOfMonth} · 3日"
        CalendarViewMode.Day -> "${selected.monthValue}月${selected.dayOfMonth}日"
        CalendarViewMode.List -> "${selected.monthValue}月${selected.dayOfMonth}日"
    }
}

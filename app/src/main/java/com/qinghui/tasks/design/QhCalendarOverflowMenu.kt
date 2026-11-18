package com.qinghui.tasks.design

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.unit.dp
import com.qinghui.tasks.Blue
import com.qinghui.tasks.CalendarMonthStyle
import com.qinghui.tasks.CalendarViewMode
import com.qinghui.tasks.Ink
import com.qinghui.tasks.Muted

@Composable
internal fun QhCalendarOverflowMenu(
    calendarViewMode: CalendarViewMode,
    calendarMonthStyle: CalendarMonthStyle,
    calendarWeekGrid: Boolean,
    searchOpen: Boolean,
    filterActive: Boolean,
    onToday: () -> Unit,
    onPickDate: () -> Unit,
    onToggleSearch: () -> Unit,
    onOpenFilter: () -> Unit,
    onSelectMode: (CalendarViewMode) -> Unit,
    onSelectMonthStyle: (CalendarMonthStyle) -> Unit,
    onToggleWeekGrid: () -> Unit,
    enabled: Boolean = true,
) {
    var menuExpanded by rememberSaveable { mutableStateOf(false) }
    Box {
        QhIconButton(
            onClick = { menuExpanded = true },
            enabled = enabled,
            modifier = Modifier.testTag("calendar-overflow-menu"),
        ) {
            QhIcon(
                QhIcons.Filled.MoreVert,
                contentDescription = if (filterActive) "日历视图与更多，筛选已启用" else "日历视图与更多",
                tint = Ink,
            )
        }
        if (filterActive && !searchOpen) {
            Box(
                Modifier
                    .align(Alignment.TopEnd)
                    .padding(top = 8.dp, end = 8.dp)
                    .size(7.dp)
                    .background(Blue, CircleShape)
                    .testTag("calendar-filter-active-indicator"),
            )
        }
        QhDropdownMenu(
            expanded = menuExpanded,
            onDismissRequest = { menuExpanded = false },
        ) {
            QhDropdownMenuItem(
                text = { Text("回到今天") },
                enabled = enabled,
                onClick = { menuExpanded = false; onToday() },
            )
            QhDropdownMenuItem(
                text = { Text("选择日期") },
                enabled = enabled,
                onClick = { menuExpanded = false; onPickDate() },
            )
            QhDropdownMenuItem(
                text = { Text(if (searchOpen) "关闭搜索" else "搜索任务") },
                enabled = enabled,
                onClick = { menuExpanded = false; onToggleSearch() },
            )
            if (!searchOpen) {
                QhDropdownMenuItem(
                    text = { Text("筛选") },
                    modifier = Modifier.testTag("calendar-filter-menu-item"),
                    enabled = enabled,
                    onClick = {
                        menuExpanded = false
                        onOpenFilter()
                    },
                )
            }
            QhHorizontalDivider()
            CalendarViewMode.entries.forEach { mode ->
                QhDropdownMenuItem(
                    text = {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Text("${mode.title}视图", modifier = Modifier.weight(1f))
                            if (calendarViewMode == mode) {
                                QhIcon(
                                    QhIcons.Filled.Check,
                                    contentDescription = null,
                                    tint = Blue,
                                    modifier = Modifier.size(17.dp),
                                )
                            }
                        }
                    },
                    enabled = enabled,
                    onClick = { menuExpanded = false; onSelectMode(mode) },
                )
            }
            if (calendarViewMode == CalendarViewMode.Month) {
                QhHorizontalDivider()
                Text(
                    "月历显示",
                    modifier = Modifier.padding(horizontal = 16.dp, vertical = 8.dp),
                    color = Muted,
                    style = MaterialTheme.typography.labelMedium,
                )
                CalendarMonthStyle.entries.forEach { style ->
                    QhDropdownMenuItem(
                        text = {
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                Text(
                                    if (style == CalendarMonthStyle.Compact) "简约月历" else "日程月历",
                                    modifier = Modifier.weight(1f),
                                )
                                if (calendarMonthStyle == style) {
                                    QhIcon(
                                        QhIcons.Filled.Check,
                                        contentDescription = null,
                                        tint = Blue,
                                        modifier = Modifier.size(17.dp),
                                    )
                                }
                            }
                        },
                        enabled = enabled,
                        onClick = {
                            menuExpanded = false
                            onSelectMonthStyle(style)
                        },
                    )
                }
            }
            if (calendarViewMode == CalendarViewMode.Week) {
                QhHorizontalDivider()
                QhDropdownMenuItem(
                    text = { Text(if (calendarWeekGrid) "切换到周列表" else "切换到周网格") },
                    enabled = enabled,
                    onClick = {
                        menuExpanded = false
                        onToggleWeekGrid()
                    },
                )
            }
        }
    }
}

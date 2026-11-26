package com.qinghui.tasks.design

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.unit.dp
import com.qinghui.tasks.Blue
import com.qinghui.tasks.CalendarMonthStyle
import com.qinghui.tasks.CalendarViewMode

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
) {
    val showFilterIndicator = filterActive && !searchOpen
    QhMenu(
        buttonDescription = if (showFilterIndicator) "日历视图与更多，筛选已启用" else "日历视图与更多",
        modifier = Modifier.testTag("calendar-overflow-menu"),
        sections = listOf(
            QhMenuSection(
                buildList {
                    if (!searchOpen) {
                        add(QhMenuOption("回到今天", QhIcons.Filled.Today, onClick = onToday))
                        add(QhMenuOption("选择日期", QhIcons.Filled.CalendarMonth, opensPanel = true, onClick = onPickDate))
                    }
                    add(
                        QhMenuOption(
                            label = if (searchOpen) "关闭搜索" else "搜索任务",
                            icon = if (searchOpen) QhIcons.Filled.Close else QhIcons.Filled.Search,
                            opensPanel = !searchOpen,
                            onClick = onToggleSearch,
                        ),
                    )
                    if (!searchOpen) {
                        add(
                            QhMenuOption(
                                label = "筛选",
                                icon = QhIcons.Filled.FilterAlt,
                                value = "已启用".takeIf { filterActive },
                                opensPanel = true,
                                modifier = Modifier.testTag("calendar-filter-menu-item"),
                                onClick = onOpenFilter,
                            ),
                        )
                    }
                },
            ),
        ),
        submenu = if (searchOpen) null else QhMenuSubmenu(
            label = "视图与显示",
            icon = QhIcons.Filled.Tune,
            value = "${calendarViewMode.title}视图",
            sections = buildList {
                add(
                    QhMenuSection(
                        CalendarViewMode.entries.map { mode ->
                            QhMenuOption("${mode.title}视图", selected = mode == calendarViewMode) { onSelectMode(mode) }
                        },
                    ),
                )
                when (calendarViewMode) {
                    CalendarViewMode.Month -> add(
                        QhMenuSection(
                            title = "月历显示",
                            options = CalendarMonthStyle.entries.map { style ->
                                QhMenuOption("${style.title}月历", selected = style == calendarMonthStyle) {
                                    onSelectMonthStyle(style)
                                }
                            },
                        ),
                    )
                    CalendarViewMode.Week -> add(
                        QhMenuSection(
                            title = "周显示",
                            options = listOf(
                                QhMenuOption("周网格", selected = calendarWeekGrid) {
                                    if (!calendarWeekGrid) onToggleWeekGrid()
                                },
                                QhMenuOption("周列表", selected = !calendarWeekGrid) {
                                    if (calendarWeekGrid) onToggleWeekGrid()
                                },
                            ),
                        ),
                    )
                    else -> Unit
                }
            },
        ),
    ) {
        if (showFilterIndicator) {
            Box(
                Modifier
                    .align(Alignment.TopEnd)
                    .padding(top = 8.dp, end = 8.dp)
                    .size(7.dp)
                    .background(Blue, CircleShape)
                    .testTag("calendar-filter-active-indicator"),
            )
        }
    }
}

package com.qinghui.tasks

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import com.qinghui.tasks.design.QhIcons as Icons
import com.qinghui.tasks.design.QhDropdownMenu
import com.qinghui.tasks.design.QhDropdownMenuItem
import com.qinghui.tasks.design.QhPageHeader
import com.qinghui.tasks.design.QhIcon as Icon
import com.qinghui.tasks.design.QhIconButton as IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskKanbanStatus

@Composable
internal fun MatrixPageHeader(
    tasks: List<Task>,
    query: String,
    searchOpen: Boolean,
    filterActive: Boolean,
    onOpenDrawer: () -> Unit,
    onToggleSearch: () -> Unit,
    onQueryChange: (String) -> Unit,
    onOpenFilter: () -> Unit,
) {
    val currentSearchOpen = searchOpen && LocalMainPageActive.current
    var menuExpanded by remember { mutableStateOf(false) }
    QhPageHeader {
        Row(
            modifier = Modifier.fillMaxWidth().heightIn(min = 64.dp).padding(start = 4.dp, end = 8.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            IconButton(onClick = onOpenDrawer) {
                Icon(Icons.Filled.Menu, contentDescription = "打开清单导航", tint = Ink)
            }
            Column(Modifier.weight(1f)) {
                Text("矩阵", color = Ink, style = MaterialTheme.typography.headlineSmall)
                Text(
                    "${tasks.size} 项待整理 · 高/中优先级重要 · 3 天内到期紧急",
                    color = Muted,
                    style = MaterialTheme.typography.labelMedium,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
            IconButton(onClick = onToggleSearch) {
                Icon(if (currentSearchOpen) Icons.Filled.Close else Icons.Filled.Search, contentDescription = "搜索", tint = Ink)
            }
            if (!currentSearchOpen) {
                Box {
                    IconButton(
                        onClick = { menuExpanded = true },
                        modifier = Modifier.testTag("matrix-overflow-menu"),
                    ) {
                        Icon(
                            Icons.Filled.MoreVert,
                            contentDescription = if (filterActive) "矩阵更多，筛选已启用" else "矩阵更多",
                            tint = Ink,
                        )
                    }
                    if (filterActive) {
                        Box(
                            Modifier
                                .align(Alignment.TopEnd)
                                .padding(top = 8.dp, end = 8.dp)
                                .size(7.dp)
                                .background(Blue, CircleShape)
                                .testTag("matrix-filter-active-indicator"),
                        )
                    }
                    QhDropdownMenu(
                        expanded = menuExpanded,
                        onDismissRequest = { menuExpanded = false },
                    ) {
                        QhDropdownMenuItem(
                            text = { Text("筛选") },
                            modifier = Modifier.testTag("matrix-filter-menu-item"),
                            onClick = {
                                menuExpanded = false
                                onOpenFilter()
                            },
                        )
                    }
                }
            }
        }
        if (currentSearchOpen) {
            HeaderSearchField(query = query, onQueryChange = onQueryChange)
        }
    }
}

@Composable
internal fun kanbanStatusColor(status: String, statuses: List<TaskKanbanStatus>, projectId: String): Color {
    val id = status.ifBlank { "doing" }
    val raw = statusesForProject(statuses, projectId).firstOrNull { it.id == id }?.color ?: if (id == "abandoned") "#7F8C8D" else "#5479D4"
    return runCatching { Color(android.graphics.Color.parseColor(raw)) }.getOrDefault(Blue)
}

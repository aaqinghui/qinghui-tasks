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
import androidx.compose.foundation.shape.RoundedCornerShape
import com.qinghui.tasks.design.QhIcons as Icons
import com.qinghui.tasks.design.QhPageHeader
import com.qinghui.tasks.design.QhRadius
import com.qinghui.tasks.design.qhReadableContentColor
import com.qinghui.tasks.design.QhIcon as Icon
import com.qinghui.tasks.design.QhIconButton as IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.qinghui.tasks.design.qhTopTitleAlign
import com.qinghui.tasks.design.qhTopTitleColor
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
    onGlobalSearch: (() -> Unit)? = null,
) {
    QhPageHeader {
        Row(
            modifier = Modifier.fillMaxWidth().heightIn(min = 64.dp).padding(start = 4.dp, end = 8.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            IconButton(onClick = onOpenDrawer) {
                Icon(Icons.Filled.Menu, contentDescription = "打开清单导航", tint = Ink)
            }
            Column(Modifier.weight(1f)) {
                Text("矩阵", Modifier.fillMaxWidth(), color = qhTopTitleColor(), textAlign = qhTopTitleAlign(), style = MaterialTheme.typography.headlineSmall)
                Text(
                    "${tasks.size} 项待整理 · 高/中优先级重要 · 3 天内到期紧急",
                    color = Muted,
                    style = MaterialTheme.typography.labelMedium,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
            IconButton(onClick = onToggleSearch) {
                Icon(
                    if (searchOpen) Icons.Filled.Close else Icons.Filled.Search,
                    contentDescription = if (searchOpen) "关闭搜索" else "搜索任务",
                    tint = Ink,
                )
            }
            if (!searchOpen) {
                Box {
                    val tint = if (filterActive) qhReadableContentColor(Blue, BlueSoft) else Ink
                    IconButton(
                        onClick = onOpenFilter,
                        modifier = Modifier
                            .testTag("matrix-filter-button")
                            .then(
                                if (filterActive) Modifier.background(BlueSoft, RoundedCornerShape(QhRadius.md))
                                else Modifier,
                            ),
                    ) {
                        Icon(
                            Icons.Filled.FilterAlt,
                            contentDescription = if (filterActive) "矩阵筛选，已启用" else "矩阵筛选",
                            tint = tint,
                        )
                    }
                    if (filterActive) {
                        Box(
                            Modifier
                                .align(Alignment.TopEnd)
                                .padding(top = 8.dp, end = 8.dp)
                                .size(7.dp)
                                .background(tint, CircleShape)
                                .testTag("matrix-filter-active-indicator"),
                        )
                    }
                }
            }
        }
        if (searchOpen) {
            SearchInputAndScope(query, false, onQueryChange, onGlobalSearch?.let { action -> { all -> if (all) action() } })
        }
    }
}

@Composable
internal fun kanbanStatusColor(status: String, statuses: List<TaskKanbanStatus>, projectId: String): Color {
    val id = status.ifBlank { "doing" }
    val raw = statusesForProject(statuses, projectId).firstOrNull { it.id == id }?.color ?: if (id == "abandoned") "#7F8C8D" else "#5479D4"
    return runCatching { Color(android.graphics.Color.parseColor(raw)) }.getOrDefault(Blue)
}

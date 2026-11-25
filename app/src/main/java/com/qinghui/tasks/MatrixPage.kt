package com.qinghui.tasks

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import com.qinghui.tasks.design.QhIcons as Icons
import com.qinghui.tasks.design.QhCalendarFilterStrip
import com.qinghui.tasks.design.QhPageHeader
import com.qinghui.tasks.design.QhIcon as Icon
import com.qinghui.tasks.design.QhIconButton as IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskCategory
import com.qinghui.tasks.data.TaskKanbanStatus
import com.qinghui.tasks.data.TaskProject

@Composable
internal fun MatrixPageHeader(
    tasks: List<Task>,
    categories: List<TaskCategory>,
    projects: List<TaskProject>,
    selectedCategoryIds: Set<String>,
    selectedProjectId: String,
    selectedTagId: String,
    query: String,
    searchOpen: Boolean,
    onOpenDrawer: () -> Unit,
    onToggleSearch: () -> Unit,
    onQueryChange: (String) -> Unit,
    onToggleCategory: (String) -> Unit,
    onClearCategories: () -> Unit,
    onSelectProject: (String) -> Unit,
    onSelectTag: (String) -> Unit,
) {
    val currentSearchOpen = searchOpen && LocalMainPageActive.current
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
        }
        if (currentSearchOpen) {
            HeaderSearchField(query = query, onQueryChange = onQueryChange)
        }
        if (query.isBlank()) {
            QhCalendarFilterStrip(
                categories = categories,
                projects = projects,
                selectedCategoryIds = selectedCategoryIds,
                selectedProjectId = selectedProjectId,
                selectedTagId = selectedTagId,
                onToggleCategory = onToggleCategory,
                onClearCategories = onClearCategories,
                onSelectProject = onSelectProject,
                onSelectTag = onSelectTag,
            )
        }
    }
}

@Composable
internal fun kanbanStatusColor(status: String, statuses: List<TaskKanbanStatus>, projectId: String): Color {
    val id = status.ifBlank { "doing" }
    val raw = statusesForProject(statuses, projectId).firstOrNull { it.id == id }?.color ?: if (id == "abandoned") "#7F8C8D" else "#5479D4"
    return runCatching { Color(android.graphics.Color.parseColor(raw)) }.getOrDefault(Blue)
}

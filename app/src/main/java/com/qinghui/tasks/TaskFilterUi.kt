package com.qinghui.tasks

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.DeleteOutline
import androidx.compose.material.icons.filled.Tune
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.FilterChip
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.qinghui.tasks.data.SavedTaskFilter
import com.qinghui.tasks.data.TaskCategory
import com.qinghui.tasks.data.TaskFilterCriteria
import com.qinghui.tasks.data.TaskFilterDateScope
import com.qinghui.tasks.data.TaskPriority
import com.qinghui.tasks.data.TaskProject

@Composable
internal fun TaskFilterRail(
    summary: String,
    filterActive: Boolean,
    onOpenFilter: () -> Unit,
) {
    Row(
        modifier = Modifier.fillMaxWidth().heightIn(min = 46.dp),
        horizontalArrangement = Arrangement.spacedBy(8.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Spacer(Modifier.width(12.dp))
        Box {
            FilterChip(
                selected = filterActive,
                onClick = onOpenFilter,
                label = { Text("筛选") },
                leadingIcon = {
                    Icon(Icons.Filled.Tune, contentDescription = null, modifier = Modifier.size(16.dp))
                },
            )
        }
        Text(
            summary,
            color = MutedStrong,
            style = MaterialTheme.typography.labelMedium,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.weight(1f).padding(end = 12.dp),
        )
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun TaskFilterSheet(
    criteria: TaskFilterCriteria,
    activeFilter: SavedTaskFilter?,
    projects: List<TaskProject>,
    categories: List<TaskCategory>,
    tagOptions: List<Pair<String, String>>,
    showSave: Boolean,
    onDismiss: () -> Unit,
    onApply: (TaskFilterCriteria) -> Unit,
    onSave: (String, TaskFilterCriteria) -> Unit,
    onDelete: (() -> Unit)?,
) {
    var projectId by rememberSaveable(criteria) { mutableStateOf(criteria.projectId) }
    var categoryId by rememberSaveable(criteria) { mutableStateOf(criteria.categoryId) }
    var tagId by rememberSaveable(criteria) { mutableStateOf(criteria.tagId) }
    var priority by rememberSaveable(criteria) { mutableStateOf(criteria.priority) }
    var dateScope by rememberSaveable(criteria) { mutableStateOf(criteria.dateScope) }
    var includeCompleted by rememberSaveable(criteria) { mutableStateOf(criteria.includeCompleted) }
    var name by rememberSaveable(criteria, activeFilter?.id) { mutableStateOf(activeFilter?.name.orEmpty()) }
    var confirmDelete by remember { mutableStateOf(false) }
    fun currentCriteria() = TaskFilterCriteria(
        projectId = projectId,
        categoryId = categoryId,
        tagId = tagId,
        priority = priority,
        dateScope = dateScope,
        includeCompleted = includeCompleted,
    )

    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(usePlatformDefaultWidth = false),
    ) {
        Box(
            Modifier.fillMaxSize().background(Color.Black.copy(alpha = 0.28f)),
            contentAlignment = Alignment.BottomCenter,
        ) {
            Surface(
                Modifier.fillMaxWidth().fillMaxHeight(0.84f).imePadding(),
                shape = RoundedCornerShape(topStart = 28.dp, topEnd = 28.dp),
                color = themeTintedSurface(0.5f),
                tonalElevation = 0.dp,
            ) {
                Column(Modifier.fillMaxSize()) {
                    Box(Modifier.fillMaxWidth().padding(top = 8.dp, bottom = 2.dp), contentAlignment = Alignment.Center) {
                        Box(Modifier.width(36.dp).height(4.dp).background(Line, RoundedCornerShape(2.dp)))
                    }
                    Row(
                        Modifier.fillMaxWidth().padding(start = 20.dp, end = 8.dp, top = 2.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Text("筛选任务", modifier = Modifier.weight(1f), color = Ink, style = MaterialTheme.typography.titleLarge)
                        if (onDelete != null) {
                            IconButton(onClick = { confirmDelete = true }) {
                                Icon(Icons.Filled.DeleteOutline, contentDescription = "删除筛选器", tint = HighRed)
                            }
                        }
                        IconButton(onClick = onDismiss) {
                            Icon(Icons.Filled.Close, contentDescription = "关闭筛选", tint = MutedStrong)
                        }
                    }
                    HorizontalDivider(color = Line)
                    Column(
                        Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(horizontal = 20.dp, vertical = 10.dp),
                        verticalArrangement = Arrangement.spacedBy(14.dp),
                    ) {
                        if (showSave) {
                            OutlinedTextField(
                                value = name,
                                onValueChange = { name = it.take(40) },
                                label = { Text("筛选器名称") },
                                singleLine = true,
                                shape = RoundedCornerShape(14.dp),
                                modifier = Modifier.fillMaxWidth(),
                            )
                        }
                        FilterSection("清单") {
                            CategoryChip("全部", projectId == "全部") { projectId = "全部" }
                            projects.filterNot { it.archived }.forEach { project ->
                                CategoryChip(projectDisplayName(project), projectId == project.id) { projectId = project.id }
                            }
                        }
                        FilterSection("分类") {
                            CategoryChip("全部", categoryId == "全部") { categoryId = "全部" }
                            categories.forEach { category ->
                                CategoryChip(category.name, categoryId == category.id) { categoryId = category.id }
                            }
                        }
                        FilterSection("标签") {
                            CategoryChip("全部", tagId == "全部") { tagId = "全部" }
                            tagOptions.forEach { (id, label) ->
                                CategoryChip("#$label", tagId == id) { tagId = id }
                            }
                        }
                        FilterSection("优先级") {
                            CategoryChip("全部", priority == "全部") { priority = "全部" }
                            TaskPriority.entries.forEach { item ->
                                CategoryChip(item.label, priority == item.wireValue) { priority = item.wireValue }
                            }
                        }
                        FilterSection("日期") {
                            CategoryChip("全部", dateScope == TaskFilterDateScope.All) {
                                dateScope = TaskFilterDateScope.All
                            }
                            TaskFilterDateScope.entries.filterNot { it == TaskFilterDateScope.All }.forEach { scope ->
                                CategoryChip(scope.title, dateScope == scope) { dateScope = scope }
                            }
                        }
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Column(Modifier.weight(1f)) {
                                Text("显示已完成", color = Ink, style = MaterialTheme.typography.titleSmall)
                                Text("默认只显示未完成任务", color = Muted, style = MaterialTheme.typography.bodySmall)
                            }
                            Switch(checked = includeCompleted, onCheckedChange = { includeCompleted = it })
                        }
                    }
                    HorizontalDivider(color = Line)
                    Row(
                        Modifier.fillMaxWidth().padding(horizontal = 12.dp, vertical = 8.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(4.dp),
                    ) {
                        TextButton(onClick = {
                            projectId = "全部"
                            categoryId = "全部"
                            tagId = "全部"
                            priority = "全部"
                            dateScope = TaskFilterDateScope.All
                            includeCompleted = false
                        }) { Text("重置") }
                        Spacer(Modifier.weight(1f))
                        if (showSave) {
                            TextButton(onClick = onDismiss) { Text("取消") }
                            Button(
                                enabled = name.isNotBlank(),
                                onClick = { onSave(name.trim(), currentCriteria()) },
                            ) { Text("保存筛选器") }
                        } else {
                            TextButton(onClick = onDismiss) { Text("取消") }
                            Button(onClick = { onApply(currentCriteria()) }) { Text("应用") }
                        }
                    }
                }
            }
        }
    }
    if (confirmDelete && onDelete != null) {
        AlertDialog(
            onDismissRequest = { confirmDelete = false },
            title = { Text("删除筛选器？") },
            text = { Text("将删除“${activeFilter?.name.orEmpty()}”，并把删除同步到其他设备。") },
            confirmButton = {
                TextButton(onClick = {
                    confirmDelete = false
                    onDelete()
                }) { Text("删除", color = HighRed) }
            },
            dismissButton = { TextButton(onClick = { confirmDelete = false }) { Text("取消") } },
        )
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun FilterSection(title: String, content: @Composable () -> Unit) {
    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Text(title, color = MutedStrong, style = MaterialTheme.typography.labelLarge)
        FlowRow(
            horizontalArrangement = Arrangement.spacedBy(6.dp),
            verticalArrangement = Arrangement.spacedBy(4.dp),
        ) {
            content()
        }
    }
}

@Composable
internal fun TaskFilterManagerDialog(
    filters: List<SavedTaskFilter>,
    onDismiss: () -> Unit,
    onDelete: (SavedTaskFilter) -> Unit,
) {
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text("管理筛选器", fontWeight = FontWeight.Bold) },
        text = {
            if (filters.isEmpty()) {
                Text("还没有保存的筛选器。先点筛选按钮，设置条件后保存。", color = Muted)
            } else {
                Column(
                    modifier = Modifier.heightIn(max = 420.dp).verticalScroll(rememberScrollState()),
                    verticalArrangement = Arrangement.spacedBy(4.dp),
                ) {
                    filters.forEach { filter ->
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Text(filter.name, modifier = Modifier.weight(1f), color = Ink)
                            TextButton(onClick = { onDelete(filter) }) { Text("删除", color = HighRed) }
                        }
                        HorizontalDivider(color = Line)
                    }
                }
            }
        },
        confirmButton = { TextButton(onClick = onDismiss) { Text("完成") } },
    )
}

internal fun TaskFilterCriteria.summary(
    projects: List<TaskProject>,
    categories: List<TaskCategory>,
    tagOptions: List<Pair<String, String>>,
): String {
    if (this == TaskFilterCriteria()) return "全部任务"
    val parts = buildList {
        if (projectId != "全部") {
            add(projects.firstOrNull { it.id == projectId }?.let(::projectDisplayName) ?: projectId)
        }
        if (categoryId != "全部") add(categories.firstOrNull { it.id == categoryId }?.name ?: categoryId)
        if (tagId != "全部") add("#" + (tagOptions.firstOrNull { it.first == tagId }?.second ?: tagId))
        if (priority != "全部") {
            add(TaskPriority.entries.firstOrNull { it.wireValue == priority }?.label ?: priority)
        }
        if (dateScope != TaskFilterDateScope.All) add(dateScope.title)
    }
    return parts.joinToString(" · ").ifBlank { "全部任务" }
}

package com.qinghui.tasks

import com.qinghui.tasks.appearance.QhLayout
import com.qinghui.tasks.appearance.QhRole
import com.qinghui.tasks.appearance.qhLayout
import com.qinghui.tasks.appearance.qhStyle
import com.qinghui.tasks.design.QhFilterSection as FilterSection
import com.qinghui.tasks.design.QhFilterOption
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
import com.qinghui.tasks.design.QhIcons as Icons
import com.qinghui.tasks.design.QhButton as Button
import com.qinghui.tasks.design.QhConfirmDialog
import com.qinghui.tasks.design.QhFilterChip as FilterChip
import com.qinghui.tasks.design.QhHorizontalDivider as HorizontalDivider
import com.qinghui.tasks.design.QhIcon as Icon
import com.qinghui.tasks.design.QhIconButton as IconButton
import androidx.compose.material3.MaterialTheme
import com.qinghui.tasks.design.QhOutlinedTextField as OutlinedTextField
import androidx.compose.material3.Surface
import com.qinghui.tasks.design.QhSwitch as Switch
import androidx.compose.material3.Text
import com.qinghui.tasks.design.QhTextButton as TextButton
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
        FilterChip(
            selected = filterActive,
            onClick = onOpenFilter,
            label = { Text("筛选 · $summary", maxLines = 2, overflow = TextOverflow.Ellipsis) },
            leadingIcon = { Icon(Icons.Filled.Tune, contentDescription = null, modifier = Modifier.size(16.dp)) },
            modifier = Modifier.padding(end = 12.dp),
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
    inboxOnly: Boolean = false,
) {
    var projectId by rememberSaveable(criteria) { mutableStateOf(if (inboxOnly) "inbox" else criteria.projectId) }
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

    val sheet = qhStyle(QhRole.Sheet)
    val corner = sheet.corner(28.dp)
    val atTop = qhLayout(QhLayout.Actions) == "top"
    val actions: @Composable () -> Unit = {
        HorizontalDivider(color = Line)
        Row(
            Modifier.fillMaxWidth().padding(horizontal = 12.dp, vertical = 8.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(4.dp),
        ) {
            TextButton(onClick = {
                projectId = if (inboxOnly) "inbox" else "全部"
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
                shape = RoundedCornerShape(topStart = corner, topEnd = corner),
                color = sheet.accent?.soft ?: Surface,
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
                        Text(if (activeFilter != null) "编辑筛选器" else if (showSave) "新建筛选器" else "筛选任务", modifier = Modifier.weight(1f), color = Ink, style = MaterialTheme.typography.titleLarge)
                        if (onDelete != null) {
                            IconButton(onClick = { confirmDelete = true }) {
                                Icon(Icons.Filled.DeleteOutline, contentDescription = "删除筛选器", tint = HighRed)
                            }
                        }
                        IconButton(onClick = onDismiss) {
                            Icon(Icons.Filled.Close, contentDescription = "关闭筛选", tint = MutedStrong)
                        }
                    }
                    if (atTop) actions()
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
                            if (!inboxOnly) QhFilterOption("全部", projectId == "全部") { projectId = "全部" }
                            projects.filter { !it.archived && (!inboxOnly || it.id == "inbox") }.forEach { project ->
                                QhFilterOption(projectDisplayName(project), projectId == project.id) { projectId = project.id }
                            }
                        }
                        FilterSection("分类") {
                            QhFilterOption("全部", categoryId == "全部") { categoryId = "全部" }
                            categories.forEach { category ->
                                QhFilterOption(category.name, categoryId == category.id) { categoryId = category.id }
                            }
                        }
                        FilterSection("标签") {
                            QhFilterOption("全部", tagId == "全部") { tagId = "全部" }
                            tagOptions.forEach { (id, label) ->
                                QhFilterOption("#$label", tagId == id) { tagId = id }
                            }
                        }
                        FilterSection("优先级") {
                            QhFilterOption("全部", priority == "全部") { priority = "全部" }
                            TaskPriority.entries.forEach { item ->
                                QhFilterOption(item.label, priority == item.wireValue) { priority = item.wireValue }
                            }
                        }
                        FilterSection("日期") {
                            QhFilterOption("全部", dateScope == TaskFilterDateScope.All) {
                                dateScope = TaskFilterDateScope.All
                            }
                            TaskFilterDateScope.entries.filterNot { it == TaskFilterDateScope.All }.forEach { scope ->
                                QhFilterOption(scope.title, dateScope == scope) { dateScope = scope }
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
                    if (!atTop) actions()
                }
            }
        }
    }
    if (confirmDelete && onDelete != null) {
        QhConfirmDialog(
            title = "删除筛选器？",
            message = "将删除“${activeFilter?.name.orEmpty()}”，并把删除同步到其他设备。",
            confirmLabel = "删除",
            destructive = true,
            onConfirm = {
                confirmDelete = false
                onDelete()
            },
            onDismiss = { confirmDelete = false },
        )
    }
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
        if (includeCompleted) add("含已完成")
    }
    return parts.joinToString(" · ").ifBlank { "全部任务" }
}

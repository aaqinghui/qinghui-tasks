package com.qinghui.tasks

import com.qinghui.tasks.design.QhSpacing

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskCategory
import com.qinghui.tasks.data.TaskChecklistItem
import com.qinghui.tasks.data.TaskKanbanStatus
import com.qinghui.tasks.data.TaskProject
import com.qinghui.tasks.interaction.QhControlPolicy
import com.qinghui.tasks.design.QhAlertDialog as AlertDialog
import com.qinghui.tasks.design.QhCheckbox as Checkbox
import com.qinghui.tasks.design.QhDropdownMenu as DropdownMenu
import com.qinghui.tasks.design.QhDropdownMenuItem as DropdownMenuItem
import com.qinghui.tasks.design.QhFilterChip as FilterChip
import com.qinghui.tasks.design.QhHorizontalDivider as HorizontalDivider
import com.qinghui.tasks.design.QhIcon as Icon
import com.qinghui.tasks.design.QhIconButton as IconButton
import com.qinghui.tasks.design.QhIcons as Icons
import com.qinghui.tasks.design.QhOutlinedTextField as OutlinedTextField
import com.qinghui.tasks.design.QhSettingsActionRow as SettingsActionRow
import com.qinghui.tasks.design.QhSettingsSectionTitle as SettingsSectionTitle
import com.qinghui.tasks.design.QhSettingsSurface as SettingsSurface
import com.qinghui.tasks.design.QhTextButton as TextButton

@Composable
internal fun QhTaskEditorChecklistRow(
    item: TaskChecklistItem,
    autoFocus: Boolean,
    onFocused: () -> Unit,
    onChange: (String) -> Unit,
    onToggle: (Boolean) -> Unit,
    onRemove: () -> Unit,
    editable: Boolean = true,
) {
    val focusRequester = remember { FocusRequester() }
    LaunchedEffect(autoFocus) {
        if (autoFocus) {
            focusRequester.requestFocus()
            onFocused()
        }
    }
    Row(
        Modifier.fillMaxWidth().heightIn(min = 42.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Checkbox(checked = item.completed, onCheckedChange = onToggle, modifier = Modifier.size(42.dp))
        if (editable) {
            BasicTextField(
                value = item.title,
                onValueChange = onChange,
                modifier = Modifier.weight(1f).focusRequester(focusRequester),
                textStyle = MaterialTheme.typography.bodyMedium.copy(
                    color = if (item.completed) Muted else Ink,
                    textDecoration = if (item.completed) TextDecoration.LineThrough else TextDecoration.None,
                ),
                cursorBrush = SolidColor(Blue),
                singleLine = true,
                decorationBox = { innerTextField ->
                    Box(Modifier.fillMaxWidth().padding(vertical = 8.dp)) {
                        if (item.title.isBlank()) {
                            Text("待办事项", color = Muted, style = MaterialTheme.typography.bodyMedium)
                        }
                        innerTextField()
                    }
                },
            )
            IconButton(onClick = onRemove, modifier = Modifier.size(36.dp)) {
                Icon(
                    Icons.Filled.Close,
                    contentDescription = "删除待办事项",
                    tint = Muted,
                    modifier = Modifier.size(17.dp),
                )
            }
        } else {
            Text(item.title, modifier = Modifier.weight(1f).padding(vertical = QhSpacing.xs),
                color = if (item.completed) MutedStrong else Ink,
                style = MaterialTheme.typography.bodyLarge,
                textDecoration = if (item.completed) TextDecoration.LineThrough else TextDecoration.None)
        }
    }
}

@Composable
internal fun QhTaskEditorToolbar(
    tagCount: Int,
    checklistCount: Int,
    onTagClick: () -> Unit,
    onChecklistClick: () -> Unit,
) {
    HorizontalDivider(color = Line)
    Row(
        Modifier.fillMaxWidth().height(58.dp).padding(horizontal = 14.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.SpaceEvenly,
    ) {
        ToolbarAction(
            icon = Icons.Filled.Sell,
            label = if (tagCount > 0) "标签 $tagCount" else "标签",
            onClick = onTagClick,
        )
        ToolbarAction(
            icon = Icons.Filled.Checklist,
            label = if (checklistCount > 0) "待办 $checklistCount" else "待办",
            onClick = onChecklistClick,
        )
    }
}

@Composable
private fun ToolbarAction(
    icon: androidx.compose.ui.graphics.vector.ImageVector,
    label: String,
    enabled: Boolean = true,
    onClick: () -> Unit,
) {
    Column(
        modifier = Modifier.width(98.dp).clip(RoundedCornerShape(12.dp))
            .clickable(enabled = enabled, onClick = onClick).padding(vertical = 6.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Icon(icon, contentDescription = label, tint = if (enabled) Ink else Muted.copy(alpha = 0.45f))
        Text(
            label,
            color = if (enabled) MutedStrong else Muted.copy(alpha = 0.45f),
            style = MaterialTheme.typography.labelSmall,
            maxLines = 1,
        )
    }
}

@Composable
internal fun QhTaskEditorAdvancedContent(
    modifier: Modifier,
    initialTask: Task?,
    isSingleOccurrence: Boolean,
    categoryChoices: List<TaskCategory>,
    selectedCategoryLabel: String,
    parentLabel: String,
    parentChoices: List<Task>,
    kanbanStatus: String,
    kanbanStatuses: List<TaskKanbanStatus>,
    projectId: String,
    deadlineDate: String,
    reminderTimesJson: String,
    url: String,
    onSelectCategory: (String) -> Unit,
    onSelectParent: (String) -> Unit,
    onSelectKanban: (String) -> Unit,
    onPickDeadline: () -> Unit,
    onAddReminder: () -> Unit,
    onRemoveReminder: (Int) -> Unit,
    onUrlChange: (String) -> Unit,
    onDelete: () -> Unit,
) {
    var showReminders by remember { mutableStateOf(false) }
    var showLink by remember { mutableStateOf(false) }
    val reminders = remember(reminderTimesJson) { reminderTimeLabels(reminderTimesJson) }
    val hasParent = !isSingleOccurrence && !initialTask?.parentId.isNullOrBlank()
    val hasColumn = kanbanStatus.isNotBlank() || !initialTask?.kanbanStatus.isNullOrBlank()
    val hasLink = !initialTask?.url.isNullOrBlank()
    Column(
        modifier.fillMaxWidth().verticalScroll(rememberScrollState())
            .padding(horizontal = QhSpacing.md, vertical = QhSpacing.sm),
        verticalArrangement = Arrangement.spacedBy(QhSpacing.md),
    ) {
        SettingsSurface {
            Column {
                AttributeChoiceRow(Icons.Filled.Sell, "分类", selectedCategoryLabel,
                    categoryChoices.map { it.id to it.name }, onSelectCategory)
                SettingsActionRow(Icons.Filled.CalendarMonth, "截止日", deadlineDate.ifBlank { "未设置" }, onPickDeadline)
                SettingsActionRow(Icons.Filled.Notifications, "提醒", when (reminders.size) {
                    0 -> "无"
                    1 -> reminders.first()
                    else -> "${reminders.size} 个提醒"
                }) { showReminders = true }
            }
        }
        if (hasParent || hasColumn || hasLink) {
            SettingsSectionTitle("关联信息")
            SettingsSurface {
                Column {
                    if (hasParent) {
                        AttributeChoiceRow(Icons.Filled.Checklist, "上级任务", parentLabel,
                            listOf("" to "无上级任务") + parentChoices.map { it.id to it.title }, onSelectParent)
                    }
                    if (hasColumn) {
                        AttributeChoiceRow(Icons.Filled.FolderOpen, "看板列",
                            kanbanStatusLabel(kanbanStatus, kanbanStatuses, projectId),
                            kanbanStatusChoices(kanbanStatus, kanbanStatuses, projectId), onSelectKanban)
                    }
                    if (hasLink) SettingsActionRow(Icons.Filled.Link, "网页链接", if (url.isBlank()) "未设置" else "编辑链接") {
                        showLink = true
                    }
                }
            }
        }
        if (initialTask != null) {
            TextButton(onClick = onDelete) {
                Text(if (isSingleOccurrence) "跳过本次" else "删除任务", color = HighRed)
            }
        }
    }
    if (showReminders) {
        AlertDialog(
            onDismissRequest = { showReminders = false },
            title = { Text("提醒") },
            text = {
                Column(Modifier.verticalScroll(rememberScrollState())) {
                    reminders.forEachIndexed { index, value ->
                        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                            Text(value, Modifier.weight(1f))
                            IconButton(onClick = { onRemoveReminder(index) }) {
                                Icon(Icons.Filled.Close, contentDescription = "移除 $value 提醒")
                            }
                        }
                    }
                    TextButton(
                        onClick = onAddReminder,
                        enabled = reminders.size < QhControlPolicy.reminderMaxPerTask,
                    ) { Text("添加提醒") }
                    if (reminders.size >= QhControlPolicy.reminderMaxPerTask) {
                        Text(
                            "每个任务最多 ${QhControlPolicy.reminderMaxPerTask} 个提醒",
                            style = MaterialTheme.typography.bodySmall,
                            color = MutedStrong,
                        )
                    }
                }
            },
            confirmButton = { TextButton(onClick = { showReminders = false }) { Text("完成") } },
        )
    }
    if (showLink) {
        var draft by androidx.compose.runtime.saveable.rememberSaveable { mutableStateOf(url) }
        AlertDialog(
            onDismissRequest = { showLink = false },
            title = { Text("网页链接") },
            text = { OutlinedTextField(value = draft, onValueChange = { draft = it.take(2000) }, singleLine = true) },
            dismissButton = { TextButton(onClick = { showLink = false }) { Text("取消") } },
            confirmButton = { TextButton(onClick = { onUrlChange(draft); showLink = false }) { Text("确定") } },
        )
    }
}

@Composable
private fun AttributeChoiceRow(
    icon: androidx.compose.ui.graphics.vector.ImageVector,
    label: String,
    value: String,
    choices: List<Pair<String, String>>,
    onSelect: (String) -> Unit,
) {
    var expanded by remember { mutableStateOf(false) }
    Box {
        SettingsActionRow(icon, label, value) { expanded = true }
        DropdownMenu(expanded = expanded, onDismissRequest = { expanded = false }) {
            choices.forEach { (id, name) ->
                DropdownMenuItem(text = { Text(name, maxLines = 1, overflow = TextOverflow.Ellipsis) }, onClick = {
                    onSelect(id)
                    expanded = false
                })
            }
        }
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun QhTaskEditorTagDialog(
    project: TaskProject?,
    selectedIds: List<String>,
    onDismiss: () -> Unit,
    onToggle: (String) -> Unit,
    onCreate: (String) -> Unit,
) {
    var input by remember { mutableStateOf("") }
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text("标签") },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                val tags = project?.tags.orEmpty()
                if (tags.isNotEmpty()) {
                    FlowRow(
                        horizontalArrangement = Arrangement.spacedBy(6.dp),
                        verticalArrangement = Arrangement.spacedBy(4.dp),
                    ) {
                        tags.forEach { tag ->
                            FilterChip(
                                selected = tag.id in selectedIds,
                                onClick = { onToggle(tag.id) },
                                label = { Text("#${tag.name}") },
                            )
                        }
                    }
                }
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(6.dp),
                ) {
                    OutlinedTextField(
                        value = input,
                        onValueChange = { input = it.take(40) },
                        label = { Text("新建标签") },
                        singleLine = true,
                        shape = RoundedCornerShape(14.dp),
                        modifier = Modifier.weight(1f),
                    )
                    IconButton(
                        onClick = {
                            val name = input.trim()
                            if (name.isNotBlank()) {
                                onCreate(name)
                                input = ""
                            }
                        },
                        enabled = input.isNotBlank(),
                    ) {
                        Icon(Icons.Filled.Add, contentDescription = "新建标签", tint = Blue)
                    }
                }
            }
        },
        confirmButton = { TextButton(onClick = onDismiss) { Text("完成") } },
    )
}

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

@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun QhTaskEditorAdvancedContent(
    modifier: Modifier,
    initialTask: Task?,
    isSingleOccurrence: Boolean,
    categoryChoices: List<TaskCategory>,
    selectedCategoryLabel: String,
    parentLabel: String,
    parentChoices: List<Task>,
    parentMenuExpanded: Boolean,
    categoryMenuExpanded: Boolean,
    kanbanMenuExpanded: Boolean,
    kanbanStatus: String,
    kanbanStatuses: List<TaskKanbanStatus>,
    projectId: String,
    endDate: String,
    endTime: String,
    validDateRange: Boolean,
    reminderTimesJson: String,
    onCategoryMenuChange: (Boolean) -> Unit,
    onSelectCategory: (String) -> Unit,
    onParentMenuChange: (Boolean) -> Unit,
    onSelectParent: (String) -> Unit,
    onKanbanMenuChange: (Boolean) -> Unit,
    onSelectKanban: (String) -> Unit,
    onPickEndDate: () -> Unit,
    onPickEndTime: () -> Unit,
    onClearEnd: () -> Unit,
    onRemoveReminder: (Int) -> Unit,
    onAddReminder: () -> Unit,
    url: String,
    onUrlChange: (String) -> Unit,
    onDelete: () -> Unit,
) {
    val extraReminderTimes = reminderTimeLabels(reminderTimesJson)
    Column(
        modifier.fillMaxWidth().verticalScroll(rememberScrollState())
            .padding(horizontal = 18.dp, vertical = 10.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        EditorSelectRow(
            label = "分类",
            value = selectedCategoryLabel,
            onClick = { onCategoryMenuChange(true) },
            menuExpanded = categoryMenuExpanded,
            onDismiss = { onCategoryMenuChange(false) },
        ) {
            categoryChoices.forEach { item ->
                DropdownMenuItem(
                    text = { Text(item.name) },
                    onClick = { onSelectCategory(item.id) },
                )
            }
        }
        if (!isSingleOccurrence) {
            EditorSelectRow(
                label = "上级任务",
                value = parentLabel,
                onClick = { onParentMenuChange(true) },
                menuExpanded = parentMenuExpanded,
                onDismiss = { onParentMenuChange(false) },
            ) {
                DropdownMenuItem(
                    text = { Text("无上级任务") },
                    onClick = { onSelectParent("") },
                )
                parentChoices.forEach { candidate ->
                    DropdownMenuItem(
                        text = { Text(candidate.title, maxLines = 1, overflow = TextOverflow.Ellipsis) },
                        onClick = { onSelectParent(candidate.id) },
                    )
                }
            }
        }
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            QuickAddActionChip(
                label = if (endDate.isBlank()) "结束日期" else "至 $endDate",
                selected = endDate.isNotBlank(),
                icon = Icons.Filled.CalendarMonth,
                onClick = onPickEndDate,
            )
            QuickAddActionChip(
                label = if (endTime.isBlank()) "结束时间" else endTime,
                selected = endTime.isNotBlank(),
                icon = Icons.Filled.Notifications,
                onClick = onPickEndTime,
            )
            if (endDate.isNotBlank() || endTime.isNotBlank()) {
                TextButton(onClick = onClearEnd) { Text("清除") }
            }
        }
        if (!validDateRange) {
            Text("结束日期不能早于开始日期。", color = HighRed, fontSize = 11.sp)
        }
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text("提醒", color = MutedStrong, style = MaterialTheme.typography.bodyMedium)
            Spacer(Modifier.weight(1f))
            TextButton(onClick = onAddReminder) { Text("添加") }
        }
        if (extraReminderTimes.isNotEmpty()) {
            FlowRow(horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                extraReminderTimes.forEachIndexed { index, value ->
                    TextButton(onClick = { onRemoveReminder(index) }) {
                        Text("$value ×", color = Blue, fontSize = 12.sp)
                    }
                }
            }
        }
        EditorSelectRow(
            label = "看板",
            value = kanbanStatusLabel(kanbanStatus, kanbanStatuses, projectId),
            onClick = { onKanbanMenuChange(true) },
            menuExpanded = kanbanMenuExpanded,
            onDismiss = { onKanbanMenuChange(false) },
        ) {
            kanbanStatusChoices(kanbanStatus, kanbanStatuses, projectId).forEach { (value, label) ->
                DropdownMenuItem(
                    text = { Text(label) },
                    onClick = { onSelectKanban(value) },
                )
            }
        }
        OutlinedTextField(
            value = url,
            onValueChange = onUrlChange,
            label = { Text("网页链接") },
            placeholder = { Text("https://example.com") },
            singleLine = true,
            shape = RoundedCornerShape(14.dp),
            modifier = Modifier.fillMaxWidth(),
        )
        if (initialTask != null) {
            TextButton(onClick = onDelete) {
                Text(if (isSingleOccurrence) "跳过本次" else "删除任务", color = HighRed)
            }
        }
    }
}

@Composable
private fun EditorSelectRow(
    label: String,
    value: String,
    onClick: () -> Unit,
    menuExpanded: Boolean,
    onDismiss: () -> Unit,
    content: @Composable () -> Unit,
) {
    Row(verticalAlignment = Alignment.CenterVertically) {
        Text(label, color = MutedStrong, style = MaterialTheme.typography.bodyMedium)
        Spacer(Modifier.width(12.dp))
        Box {
            TextButton(onClick = onClick) {
                Text(value, color = Blue, maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
            DropdownMenu(expanded = menuExpanded, onDismissRequest = onDismiss) { content() }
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

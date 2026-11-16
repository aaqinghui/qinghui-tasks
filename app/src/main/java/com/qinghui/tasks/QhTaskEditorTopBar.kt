package com.qinghui.tasks

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.qinghui.tasks.data.TaskPriority
import com.qinghui.tasks.data.TaskProject
import com.qinghui.tasks.design.QhDropdownMenu as DropdownMenu
import com.qinghui.tasks.design.QhDropdownMenuItem as DropdownMenuItem
import com.qinghui.tasks.design.QhIcon as Icon
import com.qinghui.tasks.design.QhIconButton as IconButton
import com.qinghui.tasks.design.QhIcons as Icons
import com.qinghui.tasks.design.QhTextButton as TextButton

@Composable
internal fun QhTaskEditorHeader(
    selectedProjectLabel: String,
    projects: List<TaskProject>,
    priority: TaskPriority,
    titleReady: Boolean,
    saving: Boolean,
    onClose: () -> Unit,
    onProjectSelected: (TaskProject) -> Unit,
    onPrioritySelected: (TaskPriority) -> Unit,
    onSave: () -> Unit,
    onAdvanced: () -> Unit,
) {
    var projectExpanded by remember { mutableStateOf(false) }
    var priorityExpanded by remember { mutableStateOf(false) }
    Row(
        Modifier.fillMaxWidth().padding(horizontal = 2.dp, vertical = 2.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        IconButton(onClick = onClose, enabled = !saving) {
            Icon(
                Icons.AutoMirrored.Filled.ArrowBack,
                contentDescription = "返回编辑",
                tint = MutedStrong,
            )
        }
        Box(Modifier.weight(1f)) {
            Surface(
                modifier = Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp))
                    .clickable { projectExpanded = true },
                color = Color.Transparent,
            ) {
                Row(
                    Modifier.padding(horizontal = 4.dp, vertical = 10.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Icon(
                        Icons.Filled.FolderOpen,
                        contentDescription = null,
                        tint = MutedStrong,
                        modifier = Modifier.size(19.dp),
                    )
                    Spacer(Modifier.width(7.dp))
                    Text(
                        selectedProjectLabel,
                        color = Ink,
                        style = MaterialTheme.typography.titleMedium,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                    Icon(
                        Icons.Filled.KeyboardArrowDown,
                        contentDescription = null,
                        tint = Muted,
                        modifier = Modifier.size(18.dp),
                    )
                }
            }
            DropdownMenu(
                expanded = projectExpanded,
                onDismissRequest = { projectExpanded = false },
            ) {
                projects.forEach { item ->
                    DropdownMenuItem(
                        text = { Text(projectDisplayName(item)) },
                        onClick = {
                            onProjectSelected(item)
                            projectExpanded = false
                        },
                    )
                }
            }
        }
        Box {
            IconButton(onClick = { priorityExpanded = true }) {
                Icon(
                    Icons.Filled.Flag,
                    contentDescription = "优先级 ${priority.label}",
                    tint = priorityTint(priority),
                )
            }
            DropdownMenu(
                expanded = priorityExpanded,
                onDismissRequest = { priorityExpanded = false },
            ) {
                TaskPriority.entries.forEach { item ->
                    DropdownMenuItem(
                        text = { Text(item.label, color = priorityTint(item)) },
                        onClick = {
                            onPrioritySelected(item)
                            priorityExpanded = false
                        },
                    )
                }
            }
        }
        IconButton(onClick = onSave, enabled = titleReady && !saving) {
            Icon(
                Icons.Filled.CheckCircle,
                contentDescription = "保存任务",
                tint = if (titleReady && !saving) Blue else Muted,
            )
        }
        IconButton(onClick = onAdvanced) {
            Icon(Icons.Filled.MoreVert, contentDescription = "更多设置", tint = Ink)
        }
    }
}

@Composable
internal fun QhTaskEditorAdvancedHeader(
    isSingleOccurrence: Boolean,
    saving: Boolean,
    onBack: () -> Unit,
    onSave: () -> Unit,
) {
    Row(
        Modifier.fillMaxWidth().padding(horizontal = 2.dp, vertical = 2.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        IconButton(onClick = onBack, enabled = !saving) {
            Icon(
                Icons.AutoMirrored.Filled.ArrowBack,
                contentDescription = "返回编辑",
                tint = Ink,
            )
        }
        Text(
            if (isSingleOccurrence) "更多设置 · 本次" else "更多设置",
            modifier = Modifier.weight(1f),
            color = Ink,
            style = MaterialTheme.typography.titleMedium,
            fontWeight = FontWeight.SemiBold,
        )
        TextButton(onClick = onSave, enabled = !saving) { Text("保存") }
    }
}

@Composable
private fun priorityTint(priority: TaskPriority): Color = when (priority) {
    TaskPriority.HIGH -> HighRed
    TaskPriority.MEDIUM -> Amber
    TaskPriority.LOW -> Blue
    TaskPriority.NONE -> Muted
}

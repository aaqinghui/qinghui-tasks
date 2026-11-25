package com.qinghui.tasks

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusProperties
import androidx.compose.ui.focus.focusRequester
import com.qinghui.tasks.commands.TaskOrganizationAction
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskProject
import com.qinghui.tasks.design.QhAlertDialog
import com.qinghui.tasks.design.QhButton
import com.qinghui.tasks.design.QhDatePickerDialog
import com.qinghui.tasks.design.QhHorizontalDivider
import com.qinghui.tasks.design.QhIcon
import com.qinghui.tasks.design.QhIconButton
import com.qinghui.tasks.design.QhIcons
import com.qinghui.tasks.design.QhPageHeader
import com.qinghui.tasks.design.QhSpacing
import com.qinghui.tasks.design.QhTextButton
import androidx.compose.ui.unit.dp
import java.time.LocalDate

@Composable
internal fun TaskOrganizationHeader(count: Int, onCancel: () -> Unit) {
    val cancelFocus = remember { FocusRequester() }
    LaunchedEffect(Unit) { cancelFocus.requestFocus() }
    QhPageHeader {
        Row(
            modifier = Modifier.fillMaxWidth().heightIn(min = 56.dp).padding(horizontal = QhSpacing.xs),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            QhIconButton(
                onClick = onCancel,
                modifier = Modifier.focusRequester(cancelFocus).focusProperties { canFocus = true },
            ) {
                QhIcon(QhIcons.Filled.Close, contentDescription = "退出多选")
            }
            Text("已选 $count 项", color = Ink, style = MaterialTheme.typography.titleLarge)
        }
    }
}

@Composable
internal fun TaskOrganizationActions(state: TaskOrganizationState) {
    val enabled = state.selected.isNotEmpty() && !state.saving
    Surface(color = Surface) {
        Column {
            QhHorizontalDivider()
            Row(
                modifier = Modifier.fillMaxWidth().navigationBarsPadding().padding(QhSpacing.sm),
                horizontalArrangement = Arrangement.spacedBy(QhSpacing.sm),
            ) {
                QhButton(
                    onClick = { state.dialog = TaskOrganizationDialog.Date },
                    enabled = enabled,
                    modifier = Modifier.weight(1f),
                ) { Text("改期") }
                QhButton(
                    onClick = { state.dialog = TaskOrganizationDialog.Project },
                    enabled = enabled,
                    modifier = Modifier.weight(1f),
                ) { Text("移动清单") }
            }
        }
    }
}

@Composable
internal fun TaskOrganizationDialogs(
    state: TaskOrganizationState,
    tasks: List<Task>,
    projects: List<TaskProject>,
) {
    val dismiss = { state.dialog = null }
    when (val dialog = state.dialog) {
        TaskOrganizationDialog.Date -> QhDatePickerDialog(
            initialDate = LocalDate.now(),
            onSelect = { state.propose(TaskOrganizationAction.Reschedule(it), tasks) },
            onDismiss = dismiss,
            title = "批量改期",
        )
        TaskOrganizationDialog.Project -> TaskDestinationDialog(
            projects = projects,
            onSelect = { state.propose(TaskOrganizationAction.Move(it), tasks) },
            onDismiss = dismiss,
        )
        is TaskOrganizationDialog.ConfirmSeries -> QhAlertDialog(
            onDismissRequest = dismiss,
            title = { Text("修改重复系列？") },
            text = { Text("所选包含 ${dialog.count} 个重复系列，确认后将修改这些系列。所选的单次重复事项只修改本次。") },
            confirmButton = {
                QhTextButton(onClick = { state.submit(dialog.action, includeSeries = true) }) { Text("确认修改") }
            },
            dismissButton = { QhTextButton(onClick = dismiss) { Text("取消") } },
        )
        null -> Unit
    }
}

@Composable
private fun TaskDestinationDialog(
    projects: List<TaskProject>,
    onSelect: (String) -> Unit,
    onDismiss: () -> Unit,
) {
    val choices = remember(projects) { projects.filterNot { it.archived } }
    QhAlertDialog(
        onDismissRequest = onDismiss,
        title = { Text("移动到清单") },
        text = {
            LazyColumn(Modifier.fillMaxWidth().heightIn(max = 320.dp)) {
                items(choices, key = { it.id }) { project ->
                    Text(
                        text = projectDisplayName(project),
                        modifier = Modifier.fillMaxWidth()
                            .clickable { onSelect(project.id) }
                            .padding(horizontal = QhSpacing.sm, vertical = QhSpacing.md),
                        color = Ink,
                        style = MaterialTheme.typography.bodyLarge,
                    )
                }
            }
        },
        confirmButton = { QhTextButton(onClick = onDismiss) { Text("取消") } },
    )
}

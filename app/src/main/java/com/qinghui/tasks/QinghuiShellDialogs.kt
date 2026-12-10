package com.qinghui.tasks

import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import com.qinghui.tasks.appearance.QhAppearanceScene
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.design.QhAlertDialog
import com.qinghui.tasks.design.QhDatePickerDialog
import com.qinghui.tasks.design.QhTextButton
import java.time.LocalDate

@Composable
internal fun QinghuiQuickActionHost(
    task: Task?,
    onDismiss: () -> Unit,
    onTogglePinned: (Task) -> Unit,
    onEdit: (Task) -> Unit,
    onSkipOccurrence: (Task) -> Unit,
    onRequestDelete: (Task, Boolean) -> Unit,
) {
    task ?: return
    TaskQuickActionsSheet(
        task = task,
        onDismiss = onDismiss,
        onTogglePinned = {
            onDismiss()
            onTogglePinned(task)
        },
        onEdit = {
            onDismiss()
            onEdit(task)
        },
        onSkipInstance = task.repeatInstanceDate?.let {
            {
                onDismiss()
                onSkipOccurrence(task)
            }
        },
        onDelete = {
            onDismiss()
            onRequestDelete(task, task.repeatInstanceDate != null || task.isRepeating)
        },
    )
}

@Composable
internal fun QinghuiTaskDeleteDialog(
    task: Task?,
    deleteWholeSeries: Boolean,
    onDismiss: () -> Unit,
    onConfirm: (Task, Boolean) -> Unit,
) {
    task ?: return
    QhAlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(if (deleteWholeSeries) "删除重复系列？" else "删除任务？") },
        text = {
            Text(
                if (deleteWholeSeries) {
                    "这会删除「${task.title}」的整个重复系列，其他日期也不会再出现。"
                } else {
                    "删除后会从本机列表移除；已同步的任务会在下次同步时从云端清单移除。"
                },
            )
        },
        confirmButton = {
            QhTextButton(onClick = { onConfirm(task, deleteWholeSeries) }) {
                Text("删除", color = HighRed)
            }
        },
        dismissButton = {
            QhTextButton(onClick = onDismiss) { Text("取消") }
        },
    )
}

@Composable
internal fun QinghuiRepeatEditChoiceHost(
    occurrence: Task?,
    allTasks: List<Task>,
    onDismiss: () -> Unit,
    onOpenEditor: (Task?) -> Unit,
) {
    occurrence ?: return
    RepeatEditChoiceDialog(
        onDismiss = onDismiss,
        onEditOccurrence = {
            onDismiss()
            onOpenEditor(occurrence)
        },
        onEditSeries = {
            val series = allTasks.firstOrNull { it.id == occurrence.repeatSeriesId }
            onDismiss()
            onOpenEditor(series)
        },
    )
}

@Composable
internal fun QinghuiTaskSortDialogHost(
    visible: Boolean,
    scene: String,
    selected: TaskSortMode,
    allowManual: Boolean,
    onSelect: (TaskSortMode) -> Unit,
    onDismiss: () -> Unit,
) {
    if (!visible) return
    QhAppearanceScene(scene) {
        TaskSortDialog(
            selected = selected,
            allowManual = allowManual,
            onSelect = onSelect,
            onDismiss = onDismiss,
        )
    }
}

@Composable
internal fun QinghuiCalendarDatePickerHost(
    visible: Boolean,
    selectedDate: String,
    onSelect: (String) -> Unit,
    onDismiss: () -> Unit,
) {
    if (!visible) return
    QhAppearanceScene("calendar") {
        val initial = runCatching { LocalDate.parse(selectedDate) }.getOrElse { LocalDate.now() }
        QhDatePickerDialog(
            initialDate = initial,
            onSelect = {
                onSelect(it.toString())
                onDismiss()
            },
            onDismiss = onDismiss,
            focusOnOpen = true,
        )
    }
}

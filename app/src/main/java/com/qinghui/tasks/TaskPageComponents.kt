package com.qinghui.tasks

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import com.qinghui.tasks.design.QhTextButton as TextButton
import com.qinghui.tasks.design.QhAlertDialog as AlertDialog
import com.qinghui.tasks.design.QhChip
import com.qinghui.tasks.design.QhDatePickerDialog
import com.qinghui.tasks.design.QhDateShortcut
import com.qinghui.tasks.design.QhIcon as Icon
import com.qinghui.tasks.design.QhIconButton as IconButton
import com.qinghui.tasks.design.QhIcons as Icons
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.RectangleShape
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.qinghui.tasks.data.TaskCategory
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.design.QhSectionHeader
import java.time.LocalDate

@Composable
internal fun CategoryChip(label: String, active: Boolean, enabled: Boolean = true, onClick: () -> Unit) {
    QhChip(label = label, selected = active, onClick = onClick, enabled = enabled)
}

@Composable
internal fun CompletedSectionHeader(
    count: Int,
    expanded: Boolean,
    collapsible: Boolean,
    onToggle: () -> Unit,
) {
    Row(
        modifier = Modifier.fillMaxWidth()
            .clip(RoundedCornerShape(12.dp))
            .clickable(enabled = collapsible, onClick = onToggle)
            .padding(start = 7.dp, top = 20.dp, bottom = 7.dp, end = 10.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(Modifier.size(7.dp).clip(CircleShape).background(Green))
        Spacer(Modifier.width(8.dp))
        Text("已完成", color = Ink, style = MaterialTheme.typography.titleSmall)
        Spacer(Modifier.width(6.dp))
        Text(count.toString(), color = Muted, style = MaterialTheme.typography.labelMedium)
        Spacer(Modifier.weight(1f))
        if (collapsible) {
            Text(
                if (expanded) "收起" else "展开",
                color = Muted,
                style = MaterialTheme.typography.labelMedium,
            )
            Icon(
                if (expanded) Icons.Filled.KeyboardArrowUp else Icons.Filled.KeyboardArrowDown,
                contentDescription = if (expanded) "收起已完成任务" else "展开已完成任务",
                tint = Muted,
                modifier = Modifier.size(18.dp),
            )
        }
    }
}

@Composable
internal fun QuickDatePickerSheet(
    selectedDate: String,
    onDismiss: () -> Unit,
    onSelect: (String) -> Unit,
    onChooseRange: () -> Unit,
) {
    val initialDate = selectedDate.takeIf { it.isNotBlank() }
        ?.let { runCatching { LocalDate.parse(it) }.getOrNull() }
        ?: LocalDate.now()
    val today = LocalDate.now()
    val nextMonday = today.plusDays(((8 - today.dayOfWeek.value) % 7).let { if (it == 0) 7 else it }.toLong())
    QhDatePickerDialog(
        initialDate = initialDate,
        onSelect = { onSelect(it.toString()) },
        onDismiss = onDismiss,
        title = "选择日期",
        allowClear = true,
        onClear = { onSelect("") },
        shortcuts = listOf(
            QhDateShortcut("今天", today),
            QhDateShortcut("明天", today.plusDays(1)),
            QhDateShortcut("下周一", nextMonday),
        ),
        onChooseRange = onChooseRange,
    )
}

@Composable
internal fun RepeatEditChoiceDialog(
    onDismiss: () -> Unit,
    onEditOccurrence: () -> Unit,
    onEditSeries: () -> Unit,
) {
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text("编辑重复任务") },
        text = { Text("只修改这一次，还是修改整个重复系列？", color = Muted) },
        confirmButton = { TextButton(onClick = onEditOccurrence) { Text("只修改本次") } },
        dismissButton = {
            Row {
                TextButton(onClick = onEditSeries) { Text("修改整个系列") }
                TextButton(onClick = onDismiss) { Text("取消") }
            }
        },
    )
}

@Composable
internal fun TaskSectionHeader(
    title: String,
    count: Int,
    accentColor: Color,
    modifier: Modifier = Modifier,
    actionLabel: String? = null,
    onAction: (() -> Unit)? = null,
    expanded: Boolean? = null,
    onToggle: (() -> Unit)? = null,
    hasRowsBelow: Boolean = true,
) {
    QhSectionHeader(
        title = title,
        count = count,
        accentColor = accentColor,
        modifier = modifier,
        actionLabel = actionLabel,
        onAction = onAction,
        expanded = expanded,
        onToggle = onToggle,
        hasRowsBelow = hasRowsBelow,
    )
}

@Composable
internal fun TaskSectionRow(
    isLast: Boolean,
    modifier: Modifier = Modifier,
    content: @Composable () -> Unit,
) {
    Surface(
        modifier = modifier.fillMaxWidth(),
        color = Surface,
        shape = if (isLast) {
            RoundedCornerShape(bottomStart = 18.dp, bottomEnd = 18.dp)
        } else {
            RectangleShape
        },
        content = content,
    )
}

@Composable
internal fun TaskSectionEmptyRow(text: String, modifier: Modifier = Modifier) {
    Surface(
        modifier = modifier.fillMaxWidth(),
        color = Surface,
        shape = RoundedCornerShape(bottomStart = 18.dp, bottomEnd = 18.dp),
    ) {
        Box(Modifier.fillMaxWidth().padding(horizontal = 18.dp, vertical = 22.dp)) {
            Text(text, color = MutedStrong, style = MaterialTheme.typography.bodyMedium)
        }
    }
}

@Composable
internal fun TaskCategoryBadge(categoryId: String, categories: List<TaskCategory>) {
    val category = categories.firstOrNull { it.id == categoryId } ?: return
    val tint = runCatching { Color(android.graphics.Color.parseColor(category.color)) }.getOrDefault(Blue)
    Row(
        modifier = Modifier.widthIn(max = 94.dp)
            .clip(RoundedCornerShape(8.dp))
            .background(tint.copy(alpha = 0.11f))
            .padding(horizontal = 6.dp, vertical = 3.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(3.dp),
    ) {
        if (category.icon.isNotBlank()) Text(category.icon, fontSize = 10.sp, maxLines = 1)
        Text(
            category.name,
            color = tint,
            fontSize = 10.sp,
            lineHeight = 12.sp,
            fontWeight = FontWeight.Medium,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
    }
}

@Composable
internal fun TaskSortDialog(
    selected: TaskSortMode,
    onSelect: (TaskSortMode) -> Unit,
    onDismiss: () -> Unit,
) {
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text("排序方式", fontWeight = FontWeight.Bold) },
        text = {
            Column {
                TaskSortMode.entries.forEach { mode ->
                    Row(
                        modifier = Modifier.fillMaxWidth().clip(RoundedCornerShape(10.dp))
                            .clickable {
                                onSelect(mode)
                                onDismiss()
                            }
                            .padding(horizontal = 10.dp, vertical = 12.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Text(
                            mode.title,
                            color = Ink,
                            modifier = Modifier.weight(1f),
                            fontSize = 14.sp,
                        )
                        if (selected == mode) {
                            Icon(
                                Icons.Filled.Check,
                                contentDescription = "当前排序方式",
                                tint = Blue,
                                modifier = Modifier.size(18.dp),
                            )
                        }
                    }
                }
            }
        },
        confirmButton = { TextButton(onClick = onDismiss) { Text("完成") } },
    )
}

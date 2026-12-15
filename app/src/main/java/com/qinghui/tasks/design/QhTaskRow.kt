// Shared task row used by task lists, boards, archive and search. External-calendar tasks are
// read-only: they show a calendar glyph instead of the completion checkbox and expose no
// category or skip-instance actions.
// selectionChecked != null switches the leading control to selection mode; otherwise it toggles
// completion. The large-font threshold comes from QhControlPolicy; maxLines are local constants
// and touch sizes come from QhControl tokens.
// Harmony counterpart: harmony/entry/src/main/ets/components/QhTaskRow.ets.
package com.qinghui.tasks.design

import com.qinghui.tasks.appearance.QhRole
import com.qinghui.tasks.appearance.qhStyle
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.widget.Toast
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.ui.draw.drawBehind
import androidx.compose.material3.MaterialTheme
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
import androidx.compose.ui.graphics.compositeOver
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.qinghui.tasks.Amber
import com.qinghui.tasks.Blue
import com.qinghui.tasks.BlueSoft
import com.qinghui.tasks.Green
import com.qinghui.tasks.GreenSoft
import com.qinghui.tasks.HighRed
import com.qinghui.tasks.Ink
import com.qinghui.tasks.Muted
import com.qinghui.tasks.Surface
import com.qinghui.tasks.TaskCategoryBadge
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskCategory
import com.qinghui.tasks.data.TaskKanbanStatus
import com.qinghui.tasks.data.TaskPriority
import com.qinghui.tasks.data.TaskProject
import com.qinghui.tasks.data.isExternalCalendarTask
import com.qinghui.tasks.interaction.QhInteractionRules
import com.qinghui.tasks.kanbanStatusColor
import com.qinghui.tasks.kanbanStatusLabel
import com.qinghui.tasks.reminderTimeLabels
import com.qinghui.tasks.taskScheduleLabel
import com.qinghui.tasks.interaction.QhControlPolicy

@OptIn(ExperimentalFoundationApi::class, ExperimentalLayoutApi::class)
@Composable
internal fun QhTaskRow(
    task: Task,
    categories: List<TaskCategory>,
    projects: List<TaskProject>,
    kanbanStatuses: List<TaskKanbanStatus>,
    referenceDate: String,
    onToggle: () -> Unit,
    onEdit: () -> Unit,
    onSkipInstance: (() -> Unit)?,
    onQuickActions: (() -> Unit)? = null,
    modifier: Modifier = Modifier,
    showDivider: Boolean = true,
    selected: Boolean = false,
    selectionChecked: Boolean? = null,
    groupDate: String? = null,
    completionTransition: Boolean = false,
    completionPending: Boolean = false,
    contentPadding: androidx.compose.foundation.layout.PaddingValues? = null,
    showCategory: Boolean = true,
) {
    val context = LocalContext.current
    // Large fonts get more title/note lines without changing hit targets.
    val largeFont = LocalDensity.current.fontScale >= QhControlPolicy.largeFontScale
    val externalEvent = isExternalCalendarTask(task)
    val externalAccent = task.qhExternalAccent()
    val scheduleDate = task.scheduleDate
    val showSchedule = scheduleDate.isNotBlank() && (
        scheduleDate != groupDate || task.scheduleTime.isNotBlank() ||
            (task.endDate.isNotBlank() && task.endDate != scheduleDate)
    )
    val checklistItems = remember(task.checklistItemsJson) { task.checklistItems }
    val taskTags = remember(task.projectId, task.tagIdsJson, projects) {
        val projectTags = projects.firstOrNull { it.id == task.projectId }?.tags.orEmpty().associateBy { it.id }
        task.tagIds.map { projectTags[it]?.name ?: it }
    }
    var actionsExpanded by remember(task.id) { mutableStateOf(false) }
    val rowInteraction = remember { MutableInteractionSource() }
    val rowPressed = rowInteraction.collectIsPressedAsState()
    val style = qhStyle(QhRole.Row)
    val rowBackgroundTarget = when {
        completionTransition -> GreenSoft
        selected || selectionChecked == true -> (style.accent?.soft ?: BlueSoft).copy(alpha = 0.75f)
        style.accent != null -> style.accent.soft.copy(alpha = 0.42f)
        else -> Color.Transparent
    }
    val rowBackground by animateColorAsState(
        targetValue = rowBackgroundTarget,
        animationSpec = tween(QhMotion.Standard),
        label = "task-row-completion",
    )
    val checkboxBackground = rowBackground.compositeOver(Surface)
    val shape = style.shape(QhRadius.input)
    val pressedOverlay = Blue.copy(alpha = QhOpacity.Pressed)
    Column(modifier.fillMaxWidth().padding(start = if (task.parentId.isNullOrBlank()) 0.dp else QhSpacing.lg)) {
        Row(
            modifier = Modifier.fillMaxWidth()
                .heightIn(min = QhControl.taskRowMinHeight)
                .clip(shape)
                .background(rowBackground)
                .drawBehind {
                    if (rowPressed.value && !completionPending) {
                        drawRect(pressedOverlay)
                    }
                }
                .qhKeyboardFocusRing(shape, checkboxBackground)
                .combinedClickable(
                    enabled = !completionPending,
                    interactionSource = rowInteraction,
                    indication = null,
                    onClick = {
                        onEdit()
                    },
                    onLongClickLabel = "任务快捷操作",
                    onLongClick = onQuickActions?.let {
                        {
                            it()
                        }
                    },
                )
                .padding(
                    contentPadding ?: androidx.compose.foundation.layout.PaddingValues(
                        horizontal = QhSpacing.sm,
                        vertical = style.space(QhSpacing.xs),
                    ),
                ),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Box {
                // External calendar events are read-only here: no completion toggle.
                if (externalEvent) {
                    Box(
                        Modifier.size(QhControl.taskCheckTouch)
                            .clip(CircleShape)
                            .background(externalAccent.copy(alpha = 0.14f).compositeOver(Surface)),
                        contentAlignment = Alignment.Center,
                    ) {
                        QhIcon(
                            QhIcons.Filled.CalendarMonth,
                            contentDescription = "外部日程",
                            tint = externalAccent,
                            modifier = Modifier.size(QhIconSize.md),
                        )
                    }
                } else if (selectionChecked != null) {
                    QhTaskCheckbox(
                        checked = selectionChecked,
                        tint = Blue,
                        onCheckedChange = { onToggle() },
                        contentDescription = if (selectionChecked) "取消选择：${task.title}" else "选择：${task.title}",
                        adjacent = checkboxBackground,
                    )
                } else {
                    QhTaskCheckbox(
                        checked = task.completed,
                        tint = Green,
                        busy = completionPending,
                        animateCompletion = true,
                        onCheckedChange = { onToggle() },
                        contentDescription = when {
                            completionPending -> QhInteractionRules.completionBusyLabel + "：" + task.title
                            task.completed -> "取消完成：${task.title}"
                            else -> "完成：${task.title}"
                        },
                        adjacent = checkboxBackground,
                    )
                }
            }
            // Subtask indent/glyph is driven by parentId, not by the list that renders the row.
            if (!task.parentId.isNullOrBlank()) {
                Spacer(Modifier.width(2.dp))
                Text("↳", color = Muted, fontSize = 15.sp)
            }
            Spacer(Modifier.width(5.dp))
            Column(Modifier.weight(1f)) {
                Text(
                    task.title,
                    color = if (task.completed) Muted else Ink,
                    style = MaterialTheme.typography.bodyLarge,
                    fontWeight = FontWeight.Medium,
                    textDecoration = if (task.completed) TextDecoration.LineThrough else TextDecoration.None,
                    maxLines = if (largeFont) 4 else 2,
                    overflow = TextOverflow.Ellipsis,
                )
                if (task.note.isNotBlank()) {
                    Spacer(Modifier.height(3.dp))
                    Text(
                        task.note,
                        color = Muted,
                        style = MaterialTheme.typography.bodySmall,
                        maxLines = if (largeFont) 3 else 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                }
                if (hasTaskMetadata(task, showSchedule, checklistItems.size, taskTags.size)) {
                    Spacer(Modifier.height(3.dp))
                    FlowRow(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.spacedBy(7.dp),
                        verticalArrangement = Arrangement.spacedBy(2.dp),
                    ) {
                        if (task.pinned) {
                            QhIcon(
                                QhIcons.Filled.PushPin,
                                contentDescription = "已置顶",
                                tint = Blue,
                                modifier = Modifier.size(12.dp),
                            )
                        }
                        if (showSchedule) {
                            val scheduleEnd = task.endDate.ifBlank { task.scheduleDate }
                            Text(
                                taskScheduleLabel(task, referenceDate),
                                color = if (!externalEvent && scheduleEnd < referenceDate && !task.completed) HighRed else Muted,
                                style = MaterialTheme.typography.labelSmall,
                                maxLines = 1,
                            )
                        }
                        if (task.deadlineDate.isNotBlank()) {
                            val overdueDeadline = task.deadlineDate < referenceDate && !task.completed
                            Text(
                                "${if (overdueDeadline) "截止已过" else "截止"} ${task.deadlineDate}",
                                color = if (overdueDeadline) HighRed else Muted,
                                style = MaterialTheme.typography.labelSmall,
                            )
                        }
                        if (task.priority != TaskPriority.NONE) {
                            val color = when (task.priority) {
                                TaskPriority.HIGH -> HighRed
                                TaskPriority.MEDIUM -> Amber
                                TaskPriority.LOW -> Blue
                                else -> Muted
                            }
                            Text(
                                "◆ ${task.priority.label}",
                                color = color,
                                style = MaterialTheme.typography.labelSmall,
                                maxLines = 1,
                            )
                        }
                        val extraReminderTimes = reminderTimeLabels(task.reminderTimesJson)
                        if (extraReminderTimes.isNotEmpty() || task.scheduleTime.isNotBlank()) {
                            QhIcon(
                                QhIcons.Filled.AccessTime,
                                contentDescription = "已设置时间",
                                tint = Muted,
                                modifier = Modifier.size(12.dp),
                            )
                        }
                        if (task.isRepeating) {
                            QhIcon(
                                QhIcons.Filled.Repeat,
                                contentDescription = "重复任务",
                                tint = Blue,
                                modifier = Modifier.size(12.dp),
                            )
                        }
                        if (task.kanbanStatus.isNotBlank()) {
                            Text(
                                kanbanStatusLabel(task.kanbanStatus, kanbanStatuses, task.projectId),
                                color = kanbanStatusColor(task.kanbanStatus, kanbanStatuses, task.projectId),
                                style = MaterialTheme.typography.labelSmall,
                                maxLines = 1,
                            )
                        }
                        if (checklistItems.isNotEmpty()) {
                            val completedCount = checklistItems.count { it.completed }
                            Row(
                                horizontalArrangement = Arrangement.spacedBy(2.dp),
                                verticalAlignment = Alignment.CenterVertically,
                            ) {
                                QhIcon(
                                    QhIcons.Filled.Checklist,
                                    contentDescription = "检查项",
                                    tint = Muted,
                                    modifier = Modifier.size(12.dp),
                                )
                                Text(
                                    "$completedCount/${checklistItems.size}",
                                    color = Muted,
                                    style = MaterialTheme.typography.labelSmall,
                                    maxLines = 1,
                                )
                            }
                        }
                        taskTags.firstOrNull()?.let { firstTag ->
                            val moreTags = taskTags.size - 1
                            Text(
                                "#$firstTag${if (moreTags > 0) " +$moreTags" else ""}",
                                color = Blue,
                                style = MaterialTheme.typography.labelSmall,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                            )
                        }
                        if (selectionChecked == null && !completionPending && task.url.isNotBlank()) {
                            QhIconButton(onClick = { openTaskUrl(context, task.url) }) {
                                QhIcon(
                                    QhIcons.Filled.Link, contentDescription = "打开任务链接",
                                    tint = Blue, size = QhIconSize.sm,
                                )
                            }
                        }
                    }
                }
            }
            Spacer(Modifier.width(QhSpacing.xs))
            if (!externalEvent && showCategory) {
                Box {
                    TaskCategoryBadge(task.categoryId, categories)
                }
            }
            if (onSkipInstance != null) {
                Box {
                    QhIconButton(onClick = { actionsExpanded = true }, modifier = Modifier.size(34.dp)) {
                        QhIcon(
                            QhIcons.Filled.MoreVert,
                            contentDescription = "重复任务操作",
                            tint = Muted,
                            modifier = Modifier.size(19.dp),
                        )
                    }
                    QhDropdownMenu(
                        expanded = actionsExpanded,
                        onDismissRequest = { actionsExpanded = false },
                    ) {
                        QhDropdownMenuItem(
                            text = { Text("跳过本次") },
                            onClick = {
                                actionsExpanded = false
                                onSkipInstance()
                            },
                        )
                    }
                }
            }
        }
        if (showDivider) QhRowDivider()
    }
}

@Composable
internal fun QhSectionHeader(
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
    val style = qhStyle(QhRole.Heading)
    val radius = qhStyle(QhRole.Card).corner(QhRadius.lg)
    val shape = RoundedCornerShape(
        topStart = radius, topEnd = radius,
        bottomStart = if (hasRowsBelow) 0.dp else radius,
        bottomEnd = if (hasRowsBelow) 0.dp else radius,
    )
    androidx.compose.material3.Surface(
        modifier = modifier.fillMaxWidth().then(
            if (onToggle != null) Modifier.clickable(onClick = onToggle) else Modifier,
        ),
        color = qhStyle(QhRole.Card).accent?.soft ?: Surface,
        shape = shape,
    ) {
        Row(
            modifier = Modifier.fillMaxWidth().padding(
                start = QhSpacing.md,
                end = 10.dp,
                top = style.space(13.dp),
                bottom = style.space(11.dp),
            ),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Box(Modifier.size(7.dp).clip(CircleShape).background(style.accent?.fill ?: accentColor))
            Spacer(Modifier.width(QhSpacing.xs))
            Text(
                title,
                color = style.accent?.emphasis ?: Ink,
                style = MaterialTheme.typography.titleMedium,
                fontWeight = FontWeight.SemiBold,
                modifier = Modifier.weight(1f, fill = false),
                maxLines = 3,
                overflow = TextOverflow.Ellipsis,
            )
            Spacer(Modifier.width(7.dp))
            Text(count.toString(), color = Muted, style = MaterialTheme.typography.labelLarge)
            // An extra weighted spacer would split width with the wrap-content
            // title and strand the disclosure halfway across the card.
            if (expanded != null && onToggle != null && actionLabel == null) {
                Spacer(Modifier.width(QhSpacing.xs))
            } else {
                Spacer(Modifier.weight(1f))
            }
            if (actionLabel != null && onAction != null) {
                QhTextButton(
                    onClick = onAction,
                    contentPadding = androidx.compose.foundation.layout.PaddingValues(
                        horizontal = QhSpacing.xs,
                        vertical = 2.dp,
                    ),
                ) {
                    Text(actionLabel, style = MaterialTheme.typography.labelLarge)
                }
            }
            if (expanded != null && onToggle != null) {
                Text(
                    if (expanded) "收起" else "展开",
                    color = Muted,
                    style = MaterialTheme.typography.labelMedium,
                )
                QhIcon(
                    if (expanded) QhIcons.Filled.KeyboardArrowUp else QhIcons.Filled.KeyboardArrowDown,
                    contentDescription = if (expanded) "收起已完成任务" else "展开已完成任务",
                    tint = Muted,
                    modifier = Modifier.size(18.dp),
                )
            }
        }
    }
}

private fun hasTaskMetadata(task: Task, showSchedule: Boolean, checklistCount: Int, tagCount: Int): Boolean =
    task.pinned ||
        showSchedule ||
        task.deadlineDate.isNotBlank() ||
        task.priority != TaskPriority.NONE ||
        task.reminderTimesJson.isNotBlank() ||
        task.isRepeating ||
        task.url.isNotBlank() ||
        task.kanbanStatus.isNotBlank() ||
        checklistCount > 0 ||
        tagCount > 0

// Accept bare domains but reject non-http(s) schemes; failures stay in a local toast.
private fun openTaskUrl(context: Context, rawUrl: String) {
    val value = rawUrl.trim()
    if (value.isBlank()) return
    val normalized = if (Regex("^https?://", RegexOption.IGNORE_CASE).containsMatchIn(value)) {
        value
    } else {
        "https://$value"
    }
    val uri = runCatching { Uri.parse(normalized) }.getOrNull()
    if (uri == null || uri.scheme !in setOf("http", "https") || uri.host.isNullOrBlank()) {
        Toast.makeText(context, "请输入有效的网页链接", Toast.LENGTH_SHORT).show()
        return
    }
    runCatching { context.startActivity(Intent(Intent.ACTION_VIEW, uri)) }
        .onFailure { Toast.makeText(context, "没有可打开此链接的应用", Toast.LENGTH_SHORT).show() }
}

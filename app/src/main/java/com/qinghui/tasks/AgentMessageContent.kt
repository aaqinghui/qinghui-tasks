// Render assistant messages and start press feedback only after recognition.
// See docs/AGENT_PAGE_UX.md and HarmonyOS components/AgentMessageContent.ets.
// Approval matching follows the shared QhInteractionRules contract.
package com.qinghui.tasks

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.tween
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import com.qinghui.tasks.design.QhMotion
import com.qinghui.tasks.design.QhOpacity
import kotlinx.coroutines.launch
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.unit.dp
import com.qinghui.tasks.design.QhIcon
import com.qinghui.tasks.design.QhIcons as Icons
import com.qinghui.tasks.design.QhRadius
import com.qinghui.tasks.design.QhSpacing
import com.qinghui.tasks.design.QhSpinner

/**
 * Message rendering for the assistant transcript: user bubbles, assistant markdown/thinking,
 * tool-call rows and result cards.
 *
 * Tool rows are the visible half of the approval contract: a pending write call reopens the
 * approval sheet while read calls expand their arguments. External results carry `readOnly` and
 * must never render an open-task affordance. Harmony counterpart:
 * harmony/entry/src/main/ets/components/AgentMessageContent.ets.
 */
@OptIn(ExperimentalFoundationApi::class)
@Composable
internal fun AgentMessageRow(
    message: AgentChatMessage,
    markdown: List<MarkdownBlock>?,
    truncated: Boolean = false,
    selectable: Boolean = false,
    thinkingExpanded: Boolean = false,
    streamingThinking: Boolean = false,
    expandedTools: Set<String> = emptySet(),
    pendingApprovalCallId: String = "",
    projectNames: Map<String, String> = emptyMap(),
    onToggleThinking: () -> Unit = {},
    onToggleTool: (String) -> Unit = {},
    onReopenApproval: (String) -> Unit = {},
    onLongPress: ((AgentChatMessage) -> Unit)? = null,
    onTap: () -> Unit = {},
    onOpenLink: (String) -> Unit,
    onOpenTask: (String) -> Unit = {},
) {
    BoxWithConstraints(Modifier.fillMaxWidth()) {
        val bubbleMaxWidth = maxWidth * 0.86f
        if (message.user) {
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.End) {
                Surface(
                    color = BlueSoft,
                    shape = RoundedCornerShape(QhRadius.input),
                    modifier = Modifier.widthIn(max = bubbleMaxWidth).combinedClickable(
                        onClick = onTap,
                        onLongClickLabel = "消息操作",
                        onLongClick = if (selectable) {
                            null
                        } else {
                            onLongPress?.let { handler -> { handler(message) } }
                        },
                    ),
                ) {
                    Column(Modifier.padding(horizontal = QhSpacing.sm, vertical = QhSpacing.xs)) {
                        val body: @Composable () -> Unit = {
                            Text(
                                message.text,
                                style = MaterialTheme.typography.bodyLarge,
                                color = Ink,
                            )
                        }
                        if (selectable) SelectionContainer { body() } else body()
                    }
                }
            }
        } else {
            // Only recognition fires the pulse. Down, a short tap or a scroll
            // must not start Material's default press ripple (AgentMessageContent.ets).
            val pulse = remember(message.id) { Animatable(1f) }
            val scope = rememberCoroutineScope()
            val tint = Ink
            Column(
                Modifier
                    .fillMaxWidth()
                    .drawBehind {
                        val progress = pulse.value
                        if (progress < 1f) {
                            val width = size.width * progress
                            drawRect(tint.copy(alpha = QhOpacity.Pressed * (1f - progress)),
                                topLeft = Offset((size.width - width) / 2f, 0f), size = Size(width, size.height))
                        }
                    }
                    .combinedClickable(
                        interactionSource = remember(message.id) { MutableInteractionSource() },
                        indication = null,
                        onClick = onTap,
                        onLongClickLabel = "消息操作",
                        onLongClick = if (selectable) null else onLongPress?.let { handler ->
                            {
                                scope.launch {
                                    pulse.snapTo(0f)
                                    pulse.animateTo(1f, tween(QhMotion.Standard, easing = LinearEasing))
                                }
                                handler(message)
                            }
                        },
                    ),
            ) {
                if (message.hasThinking) {
                    AgentThinkingRow(
                        thinking = message.thinking,
                        seconds = message.thinkingSeconds,
                        streaming = streamingThinking,
                        expanded = thinkingExpanded,
                        selectable = selectable,
                        onToggle = onToggleThinking,
                    )
                    if (message.text.isNotBlank() || message.toolCalls.isNotEmpty()) {
                        Spacer(Modifier.size(QhSpacing.xs))
                    }
                }
                if (message.text.isNotBlank()) {
                    if (markdown != null) {
                        QhMarkdownMessage(
                            blocks = markdown,
                            fallback = message.text,
                            truncated = truncated,
                            selectable = selectable,
                            onOpenLink = onOpenLink,
                        )
                    } else {
                        val body: @Composable () -> Unit = {
                            Text(
                                message.text,
                                style = MaterialTheme.typography.bodyLarge,
                                color = Ink,
                            )
                        }
                        if (selectable) SelectionContainer { body() } else body()
                    }
                }
                if (message.toolCalls.isNotEmpty()) {
                    if (message.text.isNotBlank()) Spacer(Modifier.size(QhSpacing.xs))
                    Column(verticalArrangement = Arrangement.spacedBy(QhSpacing.xxs)) {
                        message.toolCalls.forEach { call ->
                            AgentToolCallRow(
                                call = call,
                                expanded = call.callId in expandedTools,
                                approvalPending = call.awaitsApproval(pendingApprovalCallId),
                                projectNames = projectNames,
                                onToggle = {
                                    if (call.awaitsApproval(pendingApprovalCallId)) {
                                        // A pending write reopens consent; expanding must never be a
                                        // way to inspect the operation without deciding.
                                        if (call.isWrite) onReopenApproval(call.callId)
                                    } else {
                                        onToggleTool(call.callId)
                                    }
                                },
                                onOpenTask = onOpenTask,
                            )
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun AgentThinkingRow(
    thinking: String,
    seconds: Int?,
    streaming: Boolean,
    expanded: Boolean,
    selectable: Boolean,
    onToggle: () -> Unit,
) {
    val label = when {
        streaming -> "正在思考…"
        seconds != null && seconds > 0 -> "已思考 ${seconds} 秒"
        else -> "思考过程"
    }
    Column(
        Modifier
            .fillMaxWidth()
            .clickable(onClick = onToggle)
            .semantics {
                role = Role.Button
                contentDescription = when {
                    streaming -> "助手正在思考"
                    expanded -> "思考过程，已展开"
                    else -> "思考过程，已折叠"
                }
            },
    ) {
        Row(
            Modifier.fillMaxWidth().heightIn(min = 32.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(QhSpacing.xxs),
        ) {
            if (streaming) {
                QhSpinner()
            } else {
                QhIcon(Icons.Outlined.Assistant, null, tint = MutedStrong, size = 15.dp)
            }
            Text(
                label,
                style = MaterialTheme.typography.labelMedium,
                color = MutedStrong,
                modifier = Modifier.weight(1f),
            )
            QhIcon(
                if (expanded) Icons.Filled.KeyboardArrowUp else Icons.Filled.KeyboardArrowDown,
                null,
                tint = Muted,
                size = 18.dp,
            )
        }
        if (expanded && thinking.isNotBlank()) {
            Surface(
                color = ControlSurface,
                shape = RoundedCornerShape(QhRadius.md),
                modifier = Modifier.fillMaxWidth(),
            ) {
                Row(
                    Modifier
                        .fillMaxWidth()
                        .height(IntrinsicSize.Min)
                        .padding(horizontal = QhSpacing.sm, vertical = QhSpacing.xs),
                ) {
                    Box(
                        Modifier
                            .width(2.dp)
                            .fillMaxHeight()
                            .background(Line, RoundedCornerShape(QhRadius.pill)),
                    )
                    val body: @Composable () -> Unit = {
                        Text(
                            thinking,
                            modifier = Modifier.padding(start = QhSpacing.sm),
                            style = MaterialTheme.typography.bodyMedium,
                            color = MutedStrong,
                        )
                    }
                    if (selectable) SelectionContainer { body() } else body()
                }
            }
        }
    }
}

@Composable
private fun AgentToolCallRow(
    call: AgentToolCallView,
    expanded: Boolean,
    approvalPending: Boolean,
    projectNames: Map<String, String>,
    onToggle: () -> Unit,
    onOpenTask: (String) -> Unit,
) {
    val statusColor = when {
        approvalPending -> Amber
        call.status == "failed" || call.result?.failed == true -> HighRed
        call.status == "pending" || call.status == "running" || call.status == "sleeping" || call.status == "waiting" -> Blue
        else -> Muted
    }
    val statusLabel = if (approvalPending) "等待确认" else call.statusLabel()
    Column(
        Modifier
            .fillMaxWidth()
            .clickable(onClick = onToggle)
            .semantics(mergeDescendants = true) {
                role = Role.Button
                contentDescription = if (approvalPending) {
                    "${call.label}，等待确认"
                } else {
                    call.accessibleLabel()
                }
            },
    ) {
        Row(
            Modifier.fillMaxWidth().heightIn(min = 40.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(QhSpacing.xs),
        ) {
            when {
                approvalPending ->
                    QhIcon(Icons.Filled.AccessTime, null, tint = Amber, size = 18.dp)
                call.status == "pending" || call.status == "running" || call.status == "sleeping" || call.status == "waiting" ->
                    QhSpinner()
                call.completed ->
                    QhIcon(Icons.Filled.CheckCircle, null, tint = Green, size = 18.dp)
                call.status == "failed" || call.result?.failed == true ->
                    QhIcon(Icons.Filled.Close, null, tint = HighRed, size = 18.dp)
                else ->
                    QhIcon(Icons.Filled.Remove, null, tint = Muted, size = 18.dp)
            }
            Text(
                call.label,
                style = MaterialTheme.typography.labelLarge,
                color = Ink,
            )
            if (call.inputSummary.isNotBlank()) {
                Text(
                    call.inputSummary,
                    style = MaterialTheme.typography.bodySmall,
                    color = MutedStrong,
                    maxLines = 1,
                    overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis,
                    modifier = Modifier.weight(1f),
                )
            } else {
                Spacer(Modifier.weight(1f))
            }
            Text(
                statusLabel,
                style = MaterialTheme.typography.bodySmall,
                color = statusColor,
            )
            QhIcon(
                if (expanded) Icons.Filled.KeyboardArrowUp else Icons.Filled.KeyboardArrowDown,
                null,
                tint = Muted,
                size = 18.dp,
            )
        }
        if (expanded) {
            Surface(
                color = ControlSurface,
                shape = RoundedCornerShape(QhRadius.md),
                modifier = Modifier.fillMaxWidth().padding(top = QhSpacing.xxs),
            ) {
                Column(
                    Modifier.padding(QhSpacing.sm),
                    verticalArrangement = Arrangement.spacedBy(QhSpacing.xxs),
                ) {
                    if (call.inputSummary.isNotBlank()) {
                        Text(
                            call.inputSummary,
                            style = MaterialTheme.typography.bodySmall,
                            color = MutedStrong,
                        )
                    }
                    if (call.resultSummary.isNotBlank() && (call.completed || call.status == "failed")) {
                        Text(
                            call.resultSummary,
                            style = MaterialTheme.typography.bodySmall,
                            color = if (call.status == "failed" || call.result?.failed == true) {
                                HighRed
                            } else {
                                Muted
                            },
                        )
                    }
                    if (call.error.isNotBlank()) {
                        Text(
                            call.error,
                            style = MaterialTheme.typography.bodySmall,
                            color = HighRed,
                        )
                    }
                    val raw = call.arguments?.toString(2).orEmpty()
                    if (raw.isNotBlank()) {
                        Text(
                            "原始参数",
                            style = MaterialTheme.typography.labelSmall,
                            color = Muted,
                        )
                        Text(
                            raw,
                            style = MaterialTheme.typography.bodySmall.copy(fontFamily = FontFamily.Monospace),
                            color = MutedStrong,
                            modifier = Modifier.padding(top = 2.dp),
                        )
                    }
                }
            }
        }
        call.result?.let { result ->
            // Read-only external results have no local task row, so no result card/open action.
            if (!result.readOnly &&
                (result.taskId.isNotBlank() || result.title.isNotBlank() || result.deleted)
            ) {
                Spacer(Modifier.size(QhSpacing.xxs))
                AgentResultCard(
                    result = result,
                    projectNames = projectNames,
                    onOpenTask = onOpenTask,
                )
            }
        }
    }
}

@Composable
private fun AgentResultCard(
    result: AgentToolResultView,
    projectNames: Map<String, String>,
    onOpenTask: (String) -> Unit,
) {
    Surface(
        color = com.qinghui.tasks.Surface,
        shape = RoundedCornerShape(QhRadius.md),
        border = androidx.compose.foundation.BorderStroke(0.5.dp, Line),
        modifier = Modifier
            .fillMaxWidth()
            .then(
                if (result.taskId.isNotBlank() && !result.deleted) {
                    Modifier
                        .clickable { onOpenTask(result.taskId) }
                        .semantics {
                            role = Role.Button
                            contentDescription = "打开任务 ${result.title}"
                        }
                } else {
                    Modifier
                },
            ),
    ) {
        Column(
            Modifier.padding(QhSpacing.sm),
            verticalArrangement = Arrangement.spacedBy(2.dp),
        ) {
            Text(
                if (result.deleted) "任务已移到最近删除" else result.title.ifBlank { "任务已更新" },
                style = MaterialTheme.typography.titleSmall,
                color = if (result.failed) HighRed else Ink,
            )
            val schedule = listOf(result.dueDate, result.dueTime).filter { it.isNotBlank() }.joinToString(" ")
            if (schedule.isNotBlank()) {
                Text(schedule, style = MaterialTheme.typography.bodySmall, color = MutedStrong)
            }
            if (result.projectId.isNotBlank()) {
                Text(
                    "清单：${projectNames[result.projectId] ?: result.projectId}",
                    style = MaterialTheme.typography.bodySmall,
                    color = Muted,
                )
            }
        }
    }
}

package com.qinghui.tasks

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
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
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.qinghui.tasks.design.QhAlertDialog
import com.qinghui.tasks.design.QhConfirmDialog
import com.qinghui.tasks.design.QhIcon
import com.qinghui.tasks.design.QhIcons as Icons
import com.qinghui.tasks.design.QhIconButton
import com.qinghui.tasks.design.QhMenu
import com.qinghui.tasks.design.QhMenuOption
import com.qinghui.tasks.design.QhMenuSection
import com.qinghui.tasks.design.QhOutlinedTextField
import com.qinghui.tasks.design.QhRadius
import com.qinghui.tasks.design.QhSpacing
import com.qinghui.tasks.design.QhTextButton
import com.qinghui.tasks.design.QhTopAppBar

internal data class AgentConversationView(
    val id: String,
    val title: String,
    val current: Boolean,
    val updatedAt: Long = 0L,
)

@Composable
internal fun AgentHistoryPage(
    conversations: List<AgentConversationView>,
    loading: Boolean = false,
    error: String = "",
    timeText: (Long) -> String,
    onBack: () -> Unit,
    onRetry: () -> Unit = {},
    onOpen: (AgentConversationView) -> Unit,
    onRename: (AgentConversationView, String) -> Unit,
    onDelete: (AgentConversationView) -> Unit,
) {
    var renameTarget by remember { mutableStateOf<AgentConversationView?>(null) }
    var renameText by remember { mutableStateOf("") }
    var deleteTarget by remember { mutableStateOf<AgentConversationView?>(null) }

    Dialog(
        onDismissRequest = onBack,
        properties = DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false),
    ) {
        Surface(Modifier.fillMaxSize(), color = Canvas) {
            Column(Modifier.fillMaxSize()) {
                QhTopAppBar(
                    title = { Text("会话历史", style = MaterialTheme.typography.headlineSmall) },
                    navigationIcon = {
                        QhIconButton(onClick = onBack) {
                            QhIcon(Icons.AutoMirrored.Filled.ArrowBack, "返回")
                        }
                    },
                )
                if (loading && conversations.isEmpty()) {
                    Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                        Text("正在加载会话", color = Muted)
                    }
                } else if (error.isNotBlank() && conversations.isEmpty()) {
                    Column(
                        Modifier.fillMaxSize(),
                        horizontalAlignment = Alignment.CenterHorizontally,
                        verticalArrangement = Arrangement.Center,
                    ) {
                        Text(error, color = HighRed)
                        QhTextButton(onClick = onRetry) { Text("重试") }
                    }
                } else if (conversations.isEmpty()) {
                    Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                        Text("暂无会话", color = Muted)
                    }
                } else {
                    LazyColumn(
                        Modifier.fillMaxSize().navigationBarsPadding(),
                        contentPadding = androidx.compose.foundation.layout.PaddingValues(
                            horizontal = QhSpacing.md,
                            vertical = QhSpacing.sm,
                        ),
                        verticalArrangement = Arrangement.spacedBy(QhSpacing.xs),
                    ) {
                        items(conversations, key = { it.id }) { conversation ->
                            AgentHistoryRow(
                                conversation = conversation,
                                timeText = timeText(conversation.updatedAt),
                                onOpen = { onOpen(conversation) },
                                onRename = {
                                    renameTarget = conversation
                                    renameText = conversation.title
                                },
                                onDelete = { deleteTarget = conversation },
                            )
                        }
                    }
                }
            }
        }
    }

    renameTarget?.let { target ->
        QhAlertDialog(
            onDismissRequest = { renameTarget = null },
            title = { Text("重命名会话") },
            text = {
                QhOutlinedTextField(
                    value = renameText,
                    onValueChange = { renameText = it.take(40) },
                    label = { Text("会话名称") },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth(),
                )
            },
            confirmButton = {
                QhTextButton(
                    enabled = renameText.isNotBlank(),
                    onClick = {
                        onRename(target, renameText.trim())
                        renameTarget = null
                    },
                ) { Text("保存") }
            },
            dismissButton = {
                QhTextButton(onClick = { renameTarget = null }) { Text("取消") }
            },
        )
    }

    deleteTarget?.let { target ->
        QhConfirmDialog(
            title = "删除会话？",
            message = "删除后从历史中移除，当前会话会切换到新会话。",
            confirmLabel = "删除",
            destructive = true,
            onConfirm = {
                onDelete(target)
                deleteTarget = null
            },
            onDismiss = { deleteTarget = null },
        )
    }
}

@Composable
private fun AgentHistoryRow(
    conversation: AgentConversationView,
    timeText: String,
    onOpen: () -> Unit,
    onRename: () -> Unit,
    onDelete: () -> Unit,
) {
    Surface(
        color = com.qinghui.tasks.Surface,
        shape = androidx.compose.foundation.shape.RoundedCornerShape(QhRadius.md),
        modifier = Modifier
            .fillMaxWidth()
            .clickable(onClick = onOpen)
            .semantics {
                role = Role.Button
                contentDescription = "打开会话 ${conversation.title}，$timeText"
            },
    ) {
        Row(
            Modifier.fillMaxWidth().padding(start = QhSpacing.md, top = QhSpacing.sm, bottom = QhSpacing.sm),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Column(Modifier.weight(1f)) {
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(QhSpacing.xs),
                ) {
                    Text(
                        conversation.title,
                        style = MaterialTheme.typography.titleSmall,
                        color = Ink,
                        maxLines = 2,
                        overflow = TextOverflow.Ellipsis,
                    )
                    if (conversation.current) {
                        Text("当前", style = MaterialTheme.typography.labelSmall, color = Blue)
                    }
                }
                Spacer(Modifier.size(2.dp))
                Text(
                    timeText,
                    style = MaterialTheme.typography.bodySmall,
                    color = Muted,
                )
            }
            QhMenu(
                buttonDescription = "会话 ${conversation.title} 的操作",
                sections = listOf(
                    QhMenuSection(
                        options = listOf(
                            QhMenuOption("重命名", icon = Icons.Filled.Edit, onClick = onRename),
                            QhMenuOption("删除", icon = Icons.Filled.DeleteOutline, onClick = onDelete),
                        ),
                    ),
                ),
            )
        }
    }
}

package com.qinghui.tasks

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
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
import com.qinghui.tasks.design.QhButton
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

internal fun validateAgentPrompt(label: String, content: String): String? {
    val trimmedLabel = label.trim()
    val trimmedContent = content.trim()
    return when {
        trimmedLabel.isEmpty() -> "标签不能为空"
        trimmedLabel.length > 20 -> "标签不能超过 20 个字符"
        trimmedContent.isEmpty() -> "内容不能为空"
        trimmedContent.length > 2000 -> "内容不能超过 2000 个字符"
        else -> null
    }
}

private data class AgentPromptDraft(
    val id: String?,
    val label: String,
    val content: String,
)

@Composable
internal fun AgentPromptManagerPage(
    prompts: List<AgentPromptItem>,
    onBack: () -> Unit,
    onCreate: (label: String, content: String) -> String?,
    onUpdate: (id: String, label: String, content: String) -> String?,
    onDelete: (id: String) -> Unit,
) {
    var editor by remember { mutableStateOf<AgentPromptDraft?>(null) }
    var deleteTarget by remember { mutableStateOf<AgentPromptItem?>(null) }
    var editorError by remember { mutableStateOf("") }
    var label by remember { mutableStateOf("") }
    var content by remember { mutableStateOf("") }

    fun openEditor(item: AgentPromptItem?) {
        editor = AgentPromptDraft(item?.id, item?.label.orEmpty(), item?.content.orEmpty())
        label = item?.label.orEmpty()
        content = item?.content.orEmpty()
        editorError = ""
    }

    Dialog(
        onDismissRequest = onBack,
        properties = DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false),
    ) {
        Surface(Modifier.fillMaxSize(), color = Canvas) {
            Column(Modifier.fillMaxSize()) {
                QhTopAppBar(
                    title = { Text("自定义提示词", style = MaterialTheme.typography.headlineSmall) },
                    navigationIcon = {
                        QhIconButton(onClick = onBack) {
                            QhIcon(Icons.AutoMirrored.Filled.ArrowBack, "返回")
                        }
                    },
                    actions = {
                        QhIconButton(onClick = { openEditor(null) }) {
                            QhIcon(Icons.Filled.Add, "新建提示词")
                        }
                    },
                )
                if (prompts.isEmpty()) {
                    Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                        Column(
                            horizontalAlignment = Alignment.CenterHorizontally,
                            verticalArrangement = Arrangement.spacedBy(QhSpacing.sm),
                        ) {
                            Text("暂无提示词", color = Muted)
                            QhButton(onClick = { openEditor(null) }) { Text("新建提示词") }
                        }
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
                        items(prompts, key = { it.id }) { prompt ->
                            AgentPromptRow(
                                prompt = prompt,
                                onOpen = { openEditor(prompt) },
                                onEdit = { openEditor(prompt) },
                                onDelete = { deleteTarget = prompt },
                            )
                        }
                    }
                }
            }
        }
    }

    editor?.let { draft ->
        QhAlertDialog(
            onDismissRequest = { editor = null },
            title = { Text(if (draft.id == null) "新建提示词" else "编辑提示词") },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(QhSpacing.sm)) {
                    QhOutlinedTextField(
                        value = label,
                        onValueChange = {
                            label = it.take(20)
                            editorError = ""
                        },
                        label = { Text("标签") },
                        placeholder = { Text("请输入提示词标签") },
                        singleLine = true,
                        modifier = Modifier.fillMaxWidth(),
                    )
                    QhOutlinedTextField(
                        value = content,
                        onValueChange = {
                            content = it.take(2000)
                            editorError = ""
                        },
                        label = { Text("内容") },
                        placeholder = { Text("请输入提示词内容") },
                        minLines = 4,
                        maxLines = 8,
                        supportingText = { Text("${content.length}/2000") },
                        modifier = Modifier.fillMaxWidth(),
                    )
                    if (editorError.isNotBlank()) {
                        Text(editorError, color = HighRed, style = MaterialTheme.typography.bodySmall)
                    }
                }
            },
            confirmButton = {
                QhTextButton(onClick = {
                    val validation = validateAgentPrompt(label, content)
                    if (validation != null) {
                        editorError = validation
                    } else {
                        val error = if (draft.id == null) {
                            onCreate(label.trim(), content.trim())
                        } else {
                            onUpdate(draft.id, label.trim(), content.trim())
                        }
                        if (error == null) {
                            editor = null
                        } else {
                            editorError = error
                        }
                    }
                }) { Text("保存") }
            },
            dismissButton = {
                QhTextButton(onClick = { editor = null }) { Text("取消") }
            },
        )
    }

    deleteTarget?.let { prompt ->
        QhConfirmDialog(
            title = "删除提示词？",
            message = "删除后不会再显示在助手空态。",
            confirmLabel = "删除",
            destructive = true,
            onConfirm = {
                onDelete(prompt.id)
                deleteTarget = null
            },
            onDismiss = { deleteTarget = null },
        )
    }
}

@Composable
private fun AgentPromptRow(
    prompt: AgentPromptItem,
    onOpen: () -> Unit,
    onEdit: () -> Unit,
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
                contentDescription = "编辑提示词 ${prompt.label}"
            },
    ) {
        Row(
            Modifier
                .fillMaxWidth()
                .heightIn(min = 64.dp)
                .padding(start = QhSpacing.md, top = QhSpacing.sm, bottom = QhSpacing.sm),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Column(Modifier.weight(1f)) {
                Text(
                    prompt.label,
                    style = MaterialTheme.typography.titleSmall,
                    color = Ink,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
                Text(
                    prompt.content,
                    style = MaterialTheme.typography.bodySmall,
                    color = Muted,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
            QhMenu(
                buttonDescription = "提示词 ${prompt.label} 的操作",
                sections = listOf(
                    QhMenuSection(
                        options = listOf(
                            QhMenuOption("编辑", icon = Icons.Filled.Edit, onClick = onEdit),
                            QhMenuOption("删除", icon = Icons.Filled.DeleteOutline, onClick = onDelete),
                        ),
                    ),
                ),
            )
        }
    }
}

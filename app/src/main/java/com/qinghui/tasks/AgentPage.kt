package com.qinghui.tasks

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.qinghui.tasks.design.QhButton
import com.qinghui.tasks.design.QhButtonVariant
import com.qinghui.tasks.design.QhChip
import com.qinghui.tasks.design.QhOutlinedTextField
import com.qinghui.tasks.design.QhSpacing
import com.qinghui.tasks.design.QhTextButton
import com.qinghui.tasks.design.QhTopAppBar

/**
 * The Agent page's first-run state. Conversation rendering and streaming are added on top of
 * this shell; the page never fabricates assistant messages when the runtime is not configured.
 */
@Composable
internal fun AgentPage(
    configured: Boolean,
    onOpenHistory: () -> Unit,
    onNewConversation: () -> Unit,
    onSendUnavailable: () -> Unit,
    modifier: Modifier = Modifier,
) {
    var draft by remember { mutableStateOf("") }
    val suggestions = listOf(
        "明天下午三点提醒我交周报",
        "这周还有哪些没完成的任务",
        "把「整理书桌」移到生活清单",
    )

    Column(modifier.fillMaxSize()) {
        QhTopAppBar(
            title = { Text("助手", style = MaterialTheme.typography.titleLarge) },
            actions = {
                QhTextButton(onClick = onNewConversation) { Text("新会话") }
                QhTextButton(onClick = onOpenHistory) { Text("历史") }
            },
        )
        Box(
            Modifier
                .weight(1f)
                .fillMaxWidth()
                .padding(horizontal = QhSpacing.xl),
            contentAlignment = Alignment.Center,
        ) {
            Column(
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(QhSpacing.md),
            ) {
                Box(
                    Modifier.size(64.dp).background(BlueSoft, CircleShape),
                    contentAlignment = Alignment.Center,
                ) {
                    Text("AI", style = MaterialTheme.typography.titleLarge, color = Blue)
                }
                Text(
                    "清辉助手",
                    style = MaterialTheme.typography.titleLarge,
                    color = Ink,
                )
                Text(
                    if (configured) {
                        "可以直接创建、整理和查询任务。"
                    } else {
                        "模型尚未配置。配置后可以直接创建、整理和查询任务。"
                    },
                    style = MaterialTheme.typography.bodyMedium,
                    color = Muted,
                    textAlign = TextAlign.Center,
                )
                Column(verticalArrangement = Arrangement.spacedBy(QhSpacing.xs)) {
                    suggestions.forEach { suggestion ->
                        QhChip(
                            label = suggestion,
                            selected = false,
                            onClick = { draft = suggestion },
                            modifier = Modifier.fillMaxWidth(),
                            variant = com.qinghui.tasks.design.QhChipVariant.Filter,
                        )
                    }
                }
            }
        }
        AgentComposer(
            draft = draft,
            onDraftChange = { draft = it },
            enabled = configured,
            onSend = onSendUnavailable,
        )
    }
}

@Composable
private fun AgentComposer(
    draft: String,
    onDraftChange: (String) -> Unit,
    enabled: Boolean,
    onSend: () -> Unit,
) {
    Row(
        Modifier
            .fillMaxWidth()
            .imePadding()
            .navigationBarsPadding()
            .padding(horizontal = QhSpacing.md, vertical = QhSpacing.sm),
        horizontalArrangement = Arrangement.spacedBy(QhSpacing.xs),
        verticalAlignment = Alignment.Bottom,
    ) {
        QhOutlinedTextField(
            value = draft,
            onValueChange = onDraftChange,
            modifier = Modifier.weight(1f),
            enabled = true,
            placeholder = { Text(if (enabled) "输入任务或问题" else "配置模型后开始") },
            minLines = 1,
            maxLines = 5,
            keyboardOptions = KeyboardOptions(imeAction = ImeAction.Send),
        )
        QhButton(
            onClick = {
                if (draft.isNotBlank()) onSend()
            },
            enabled = enabled && draft.isNotBlank(),
            variant = QhButtonVariant.Primary,
            modifier = Modifier.padding(bottom = 2.dp),
        ) {
            Text("发送")
        }
    }
}

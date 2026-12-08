package com.qinghui.tasks

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.qinghui.tasks.design.QhAgentPromptChip
import com.qinghui.tasks.design.QhButton
import com.qinghui.tasks.design.QhButtonVariant
import com.qinghui.tasks.design.QhChip
import com.qinghui.tasks.design.QhChipVariant
import com.qinghui.tasks.design.QhIcon
import com.qinghui.tasks.design.QhIcons as Icons
import com.qinghui.tasks.design.QhOutlinedTextField
import com.qinghui.tasks.design.QhRadius
import com.qinghui.tasks.design.QhSpacing
import com.qinghui.tasks.design.QhSpinner
import com.qinghui.tasks.design.QhTextButton

@Composable
internal fun AgentEmptyState(
    configured: Boolean,
    connecting: Boolean,
    prompts: List<AgentPromptItem>,
    onConfigure: () -> Unit,
    onPrompt: (AgentPromptItem) -> Unit,
    onManagePrompts: () -> Unit,
    modifier: Modifier = Modifier,
) {
    Box(modifier, contentAlignment = Alignment.Center) {
        Column(
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(QhSpacing.md, Alignment.CenterVertically),
            modifier = Modifier
                .fillMaxSize()
                .verticalScroll(rememberScrollState())
                .padding(horizontal = QhSpacing.xl, vertical = QhSpacing.md),
        ) {
            if (connecting) {
                QhSpinner()
                Text("正在连接助手", style = MaterialTheme.typography.bodyMedium, color = Muted)
            } else {
                Box(
                    Modifier.size(64.dp).background(BlueSoft, CircleShape),
                    contentAlignment = Alignment.Center,
                ) {
                    QhIcon(Icons.Outlined.Assistant, null, tint = Blue, size = 30.dp)
                }
                Text("清辉助手", style = MaterialTheme.typography.titleLarge, color = Ink)
                Text(
                    if (configured) {
                        "可以直接创建、整理和查询任务。"
                    } else {
                        "模型尚未配置。填写提供商、接口地址、模型和 API Key 后开始。"
                    },
                    style = MaterialTheme.typography.bodyMedium,
                    color = Muted,
                    textAlign = TextAlign.Center,
                )
                if (!configured) {
                    QhButton(onClick = onConfigure) { Text("配置模型") }
                } else if (prompts.isEmpty()) {
                    Text("还没有自定义提示词", style = MaterialTheme.typography.bodySmall, color = Muted)
                    QhTextButton(onClick = onManagePrompts) { Text("添加提示词") }
                } else {
                    prompts.chunked(2).forEach { rowItems ->
                        Row(
                            Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.spacedBy(QhSpacing.xs),
                        ) {
                            rowItems.forEach { prompt ->
                                QhAgentPromptChip(
                                    label = prompt.label,
                                    onClick = { onPrompt(prompt) },
                                    modifier = Modifier.weight(1f),
                                )
                            }
                            if (rowItems.size == 1) Spacer(Modifier.weight(1f))
                        }
                    }
                    QhTextButton(onClick = onManagePrompts) { Text("管理提示词") }
                }
            }
        }
    }
}

@Composable
internal fun BackToLatestButton(
    modifier: Modifier = Modifier,
    onClick: () -> Unit,
) {
    Surface(
        modifier = modifier
            .clickable(onClick = onClick)
            .semantics {
                role = Role.Button
                contentDescription = "回到最新"
            },
        color = com.qinghui.tasks.Surface,
        shape = androidx.compose.foundation.shape.RoundedCornerShape(QhRadius.pill),
        shadowElevation = 3.dp,
    ) {
        Row(
            Modifier.padding(horizontal = QhSpacing.sm, vertical = QhSpacing.xs),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(QhSpacing.xxs),
        ) {
            QhIcon(Icons.Filled.ArrowDownward, null, tint = Blue, size = 18.dp)
            Text("回到最新", style = MaterialTheme.typography.labelLarge, color = Ink)
        }
    }
}

@Composable
internal fun AgentThinkingChoiceRow(
    label: String,
    selected: Boolean,
    onClick: () -> Unit,
) {
    Row(
        Modifier
            .fillMaxWidth()
            .clickable(onClick = onClick)
            .padding(vertical = QhSpacing.sm, horizontal = QhSpacing.xs),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(label, style = MaterialTheme.typography.bodyLarge, color = Ink, modifier = Modifier.weight(1f))
        if (selected) QhIcon(Icons.Filled.Check, "已选择", tint = Blue, size = 18.dp)
    }
}

@Composable
internal fun AgentComposer(
    draft: String,
    onDraftChange: (String) -> Unit,
    configured: Boolean,
    enabled: Boolean,
    busy: Boolean,
    thinkingLabel: String?,
    onThinkingClick: () -> Unit,
    focusRequester: FocusRequester,
    onSend: () -> Unit,
    onStop: () -> Unit,
) {
    Column(
        Modifier
            .fillMaxWidth()
            .imePadding()
            .navigationBarsPadding()
            .padding(horizontal = QhSpacing.md, vertical = QhSpacing.sm),
    ) {
        Surface(
            color = com.qinghui.tasks.Surface,
            shape = androidx.compose.foundation.shape.RoundedCornerShape(QhRadius.lg),
            border = androidx.compose.foundation.BorderStroke(1.dp, Line),
            modifier = Modifier.fillMaxWidth(),
        ) {
            Column(
                Modifier.padding(QhSpacing.sm),
                verticalArrangement = Arrangement.spacedBy(QhSpacing.xs),
            ) {
                QhOutlinedTextField(
                    value = draft,
                    onValueChange = onDraftChange,
                    modifier = Modifier.fillMaxWidth().focusRequester(focusRequester),
                    enabled = enabled,
                    placeholder = { Text(if (configured) "输入任务或问题" else "配置模型后开始") },
                    minLines = 1,
                    maxLines = 5,
                    keyboardOptions = KeyboardOptions(imeAction = ImeAction.Send),
                    keyboardActions = KeyboardActions(
                        onSend = {
                            if (enabled && !busy && draft.isNotBlank()) onSend()
                        },
                    ),
                )
                Row(
                    Modifier.fillMaxWidth(),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(QhSpacing.xs),
                ) {
                    if (thinkingLabel != null) {
                        QhChip(
                            label = thinkingLabel,
                            selected = true,
                            onClick = onThinkingClick,
                            variant = QhChipVariant.Filter,
                        )
                    }
                    Spacer(Modifier.weight(1f))
                    if (busy) {
                        QhButton(onClick = onStop, variant = QhButtonVariant.Secondary) { Text("停止") }
                    } else {
                        QhButton(
                            onClick = { if (draft.isNotBlank()) onSend() },
                            enabled = enabled && draft.isNotBlank(),
                            variant = QhButtonVariant.Primary,
                        ) { Text("发送") }
                    }
                }
            }
        }
    }
}

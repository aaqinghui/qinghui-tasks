package com.qinghui.tasks

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.qinghui.tasks.agent.AgentPromptTemplate
import com.qinghui.tasks.design.QhChip
import com.qinghui.tasks.design.QhChipVariant
import com.qinghui.tasks.design.QhIcon
import com.qinghui.tasks.design.QhIcons as Icons
import com.qinghui.tasks.design.QhIconButton
import com.qinghui.tasks.design.QhOutlinedTextField
import com.qinghui.tasks.design.QhSettingsSurface
import com.qinghui.tasks.design.QhSpacing
import com.qinghui.tasks.design.QhTextButton
import com.qinghui.tasks.design.QhTopAppBar

@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun AgentSystemPromptPage(
    initial: String,
    onBack: () -> Unit,
    onSave: (String) -> Boolean,
) {
    var prompt by remember(initial) { mutableStateOf(initial) }
    var error by remember { mutableStateOf("") }

    fun save() {
        val validation = AgentPromptTemplate.validate(prompt)
        if (validation != null) {
            error = validation
            return
        }
        if (onSave(prompt.trim())) {
            error = ""
            onBack()
        } else {
            error = "保存失败，请稍后重试"
        }
    }

    Dialog(
        onDismissRequest = onBack,
        properties = DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false),
    ) {
        Surface(Modifier.fillMaxSize(), color = Canvas) {
            Column(Modifier.fillMaxSize()) {
                QhTopAppBar(
                    title = { Text("自定义系统提示词", style = MaterialTheme.typography.headlineSmall) },
                    navigationIcon = {
                        QhTextButton(onClick = onBack) { Text("取消") }
                    },
                    actions = {
                        QhTextButton(onClick = ::save) { Text("保存") }
                    },
                )
                Column(
                    Modifier
                        .fillMaxSize()
                        .verticalScroll(rememberScrollState())
                        .padding(horizontal = QhSpacing.md)
                        .navigationBarsPadding()
                        .imePadding(),
                    verticalArrangement = Arrangement.spacedBy(QhSpacing.sm),
                ) {
                    Text(
                        "追加在系统规则之后，不能覆盖时间、审批和工具规则；仅保存在本机。",
                        style = MaterialTheme.typography.bodySmall,
                        color = MutedStrong,
                    )
                    QhSettingsSurface {
                        Column(
                            Modifier.padding(horizontal = 16.dp, vertical = QhSpacing.sm),
                            verticalArrangement = Arrangement.spacedBy(QhSpacing.xs),
                        ) {
                            QhOutlinedTextField(
                                value = prompt,
                                onValueChange = {
                                    prompt = it.take(AgentPromptTemplate.MAX_LENGTH)
                                    error = ""
                                },
                                label = { Text("指令") },
                                placeholder = { Text("例如：回答先给结论，再给必要步骤。") },
                                minLines = 6,
                                maxLines = 14,
                                supportingText = {
                                    Text("${prompt.length}/${AgentPromptTemplate.MAX_LENGTH}")
                                },
                                isError = error.isNotBlank(),
                                modifier = Modifier.fillMaxWidth(),
                            )
                            FlowRow(
                                horizontalArrangement = Arrangement.spacedBy(QhSpacing.xs),
                                verticalArrangement = Arrangement.spacedBy(QhSpacing.xs),
                            ) {
                                AgentPromptTemplate.variables.forEach { (name, _) ->
                                    QhChip(
                                        label = "{{$name}}",
                                        selected = false,
                                        variant = QhChipVariant.Filter,
                                        onClick = {
                                            val macro = "{{$name}}"
                                            if (prompt.length + macro.length <= AgentPromptTemplate.MAX_LENGTH) {
                                                prompt = if (prompt.isBlank() || prompt.endsWith(" ") ||
                                                    prompt.endsWith("\n")
                                                ) {
                                                    prompt + macro
                                                } else {
                                                    "$prompt $macro"
                                                }
                                            }
                                        },
                                    )
                                }
                            }
                            AgentPromptTemplate.variables.forEach { (name, description) ->
                                Text(
                                    "{{$name}}：$description",
                                    color = Muted,
                                    style = MaterialTheme.typography.labelSmall,
                                )
                            }
                        }
                    }
                    if (error.isNotBlank()) {
                        Text(
                            error,
                            modifier = Modifier.fillMaxWidth(),
                            color = HighRed,
                            style = MaterialTheme.typography.bodyMedium,
                        )
                    }
                    Spacer(Modifier.height(QhSpacing.xl))
                }
            }
        }
    }
}

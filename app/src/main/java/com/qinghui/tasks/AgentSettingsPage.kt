package com.qinghui.tasks

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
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
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.qinghui.tasks.agent.AgentPromptTemplate
import com.qinghui.tasks.agent.AgentSettingsDraft
import com.qinghui.tasks.agent.AgentToolCatalog
import com.qinghui.tasks.design.QhChip
import com.qinghui.tasks.design.QhChipVariant
import com.qinghui.tasks.design.QhIcon
import com.qinghui.tasks.design.QhIconButton
import com.qinghui.tasks.design.QhIcons as Icons
import com.qinghui.tasks.design.QhOutlinedTextField
import com.qinghui.tasks.design.QhSettingsSectionTitle
import com.qinghui.tasks.design.QhSettingsSurface
import com.qinghui.tasks.design.QhSpacing
import com.qinghui.tasks.design.QhSwitch
import com.qinghui.tasks.design.QhTextButton
import com.qinghui.tasks.design.QhTopAppBar

@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun AgentSettingsPage(
    initial: AgentSettingsDraft,
    onDismiss: () -> Unit,
    onSave: (String, String, String, Set<String>, String) -> Boolean,
) {
    var baseUrl by remember(initial) { mutableStateOf(initial.baseUrl) }
    var model by remember(initial) { mutableStateOf(initial.model) }
    var apiKey by remember(initial) { mutableStateOf("") }
    var apiKeyVisible by remember { mutableStateOf(false) }
    var enabledTools by remember(initial) { mutableStateOf(initial.enabledTools) }
    var prompt by remember(initial) { mutableStateOf(initial.promptTemplate) }
    var error by remember { mutableStateOf("") }

    fun toggleTool(name: String) {
        enabledTools = if (name in enabledTools) enabledTools - name else enabledTools + name
    }

    fun save() {
        val url = baseUrl.trim()
        val modelName = model.trim()
        if (url.isBlank() || modelName.isBlank()) {
            error = "接口地址和模型不能为空"
            return
        }
        if (!initial.hasApiKey && apiKey.isBlank()) {
            error = "请填写 API Key"
            return
        }
        val templateError = AgentPromptTemplate.validate(prompt)
        if (templateError != null) {
            error = templateError
            return
        }
        if (!onSave(url, modelName, apiKey.trim(), enabledTools, prompt)) {
            error = "无法保存 API Key，请重新填写"
            return
        }
        error = ""
    }

    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(
            usePlatformDefaultWidth = false,
            decorFitsSystemWindows = false,
        ),
    ) {
        Surface(Modifier.fillMaxSize(), color = Canvas) {
            Column(Modifier.fillMaxSize()) {
                QhTopAppBar(
                    title = { Text("助手设置", style = MaterialTheme.typography.headlineSmall) },
                    navigationIcon = {
                        QhIconButton(onClick = onDismiss) {
                            QhIcon(Icons.AutoMirrored.Filled.ArrowBack, "返回")
                        }
                    },
                    actions = {
                        QhTextButton(onClick = { save() }) { Text("保存") }
                    },
                )
                Column(
                    Modifier
                        .weight(1f)
                        .verticalScroll(rememberScrollState())
                        .padding(horizontal = QhSpacing.md)
                        .navigationBarsPadding()
                        .imePadding(),
                ) {
                    QhSettingsSectionTitle("模型")
                    QhSettingsSurface {
                        Column(
                            Modifier.padding(horizontal = 16.dp, vertical = QhSpacing.sm),
                            verticalArrangement = Arrangement.spacedBy(QhSpacing.xs),
                        ) {
                            QhOutlinedTextField(
                                value = baseUrl,
                                onValueChange = { baseUrl = it },
                                label = { Text("接口地址") },
                                singleLine = true,
                                modifier = Modifier.fillMaxWidth(),
                            )
                            QhOutlinedTextField(
                                value = model,
                                onValueChange = { model = it },
                                label = { Text("模型") },
                                singleLine = true,
                                modifier = Modifier.fillMaxWidth(),
                            )
                            QhOutlinedTextField(
                                value = apiKey,
                                onValueChange = { apiKey = it },
                                label = { Text("API Key") },
                                placeholder = {
                                    Text(if (initial.hasApiKey) "留空表示不修改" else "必填")
                                },
                                singleLine = true,
                                visualTransformation = if (apiKeyVisible) {
                                    VisualTransformation.None
                                } else {
                                    PasswordVisualTransformation()
                                },
                                trailingIcon = {
                                    QhIconButton(onClick = { apiKeyVisible = !apiKeyVisible }) {
                                        QhIcon(
                                            if (apiKeyVisible) Icons.Filled.VisibilityOff else Icons.Filled.Visibility,
                                            contentDescription = if (apiKeyVisible) "隐藏密码" else "显示密码",
                                            tint = MutedStrong,
                                        )
                                    }
                                },
                                modifier = Modifier.fillMaxWidth(),
                            )
                        }
                    }

                    QhSettingsSectionTitle("工具")
                    QhSettingsSurface {
                        Column(Modifier.padding(vertical = QhSpacing.xs)) {
                            Column(
                                Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 4.dp),
                                verticalArrangement = Arrangement.spacedBy(QhSpacing.xxs),
                            ) {
                                Text(
                                    "已开启 ${enabledTools.size}/${AgentToolCatalog.tools.size}",
                                    color = MutedStrong,
                                    style = MaterialTheme.typography.bodyMedium,
                                )
                                Row(
                                    Modifier.fillMaxWidth(),
                                    horizontalArrangement = Arrangement.End,
                                ) {
                                    QhTextButton(onClick = {
                                        enabledTools = AgentToolCatalog.names
                                    }) { Text("全部开启") }
                                    QhTextButton(onClick = { enabledTools = emptySet() }) { Text("全部关闭") }
                                }
                            }
                            AgentToolCatalog.tools.forEach { tool ->
                                Row(
                                    Modifier.fillMaxWidth().heightIn(min = 56.dp)
                                        .clickable { toggleTool(tool.name) }
                                        .padding(horizontal = 16.dp, vertical = 8.dp),
                                    verticalAlignment = Alignment.CenterVertically,
                                ) {
                                    Column(Modifier.weight(1f).padding(end = QhSpacing.sm)) {
                                        Text(tool.label, style = MaterialTheme.typography.titleSmall)
                                        Text(
                                            tool.description,
                                            color = MutedStrong,
                                            style = MaterialTheme.typography.bodySmall,
                                        )
                                    }
                                    QhSwitch(
                                        checked = tool.name in enabledTools,
                                        onCheckedChange = { toggleTool(tool.name) },
                                    )
                                }
                            }
                        }
                    }

                    QhSettingsSectionTitle("自定义指令")
                    QhSettingsSurface {
                        Column(
                            Modifier.padding(horizontal = 16.dp, vertical = QhSpacing.sm),
                            verticalArrangement = Arrangement.spacedBy(QhSpacing.xs),
                        ) {
                            Text(
                                "追加在系统规则之后，不能覆盖时间、审批和工具规则；仅保存在本机。",
                                color = MutedStrong,
                                style = MaterialTheme.typography.bodySmall,
                            )
                            QhOutlinedTextField(
                                value = prompt,
                                onValueChange = {
                                    if (it.length <= AgentPromptTemplate.MAX_LENGTH) prompt = it
                                },
                                label = { Text("指令") },
                                placeholder = { Text("例如：回答先给结论，再给必要步骤。") },
                                minLines = 5,
                                maxLines = 12,
                                supportingText = {
                                    Text("${prompt.length}/${AgentPromptTemplate.MAX_LENGTH}")
                                },
                                modifier = Modifier.fillMaxWidth().testTag("agent-prompt-field"),
                            )
                            FlowRow(
                                horizontalArrangement = Arrangement.spacedBy(QhSpacing.xs),
                                verticalArrangement = Arrangement.spacedBy(QhSpacing.xs),
                            ) {
                                AgentPromptTemplate.variables.forEach { (name, description) ->
                                    QhChip(
                                        label = "{{$name}}",
                                        selected = false,
                                        variant = QhChipVariant.Filter,
                                        onClick = {
                                            val macro = "{{$name}}"
                                            if (prompt.length + macro.length <= AgentPromptTemplate.MAX_LENGTH) {
                                                prompt = if (prompt.isBlank() || prompt.endsWith(" ") || prompt.endsWith("\n")) {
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
                            modifier = Modifier.fillMaxWidth().padding(top = QhSpacing.sm),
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

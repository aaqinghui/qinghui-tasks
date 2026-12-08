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
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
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
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.qinghui.tasks.design.QhAlertDialog
import com.qinghui.tasks.design.QhConfirmDialog
import com.qinghui.tasks.design.QhIcon
import com.qinghui.tasks.design.QhIcons as Icons
import com.qinghui.tasks.design.QhIconButton
import com.qinghui.tasks.design.QhOutlinedTextField
import com.qinghui.tasks.design.QhRadius
import com.qinghui.tasks.design.QhSettingsSectionTitle
import com.qinghui.tasks.design.QhSettingsSurface
import com.qinghui.tasks.design.QhSpacing
import com.qinghui.tasks.design.QhSpinner
import com.qinghui.tasks.design.QhTextButton
import com.qinghui.tasks.design.QhTopAppBar

private data class AgentModelChoice(
    val id: String,
    val name: String,
    val api: String,
    val custom: Boolean,
)

@Composable
internal fun AgentAssistantSettingsPage(
    initial: AgentSettingsForm,
    models: List<AgentModelUi>,
    loading: Boolean,
    catalogError: String,
    onRefresh: () -> Unit,
    onBack: () -> Unit,
    onSave: (AgentSettingsForm, String) -> Boolean,
) {
    var provider by remember(initial) { mutableStateOf(initial.provider.ifBlank { "opencode-go" }) }
    var api by remember(initial) { mutableStateOf(initial.api.ifBlank { "openai-completions" }) }
    var baseUrl by remember(initial) { mutableStateOf(initial.baseUrl) }
    var model by remember(initial) { mutableStateOf(initial.model) }
    var apiKey by remember(initial) { mutableStateOf("") }
    var apiKeyVisible by remember { mutableStateOf(false) }
    var query by remember { mutableStateOf("") }
    var searchOpen by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf("") }
    var providerPicker by remember { mutableStateOf(false) }
    var protocolPicker by remember { mutableStateOf(false) }
    var addModelOpen by remember { mutableStateOf(false) }
    var addModelId by remember { mutableStateOf("") }
    var addModelName by remember { mutableStateOf("") }
    var addModelError by remember { mutableStateOf("") }
    var deleteModel by remember { mutableStateOf<AgentModelChoice?>(null) }
    var customModels by remember(initial) { mutableStateOf(initial.customModels) }

    val providerInfo = AgentProviderDefaults.provider(provider)
    val keyForProvider = initial.hasApiKey && initial.keyProvider == provider
    val catalogModels = models.filter { it.provider == provider && it.api == api }
    val customChoices = customModels
        .filter { it.provider == provider && it.api == api }
        .map { AgentModelChoice(it.id, it.name.ifBlank { it.id }, it.api, custom = true) }
    val customIds = customChoices.map { it.id }.toSet()
    val choices = (catalogModels.map {
        AgentModelChoice(it.id, it.name.ifBlank { it.id }, it.api, custom = it.id in customIds)
    } + customChoices)
        .distinctBy { it.id }
        .let { current ->
            if (model.isNotBlank() && current.none { it.id == model }) {
                current + AgentModelChoice(model, model, api, custom = false)
            } else {
                current
            }
        }
    val filtered = if (query.isBlank()) {
        choices
    } else {
        choices.filter {
            it.id.contains(query.trim(), ignoreCase = true) ||
                it.name.contains(query.trim(), ignoreCase = true)
        }
    }

    fun firstModel(providerId: String, apiId: String): String {
        return models.firstOrNull { it.provider == providerId && it.api == apiId }?.id
            ?: customModels.firstOrNull { it.provider == providerId && it.api == apiId }?.id
            ?: ""
    }

    fun selectProvider(next: AgentProviderUi) {
        provider = next.id
        api = next.apis.firstOrNull() ?: api
        baseUrl = next.baseUrls[api] ?: if (next.id == "custom") baseUrl else ""
        model = firstModel(provider, api)
        query = ""
        error = ""
        apiKey = ""
    }

    fun selectProtocol(next: String) {
        api = next
        providerInfo.baseUrls[next]?.takeIf { it.isNotBlank() }?.let { baseUrl = it }
        model = firstModel(provider, next)
        query = ""
        error = ""
    }

    fun save() {
        val url = baseUrl.trim()
        val modelName = model.trim()
        if (url.isBlank() || modelName.isBlank()) {
            error = "接口地址和模型不能为空"
            return
        }
        if (!url.lowercase().startsWith("http://") && !url.lowercase().startsWith("https://")) {
            error = "API 地址必须以 http:// 或 https:// 开头"
            return
        }
        if (!keyForProvider && apiKey.isBlank()) {
            error = "请填写 API Key"
            return
        }
        val form = AgentSettingsForm(
            provider = provider,
            api = api,
            baseUrl = url,
            model = modelName,
            hasApiKey = keyForProvider || apiKey.isNotBlank(),
            keyProvider = if (apiKey.isNotBlank() || keyForProvider) provider else initial.keyProvider,
            thinkingLevel = initial.thinkingLevel,
            customModels = customModels,
        )
        if (onSave(form, apiKey.trim())) {
            error = ""
            onBack()
        } else {
            error = "保存失败，请检查接口地址、模型和 API Key"
        }
    }

    Dialog(
        onDismissRequest = onBack,
        properties = DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false),
    ) {
        Surface(Modifier.fillMaxSize(), color = Canvas) {
            Column(Modifier.fillMaxSize()) {
                QhTopAppBar(
                    title = { Text("助手设置", style = MaterialTheme.typography.headlineSmall) },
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
                ) {
                    QhSettingsSectionTitle("提供商")
                    QhSettingsSurface {
                        Column {
                            AgentSettingValueRow(
                                label = "提供商",
                                value = providerInfo.name,
                                onClick = { providerPicker = true },
                            )
                            AgentSettingValueRow(
                                label = "接口协议",
                                value = AgentProtocols.label(api),
                                onClick = { protocolPicker = true },
                            )
                        }
                    }

                    QhSettingsSectionTitle("接口")
                    QhSettingsSurface {
                        Column(
                            Modifier.padding(horizontal = 16.dp, vertical = QhSpacing.sm),
                            verticalArrangement = Arrangement.spacedBy(QhSpacing.xs),
                        ) {
                            QhOutlinedTextField(
                                value = baseUrl,
                                onValueChange = {
                                    baseUrl = it
                                    error = ""
                                },
                                label = { Text("API 地址") },
                                placeholder = { Text("https://") },
                                singleLine = true,
                                modifier = Modifier.fillMaxWidth(),
                            )
                            QhOutlinedTextField(
                                value = apiKey,
                                onValueChange = {
                                    apiKey = it
                                    error = ""
                                },
                                label = { Text("API Key") },
                                placeholder = { Text(if (keyForProvider) "留空表示不修改" else "必填") },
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
                                supportingText = if (keyForProvider) {
                                    { Text("已保存，留空表示不修改") }
                                } else {
                                    null
                                },
                                modifier = Modifier.fillMaxWidth(),
                            )
                        }
                    }

                    QhSettingsSectionTitle("模型")
                    QhSettingsSurface {
                        Column(Modifier.padding(vertical = QhSpacing.xs)) {
                            Row(
                                Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 4.dp),
                                verticalAlignment = Alignment.CenterVertically,
                            ) {
                                Text(
                                    "当前：${model.ifBlank { "未选择" }}",
                                    style = MaterialTheme.typography.bodySmall,
                                    color = MutedStrong,
                                    modifier = Modifier.weight(1f),
                                )
                                QhIconButton(onClick = {
                                    searchOpen = !searchOpen
                                    if (!searchOpen) query = ""
                                }) {
                                    QhIcon(Icons.Filled.Search, "搜索模型", tint = MutedStrong)
                                }
                                QhIconButton(onClick = onRefresh) {
                                    QhIcon(Icons.Filled.Refresh, "刷新模型", tint = MutedStrong)
                                }
                                QhIconButton(onClick = {
                                    addModelId = ""
                                    addModelName = ""
                                    addModelError = ""
                                    addModelOpen = true
                                }) {
                                    QhIcon(Icons.Filled.Add, "添加模型", tint = MutedStrong)
                                }
                            }
                            if (searchOpen) {
                                QhOutlinedTextField(
                                    value = query,
                                    onValueChange = { query = it.take(60) },
                                    placeholder = { Text("搜索模型") },
                                    leadingIcon = {
                                        QhIcon(Icons.Filled.Search, null, tint = MutedStrong, size = 18.dp)
                                    },
                                    singleLine = true,
                                    modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp),
                                )
                            }
                            if (loading) {
                                Row(
                                    Modifier.fillMaxWidth().padding(16.dp),
                                    verticalAlignment = Alignment.CenterVertically,
                                    horizontalArrangement = Arrangement.spacedBy(QhSpacing.xs),
                                ) {
                                    QhSpinner()
                                    Text("正在读取模型列表", color = Muted, style = MaterialTheme.typography.bodySmall)
                                }
                            }
                            if (catalogError.isNotBlank()) {
                                Text(
                                    catalogError,
                                    modifier = Modifier.padding(horizontal = 16.dp, vertical = 4.dp),
                                    color = HighRed,
                                    style = MaterialTheme.typography.bodySmall,
                                )
                            }
                            if (filtered.isEmpty()) {
                                Text(
                                    "没有匹配的模型",
                                    modifier = Modifier.padding(horizontal = 16.dp, vertical = QhSpacing.sm),
                                    color = Muted,
                                    style = MaterialTheme.typography.bodyMedium,
                                )
                            } else {
                                filtered.forEach { choice ->
                                    AgentModelChoiceRow(
                                        choice = choice,
                                        selected = choice.id == model,
                                        onClick = {
                                            model = choice.id
                                            error = ""
                                        },
                                        onDelete = if (choice.custom) {
                                            { deleteModel = choice }
                                        } else {
                                            null
                                        },
                                    )
                                }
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
                    Spacer(Modifier.size(QhSpacing.xl))
                }
            }
        }
    }

    if (providerPicker) {
        QhAlertDialog(
            onDismissRequest = { providerPicker = false },
            title = { Text("选择提供商") },
            text = {
                Column(Modifier.verticalScroll(rememberScrollState())) {
                    AgentProviderDefaults.all.forEach { option ->
                        AgentChoiceRow(
                            label = option.name,
                            selected = option.id == provider,
                            onClick = {
                                selectProvider(option)
                                providerPicker = false
                            },
                        )
                    }
                }
            },
            confirmButton = {
                QhTextButton(onClick = { providerPicker = false }) { Text("关闭") }
            },
        )
    }

    if (protocolPicker) {
        QhAlertDialog(
            onDismissRequest = { protocolPicker = false },
            title = { Text("选择接口协议") },
            text = {
                Column {
                    providerInfo.apis.forEach { option ->
                        AgentChoiceRow(
                            label = AgentProtocols.label(option),
                            selected = option == api,
                            onClick = {
                                selectProtocol(option)
                                protocolPicker = false
                            },
                        )
                    }
                }
            },
            confirmButton = {
                QhTextButton(onClick = { protocolPicker = false }) { Text("关闭") }
            },
        )
    }

    if (addModelOpen) {
        QhAlertDialog(
            onDismissRequest = { addModelOpen = false },
            title = { Text("添加模型") },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(QhSpacing.sm)) {
                    QhOutlinedTextField(
                        value = addModelId,
                        onValueChange = {
                            addModelId = it.take(100)
                            addModelError = ""
                        },
                        label = { Text("模型 ID") },
                        singleLine = true,
                        modifier = Modifier.fillMaxWidth(),
                    )
                    QhOutlinedTextField(
                        value = addModelName,
                        onValueChange = { addModelName = it.take(100) },
                        label = { Text("显示名称（可选）") },
                        singleLine = true,
                        modifier = Modifier.fillMaxWidth(),
                    )
                    if (addModelError.isNotBlank()) {
                        Text(addModelError, color = HighRed, style = MaterialTheme.typography.bodySmall)
                    }
                }
            },
            confirmButton = {
                QhTextButton(onClick = {
                    val id = addModelId.trim()
                    if (id.isBlank()) {
                        addModelError = "模型 ID 不能为空"
                    } else if (choices.any { it.id == id }) {
                        addModelError = "模型已存在"
                    } else {
                        customModels = customModels + AgentCustomModelUi(
                            provider = provider,
                            api = api,
                            id = id,
                            name = addModelName.trim(),
                        )
                        model = id
                        addModelOpen = false
                    }
                }) { Text("保存") }
            },
            dismissButton = {
                QhTextButton(onClick = { addModelOpen = false }) { Text("取消") }
            },
        )
    }

    deleteModel?.let { choice ->
        QhConfirmDialog(
            title = "删除模型？",
            message = "只会从本机模型列表移除，不会删除提供商上的模型。",
            confirmLabel = "删除",
            destructive = true,
            onConfirm = {
                customModels = customModels.filterNot {
                    it.provider == provider && it.api == choice.api && it.id == choice.id
                }
                if (model == choice.id) {
                    model = choices.firstOrNull { it.id != choice.id }?.id.orEmpty()
                }
                deleteModel = null
            },
            onDismiss = { deleteModel = null },
        )
    }
}

@Composable
private fun AgentSettingValueRow(
    label: String,
    value: String,
    onClick: () -> Unit,
) {
    Row(
        Modifier
            .fillMaxWidth()
            .heightIn(min = 56.dp)
            .clickable(onClick = onClick)
            .padding(horizontal = 16.dp, vertical = QhSpacing.xs),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(label, style = MaterialTheme.typography.bodyLarge, color = Ink, modifier = Modifier.weight(1f))
        Text(
            value,
            style = MaterialTheme.typography.bodyMedium,
            color = MutedStrong,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
        Spacer(Modifier.width(QhSpacing.xxs))
        QhIcon(Icons.Filled.ChevronRight, null, tint = Muted, size = 18.dp)
    }
}

@Composable
private fun AgentChoiceRow(
    label: String,
    selected: Boolean,
    onClick: () -> Unit,
) {
    Row(
        Modifier
            .fillMaxWidth()
            .heightIn(min = 48.dp)
            .clickable(onClick = onClick)
            .background(if (selected) BlueSoft else androidx.compose.ui.graphics.Color.Transparent, RoundedCornerShape(QhRadius.sm))
            .padding(horizontal = QhSpacing.sm, vertical = QhSpacing.xs),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(label, style = MaterialTheme.typography.bodyLarge, color = Ink, modifier = Modifier.weight(1f))
        if (selected) QhIcon(Icons.Filled.Check, "已选择", tint = Blue, size = 18.dp)
    }
}

@Composable
private fun AgentModelChoiceRow(
    choice: AgentModelChoice,
    selected: Boolean,
    onClick: () -> Unit,
    onDelete: (() -> Unit)?,
) {
    Row(
        Modifier
            .fillMaxWidth()
            .heightIn(min = 56.dp)
            .clickable(onClick = onClick)
            .padding(horizontal = 16.dp, vertical = 4.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Column(Modifier.weight(1f)) {
            Text(
                choice.name,
                style = MaterialTheme.typography.bodyLarge,
                color = Ink,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
            if (choice.name != choice.id) {
                Text(
                    choice.id,
                    style = MaterialTheme.typography.bodySmall,
                    color = Muted,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }
        Text(
            AgentProtocols.shortLabel(choice.api),
            style = MaterialTheme.typography.labelSmall,
            color = Muted,
        )
        if (selected) {
            Spacer(Modifier.width(QhSpacing.xs))
            QhIcon(Icons.Filled.Check, "当前模型", tint = Blue, size = 18.dp)
        }
        if (onDelete != null) {
            QhIconButton(onClick = onDelete) {
                QhIcon(Icons.Filled.DeleteOutline, "删除自定义模型", tint = MutedStrong)
            }
        }
    }
}

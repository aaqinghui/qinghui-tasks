// Full-screen assistant settings for provider, model and API-key fields. Prompts and tool
// switches are separate AgentPage sub-pages. Presented above the bottom bar; back/cancel discard
// unsaved edits and restore the caller.
package com.qinghui.tasks

import com.qinghui.tasks.design.QhAssistantPage

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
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
import androidx.compose.ui.window.DialogProperties
import com.qinghui.tasks.agent.AgentModelEntry
import com.qinghui.tasks.agent.AgentProviderProfile
import com.qinghui.tasks.design.QhAlertDialog
import com.qinghui.tasks.design.QhButton
import com.qinghui.tasks.design.QhButtonVariant
import com.qinghui.tasks.design.QhConfirmDialog
import com.qinghui.tasks.design.QhIcon
import com.qinghui.tasks.design.QhIcons as Icons
import com.qinghui.tasks.design.QhIconButton
import com.qinghui.tasks.design.QhMenu
import com.qinghui.tasks.design.QhMenuOption
import com.qinghui.tasks.design.QhMenuSection
import com.qinghui.tasks.design.QhOutlinedTextField
import com.qinghui.tasks.design.QhRadius
import com.qinghui.tasks.design.QhSettingsSectionTitle
import com.qinghui.tasks.design.QhSettingsSurface
import com.qinghui.tasks.design.QhSpacing
import com.qinghui.tasks.design.QhSpinner
import com.qinghui.tasks.design.QhTextButton
import com.qinghui.tasks.design.QhTopAppBar

/**
 * Settings for the active provider profile. Models are local until the user explicitly adds
 * them or confirms a remote refresh; entering this page never fetches the model directory.
 */
@Composable
internal fun AgentAssistantSettingsPage(
    initial: AgentProviderProfile,
    hasApiKey: Boolean,
    remoteModels: List<AgentModelUi>,
    loading: Boolean,
    catalogError: String,
    onBack: () -> Unit,
    onOpenProviders: () -> Unit,
    onRefresh: () -> Unit,
    onSave: (AgentProviderProfile, String) -> Boolean,
) {
    var name by remember(initial.id) { mutableStateOf(initial.name) }
    var api by remember(initial.id) { mutableStateOf(initial.api) }
    var baseUrl by remember(initial.id) { mutableStateOf(initial.baseUrl) }
    var model by remember(initial.id) { mutableStateOf(initial.selectedModel) }
    var models by remember(initial.id) { mutableStateOf(initial.models) }
    var apiKey by remember(initial.id) { mutableStateOf("") }
    var apiKeyVisible by remember { mutableStateOf(false) }
    var query by remember { mutableStateOf("") }
    var searchOpen by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf("") }
    var protocolPicker by remember { mutableStateOf(false) }
    var refreshConfirm by remember { mutableStateOf(false) }
    var addModelOpen by remember { mutableStateOf(false) }
    var addModelId by remember { mutableStateOf("") }
    var addModelName by remember { mutableStateOf("") }
    var addModelError by remember { mutableStateOf("") }
    var deleteModel by remember { mutableStateOf<AgentModelEntry?>(null) }

    val provider = AgentProviderDefaults.provider(initial.preset)
    val keyStored = hasApiKey || apiKey.isNotBlank()
    val filtered = if (query.isBlank()) {
        models
    } else {
        models.filter {
            it.id.contains(query.trim(), ignoreCase = true) ||
                it.displayName.contains(query.trim(), ignoreCase = true)
        }
    }
    val remoteAvailable = remoteModels.filter { remote ->
        models.none { it.id == remote.id }
    }

    fun selectProtocol(next: String) {
        api = next
        provider.baseUrls[next]?.takeIf { it.isNotBlank() }?.let { baseUrl = it }
        error = ""
    }

    fun save() {
        val trimmedName = name.trim()
        val url = baseUrl.trim()
        if (trimmedName.isBlank()) {
            error = "名称不能为空"
            return
        }
        if (url.isBlank()) {
            error = "API 地址不能为空"
            return
        }
        if (!url.lowercase().startsWith("http://") && !url.lowercase().startsWith("https://")) {
            error = "API 地址必须以 http:// 或 https:// 开头"
            return
        }
        if (models.isEmpty()) {
            error = "请先添加至少一个模型"
            return
        }
        if (!keyStored) {
            error = "请填写 API Key"
            return
        }
        val updated = initial.copy(
            name = trimmedName,
            api = api,
            baseUrl = url,
            models = models,
            selectedModel = model.ifBlank { models.first().id },
        )
        if (onSave(updated, apiKey.trim())) {
            error = ""
        } else {
            error = "保存失败，请检查接口地址、模型和 API Key"
        }
    }

    QhAssistantPage {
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
                            value = name.ifBlank { initial.name },
                            onClick = onOpenProviders,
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
                            placeholder = { Text(if (keyStored) "留空表示不修改" else "必填") },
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
                            supportingText = if (keyStored) {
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
                                "当前：${models.firstOrNull { it.id == model }?.displayName ?: "未选择"}",
                                style = MaterialTheme.typography.bodySmall,
                                color = MutedStrong,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                                modifier = Modifier.weight(1f),
                            )
                            QhIconButton(onClick = {
                                searchOpen = !searchOpen
                                if (!searchOpen) query = ""
                            }) {
                                QhIcon(Icons.Filled.Search, "搜索模型", tint = MutedStrong)
                            }
                            QhIconButton(onClick = { refreshConfirm = true }) {
                                QhIcon(Icons.Filled.Refresh, "从远端拉取模型", tint = MutedStrong)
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
                                Text("正在从远端拉取模型", color = Muted, style = MaterialTheme.typography.bodySmall)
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
                                if (models.isEmpty()) "还没有模型，点加号添加" else "没有匹配的模型",
                                modifier = Modifier.padding(horizontal = 16.dp, vertical = QhSpacing.sm),
                                color = Muted,
                                style = MaterialTheme.typography.bodyMedium,
                            )
                        } else {
                            filtered.forEach { entry ->
                                AgentModelEntryRow(
                                    entry = entry,
                                    selected = entry.id == model,
                                    onClick = {
                                        model = entry.id
                                        error = ""
                                    },
                                    onSelect = {
                                        model = entry.id
                                        error = ""
                                    },
                                    onDelete = { deleteModel = entry },
                                )
                            }
                        }
                        if (remoteAvailable.isNotEmpty()) {
                            Spacer(Modifier.size(QhSpacing.xs))
                            Text(
                                "远端模型",
                                modifier = Modifier.padding(horizontal = 16.dp),
                                style = MaterialTheme.typography.labelMedium,
                                color = MutedStrong,
                            )
                            remoteAvailable.forEach { remote ->
                                AgentRemoteModelRow(
                                    model = remote,
                                    onAdd = {
                                        models = models + AgentModelEntry(
                                            remote.id,
                                            remote.name.ifBlank { remote.id },
                                        )
                                        if (model.isBlank()) model = remote.id
                                        error = ""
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

    if (protocolPicker) {
        QhAlertDialog(
            onDismissRequest = { protocolPicker = false },
            title = { Text("选择接口协议") },
            text = {
                Column {
                    provider.apis.forEach { option ->
                        AgentProtocolOptionRow(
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

    if (refreshConfirm) {
        QhConfirmDialog(
            title = "从远端拉取模型？",
            message = "将使用当前 API 地址和密钥向提供商读取模型列表。只有确认后才会发起这次请求。",
            confirmLabel = "拉取",
            onConfirm = {
                refreshConfirm = false
                onRefresh()
            },
            onDismiss = { refreshConfirm = false },
        )
    }

    if (addModelOpen) {
        QhAlertDialog(
            onDismissRequest = { addModelOpen = false },
            modifier = Modifier.imePadding(),
            properties = DialogProperties(decorFitsSystemWindows = false),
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
                    } else if (models.any { it.id == id }) {
                        addModelError = "模型已存在"
                    } else {
                        models = models + AgentModelEntry(id, addModelName.trim())
                        model = id
                        addModelOpen = false
                        error = ""
                    }
                }) { Text("保存") }
            },
            dismissButton = {
                QhTextButton(onClick = { addModelOpen = false }) { Text("取消") }
            },
        )
    }

    deleteModel?.let { entry ->
        QhConfirmDialog(
            title = "删除模型？",
            message = "只会从本机模型列表移除，不会删除提供商上的模型。",
            confirmLabel = "删除",
            destructive = true,
            onConfirm = {
                models = models.filterNot { it.id == entry.id }
                if (model == entry.id) {
                    model = models.firstOrNull()?.id.orEmpty()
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
private fun AgentProtocolOptionRow(
    label: String,
    selected: Boolean,
    onClick: () -> Unit,
) {
    Row(
        Modifier
            .fillMaxWidth()
            .heightIn(min = 48.dp)
            .clickable(onClick = onClick)
            .background(
                if (selected) BlueSoft else androidx.compose.ui.graphics.Color.Transparent,
                RoundedCornerShape(QhRadius.sm),
            )
            .padding(horizontal = QhSpacing.sm, vertical = QhSpacing.xs),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(label, style = MaterialTheme.typography.bodyLarge, color = Ink, modifier = Modifier.weight(1f))
        if (selected) QhIcon(Icons.Filled.Check, "已选择", tint = Blue, size = 18.dp)
    }
}

@Composable
private fun AgentModelEntryRow(
    entry: AgentModelEntry,
    selected: Boolean,
    onClick: () -> Unit,
    onSelect: () -> Unit,
    onDelete: () -> Unit,
) {
    Row(
        Modifier
            .fillMaxWidth()
            .heightIn(min = 56.dp)
            .clickable(onClick = onClick)
            .padding(start = 16.dp, end = QhSpacing.xxs, top = 4.dp, bottom = 4.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Column(Modifier.weight(1f)) {
            Text(
                entry.displayName,
                style = MaterialTheme.typography.bodyLarge,
                color = Ink,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
            if (entry.displayName != entry.id) {
                Text(
                    entry.id,
                    style = MaterialTheme.typography.bodySmall,
                    color = Muted,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }
        if (selected) {
            Text("当前", style = MaterialTheme.typography.labelSmall, color = Blue)
            Spacer(Modifier.width(QhSpacing.xs))
        }
        QhMenu(
            buttonDescription = "模型操作",
            sections = listOf(
                QhMenuSection(
                    options = listOf(
                        QhMenuOption("设为当前", enabled = !selected, onClick = onSelect),
                        QhMenuOption("删除", onClick = onDelete),
                    ),
                ),
            ),
        )
    }
}

@Composable
private fun AgentRemoteModelRow(
    model: AgentModelUi,
    onAdd: () -> Unit,
) {
    Row(
        Modifier
            .fillMaxWidth()
            .heightIn(min = 52.dp)
            .padding(start = 16.dp, end = QhSpacing.xxs),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Column(Modifier.weight(1f)) {
            Text(
                model.name.ifBlank { model.id },
                style = MaterialTheme.typography.bodyMedium,
                color = Ink,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
            if (model.name.isNotBlank() && model.name != model.id) {
                Text(
                    model.id,
                    style = MaterialTheme.typography.bodySmall,
                    color = Muted,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }
        QhIconButton(onClick = onAdd) {
            QhIcon(Icons.Filled.Add, "添加 ${model.name.ifBlank { model.id }}", tint = Blue)
        }
    }
}

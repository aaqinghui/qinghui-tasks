package com.qinghui.tasks

import com.qinghui.tasks.design.QhAssistantPage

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
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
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
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.qinghui.tasks.agent.AgentProviderProfile
import com.qinghui.tasks.design.QhAlertDialog
import com.qinghui.tasks.design.QhButton
import com.qinghui.tasks.design.QhButtonVariant
import com.qinghui.tasks.design.QhIcon
import com.qinghui.tasks.design.QhIcons as Icons
import com.qinghui.tasks.design.QhIconButton
import com.qinghui.tasks.design.QhOutlinedTextField
import com.qinghui.tasks.design.QhRadius
import com.qinghui.tasks.design.QhSheetSurface
import com.qinghui.tasks.design.QhSpacing
import com.qinghui.tasks.design.QhSwitch
import com.qinghui.tasks.design.QhTextButton
import com.qinghui.tasks.design.QhTopAppBar

/**
 * The provider page lists only providers the user added. Presets are templates in the add
 * sheet; they are never rows by themselves.
 */
@Composable
internal fun AgentProviderSettingsPage(
    profiles: List<AgentProviderProfile>,
    activeProfileId: String,
    onBack: () -> Unit,
    onSelect: (AgentProviderProfile) -> Unit,
    onAdd: (preset: String, api: String, name: String) -> String?,
    onToggle: (AgentProviderProfile, Boolean) -> String?,
) {
    var addOpen by remember { mutableStateOf(false) }
    var toggleError by remember { mutableStateOf("") }

    QhAssistantPage {
            QhTopAppBar(
                title = { Text("提供商", style = MaterialTheme.typography.headlineSmall) },
                navigationIcon = {
                    QhIconButton(onClick = onBack) {
                        QhIcon(Icons.AutoMirrored.Filled.ArrowBack, "返回")
                    }
                },
                actions = {
                    QhIconButton(onClick = { addOpen = true }) {
                        QhIcon(Icons.Filled.Add, "添加提供商")
                    }
                },
            )
            if (profiles.isEmpty()) {
                Column(
                    Modifier.fillMaxSize().navigationBarsPadding().padding(QhSpacing.xl),
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.Center,
                ) {
                    Text("还没有添加提供商", style = MaterialTheme.typography.titleMedium, color = Ink)
                    Spacer(Modifier.size(QhSpacing.xs))
                    Text(
                        "点右上角加号，从预置提供商中选择或创建自定义提供商。",
                        style = MaterialTheme.typography.bodyMedium,
                        color = Muted,
                    )
                    Spacer(Modifier.size(QhSpacing.md))
                    QhButton(onClick = { addOpen = true }) { Text("添加提供商") }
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
                    items(profiles, key = { it.id }) { profile ->
                        AgentProviderRow(
                            profile = profile,
                            active = profile.id == activeProfileId,
                            onOpen = { onSelect(profile) },
                            onToggle = { checked ->
                                val message = onToggle(profile, checked)
                                toggleError = message.orEmpty()
                            },
                        )
                    }
                    if (toggleError.isNotBlank()) {
                        item {
                            Text(
                                toggleError,
                                modifier = Modifier.padding(horizontal = QhSpacing.sm, vertical = QhSpacing.xs),
                                style = MaterialTheme.typography.bodySmall,
                                color = HighRed,
                            )
                        }
                    }
                }
            }
        }

    if (addOpen) {
        AgentAddProviderSheet(
            onDismiss = { addOpen = false },
            onAdd = onAdd,
        )
    }
}

@Composable
private fun AgentProviderRow(
    profile: AgentProviderProfile,
    active: Boolean,
    onOpen: () -> Unit,
    onToggle: (Boolean) -> Unit,
) {
    Surface(
        color = com.qinghui.tasks.Surface,
        shape = RoundedCornerShape(QhRadius.md),
        modifier = Modifier.fillMaxWidth().clickable(
            enabled = profile.enabled,
            onClick = onOpen,
        ),
    ) {
        Row(
            Modifier.fillMaxWidth().heightIn(min = 64.dp).padding(horizontal = QhSpacing.md),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(QhSpacing.sm),
        ) {
            Box(
                Modifier.size(36.dp).background(BlueSoft, RoundedCornerShape(QhRadius.sm)),
                contentAlignment = Alignment.Center,
            ) {
                Text(
                    profile.name.take(1).uppercase(),
                    style = MaterialTheme.typography.titleMedium,
                    color = Blue,
                )
            }
            Column(Modifier.weight(1f)) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(
                        profile.name,
                        style = MaterialTheme.typography.bodyLarge,
                        color = Ink,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                    if (active) {
                        Spacer(Modifier.width(QhSpacing.xs))
                        Text(
                            "当前",
                            style = MaterialTheme.typography.labelSmall,
                            color = Blue,
                        )
                    }
                }
                Text(
                    AgentProtocols.label(profile.api),
                    style = MaterialTheme.typography.bodySmall,
                    color = Muted,
                )
            }
            QhSwitch(checked = profile.enabled, onCheckedChange = onToggle)
        }
    }
}

@Composable
private fun AgentAddProviderSheet(
    onDismiss: () -> Unit,
    onAdd: (preset: String, api: String, name: String) -> String?,
) {
    var preset by remember { mutableStateOf("opencode-go") }
    var api by remember { mutableStateOf(AgentProviderDefaults.provider(preset).apis.first()) }
    var name by remember { mutableStateOf(AgentProviderDefaults.provider(preset).name) }
    var presetPicker by remember { mutableStateOf(false) }
    var protocolPicker by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf("") }
    val provider = AgentProviderDefaults.provider(preset)

    fun selectPreset(next: AgentProviderUi) {
        preset = next.id
        api = next.apis.firstOrNull() ?: AgentProviderProtocolFallback
        name = next.name
        error = ""
    }

    QhBottomFormHost(
        onDismiss = onDismiss,
        dismissOnBackdrop = true,
        panelModifier = Modifier.fillMaxWidth(),
        shape = RoundedCornerShape(topStart = QhRadius.lg, topEnd = QhRadius.lg),
        backdrop = androidx.compose.ui.graphics.Color.Black.copy(alpha = 0.32f),
        color = com.qinghui.tasks.Surface,
    ) {
        QhSheetSurface(
            Modifier.fillMaxWidth().navigationBarsPadding().imePadding(),
        ) {
            Column(
                Modifier
                    .fillMaxWidth()
                    .verticalScroll(rememberScrollState())
                    .padding(horizontal = QhSpacing.lg, vertical = QhSpacing.sm),
                verticalArrangement = Arrangement.spacedBy(QhSpacing.sm),
            ) {
                Text("添加提供商", style = MaterialTheme.typography.titleLarge, color = Ink)
                AgentProviderValueRow(
                    label = "预置提供商",
                    value = provider.name,
                    onClick = { presetPicker = true },
                )
                AgentProviderValueRow(
                    label = "接口协议",
                    value = AgentProtocols.label(api),
                    onClick = { protocolPicker = true },
                )
                QhOutlinedTextField(
                    value = name,
                    onValueChange = {
                        name = it.take(30)
                        error = ""
                    },
                    label = { Text("名称") },
                    placeholder = { Text("给这个提供商起个名字") },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth(),
                )
                if (error.isNotBlank()) {
                    Text(error, color = HighRed, style = MaterialTheme.typography.bodySmall)
                }
                Row(
                    Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(QhSpacing.sm, Alignment.End),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    QhTextButton(onClick = onDismiss) { Text("取消") }
                    QhButton(
                        variant = QhButtonVariant.Primary,
                        onClick = {
                            val trimmed = name.trim()
                            if (trimmed.isEmpty()) {
                                error = "名称不能为空"
                            } else {
                                val message = onAdd(preset, api, trimmed)
                                if (message != null) error = message
                            }
                        },
                    ) { Text("添加") }
                }
                Spacer(Modifier.size(QhSpacing.xs))
            }
        }
    }

    if (presetPicker) {
        QhAlertDialog(
            onDismissRequest = { presetPicker = false },
            title = { Text("预置提供商") },
            text = {
                Column(Modifier.verticalScroll(rememberScrollState())) {
                    AgentProviderDefaults.all.forEach { option ->
                        AgentProviderChoiceRow(
                            label = option.name,
                            selected = option.id == preset,
                            onClick = {
                                selectPreset(option)
                                presetPicker = false
                            },
                        )
                    }
                }
            },
            confirmButton = {
                QhTextButton(onClick = { presetPicker = false }) { Text("关闭") }
            },
        )
    }

    if (protocolPicker) {
        QhAlertDialog(
            onDismissRequest = { protocolPicker = false },
            title = { Text("接口协议") },
            text = {
                Column {
                    provider.apis.forEach { option ->
                        AgentProviderChoiceRow(
                            label = AgentProtocols.label(option),
                            selected = option == api,
                            onClick = {
                                api = option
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
}

@Composable
private fun AgentProviderValueRow(
    label: String,
    value: String,
    onClick: () -> Unit,
) {
    Row(
        Modifier
            .fillMaxWidth()
            .heightIn(min = 52.dp)
            .clickable(onClick = onClick)
            .padding(horizontal = QhSpacing.xs),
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
private fun AgentProviderChoiceRow(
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

private const val AgentProviderProtocolFallback = "openai-completions"

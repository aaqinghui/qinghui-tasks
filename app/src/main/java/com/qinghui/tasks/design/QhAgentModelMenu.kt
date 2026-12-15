package com.qinghui.tasks.design

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.layout.boundsInWindow
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.qinghui.tasks.AgentProtocols
import com.qinghui.tasks.Ink
import com.qinghui.tasks.Line
import com.qinghui.tasks.Muted
import com.qinghui.tasks.MutedStrong
import com.qinghui.tasks.QhInputSheetWindow
import com.qinghui.tasks.Surface
import com.qinghui.tasks.appearance.qhMenuUsesBottom
import com.qinghui.tasks.appearance.QhRole
import com.qinghui.tasks.appearance.qhAccent
import com.qinghui.tasks.appearance.qhAccentSoft
import com.qinghui.tasks.interaction.QhInteractionRules

internal data class QhAgentModelItem(
    val id: String,
    val name: String,
    val api: String = "",
    val profileId: String = "",
    val providerName: String = "",
)

/**
 * The model title in the agent top bar and its anchored searchable menu.
 *
 * The menu shows the current provider group, filters by id/name, marks the current model,
 * and keeps a single "助手设置" entry at the bottom.
 */
@Composable
internal fun QhAgentModelMenu(
    modelName: String,
    providerName: String,
    models: List<QhAgentModelItem>,
    selectedModelId: String,
    selectedProfileId: String = "",
    configured: Boolean = true,
    loading: Boolean = false,
    error: String = "",
    onOpen: () -> Unit = {},
    onSelect: (QhAgentModelItem) -> Unit,
    onOpenSettings: () -> Unit,
) {
    var anchor by remember { mutableStateOf(Rect.Zero) }
    var open by remember { mutableStateOf(false) }
    var query by remember { mutableStateOf("") }
    val filtered = remember(models, query) {
        val value = query.trim()
        if (value.isEmpty()) {
            models
        } else {
            models.filter {
                it.id.contains(value, ignoreCase = true) || it.name.contains(value, ignoreCase = true)
            }
        }
    }

    fun close() {
        open = false
        query = ""
    }

    Row(
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(min = QhControl.minTouch)
            .onGloballyPositioned { anchor = it.boundsInWindow() }
            .clickable {
                if (!configured) {
                    onOpenSettings()
                } else {
                    open = true
                    query = ""
                    onOpen()
                }
            }
            .semantics {
                role = Role.Button
                contentDescription = if (configured) {
                    "当前模型 $modelName，双击切换模型"
                } else {
                    "未配置模型，双击打开助手设置"
                }
            }
            .padding(horizontal = QhSpacing.xxs),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = androidx.compose.foundation.layout.Arrangement.spacedBy(QhSpacing.xxs),
    ) {
        QhIcon(QhIcons.Outlined.Assistant, null, tint = qhAccent(QhRole.Menu), size = 20.dp)
        val titleStyle = MaterialTheme.typography.titleMedium
        val fontScale = LocalDensity.current.fontScale
        Text(
            modelName,
            style = titleStyle.copy(
                fontSize = (titleStyle.fontSize.value / fontScale).sp,
                lineHeight = (titleStyle.lineHeight.value / fontScale).sp,
            ),
            color = Ink,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.weight(1f, fill = false),
        )
        QhIcon(QhIcons.Filled.KeyboardArrowDown, null, tint = MutedStrong, size = 18.dp)
    }

    if (open) {
        val content: @Composable () -> Unit = {
            QhOutlinedTextField(
                value = query,
                onValueChange = {
                    query = it.take(60)
                },
                modifier = Modifier.fillMaxWidth().padding(horizontal = QhSpacing.xs),
                placeholder = { Text("搜索模型") },
                leadingIcon = {
                    QhIcon(QhIcons.Filled.Search, null, tint = MutedStrong, size = 18.dp)
                },
                trailingIcon = if (query.isNotEmpty()) {
                    {
                        QhIconButton(onClick = { query = "" }) {
                            QhIcon(QhIcons.Filled.Close, "清除搜索", tint = MutedStrong, size = 18.dp)
                        }
                    }
                } else {
                    null
                },
                singleLine = true,
            )
            Spacer(Modifier.size(QhSpacing.xxs))
            when {
                loading -> {
                    Row(
                        Modifier.fillMaxWidth().padding(QhSpacing.md),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = androidx.compose.foundation.layout.Arrangement.spacedBy(QhSpacing.xs),
                    ) {
                        QhSpinner()
                        Text("正在读取模型列表", style = MaterialTheme.typography.bodyMedium, color = Muted)
                    }
                }
                error.isNotBlank() -> {
                    Text(
                        error,
                        modifier = Modifier.padding(horizontal = QhSpacing.md, vertical = QhSpacing.sm),
                        style = MaterialTheme.typography.bodySmall,
                        color = com.qinghui.tasks.HighRed,
                    )
                    if (selectedModelId.isNotBlank()) {
                        QhAgentModelRow(
                            item = QhAgentModelItem(selectedModelId, modelName),
                            selected = true,
                            onClick = {
                                close()
                            },
                        )
                    }
                }
                filtered.isEmpty() -> {
                    Text(
                        "没有匹配的模型",
                        modifier = Modifier.padding(horizontal = QhSpacing.md, vertical = QhSpacing.md),
                        style = MaterialTheme.typography.bodyMedium,
                        color = Muted,
                    )
                }
                else -> {
                    filtered.groupBy { it.providerName.ifBlank { providerName } }
                        .forEach { (groupName, items) ->
                            if (groupName.isNotBlank()) {
                                Text(
                                    groupName,
                                    modifier = Modifier.padding(
                                        horizontal = QhSpacing.md,
                                        vertical = QhSpacing.xs,
                                    ),
                                    style = MaterialTheme.typography.labelMedium,
                                    color = MutedStrong,
                                )
                            }
                            items.forEach { item ->
                                QhAgentModelRow(
                                    item = item,
                                    selected = item.id == selectedModelId &&
                                        (selectedProfileId.isBlank() ||
                                            item.profileId == selectedProfileId),
                                    onClick = {
                                        onSelect(item)
                                        close()
                                    },
                                )
                            }
                        }
                }
            }
            Box(
                Modifier
                    .fillMaxWidth()
                    .padding(horizontal = QhSpacing.xs, vertical = QhSpacing.xxs)
                    .height(0.5.dp)
                    .background(Line),
            )
            Row(
                Modifier
                    .fillMaxWidth()
                    .heightIn(min = QhControl.minTouch)
                    .clickable {
                        close()
                        onOpenSettings()
                    }
                    .padding(horizontal = QhSpacing.md, vertical = QhSpacing.xs),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = androidx.compose.foundation.layout.Arrangement.spacedBy(QhSpacing.xs),
            ) {
                QhIcon(QhIcons.Filled.Settings, null, tint = MutedStrong, size = 19.dp)
                Text("助手设置", style = MaterialTheme.typography.bodyLarge, color = Ink)
            }
        }

        if (qhMenuUsesBottom()) {
            Dialog(
                onDismissRequest = ::close,
                properties = DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false),
            ) {
                val dark = Surface.luminance() < 0.5f
                QhInputSheetWindow(drawOwnScrim = true, lightStatus = !dark, lightNavigation = !dark)
                BoxWithConstraints(Modifier.fillMaxSize(), contentAlignment = Alignment.BottomCenter) {
                    QhScrim(
                        alpha = QhInteractionRules.scrimAlpha("bottomMenu"),
                        onClick = ::close,
                        onClickLabel = "关闭菜单",
                    )
                    Box(
                        Modifier
                            .fillMaxWidth()
                            .heightIn(max = maxHeight * 0.86f)
                            .imePadding(),
                    ) {
                        QhSheetSurface(Modifier.fillMaxSize()) {
                            Column(
                                Modifier
                                    .fillMaxWidth()
                                    .navigationBarsPadding()
                                    .verticalScroll(rememberScrollState())
                                    .padding(top = QhSpacing.xs, bottom = QhSpacing.sm),
                            ) {
                                content()
                            }
                        }
                    }
                }
            }
        } else {
            QhAnchoredMenuWindow(
                anchor = anchor,
                scrollState = rememberScrollState(),
                modifier = Modifier,
                onBack = ::close,
                onOutside = ::close,
            ) {
                content()
            }
        }
    }
}

@Composable
private fun QhAgentModelRow(
    item: QhAgentModelItem,
    selected: Boolean,
    onClick: () -> Unit,
) {
    Row(
        Modifier
            .fillMaxWidth()
            .heightIn(min = QhControl.minTouch)
            .clickable(onClick = onClick)
            .background(if (selected) qhAccentSoft(QhRole.Menu) else androidx.compose.ui.graphics.Color.Transparent)
            .padding(horizontal = QhSpacing.md, vertical = QhSpacing.xs),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = androidx.compose.foundation.layout.Arrangement.spacedBy(QhSpacing.xs),
    ) {
        Column(Modifier.weight(1f)) {
            val rowStyle = MaterialTheme.typography.bodyLarge
            val rowFontScale = LocalDensity.current.fontScale
            Text(
                item.name.ifBlank { item.id },
                style = rowStyle.copy(
                    fontSize = (rowStyle.fontSize.value / rowFontScale).sp,
                    lineHeight = (rowStyle.lineHeight.value / rowFontScale).sp,
                ),
                color = Ink,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
            if (item.name.isNotBlank() && item.name != item.id) {
                Text(
                    item.id,
                    style = MaterialTheme.typography.bodySmall,
                    color = Muted,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }
        if (item.api.isNotBlank()) {
            Text(
                AgentProtocols.shortLabel(item.api),
                style = MaterialTheme.typography.labelSmall,
                color = Muted,
                maxLines = 1,
            )
        }
        if (selected) {
            QhIcon(QhIcons.Filled.Check, "当前模型", tint = qhAccent(QhRole.Menu), size = 19.dp)
        }
    }
}

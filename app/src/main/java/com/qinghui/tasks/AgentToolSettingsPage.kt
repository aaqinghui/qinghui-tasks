package com.qinghui.tasks

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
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
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.qinghui.tasks.agent.AgentToolCatalog
import com.qinghui.tasks.agent.AgentToolInfo
import com.qinghui.tasks.design.QhIcon
import com.qinghui.tasks.design.QhIcons as Icons
import com.qinghui.tasks.design.QhIconButton
import com.qinghui.tasks.design.QhSettingsSurface
import com.qinghui.tasks.design.QhSpacing
import com.qinghui.tasks.design.QhSwitch
import com.qinghui.tasks.design.QhTextButton
import com.qinghui.tasks.design.QhTopAppBar

@Composable
internal fun AgentToolSettingsPage(
    enabledTools: Set<String>,
    onBack: () -> Unit,
    onToggle: (String, Boolean) -> Unit,
    onSetAll: (Boolean) -> Unit,
) {
    var local by remember(enabledTools) { mutableStateOf(enabledTools) }

    Dialog(
        onDismissRequest = onBack,
        properties = DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false),
    ) {
        Surface(Modifier.fillMaxSize(), color = Canvas) {
            Column(Modifier.fillMaxSize()) {
                QhTopAppBar(
                    title = { Text("工具管理", style = MaterialTheme.typography.headlineSmall) },
                    navigationIcon = {
                        QhIconButton(onClick = onBack) {
                            QhIcon(Icons.AutoMirrored.Filled.ArrowBack, "返回")
                        }
                    },
                )
                LazyColumn(
                    Modifier.fillMaxSize().navigationBarsPadding(),
                    contentPadding = androidx.compose.foundation.layout.PaddingValues(
                        horizontal = QhSpacing.md,
                        vertical = QhSpacing.sm,
                    ),
                    verticalArrangement = Arrangement.spacedBy(QhSpacing.xs),
                ) {
                    item("intro") {
                        Column(
                            Modifier.fillMaxWidth().padding(horizontal = 4.dp, vertical = QhSpacing.xs),
                            verticalArrangement = Arrangement.spacedBy(QhSpacing.xs),
                        ) {
                            Text(
                                "读取类工具自动执行；写入类工具每次执行前都会请求确认。",
                                style = MaterialTheme.typography.bodySmall,
                                color = MutedStrong,
                            )
                            Row(
                                Modifier.fillMaxWidth(),
                                verticalAlignment = Alignment.CenterVertically,
                            ) {
                                Text(
                                    "已开启 ${local.size}/${AgentToolCatalog.tools.size}",
                                    style = MaterialTheme.typography.labelLarge,
                                    color = MutedStrong,
                                    modifier = Modifier.weight(1f),
                                )
                                QhTextButton(onClick = {
                                    local = AgentToolCatalog.names
                                    onSetAll(true)
                                }) { Text("全部开启") }
                                QhTextButton(onClick = {
                                    local = emptySet()
                                    onSetAll(false)
                                }) { Text("全部关闭") }
                            }
                        }
                    }
                    items(AgentToolCatalog.tools, key = { it.name }) { tool ->
                        AgentToolSettingsRow(
                            tool = tool,
                            checked = tool.name in local,
                            onToggle = { checked ->
                                local = if (checked) local + tool.name else local - tool.name
                                onToggle(tool.name, checked)
                            },
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun AgentToolSettingsRow(
    tool: AgentToolInfo,
    checked: Boolean,
    onToggle: (Boolean) -> Unit,
) {
    QhSettingsSurface {
        Row(
            Modifier
                .fillMaxWidth()
                .heightIn(min = 64.dp)
                .clickable { onToggle(!checked) }
                .padding(horizontal = QhSpacing.md, vertical = QhSpacing.sm),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Column(Modifier.weight(1f).padding(end = QhSpacing.sm)) {
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(QhSpacing.xs),
                ) {
                    Text(tool.label, style = MaterialTheme.typography.titleSmall, color = Ink)
                    Text(
                        if (tool.write) "写入前确认" else "读取",
                        style = MaterialTheme.typography.labelSmall,
                        color = if (tool.write) Amber else Muted,
                    )
                }
                Text(
                    tool.description,
                    style = MaterialTheme.typography.bodySmall,
                    color = MutedStrong,
                    modifier = Modifier.padding(top = 2.dp),
                )
            }
            QhSwitch(checked = checked, onCheckedChange = onToggle)
        }
    }
}

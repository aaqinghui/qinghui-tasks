package com.qinghui.tasks

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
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
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.qinghui.tasks.data.TaskChecklistItem
import com.qinghui.tasks.design.QhButton
import com.qinghui.tasks.design.QhHorizontalDivider
import com.qinghui.tasks.design.QhIcon
import com.qinghui.tasks.design.QhIconButton
import com.qinghui.tasks.design.QhIcons
import com.qinghui.tasks.design.QhTextButton

@Composable
internal fun QuickChecklistSheet(
    initialItems: List<TaskChecklistItem>,
    onDismiss: () -> Unit,
    onApply: (List<TaskChecklistItem>) -> Unit,
) {
    var items by remember { mutableStateOf(initialItems) }
    var pendingFocusId by remember { mutableStateOf<String?>(null) }

    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(usePlatformDefaultWidth = false),
    ) {
        Box(
            Modifier.fillMaxSize().background(Color.Black.copy(alpha = 0.3f)),
            contentAlignment = Alignment.BottomCenter,
        ) {
            Surface(
                modifier = Modifier.fillMaxWidth().fillMaxHeight(0.82f).imePadding()
                    .testTag("quick-checklist-sheet"),
                shape = RoundedCornerShape(topStart = 28.dp, topEnd = 28.dp),
                color = themeTintedSurface(0.5f),
                tonalElevation = 0.dp,
            ) {
                Column(Modifier.fillMaxSize().navigationBarsPadding()) {
                    Box(
                        Modifier.fillMaxWidth().padding(top = 8.dp, bottom = 2.dp),
                        contentAlignment = Alignment.Center,
                    ) {
                        Box(
                            Modifier.width(36.dp).height(4.dp)
                                .background(Line, RoundedCornerShape(2.dp)),
                        )
                    }
                    Row(
                        Modifier.fillMaxWidth().padding(start = 20.dp, end = 8.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Text(
                            "待办",
                            modifier = Modifier.weight(1f),
                            color = Ink,
                            style = MaterialTheme.typography.titleLarge,
                        )
                        QhIconButton(onClick = onDismiss) {
                            QhIcon(QhIcons.Filled.Close, contentDescription = "关闭待办编辑", tint = MutedStrong)
                        }
                        QhIconButton(
                            onClick = { onApply(items.filter { it.title.isNotBlank() }) },
                            enabled = true,
                        ) {
                            QhIcon(QhIcons.Filled.Check, contentDescription = "完成待办编辑", tint = Blue)
                        }
                    }
                    QhHorizontalDivider(color = Line)
                    Column(
                        Modifier.weight(1f).fillMaxWidth().verticalScroll(rememberScrollState())
                            .padding(horizontal = 18.dp, vertical = 8.dp),
                        verticalArrangement = Arrangement.spacedBy(2.dp),
                    ) {
                        if (items.isEmpty()) {
                            Box(
                                Modifier.fillMaxWidth().height(160.dp),
                                contentAlignment = Alignment.Center,
                            ) {
                                Text("暂无待办，点击下方添加", color = Muted, style = MaterialTheme.typography.bodyMedium)
                            }
                        } else {
                            items.forEach { item ->
                                QhTaskEditorChecklistRow(
                                    item = item,
                                    autoFocus = pendingFocusId == item.id,
                                    onFocused = { pendingFocusId = null },
                                    onChange = { value ->
                                        items = items.map {
                                            if (it.id == item.id) it.copy(title = value.take(300)) else it
                                        }
                                    },
                                    onToggle = { checked ->
                                        items = items.map {
                                            if (it.id == item.id) it.copy(completed = checked) else it
                                        }
                                    },
                                    onRemove = {
                                        items = items.filterNot { it.id == item.id }
                                    },
                                )
                            }
                        }
                    }
                    QhHorizontalDivider(color = Line)
                    Row(
                        Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 8.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(8.dp),
                    ) {
                        QhButton(
                            onClick = {
                                val item = TaskChecklistItem(title = "")
                                items = items + item
                                pendingFocusId = item.id
                            },
                            modifier = Modifier.weight(1f).testTag("quick-checklist-add"),
                        ) {
                            QhIcon(
                                QhIcons.Filled.Add,
                                contentDescription = null,
                                tint = Color.White,
                                modifier = Modifier.size(18.dp),
                            )
                            Spacer(Modifier.width(6.dp))
                            Text("添加待办")
                        }
                        QhTextButton(
                            onClick = {
                                items = emptyList()
                                pendingFocusId = null
                            },
                        ) {
                            Text("清空")
                        }
                    }
                }
            }
        }
    }
}

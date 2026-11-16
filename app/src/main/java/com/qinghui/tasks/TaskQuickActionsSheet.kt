package com.qinghui.tasks

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.DeleteOutline
import androidx.compose.material.icons.filled.Edit
import androidx.compose.material.icons.filled.PushPin
import androidx.compose.material.icons.filled.SkipNext
import com.qinghui.tasks.design.QhIcon as Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.qinghui.tasks.data.Task

@Composable
internal fun TaskQuickActionsSheet(
    task: Task,
    onDismiss: () -> Unit,
    onTogglePinned: () -> Unit,
    onEdit: () -> Unit,
    onSkipInstance: (() -> Unit)?,
    onDelete: () -> Unit,
) {
    val sheetInteraction = remember { MutableInteractionSource() }
    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(usePlatformDefaultWidth = false),
    ) {
        Box(
            Modifier.fillMaxSize().background(Color.Black.copy(alpha = 0.3f))
                .clickable(
                    interactionSource = remember { MutableInteractionSource() },
                    indication = null,
                    onClick = onDismiss,
                ),
            contentAlignment = Alignment.BottomCenter,
        ) {
            Surface(
                modifier = Modifier.fillMaxWidth()
                    .clickable(interactionSource = sheetInteraction, indication = null, onClick = {}),
                color = themeTintedSurface(0.86f),
                shape = RoundedCornerShape(topStart = 26.dp, topEnd = 26.dp),
            ) {
                Column(
                    Modifier.fillMaxWidth().navigationBarsPadding()
                        .padding(start = 12.dp, end = 12.dp, top = 8.dp, bottom = 10.dp),
                    verticalArrangement = Arrangement.spacedBy(2.dp),
                ) {
                    Box(
                        Modifier.align(Alignment.CenterHorizontally).width(38.dp).height(4.dp)
                            .background(Line, RoundedCornerShape(2.dp)),
                    )
                    Column(Modifier.padding(horizontal = 8.dp, vertical = 10.dp)) {
                        Text(
                            task.title,
                            color = Ink,
                            style = MaterialTheme.typography.titleMedium,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                        Text(
                            if (task.repeatInstanceDate != null || task.isRepeating) "重复任务 · 长按快捷操作" else "任务快捷操作",
                            color = Muted,
                            style = MaterialTheme.typography.labelMedium,
                        )
                    }
                    if (!task.completed) {
                        TaskQuickActionRow(
                            icon = Icons.Filled.PushPin,
                            label = if (task.pinned) "取消置顶" else "置顶任务",
                            tint = Blue,
                            onClick = onTogglePinned,
                        )
                    }
                    TaskQuickActionRow(
                        icon = Icons.Filled.Edit,
                        label = "编辑任务",
                        tint = Ink,
                        onClick = onEdit,
                    )
                    if (onSkipInstance != null) {
                        TaskQuickActionRow(
                            icon = Icons.Filled.SkipNext,
                            label = "跳过本次",
                            tint = MutedStrong,
                            onClick = onSkipInstance,
                        )
                    }
                    TaskQuickActionRow(
                        icon = Icons.Filled.DeleteOutline,
                        label = if (task.repeatInstanceDate != null || task.isRepeating) "删除重复系列" else "删除任务",
                        tint = HighRed,
                        onClick = onDelete,
                    )
                }
            }
        }
    }
}

@Composable
private fun TaskQuickActionRow(
    icon: ImageVector,
    label: String,
    tint: Color,
    onClick: () -> Unit,
) {
    Row(
        modifier = Modifier.fillMaxWidth()
            .clickable(onClick = onClick)
            .padding(horizontal = 14.dp, vertical = 13.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Icon(icon, contentDescription = null, tint = tint, modifier = Modifier.size(21.dp))
        Spacer(Modifier.width(13.dp))
        Text(
            label,
            color = tint,
            style = MaterialTheme.typography.bodyLarge,
            fontWeight = FontWeight.Medium,
        )
    }
}

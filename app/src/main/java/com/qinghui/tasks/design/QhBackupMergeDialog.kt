package com.qinghui.tasks.design

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.qinghui.tasks.Muted
import com.qinghui.tasks.data.TaskBackupPayload
import com.qinghui.tasks.sync.backupCounts

@Composable
internal fun QhBackupMergeDialog(
    backup: TaskBackupPayload,
    onDismiss: () -> Unit,
    onConfirm: () -> Unit,
) {
    QhAlertDialog(
        onDismissRequest = onDismiss,
        title = { Text("合并本地备份", fontWeight = FontWeight.Bold) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Text(
                    "文件导出时间：${backup.exportedAt.ifBlank { "未知" }}",
                    color = Muted,
                    fontSize = 12.sp,
                )
                Text(backup.backupCounts().description())
                Text(
                    "只补入本机不存在的 ID；已有任务、分类、清单和看板状态保持原样。任务的重复实例状态、删除标记、思源同步基线与冲突信息会随备份恢复。",
                    color = Muted,
                    fontSize = 12.sp,
                )
            }
        },
        confirmButton = {
            QhTextButton(onClick = onConfirm) {
                Text("合并恢复")
            }
        },
        dismissButton = {
            QhTextButton(onClick = onDismiss) {
                Text("取消")
            }
        },
    )
}

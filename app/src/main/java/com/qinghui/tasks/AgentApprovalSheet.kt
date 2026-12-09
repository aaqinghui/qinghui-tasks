package com.qinghui.tasks

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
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
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.unit.dp
import com.qinghui.tasks.design.QhButton
import com.qinghui.tasks.design.QhButtonVariant
import com.qinghui.tasks.design.QhIcon
import com.qinghui.tasks.design.QhIcons as Icons
import com.qinghui.tasks.design.QhRadius
import com.qinghui.tasks.design.QhSheetSurface
import com.qinghui.tasks.design.QhSpacing
import com.qinghui.tasks.design.QhTextButton

@Composable
internal fun AgentApprovalSheet(
    approval: AgentApprovalView,
    onAllow: () -> Unit,
    onReject: () -> Unit,
    onDismiss: () -> Unit,
) {
    var detailsOpen by remember(approval.operationId) { mutableStateOf(false) }
    val destructive = approval.name in setOf(
        "task_delete", "task_purge", "category_delete", "tag_delete", "filter_delete",
    )
    QhBottomFormHost(
        onDismiss = onDismiss,
        dismissOnBackdrop = true,
        panelModifier = Modifier.fillMaxWidth(),
        shape = RoundedCornerShape(topStart = QhRadius.lg, topEnd = QhRadius.lg),
        backdrop = androidx.compose.ui.graphics.Color.Black.copy(alpha = 0.32f),
        color = com.qinghui.tasks.Surface,
    ) {
        val maxSheetHeight = (LocalConfiguration.current.screenHeightDp.dp * 0.8f).coerceAtMost(560.dp)
        QhSheetSurface(
            Modifier
                .fillMaxWidth()
                .heightIn(max = maxSheetHeight)
                .navigationBarsPadding(),
        ) {
            Column(
                Modifier
                    .fillMaxWidth()
                    .verticalScroll(rememberScrollState())
                    .padding(horizontal = QhSpacing.lg, vertical = QhSpacing.md),
                verticalArrangement = Arrangement.spacedBy(QhSpacing.sm),
            ) {
                Text(
                    "允许执行这个操作？",
                    style = MaterialTheme.typography.titleLarge,
                    color = Ink,
                )
                Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    Text(
                        approval.title.ifBlank { approval.label },
                        style = MaterialTheme.typography.titleMedium,
                        color = Ink,
                    )
                    if (approval.summary.isNotBlank()) {
                        Text(
                            approval.summary,
                            style = MaterialTheme.typography.bodyMedium,
                            color = MutedStrong,
                        )
                    }
                }
                if (approval.fields.isNotEmpty()) {
                    Surface(
                        color = ControlSurface,
                        shape = RoundedCornerShape(QhRadius.md),
                        modifier = Modifier.fillMaxWidth(),
                    ) {
                        Column(
                            Modifier.padding(QhSpacing.sm),
                            verticalArrangement = Arrangement.spacedBy(QhSpacing.xs),
                        ) {
                            approval.fields.forEach { field ->
                                Row(Modifier.fillMaxWidth()) {
                                    Text(
                                        field.label,
                                        style = MaterialTheme.typography.bodySmall,
                                        color = Muted,
                                        modifier = Modifier.width(72.dp),
                                    )
                                    Text(
                                        field.value,
                                        style = MaterialTheme.typography.bodyMedium,
                                        color = Ink,
                                        modifier = Modifier.weight(1f),
                                    )
                                }
                            }
                        }
                    }
                }
                if (approval.warning.isNotBlank()) {
                    Surface(
                        color = AmberSoft,
                        shape = RoundedCornerShape(QhRadius.md),
                        modifier = Modifier.fillMaxWidth(),
                    ) {
                        Text(
                            approval.warning,
                            modifier = Modifier.padding(QhSpacing.sm),
                            style = MaterialTheme.typography.bodySmall,
                            color = Amber,
                        )
                    }
                }
                if (approval.details.isNotBlank()) {
                    Column(
                        Modifier
                            .fillMaxWidth()
                            .clickable { detailsOpen = !detailsOpen }
                            .semantics { contentDescription = if (detailsOpen) "收起详情" else "展开详情" },
                    ) {
                        Row(
                            Modifier.fillMaxWidth(),
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            Text(
                                "详情",
                                style = MaterialTheme.typography.labelLarge,
                                color = MutedStrong,
                                modifier = Modifier.weight(1f),
                            )
                            QhIcon(
                                if (detailsOpen) Icons.Filled.KeyboardArrowUp else Icons.Filled.KeyboardArrowDown,
                                null,
                                tint = Muted,
                                size = 18.dp,
                            )
                        }
                        if (detailsOpen) {
                            Spacer(Modifier.size(QhSpacing.xs))
                            Text(
                                approval.details,
                                style = MaterialTheme.typography.bodySmall.copy(fontFamily = FontFamily.Monospace),
                                color = MutedStrong,
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .background(ControlSurface, RoundedCornerShape(QhRadius.sm))
                                    .padding(QhSpacing.sm),
                            )
                        }
                    }
                }
                Spacer(Modifier.size(QhSpacing.xs))
                Row(
                    Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(QhSpacing.sm, Alignment.End),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    QhTextButton(onClick = onReject) { Text("取消") }
                    QhButton(
                        onClick = onAllow,
                        variant = if (destructive) QhButtonVariant.Danger else QhButtonVariant.Primary,
                    ) {
                        Text(if (destructive) "继续删除" else "允许一次")
                    }
                }
            }
        }
    }
}

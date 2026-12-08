package com.qinghui.tasks.design

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.qinghui.tasks.HighRed
import com.qinghui.tasks.Ink
import com.qinghui.tasks.Line
import com.qinghui.tasks.QhBottomFormHost
import com.qinghui.tasks.Surface as AppSurface

internal data class QhContextAction(
    val label: String,
    val icon: ImageVector? = null,
    val destructive: Boolean = false,
    val onClick: () -> Unit,
)

/** A window-level bottom action menu for long-press targets; the action runs before the host dismisses it. */
@Composable
internal fun QhContextMenu(
    title: String?,
    actions: List<QhContextAction>,
    onDismiss: () -> Unit,
) {
    QhBottomFormHost(
        onDismiss = onDismiss,
        dismissOnBackdrop = true,
        panelModifier = Modifier.fillMaxWidth(),
        shape = RoundedCornerShape(topStart = QhRadius.xl, topEnd = QhRadius.xl),
        backdrop = Color.Black.copy(alpha = 0.3f),
        color = AppSurface,
    ) {
        Column(
            Modifier.fillMaxWidth().navigationBarsPadding()
                .padding(start = 12.dp, end = 12.dp, top = 8.dp, bottom = 10.dp)
                .testTag("qh-context-menu"),
            verticalArrangement = Arrangement.spacedBy(2.dp),
        ) {
            Box(
                Modifier.align(Alignment.CenterHorizontally).width(38.dp).height(4.dp)
                    .background(Line, RoundedCornerShape(2.dp)),
            )
            if (!title.isNullOrBlank()) {
                Text(
                    title,
                    modifier = Modifier.padding(horizontal = 14.dp, vertical = 10.dp),
                    color = Ink,
                    style = MaterialTheme.typography.titleMedium,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
            actions.forEach { action ->
                QhContextMenuRow(action, onDismiss)
            }
        }
    }
}

@Composable
private fun QhContextMenuRow(action: QhContextAction, onDismiss: () -> Unit) {
    val tint = if (action.destructive) HighRed else Ink
    Row(
        modifier = Modifier.fillMaxWidth().heightIn(min = 48.dp)
            .clickable {
                action.onClick()
                onDismiss()
            }
            .padding(horizontal = 14.dp, vertical = 13.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        if (action.icon != null) {
            QhIcon(action.icon, contentDescription = null, tint = tint, modifier = Modifier.size(21.dp))
            Spacer(Modifier.width(13.dp))
        }
        Text(
            action.label,
            color = tint,
            style = MaterialTheme.typography.bodyLarge,
            fontWeight = FontWeight.Medium,
        )
    }
}

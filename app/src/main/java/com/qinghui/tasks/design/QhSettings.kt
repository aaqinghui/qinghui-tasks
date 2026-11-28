package com.qinghui.tasks.design

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.unit.dp
import com.qinghui.tasks.ControlSurface
import com.qinghui.tasks.Ink
import com.qinghui.tasks.MutedStrong
import com.qinghui.tasks.Surface as AppSurface
import com.qinghui.tasks.appearance.QhRole
import com.qinghui.tasks.appearance.qhStyle

@Composable
internal fun QhSettingsSectionTitle(title: String) {
    Text(
        title,
        modifier = Modifier.padding(
            start = 4.dp,
            top = qhStyle(QhRole.Heading).space(12.dp),
            bottom = 7.dp,
        ),
        color = qhStyle(QhRole.Heading).accent?.emphasis ?: MutedStrong,
        style = MaterialTheme.typography.labelLarge,
    )
}

@Composable
internal fun QhSettingsSurface(content: @Composable () -> Unit) {
    val style = qhStyle(QhRole.Card)
    Surface(
        modifier = Modifier.fillMaxWidth(),
        color = style.accent?.soft ?: AppSurface,
        contentColor = Ink,
        shape = style.shape(QhRadius.lg),
        tonalElevation = 0.dp,
        content = content,
    )
}

@Composable
internal fun QhSettingsIconTile(
    icon: ImageVector,
    modifier: Modifier = Modifier,
) {
    Box(
        modifier.size(34.dp).clip(RoundedCornerShape(11.dp)).background(ControlSurface),
        contentAlignment = Alignment.Center,
    ) {
        QhIcon(icon, contentDescription = null, tint = MutedStrong, modifier = Modifier.size(19.dp))
    }
}

@Composable
internal fun QhSettingsActionRow(
    icon: ImageVector,
    title: String,
    description: String = "",
    onClick: () -> Unit,
) {
    val style = qhStyle(QhRole.Row)
    Row(
        modifier = Modifier.fillMaxWidth().heightIn(min = QhControl.minTouch)
            .clip(style.shape(QhRadius.sm)).clickable(onClick = onClick)
            .padding(horizontal = 16.dp, vertical = style.space(14.dp)),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        QhSettingsIconTile(icon)
        Spacer(Modifier.width(12.dp))
        Text(title, Modifier.weight(1f), style = MaterialTheme.typography.titleSmall)
        if (description.isNotEmpty()) {
            Text(
                description,
                modifier = Modifier.widthIn(max = 150.dp).padding(horizontal = QhSpacing.xs),
                color = MutedStrong,
                style = MaterialTheme.typography.bodyMedium,
            )
        }
        QhIcon(
            QhIcons.Filled.ChevronRight,
            contentDescription = null,
            tint = style.accent?.emphasis ?: MutedStrong,
            modifier = Modifier.size(16.dp),
        )
    }
}

package com.qinghui.tasks.design

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.qinghui.tasks.ControlSurface
import com.qinghui.tasks.Muted
import com.qinghui.tasks.MutedStrong
import com.qinghui.tasks.pressScale

/**
 * Compact thinking-level control under the composer input.
 *
 * The label keeps a fixed physical size so the auxiliary row stays short at 200% font scale;
 * the input text itself still follows the system font size.
 */
@Composable
internal fun QhAgentThinkingChip(
    label: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val fontScale = LocalDensity.current.fontScale
    val labelStyle = MaterialTheme.typography.labelMedium
    val interaction = remember { MutableInteractionSource() }
    Box(
        modifier = modifier
            .heightIn(min = 40.dp)
            .pressScale(interaction, pressedScale = 0.96f)
            .clickable(
                interactionSource = interaction,
                indication = null,
                role = Role.Button,
                onClick = onClick,
            )
            .semantics {
                role = Role.Button
                contentDescription = "$label，双击更改思考程度"
            },
        contentAlignment = Alignment.Center,
    ) {
        Row(
            Modifier
                .height(30.dp)
                .background(ControlSurface, CircleShape)
                .padding(horizontal = 10.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(2.dp),
        ) {
            Text(
                label,
                style = labelStyle.copy(
                    fontSize = (14f / fontScale).sp,
                    lineHeight = (18f / fontScale).sp,
                ),
                color = MutedStrong,
                maxLines = 1,
            )
            QhIcon(QhIcons.Filled.KeyboardArrowDown, null, tint = Muted, size = 14.dp)
        }
    }
}

package com.qinghui.tasks.design

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.Remove
import androidx.compose.material3.Icon
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.qinghui.tasks.Green
import com.qinghui.tasks.Line
import com.qinghui.tasks.pressScale

@Composable
internal fun QhTaskCheckbox(
    checked: Boolean,
    onCheckedChange: (Boolean) -> Unit,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
    tint: Color? = null,
    contentDescription: String = if (checked) "取消完成任务" else "完成任务",
    outerSize: Dp = QhControl.taskCheckTouch,
    innerSize: Dp = QhControl.taskCheckInner,
    indeterminate: Boolean = false,
    forcePressed: Boolean = false,
) {
    val interaction = remember { MutableInteractionSource() }
    val haptic = LocalHapticFeedback.current
    val resolvedTint = tint ?: Green
    Box(
        modifier = modifier
            .size(outerSize)
            .alpha(if (enabled) 1f else QhOpacity.Disabled)
            .graphicsLayer {
                val scale = if (forcePressed) 0.82f else 1f
                scaleX = scale
                scaleY = scale
            }
            .pressScale(interaction, pressedScale = 0.82f, enabled = enabled)
            .clip(CircleShape)
            .semantics { this.contentDescription = contentDescription }
            .toggleable(
                value = checked,
                enabled = enabled,
                interactionSource = interaction,
                indication = null,
                role = Role.Checkbox,
            ) {
                haptic.performHapticFeedback(HapticFeedbackType.LongPress)
                onCheckedChange(!checked)
            },
        contentAlignment = Alignment.Center,
    ) {
        Box(
            modifier = Modifier
                .size(innerSize)
                .clip(CircleShape)
                .background(if (checked || indeterminate) resolvedTint else Color.Transparent)
                .border(
                    width = if (checked || indeterminate) 0.dp else 1.5.dp,
                    color = if (checked || indeterminate) resolvedTint else Line.copy(alpha = 0.78f),
                    shape = CircleShape,
                ),
            contentAlignment = Alignment.Center,
        ) {
            if (checked || indeterminate) {
                Icon(
                    if (indeterminate) Icons.Filled.Remove else Icons.Filled.Check,
                    contentDescription = null,
                    tint = Color.White,
                    modifier = Modifier.size(innerSize * 0.64f),
                )
            }
        }
    }
}

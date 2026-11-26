package com.qinghui.tasks.design

import com.qinghui.tasks.appearance.QhRole
import com.qinghui.tasks.appearance.qhStyle
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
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
import com.qinghui.tasks.Surface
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
    adjacent: Color = Surface,
) {
    val interaction = remember { MutableInteractionSource() }
    val haptic = LocalHapticFeedback.current
    val style = qhStyle(QhRole.Check)
    val shape = style.radius?.let(::RoundedCornerShape) ?: CircleShape
    val resolvedTint = style.accent?.fill ?: tint ?: Green
    val indicatorSize = style.space(innerSize)
    Box(
        modifier = modifier
            .size(outerSize.coerceAtLeast(QhControl.minTouch))
            .alpha(if (enabled) 1f else QhOpacity.Disabled)
            .graphicsLayer {
                val scale = if (forcePressed) 0.82f else 1f
                scaleX = scale
                scaleY = scale
            }
            .pressScale(interaction, pressedScale = 0.82f, enabled = enabled)
            .clip(shape)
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
                .size(indicatorSize)
                .clip(shape)
                .background(if (checked || indeterminate) resolvedTint else Color.Transparent)
                .border(
                    width = if (checked || indeterminate) 0.dp else QhBorder.focus,
                    color = if (checked || indeterminate) resolvedTint else qhControlOutline(adjacent, adjacent),
                    shape = shape,
                ),
            contentAlignment = Alignment.Center,
        ) {
            if (checked || indeterminate) {
                QhIcon(
                    if (indeterminate) QhIcons.Filled.Remove else QhIcons.Filled.Check,
                    contentDescription = null,
                    tint = qhAccentContentColor(resolvedTint),
                    modifier = Modifier.size(indicatorSize * 0.64f),
                )
            }
        }
    }
}

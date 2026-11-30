package com.qinghui.tasks.design

import com.qinghui.tasks.appearance.QhRole
import com.qinghui.tasks.appearance.qhStyle
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.lerp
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
    busy: Boolean = false,
    animateCompletion: Boolean = false,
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
    val fill = remember { Animatable(if (checked || indeterminate) 1f else 0f) }
    LaunchedEffect(checked, indeterminate, animateCompletion) {
        val target = if (checked || indeterminate) 1f else 0f
        if (animateCompletion) {
            fill.animateTo(
                targetValue = target,
                animationSpec = tween(QhMotion.Standard, easing = FastOutSlowInEasing),
            )
        } else {
            fill.snapTo(target)
        }
    }
    val outline = qhControlOutline(adjacent, adjacent)
    val checkAlpha = ((fill.value - 0.2f) / 0.8f).coerceIn(0f, 1f)
    val checkScale = 0.72f + 0.28f * fill.value
    Box(
        modifier = modifier
            .size(outerSize.coerceAtLeast(QhControl.minTouch))
            .alpha(if (enabled) 1f else QhOpacity.Disabled)
            .graphicsLayer {
                val scale = if (forcePressed) 0.82f else 1f
                scaleX = scale
                scaleY = scale
            }
            .pressScale(interaction, pressedScale = 0.82f, enabled = enabled && !busy)
            .clip(shape)
            .semantics { this.contentDescription = contentDescription }
            .toggleable(
                value = checked,
                enabled = enabled && !busy,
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
                .background(lerp(Color.Transparent, resolvedTint, fill.value))
                .border(
                    width = QhBorder.focus,
                    color = lerp(outline, resolvedTint, fill.value),
                    shape = shape,
                ),
            contentAlignment = Alignment.Center,
        ) {
            if (checked || indeterminate || fill.value > 0.01f) {
                QhIcon(
                    if (indeterminate) QhIcons.Filled.Remove else QhIcons.Filled.Check,
                    contentDescription = null,
                    tint = qhAccentContentColor(resolvedTint),
                    modifier = Modifier
                        .size(indicatorSize * 0.64f)
                        .graphicsLayer {
                            alpha = checkAlpha
                            scaleX = checkScale
                            scaleY = checkScale
                        },
                )
            }
        }
    }
}

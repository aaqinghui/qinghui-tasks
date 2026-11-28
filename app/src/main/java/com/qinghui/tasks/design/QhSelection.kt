package com.qinghui.tasks.design

import androidx.compose.material3.LocalTextStyle
import androidx.compose.material3.LocalContentColor
import com.qinghui.tasks.appearance.QhRole
import com.qinghui.tasks.appearance.qhStyle
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.animateDpAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.sizeIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.compositeOver
import androidx.compose.ui.graphics.lerp
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.unit.dp
import com.qinghui.tasks.Blue
import com.qinghui.tasks.BlueSoft
import com.qinghui.tasks.Line
import com.qinghui.tasks.MutedStrong
import com.qinghui.tasks.pressScale
import com.qinghui.tasks.ControlSurface

internal fun qhSwitchOnTrack(accent: Color, surface: Color): Color {
    val fill = accent.compositeOver(surface)
    return if (qhContrastRatio(Color.White, fill) >= QhMinOutlineContrast) fill else lerp(fill, Color.Black, 0.5f)
}

@Composable
internal fun QhSwitch(
    checked: Boolean,
    onCheckedChange: (Boolean) -> Unit,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
    forcePressed: Boolean = false,
) {
    val interaction = remember { MutableInteractionSource() }
    val haptic = LocalHapticFeedback.current
    val style = qhStyle(QhRole.Toggle)
    val accent = style.accent?.fill ?: Blue
    val trackWidth = 44.dp
    val trackHeight = style.space(26.dp)
    val thumbSize = minOf(20.dp, trackHeight - 4.dp)
    val inset = 3.dp
    val trackColor by animateColorAsState(
        targetValue = if (checked) qhSwitchOnTrack(accent, com.qinghui.tasks.Surface) else Line,
        animationSpec = tween(QhMotion.Quick),
        label = "qh-switch-track",
    )
    val thumbOffset by animateDpAsState(
        targetValue = if (checked) trackWidth - inset * 2 - thumbSize else 0.dp,
        animationSpec = tween(QhMotion.Quick),
        label = "qh-switch-thumb",
    )
    Box(
        modifier = modifier
            .sizeIn(minWidth = QhControl.minTouch, minHeight = QhControl.minTouch)
            .alpha(if (enabled) 1f else QhOpacity.Disabled)
            .graphicsLayer {
                val scale = if (forcePressed) 0.97f else 1f
                scaleX = scale
                scaleY = scale
            }
            .toggleable(
                value = checked,
                enabled = enabled,
                interactionSource = interaction,
                indication = null,
                role = Role.Switch,
            ) {
                haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                onCheckedChange(!checked)
            },
        contentAlignment = Alignment.Center,
    ) {
        val shape = style.shape(QhRadius.pill)
        Box(
            Modifier.width(trackWidth).height(trackHeight)
                .clip(shape).background(trackColor).padding(horizontal = inset),
            contentAlignment = Alignment.CenterStart,
        ) {
            Box(
                Modifier.offset(x = thumbOffset).size(thumbSize).clip(CircleShape)
                    .background(if (checked) Color.White else MutedStrong),
            )
        }
    }
}

@Composable
internal fun QhCheckbox(
    checked: Boolean,
    onCheckedChange: (Boolean) -> Unit,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
    indeterminate: Boolean = false,
    forcePressed: Boolean = false,
) {
    val interaction = remember { MutableInteractionSource() }
    val haptic = LocalHapticFeedback.current
    val style = qhStyle(QhRole.Check)
    val accent = style.accent?.fill ?: Blue
    val shape = style.shape(6.dp)
    val marked = checked || indeterminate
    Box(
        modifier = modifier
            .defaultMinSize(minWidth = QhControl.minTouch, minHeight = QhControl.minTouch)
            .alpha(if (enabled) 1f else QhOpacity.Disabled)
            .graphicsLayer {
                val scale = if (forcePressed) 0.9f else 1f
                scaleX = scale
                scaleY = scale
            }
            .toggleable(
                value = checked,
                enabled = enabled,
                interactionSource = interaction,
                indication = null,
                role = Role.Checkbox,
            ) {
                haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                onCheckedChange(!checked)
            },
        contentAlignment = Alignment.Center,
    ) {
        Box(
            Modifier
                .size(style.space(20.dp))
                .clip(shape)
                .background(if (marked) accent else Color.Transparent)
                .border(1.5.dp, if (marked) accent else qhControlOutline(ControlSurface, ControlSurface), shape),
            contentAlignment = Alignment.Center,
        ) {
            if (checked || indeterminate) {
                QhIcon(
                    if (indeterminate) QhIcons.Filled.Remove else QhIcons.Filled.Check,
                    contentDescription = null,
                    tint = qhAccentContentColor(accent),
                    modifier = Modifier.size(14.dp),
                )
            }
        }
    }
}

@Composable
internal fun QhRadioButton(
    selected: Boolean,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
    forcePressed: Boolean = false,
) {
    val interaction = remember { MutableInteractionSource() }
    val haptic = LocalHapticFeedback.current
    val style = qhStyle(QhRole.Radio)
    val accent = style.accent?.emphasis ?: Blue
    val shape = style.radius?.let(::RoundedCornerShape) ?: CircleShape
    Box(
        modifier = modifier
            .defaultMinSize(minWidth = QhControl.minTouch, minHeight = QhControl.minTouch)
            .alpha(if (enabled) 1f else QhOpacity.Disabled)
            .graphicsLayer {
                val scale = if (forcePressed) 0.9f else 1f
                scaleX = scale
                scaleY = scale
            }
            .selectable(
                selected = selected,
                enabled = enabled,
                interactionSource = interaction,
                indication = null,
                role = Role.RadioButton,
            ) {
                haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                onClick()
            },
        contentAlignment = Alignment.Center,
    ) {
        Box(
            Modifier
                .size(style.space(20.dp))
                .clip(shape)
                .border(2.dp, if (selected) accent else qhControlOutline(ControlSurface, ControlSurface), shape),
            contentAlignment = Alignment.Center,
        ) {
            if (selected) {
                Box(Modifier.size(10.dp).clip(CircleShape).background(accent))
            }
        }
    }
}

@Composable
internal fun QhFilterChip(
    selected: Boolean,
    onClick: () -> Unit,
    label: @Composable () -> Unit,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
    leadingIcon: (@Composable () -> Unit)? = null,
) {
    val interaction = remember { MutableInteractionSource() }
    val haptic = LocalHapticFeedback.current
    val style = qhStyle(QhRole.Segment)
    val shape = style.shape(QhRadius.chip)
    Box(
        modifier = modifier
            .defaultMinSize(minHeight = QhControl.minTouch)
            .alpha(if (enabled) 1f else QhOpacity.Disabled)
            .clip(shape)
            .pressScale(interaction, pressedScale = 0.96f, enabled = enabled)
            .selectable(
                selected = selected,
                enabled = enabled,
                interactionSource = interaction,
                indication = null,
                role = Role.Button,
            ) {
                haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                onClick()
            },
        contentAlignment = Alignment.Center,
    ) {
        Row(
            modifier = Modifier.defaultMinSize(minWidth = QhControl.minTouch, minHeight = 36.dp)
                .background(if (selected) style.accent?.soft ?: BlueSoft else ControlSurface, shape)
                .padding(horizontal = QhSpacing.sm, vertical = QhSpacing.xxs),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(QhSpacing.xxs, Alignment.CenterHorizontally),
        ) {
            androidx.compose.runtime.CompositionLocalProvider(
                LocalContentColor provides if (selected) style.accent?.emphasis ?: Blue else MutedStrong,
                LocalTextStyle provides MaterialTheme.typography.labelLarge,
            ) {
                leadingIcon?.invoke()
                label()
            }
        }
    }
}

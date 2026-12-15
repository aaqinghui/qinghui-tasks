package com.qinghui.tasks.design

import com.qinghui.tasks.appearance.QhRole
import com.qinghui.tasks.appearance.qhStyle
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsFocusedAsState
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.LocalContentColor
import androidx.compose.material3.LocalTextStyle
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.platform.LocalInputModeManager
import androidx.compose.ui.input.InputMode
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.unit.dp
import com.qinghui.tasks.Blue
import com.qinghui.tasks.BluePressed
import com.qinghui.tasks.BlueSoft
import com.qinghui.tasks.ControlSurface
import com.qinghui.tasks.HighRed
import com.qinghui.tasks.Ink
import com.qinghui.tasks.Muted
import com.qinghui.tasks.Surface as QinghuiSurface
import com.qinghui.tasks.pressScale

internal enum class QhButtonVariant { Primary, Secondary, Danger }

internal enum class QhTextButtonVariant { Default, Danger }

@Composable
internal fun QhButton(
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
    shape: Shape = qhStyle(QhRole.Button).shape(QhRadius.button),
    variant: QhButtonVariant = QhButtonVariant.Primary,
    loading: Boolean = false,
    forcePressed: Boolean = false,
    content: @Composable RowScope.() -> Unit,
) {
    val interaction = remember { MutableInteractionSource() }
    val haptic = LocalHapticFeedback.current
    val interactionPressed by interaction.collectIsPressedAsState()
    val pressed = interactionPressed || forcePressed
    val active = enabled && !loading
    val style = qhStyle(QhRole.Button)
    val accent = style.accent
    val primary = accent?.fill ?: qhActionFill()
    val secondary = accent?.soft ?: BlueSoft
    val interactionFocused by interaction.collectIsFocusedAsState()
    val focused = interactionFocused && LocalInputModeManager.current.inputMode == InputMode.Keyboard
    val container = when (variant) {
        QhButtonVariant.Primary -> when {
            !active -> primary.copy(alpha = QhOpacity.Disabled)
            pressed -> accent?.emphasis ?: BluePressed
            else -> primary
        }
        QhButtonVariant.Secondary -> if (active && pressed) ControlSurface else secondary
        QhButtonVariant.Danger -> when {
            !active -> HighRed.copy(alpha = QhOpacity.Disabled)
            pressed -> HighRed.copy(alpha = 0.82f)
            else -> HighRed
        }
    }
    val contentColor = when (variant) {
        QhButtonVariant.Secondary -> if (active) {
            qhReadableContentColor(accent?.emphasis ?: Blue, container)
        } else {
            Ink.copy(alpha = QhOpacity.Disabled)
        }
        QhButtonVariant.Primary,
        QhButtonVariant.Danger,
        -> if (active) qhAccentContentColor(container) else Color.White.copy(alpha = 0.72f)
    }
    val outline = if (active && focused) {
        Modifier.border(QhBorder.focus, qhControlOutline(container, QinghuiSurface, primary), shape)
    } else Modifier
    Box(
        modifier = modifier
            .defaultMinSize(minWidth = QhControl.minTouch, minHeight = QhControl.minTouch)
            .clip(shape)
            .background(container)
            .then(outline)
            .then(if (loading) Modifier.semantics { stateDescription = "正在处理" } else Modifier)
            .graphicsLayer {
                val scale = if (forcePressed) QhState.PressedScale else 1f
                scaleX = scale
                scaleY = scale
            }
            .pressScale(interaction, pressedScale = QhState.PressedScale, enabled = active)
            .clickable(
                enabled = active,
                interactionSource = interaction,
                indication = null,
                role = Role.Button,
            ) {
                haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                onClick()
            }
            .padding(PaddingValues(horizontal = style.space(QhSpacing.lg), vertical = style.space(QhSpacing.xs))),
        contentAlignment = Alignment.Center,
    ) {
        Row(
            modifier = Modifier.alpha(if (loading) 0f else 1f),
            horizontalArrangement = Arrangement.Center,
            verticalAlignment = Alignment.CenterVertically,
        ) {
            CompositionLocalProvider(
                LocalContentColor provides contentColor,
                LocalTextStyle provides MaterialTheme.typography.labelLarge,
            ) {
                content()
            }
        }
        if (loading) {
            QhCircularProgressIndicator(
                modifier = Modifier.size(QhIconSize.md),
                color = contentColor,
                strokeWidth = 2.dp,
            )
        }
    }
}

@Composable
internal fun QhTextButton(
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
    contentPadding: PaddingValues? = null,
    variant: QhTextButtonVariant = QhTextButtonVariant.Default,
    forcePressed: Boolean = false,
    content: @Composable RowScope.() -> Unit,
) {
    val interaction = remember { MutableInteractionSource() }
    val haptic = LocalHapticFeedback.current
    val interactionPressed by interaction.collectIsPressedAsState()
    val pressed = interactionPressed || forcePressed
    val style = qhStyle(QhRole.Button)
    val interactionFocused by interaction.collectIsFocusedAsState()
    val focused = interactionFocused && LocalInputModeManager.current.inputMode == InputMode.Keyboard
    val shape = style.shape(QhRadius.button)
    val pressedBackground = when (variant) {
        QhTextButtonVariant.Default -> (style.accent?.soft ?: BlueSoft).copy(alpha = 0.7f)
        QhTextButtonVariant.Danger -> HighRed.copy(alpha = QhOpacity.Pressed)
    }
    val preferredForeground = when (variant) {
        QhTextButtonVariant.Default -> style.accent?.emphasis ?: Blue
        QhTextButtonVariant.Danger -> HighRed
    }
    val foreground = if (enabled) {
        qhReadableContentColor(
            preferred = preferredForeground,
            background = if (pressed) pressedBackground else QinghuiSurface,
        )
    } else {
        Muted.copy(alpha = 0.5f)
    }
    val background by animateColorAsState(
        targetValue = if (pressed && enabled) pressedBackground else Color.Transparent,
        animationSpec = tween(QhMotion.Press),
        label = "qh-text-button-press",
    )
    Row(
        modifier = modifier
            .heightIn(min = QhControl.minTouch)
            .clip(shape)
            .background(background)
            .then(if (focused) Modifier.border(QhBorder.focus, foreground, shape) else Modifier)
            .graphicsLayer {
                val scale = if (forcePressed) QhState.PressedScale else 1f
                scaleX = scale
                scaleY = scale
            }
            .pressScale(interaction, pressedScale = QhState.PressedScale, enabled = enabled)
            .clickable(
                enabled = enabled,
                interactionSource = interaction,
                indication = null,
                role = Role.Button,
            ) {
                haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                onClick()
            }
            .padding(contentPadding ?: PaddingValues(horizontal = style.space(QhSpacing.sm), vertical = QhSpacing.xxs)),
        horizontalArrangement = Arrangement.Center,
        verticalAlignment = Alignment.CenterVertically,
    ) {
        CompositionLocalProvider(
            LocalContentColor provides foreground,
            LocalTextStyle provides MaterialTheme.typography.labelLarge,
        ) {
            content()
        }
    }
}

@Composable
internal fun QhIconButton(
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
    forcePressed: Boolean = false,
    content: @Composable () -> Unit,
) {
    val interaction = remember { MutableInteractionSource() }
    val haptic = LocalHapticFeedback.current
    val style = qhStyle(QhRole.Icon)
    val interactionFocused by interaction.collectIsFocusedAsState()
    val focused = interactionFocused && LocalInputModeManager.current.inputMode == InputMode.Keyboard
    val shape = style.radius?.let(::RoundedCornerShape) ?: CircleShape
    val tint = style.accent?.emphasis ?: Ink
    Box(
        modifier = modifier
            .defaultMinSize(minWidth = QhControl.minTouch, minHeight = QhControl.minTouch)
            .clip(shape)
            .background(if (forcePressed) (style.accent?.soft ?: BlueSoft).copy(alpha = 0.7f) else Color.Transparent)
            .then(if (focused) Modifier.border(QhBorder.focus, tint, shape) else Modifier)
            .graphicsLayer {
                val scale = if (forcePressed) QhState.IconPressedScale else 1f
                scaleX = scale
                scaleY = scale
            }
            .pressScale(interaction, pressedScale = 0.9f, enabled = enabled)
            .clickable(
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
        CompositionLocalProvider(
            LocalContentColor provides if (enabled) tint
            else Muted.copy(alpha = 0.45f),
        ) {
            content()
        }
    }
}

@Composable
internal fun qhFabShape(calendarMonth: Boolean): Shape {
    val style = qhStyle(QhRole.Fab)
    return if (calendarMonth && !style.customRadius) CircleShape else style.shape(QhRadius.lg)
}

@Composable
internal fun QhFloatingActionButton(
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    shape: Shape = qhStyle(QhRole.Fab).shape(QhRadius.lg),
    containerColor: Color = qhStyle(QhRole.Fab).accent?.fill ?: qhActionFill(),
    contentColor: Color = qhAccentContentColor(containerColor),
    enabled: Boolean = true,
    forcePressed: Boolean = false,
    content: @Composable BoxScope.() -> Unit,
) {
    val interaction = remember { MutableInteractionSource() }
    val haptic = LocalHapticFeedback.current
    Box(
        modifier = modifier
            .size(qhStyle(QhRole.Fab).space(56.dp).coerceAtLeast(QhControl.minTouch))
            .shadow(QhElevation.fab, shape)
            .clip(shape)
            .background(if (enabled) containerColor else containerColor.copy(alpha = QhOpacity.Disabled))
            .graphicsLayer {
                val scale = if (forcePressed) 0.94f else 1f
                scaleX = scale
                scaleY = scale
            }
            .pressScale(interaction, pressedScale = 0.94f, enabled = enabled)
            .clickable(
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
        CompositionLocalProvider(
            LocalContentColor provides if (enabled) contentColor else contentColor.copy(alpha = 0.7f),
        ) {
            content()
        }
    }
}

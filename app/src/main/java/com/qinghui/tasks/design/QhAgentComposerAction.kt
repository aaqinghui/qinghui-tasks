package com.qinghui.tasks.design

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsFocusedAsState
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
+import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.input.InputMode
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.platform.LocalInputModeManager
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.unit.dp
import com.qinghui.tasks.ControlSurface
import com.qinghui.tasks.Ink
import com.qinghui.tasks.Muted
import com.qinghui.tasks.Surface
import com.qinghui.tasks.appearance.QhRole
import com.qinghui.tasks.appearance.qhStyle
import com.qinghui.tasks.pressScale

/** Keep the compact visual and the full-size action separate, including the stopping state. */
@Composable
internal fun QhAgentComposerAction(
    stopping: Boolean,
    enabled: Boolean,
    onClick: () -> Unit,
) {
    val active = stopping || enabled
    val interaction = remember { MutableInteractionSource() }
    val focused by interaction.collectIsFocusedAsState()
    val keyboardFocused = focused && LocalInputModeManager.current.inputMode == InputMode.Keyboard
    val haptic = LocalHapticFeedback.current
    val style = qhStyle(if (stopping) QhRole.Button else QhRole.Icon)
    val shape = style.radius?.let(::RoundedCornerShape) ?: CircleShape
    val accent = style.accent
    val fill = when {
        stopping -> accent?.soft ?: ControlSurface
        active -> accent?.fill ?: Ink
        else -> ControlSurface
    }
    val content = when {
        stopping -> qhReadableContentColor(accent?.emphasis ?: Ink, fill)
        !active -> Muted
        accent != null -> qhAccentContentColor(fill)
        else -> Surface
    }
    Box(
        Modifier
            .defaultMinSize(minWidth = QhControl.minTouch, minHeight = QhControl.minTouch)
            .then(if (keyboardFocused && active) {
                Modifier.border(QhBorder.focus, qhControlOutline(fill, Surface), shape)
            } else Modifier)
            .pressScale(interaction, pressedScale = QhState.PressedScale, enabled = active)
            .clickable(enabled = active, interactionSource = interaction, indication = null, role = Role.Button) {
                haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                onClick()
            },
        contentAlignment = Alignment.Center,
    ) {
        if (stopping) {
            Text(
                "停止",
                modifier = Modifier.background(fill, shape).padding(horizontal = QhSpacing.sm, vertical = QhSpacing.xs),
                style = MaterialTheme.typography.labelMedium,
                color = content,
            )
        } else {
            Box(Modifier.size(40.dp).background(fill, shape), contentAlignment = Alignment.Center) {
                QhIcon(QhIcons.Filled.ArrowUpward, "发送", tint = content, size = 20.dp)
            }
        }
    }
}

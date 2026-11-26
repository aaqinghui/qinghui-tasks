package com.qinghui.tasks.design

import androidx.compose.foundation.layout.Box
import com.qinghui.tasks.appearance.QhRole
import com.qinghui.tasks.appearance.qhStyle
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.compositeOver
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.qinghui.tasks.Blue
import com.qinghui.tasks.BlueSoft
import com.qinghui.tasks.HighRed
import com.qinghui.tasks.MutedStrong
import com.qinghui.tasks.pressScale
import com.qinghui.tasks.ControlSurface
import com.qinghui.tasks.Surface as QinghuiSurface

internal enum class QhChipVariant { Filter, Category, Priority, SingleChoice }

@Composable
internal fun QhChip(
    label: String,
    selected: Boolean,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
    variant: QhChipVariant = QhChipVariant.Filter,
    accentColor: Color = when (variant) {
        QhChipVariant.Filter, QhChipVariant.Category, QhChipVariant.SingleChoice -> Blue
        QhChipVariant.Priority -> HighRed
    },
    forcePressed: Boolean = false,
    adjacent: Color = QinghuiSurface,
    leading: (@Composable () -> Unit)? = null,
    allowWrap: Boolean = false,
) {
    val interaction = remember { MutableInteractionSource() }
    val haptic = LocalHapticFeedback.current
    val singleChoice = variant == QhChipVariant.SingleChoice
    val style = qhStyle(if (singleChoice) QhRole.Segment else QhRole.Chip)
    val shape = style.shape(QhRadius.chip)
    val accent = style.accent?.emphasis ?: accentColor
    val selectedBackground = style.accent?.soft ?: when (variant) {
        QhChipVariant.Filter, QhChipVariant.SingleChoice -> BlueSoft
        QhChipVariant.Category -> accentColor.copy(alpha = 0.13f)
        QhChipVariant.Priority -> accentColor.copy(alpha = 0.12f)
    }
    val background = when {
        selected -> selectedBackground
        singleChoice -> Color.Transparent
        else -> ControlSurface
    }
    val preferredForeground = when {
        selected -> accent
        variant == QhChipVariant.Priority -> HighRed.copy(alpha = 0.78f)
        else -> MutedStrong
    }
    val foreground = qhReadableContentColor(
        preferredForeground,
        background.compositeOver(adjacent),
    )
    Box(
        modifier = modifier
            .heightIn(min = QhControl.minTouch)
            .alpha(if (enabled) 1f else QhOpacity.Disabled)
            .graphicsLayer {
                val scale = if (forcePressed) 0.96f else 1f
                scaleX = scale
                scaleY = scale
            }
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
        propagateMinConstraints = singleChoice,
        contentAlignment = Alignment.Center,
    ) {
        Row(
            modifier = Modifier.heightIn(min = 36.dp).background(background, shape).padding(
                if (singleChoice) PaddingValues(horizontal = style.space(QhSpacing.xs), vertical = QhSpacing.xxs)
                else PaddingValues(horizontal = style.space(QhSpacing.sm + 2.dp)),
            ),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(
                QhSpacing.xxs,
                if (singleChoice) Alignment.CenterHorizontally else Alignment.CenterHorizontally,
            ),
        ) {
            androidx.compose.runtime.CompositionLocalProvider(
                androidx.compose.material3.LocalContentColor provides foreground,
            ) {
                leading?.invoke()
                if (singleChoice && selected) {
                    QhIcon(QhIcons.Filled.Check, contentDescription = null, size = QhIconSize.sm)
                }
                Text(
                    label,
                    color = foreground,
                    style = MaterialTheme.typography.labelLarge,
                    textAlign = if (singleChoice) TextAlign.Center else TextAlign.Start,
                    maxLines = if (singleChoice || allowWrap) Int.MAX_VALUE else 2,
                )
            }
        }
    }
}

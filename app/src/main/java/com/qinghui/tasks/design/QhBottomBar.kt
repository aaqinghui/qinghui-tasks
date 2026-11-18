package com.qinghui.tasks.design

import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.snap
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.unit.dp
import com.qinghui.tasks.Blue
import com.qinghui.tasks.BlueSoft
import com.qinghui.tasks.Line
import com.qinghui.tasks.Muted
import com.qinghui.tasks.Surface as QinghuiSurface
import com.qinghui.tasks.pressScale

internal data class QhBottomBarItem<T>(
    val value: T,
    val label: String,
    val icon: ImageVector,
    val testTag: String? = null,
)

@Composable
internal fun <T> QhBottomBar(
    items: List<QhBottomBarItem<T>>,
    selected: T,
    onSelect: (T) -> Unit,
    modifier: Modifier = Modifier,
    includeNavigationBarInset: Boolean = true,
) {
    val haptic = LocalHapticFeedback.current
    Surface(modifier = modifier.fillMaxWidth(), color = QinghuiSurface) {
        Column {
            Box(
                Modifier.fillMaxWidth().height(0.75.dp)
                    .background(Line.copy(alpha = 0.55f)),
            )
            Row(
                Modifier.fillMaxWidth()
                    .then(if (includeNavigationBarInset) Modifier.navigationBarsPadding() else Modifier)
                    .height(QhControl.bottomBarHeight),
                horizontalArrangement = Arrangement.SpaceEvenly,
            ) {
                items.forEach { item ->
                    val isSelected = item.value == selected
                    val interaction = remember(item.value) { MutableInteractionSource() }
                    val selectionSpec = if (isSelected) {
                        tween<Color>(QhMotion.Standard)
                    } else {
                        snap<Color>()
                    }
                    val indicator by animateColorAsState(
                        targetValue = if (isSelected) BlueSoft else Color.Transparent,
                        animationSpec = selectionSpec,
                        label = "qh-bottom-indicator",
                    )
                    val foreground by animateColorAsState(
                        targetValue = if (isSelected) Blue else Muted,
                        animationSpec = selectionSpec,
                        label = "qh-bottom-foreground",
                    )
                    Column(
                        modifier = Modifier
                            .weight(1f)
                            .fillMaxHeight()
                            .pressScale(interaction, pressedScale = 0.97f)
                            .selectable(
                                selected = isSelected,
                                interactionSource = interaction,
                                indication = null,
                                role = Role.Tab,
                            ) {
                                haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                                onSelect(item.value)
                            }
                            .then(
                                if (item.testTag.isNullOrBlank()) Modifier
                                else Modifier.testTag(item.testTag),
                            ),
                        horizontalAlignment = Alignment.CenterHorizontally,
                        verticalArrangement = Arrangement.Center,
                    ) {
                        Box(
                            modifier = Modifier
                                .width(56.dp)
                                .height(28.dp)
                                .clip(RoundedCornerShape(QhRadius.pill))
                                .background(indicator),
                            contentAlignment = Alignment.Center,
                        ) {
                            QhIcon(
                                item.icon,
                                contentDescription = item.label,
                                tint = foreground,
                                modifier = Modifier.width(22.dp).height(22.dp),
                            )
                        }
                        Spacer(Modifier.height(QhSpacing.xxs))
                        Text(
                            item.label,
                            color = foreground,
                            style = MaterialTheme.typography.labelMedium,
                            fontWeight = if (isSelected) FontWeight.SemiBold else FontWeight.Medium,
                            maxLines = 1,
                        )
                    }
                }
            }
        }
    }
}

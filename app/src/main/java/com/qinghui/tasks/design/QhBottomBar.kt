package com.qinghui.tasks.design

import com.qinghui.tasks.appearance.QhLayout
import com.qinghui.tasks.appearance.QhRole
import com.qinghui.tasks.appearance.qhLayout
import com.qinghui.tasks.appearance.qhStyle
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.snap
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.heightIn
import androidx.compose.ui.platform.LocalDensity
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
import com.qinghui.tasks.interaction.QhControlPolicy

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
    val style = qhStyle(QhRole.Nav)
    val preferInline = qhLayout(QhLayout.Nav) == "inline"
    val largeFont = LocalDensity.current.fontScale >= QhControlPolicy.largeFontScale
    Surface(modifier = modifier.fillMaxWidth(), color = QinghuiSurface) {
        BoxWithConstraints {
            val inline = preferInline && !largeFont && maxWidth >= 144.dp * items.size
            Column {
            Box(
                Modifier.fillMaxWidth().height(0.75.dp)
                    .background(Line.copy(alpha = 0.55f)),
            )
            Row(
                Modifier.fillMaxWidth()
                    .then(if (includeNavigationBarInset) Modifier.navigationBarsPadding() else Modifier)
                    .heightIn(min = QhControl.bottomBarHeight),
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
                        targetValue = if (isSelected) (style.accent?.soft ?: BlueSoft) else Color.Transparent,
                        animationSpec = selectionSpec,
                        label = "qh-bottom-indicator",
                    )
                    val foreground by animateColorAsState(
                        targetValue = if (isSelected) (style.accent?.emphasis ?: Blue) else Muted,
                        animationSpec = selectionSpec,
                        label = "qh-bottom-foreground",
                    )
                    val control = Modifier.weight(1f).heightIn(min = QhControl.bottomBarHeight)
                        .pressScale(interaction, pressedScale = 0.97f)
                        .selectable(isSelected, interactionSource = interaction, indication = null, role = Role.Tab) {
                            haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                            onSelect(item.value)
                          }
                        .then(if (item.testTag.isNullOrBlank()) Modifier else Modifier.testTag(item.testTag))
                    val label: @Composable () -> Unit = {
                        Text(
                            item.label, color = foreground, style = MaterialTheme.typography.labelMedium,
                            fontWeight = if (isSelected) FontWeight.SemiBold else FontWeight.Medium,
                        )
                      }
                    val icon: @Composable () -> Unit = {
                        Box(
                            Modifier.width(if (inline) 30.dp else 56.dp).height(28.dp)
                                .clip(style.shape(QhRadius.pill)).background(indicator),
                            contentAlignment = Alignment.Center,
                        ) {
                            QhIcon(
                                item.icon, contentDescription = null, tint = foreground,
                                modifier = Modifier.width(22.dp).height(22.dp),
                            )
                          }
                      }
                    if (inline) {
                        Row(
                            control, horizontalArrangement = Arrangement.spacedBy(style.space(QhSpacing.xs), Alignment.CenterHorizontally),
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            icon()
                            label()
                          }
                      } else {
                        Column(
                            control, horizontalAlignment = Alignment.CenterHorizontally,
                            verticalArrangement = Arrangement.spacedBy(style.space(QhSpacing.xxs), Alignment.CenterVertically),
                        ) {
                            icon()
                            label()
                          }
                      }
                  }
              }
            }
        }
    }
}

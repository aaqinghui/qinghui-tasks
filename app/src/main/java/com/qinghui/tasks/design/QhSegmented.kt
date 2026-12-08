package com.qinghui.tasks.design

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.qinghui.tasks.Blue
import com.qinghui.tasks.Line
import com.qinghui.tasks.MutedStrong
import com.qinghui.tasks.Surface
import com.qinghui.tasks.appearance.QhRole
import com.qinghui.tasks.appearance.qhStyle

/**
 * Equal-width view switch. The track is the structural container, so the selected
 * segment reads as a surface rather than a second chip with a checkmark.
 */
@Composable
internal fun QhSegmented(
    labels: List<String>,
    selectedIndex: Int,
    onSelect: (Int) -> Unit,
    modifier: Modifier = Modifier,
    width: Dp = QhControl.boardModeWidth,
) {
    if (labels.isEmpty()) return
    val style = qhStyle(QhRole.Segment)
    val shape = style.shape(QhRadius.chip)
    val selectedColor = style.accent?.emphasis ?: Blue
    Box(
        modifier = modifier.width(width).heightIn(min = QhControl.minTouch),
        contentAlignment = Alignment.Center,
    ) {
        Row(
            modifier = Modifier.fillMaxWidth().heightIn(min = QhControl.minTouch)
                .clip(shape)
                .background(Line)
                .selectableGroup(),
        ) {
            labels.forEachIndexed { index, label ->
                val selected = index == selectedIndex
                Box(
                    modifier = Modifier.weight(1f).heightIn(min = QhControl.minTouch)
                        .selectable(
                            selected = selected,
                            role = Role.Tab,
                            onClick = { onSelect(index) },
                        )
                        .padding(horizontal = QhSpacing.xxs, vertical = 6.dp),
                    contentAlignment = Alignment.Center,
                ) {
                    Box(
                        modifier = Modifier.fillMaxWidth().heightIn(min = 36.dp)
                            .clip(shape)
                            .background(if (selected) Surface else Color.Transparent),
                        contentAlignment = Alignment.Center,
                    ) {
                        Text(
                            label,
                            color = if (selected) selectedColor else MutedStrong,
                            style = MaterialTheme.typography.labelLarge,
                            fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Medium,
                            maxLines = 2,
                        )
                    }
                }
            }
        }
    }
}

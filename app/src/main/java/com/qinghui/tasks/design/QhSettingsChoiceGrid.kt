package com.qinghui.tasks.design

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.dp

@Composable
internal fun <T> QhSettingsChoiceGrid(
    values: List<T>,
    selected: T?,
    label: (T) -> String,
    onSelect: (T) -> Unit,
    modifier: Modifier = Modifier,
    maxColumns: Int = 3,
    leadingSwatch: ((T) -> Color)? = null,
) {
    if (values.isEmpty()) return
    val fontScale = LocalDensity.current.fontScale.coerceAtLeast(1f)
    BoxWithConstraints(modifier.fillMaxWidth().selectableGroup()) {
        val availableColumns = (maxWidth / (68.dp * fontScale)).toInt()
        val columns = availableColumns
            .coerceIn(1, maxColumns.coerceAtLeast(1))
            .coerceAtMost(values.size)
        Column(verticalArrangement = Arrangement.spacedBy(QhSpacing.xxs)) {
            for (line in values.chunked(columns)) {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(QhSpacing.xxs),
                ) {
                    for (value in line) {
                        QhChip(
                            label = label(value),
                            selected = value == selected,
                            onClick = { onSelect(value) },
                            modifier = Modifier.weight(1f),
                            variant = QhChipVariant.SingleChoice,
                            leading = leadingSwatch?.let { swatch ->
                                {
                                    Box(
                                        Modifier.size(QhSpacing.lg)
                                            .background(swatch(value), CircleShape),
                                    )
                                }
                            },
                            allowWrap = true,
                        )
                    }
                    repeat(columns - line.size) {
                        Spacer(Modifier.weight(1f))
                    }
                }
            }
        }
    }
}

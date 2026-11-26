package com.qinghui.tasks.design

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.material3.Text
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import com.qinghui.tasks.MutedStrong
import com.qinghui.tasks.appearance.QhLayout
import com.qinghui.tasks.appearance.QhRole
import com.qinghui.tasks.appearance.qhLayout
import com.qinghui.tasks.appearance.qhStyle

@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun QhFilterSection(title: String, content: @Composable () -> Unit) {
    val style = qhStyle(QhRole.Heading)
    Column(verticalArrangement = Arrangement.spacedBy(style.space(QhSpacing.xs))) {
        Text(title, color = style.accent?.emphasis ?: MutedStrong, style = MaterialTheme.typography.labelLarge)
        if (qhLayout(QhLayout.Options) == "rows") {
            Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(QhSpacing.xxs)) {
                content()
            }
        } else {
            FlowRow(
                horizontalArrangement = Arrangement.spacedBy(QhSpacing.xs),
                verticalArrangement = Arrangement.spacedBy(QhSpacing.xxs),
            ) { content() }
        }
    }
}

@Composable
internal fun QhFilterOption(
    label: String,
    selected: Boolean,
    modifier: Modifier = Modifier,
    onClick: () -> Unit,
) {
    val row = qhLayout(QhLayout.Options) == "rows"
    QhChip(
        label = label,
        selected = selected,
        onClick = onClick,
        modifier = if (row) modifier.fillMaxWidth() else modifier,
        leading = if (selected) ({ QhIcon(QhIcons.Filled.Check, contentDescription = null, size = QhIconSize.sm) }) else null,
        allowWrap = row,
    )
}

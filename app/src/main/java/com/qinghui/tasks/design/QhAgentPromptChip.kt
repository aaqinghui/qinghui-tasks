package com.qinghui.tasks.design

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.qinghui.tasks.Ink
import com.qinghui.tasks.Line
import com.qinghui.tasks.Surface as QinghuiSurface

/** A prompt-library tag shown in the assistant empty state. */
@Composable
internal fun QhAgentPromptChip(
    label: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
) {
    Surface(
        modifier = modifier
            .fillMaxWidth()
            .heightIn(min = QhControl.minTouch)
            .clickable(onClick = onClick)
            .semantics {
                role = Role.Button
                contentDescription = "提示词 $label"
            },
        color = QinghuiSurface,
        shape = RoundedCornerShape(QhRadius.pill),
        border = BorderStroke(0.8.dp, Line),
    ) {
        Box(
            Modifier.padding(horizontal = QhSpacing.sm, vertical = QhSpacing.xs),
            contentAlignment = Alignment.Center,
        ) {
            Text(
                label,
                style = MaterialTheme.typography.bodyMedium,
                color = Ink,
                textAlign = TextAlign.Center,
                maxLines = 2,
                overflow = TextOverflow.Ellipsis,
            )
        }
    }
}

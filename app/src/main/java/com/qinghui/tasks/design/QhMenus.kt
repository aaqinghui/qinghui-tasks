package com.qinghui.tasks.design

import com.qinghui.tasks.appearance.QhRole
import com.qinghui.tasks.appearance.qhStyle
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Indication
import androidx.compose.foundation.LocalIndication
import androidx.compose.foundation.ScrollState
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.DropdownMenu
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.unit.DpOffset
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.PopupProperties
import com.qinghui.tasks.Ink
import com.qinghui.tasks.Surface

@Composable
internal fun QhDropdownMenu(
    expanded: Boolean,
    onDismissRequest: () -> Unit,
    modifier: Modifier = Modifier,
    offset: DpOffset = DpOffset.Zero,
    properties: PopupProperties = PopupProperties(focusable = true),
    border: BorderStroke? = null,
    scrollState: ScrollState = rememberScrollState(),
    content: @Composable ColumnScope.() -> Unit,
) {
    DropdownMenu(
        expanded = expanded,
        onDismissRequest = onDismissRequest,
        modifier = modifier,
        offset = offset,
        properties = properties,
        border = border,
        scrollState = scrollState,
        shape = qhStyle(QhRole.Menu).shape(QhRadius.lg),
        containerColor = qhStyle(QhRole.Menu).accent?.soft ?: Surface,
        tonalElevation = 0.dp,
        shadowElevation = 10.dp,
    ) {
        content()
    }
}

@Composable
internal fun QhDropdownMenuItem(
    text: @Composable RowScope.() -> Unit,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
    leadingIcon: (@Composable () -> Unit)? = null,
    trailingIcon: (@Composable () -> Unit)? = null,
    interactionSource: MutableInteractionSource? = null,
    indication: Indication? = LocalIndication.current,
) {
    val style = qhStyle(QhRole.Menu)
    Row(
        modifier = modifier
            .fillMaxWidth()
            .heightIn(min = QhControl.minTouch)
            .clip(style.shape(QhRadius.sm))
            .clickable(
                interactionSource = interactionSource,
                indication = indication,
                enabled = enabled,
                onClick = onClick,
            )
            .padding(horizontal = QhSpacing.sm, vertical = style.space(QhSpacing.xs)),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(QhSpacing.xs),
    ) {
        leadingIcon?.invoke()
        androidx.compose.runtime.CompositionLocalProvider(
            androidx.compose.material3.LocalContentColor provides Ink,
        ) {
            text()
        }
        trailingIcon?.invoke()
    }
}

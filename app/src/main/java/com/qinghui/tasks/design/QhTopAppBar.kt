package com.qinghui.tasks.design

import com.qinghui.tasks.appearance.QhLayout
import com.qinghui.tasks.appearance.QhRole
import com.qinghui.tasks.appearance.qhLayout
import com.qinghui.tasks.appearance.qhStyle
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.LocalContentColor
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.material3.Surface
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import com.qinghui.tasks.Surface as QinghuiSurface
import com.qinghui.tasks.Ink

@Composable
internal fun QhTopAppBar(
    title: @Composable () -> Unit,
    modifier: Modifier = Modifier,
    navigationIcon: @Composable () -> Unit = {},
    actions: @Composable RowScope.() -> Unit = {},
    includeStatusBarInset: Boolean = true,
) {
    val style = qhStyle(QhRole.Top)
    val centered = qhLayout(QhLayout.Title) == "centre"
    val corner = style.corner(0.dp)
    Surface(
        modifier = modifier.fillMaxWidth(),
        color = QinghuiSurface,
        shape = RoundedCornerShape(bottomEnd = corner, bottomStart = corner),
        tonalElevation = 0.dp,
    ) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .then(if (includeStatusBarInset) Modifier.statusBarsPadding() else Modifier)
                .heightIn(min = QhControl.topBarHeight)
                .padding(start = QhSpacing.xxs, end = style.space(QhSpacing.xs)),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            navigationIcon()
            Box(
                modifier = Modifier.weight(1f).padding(start = QhSpacing.xs),
                contentAlignment = if (centered) Alignment.Center else Alignment.CenterStart,
            ) {
                CompositionLocalProvider(LocalContentColor provides qhTopTitleColor()) { title() }
            }
            actions()
        }
    }
}

@Composable
internal fun qhTopTitleAlign(): TextAlign =
    if (qhLayout(QhLayout.Title) == "centre") TextAlign.Center else TextAlign.Start

@Composable
internal fun qhTopTitleColor() = qhStyle(QhRole.Top).accent?.emphasis ?: Ink

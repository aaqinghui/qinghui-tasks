package com.qinghui.tasks.design

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.material3.Surface
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import com.qinghui.tasks.Surface as QinghuiSurface

@Composable
internal fun QhTopAppBar(
    title: @Composable () -> Unit,
    modifier: Modifier = Modifier,
    navigationIcon: @Composable () -> Unit = {},
    actions: @Composable RowScope.() -> Unit = {},
    includeStatusBarInset: Boolean = true,
) {
    Surface(
        modifier = modifier.fillMaxWidth(),
        color = QinghuiSurface,
        tonalElevation = 0.dp,
    ) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .then(if (includeStatusBarInset) Modifier.statusBarsPadding() else Modifier)
                .height(QhControl.topBarHeight)
                .padding(start = QhSpacing.xxs, end = QhSpacing.xs),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            navigationIcon()
            Box(
                modifier = Modifier.weight(1f).padding(start = QhSpacing.xs),
                contentAlignment = Alignment.CenterStart,
            ) {
                title()
            }
            actions()
        }
    }
}

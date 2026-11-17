package com.qinghui.tasks.design

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import com.qinghui.tasks.Line
import com.qinghui.tasks.Surface

@Composable
internal fun QhPageHeader(
    modifier: Modifier = Modifier,
    content: @Composable ColumnScope.() -> Unit,
) {
    Column(modifier.fillMaxWidth().background(Surface).statusBarsPadding()) {
        content()
        QhHorizontalDivider(color = Line, thickness = 1.dp)
    }
}

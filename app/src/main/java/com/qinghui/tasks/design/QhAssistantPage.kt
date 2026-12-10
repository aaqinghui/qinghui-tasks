package com.qinghui.tasks.design

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.material3.Surface
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import com.qinghui.tasks.Canvas

/**
 * Root of an assistant child page. The page replaces the assistant conversation inside the
 * main section; the shell hides the bottom bar while it is open. It is deliberately not a
 * Dialog: no scrim, no second window and no platform window corners.
 */
@Composable
internal fun QhAssistantPage(content: @Composable ColumnScope.() -> Unit) {
    Surface(Modifier.fillMaxSize(), color = Canvas) {
        Column(Modifier.fillMaxSize(), content = content)
    }
}

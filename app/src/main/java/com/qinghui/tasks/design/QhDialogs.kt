package com.qinghui.tasks.design

import androidx.compose.material3.Text
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import com.qinghui.tasks.appearance.QhLayout
import com.qinghui.tasks.appearance.qhLayout
import com.qinghui.tasks.appearance.qhConfirmationUsesStack
import com.qinghui.tasks.appearance.QhRole
import com.qinghui.tasks.appearance.qhStyle
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.ui.Alignment
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.material3.AlertDialog
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.DialogProperties
import com.qinghui.tasks.Ink
import com.qinghui.tasks.MutedStrong
import com.qinghui.tasks.Surface

@Composable
internal fun QhAlertDialog(
    onDismissRequest: () -> Unit,
    confirmButton: @Composable () -> Unit,
    modifier: Modifier = Modifier,
    dismissButton: (@Composable () -> Unit)? = null,
    title: (@Composable () -> Unit)? = null,
    text: (@Composable () -> Unit)? = null,
    properties: DialogProperties = DialogProperties(),
    form: Boolean = false,
) {
    val style = qhStyle(QhRole.Dialog)
    val topAction = form && qhLayout(QhLayout.Actions) == "top"
    val stack = !topAction && dismissButton != null && qhConfirmationUsesStack()
    AlertDialog(
        onDismissRequest = onDismissRequest,
        confirmButton = if (topAction) ({}) else if (stack) ({
            Column(horizontalAlignment = Alignment.End, verticalArrangement = Arrangement.spacedBy(style.space(QhSpacing.xs))) {
                confirmButton()
                dismissButton?.invoke()
            }
        }) else confirmButton,
        modifier = modifier,
        dismissButton = dismissButton.takeUnless { stack },
        title = if (topAction) ({
            Column(verticalArrangement = Arrangement.spacedBy(style.space(QhSpacing.xs))) {
                title?.invoke()
                confirmButton()
            }
        }) else title,
        text = text,
        shape = style.shape(QhRadius.lg),
        containerColor = style.accent?.soft ?: Surface,
        titleContentColor = Ink,
        textContentColor = MutedStrong,
        tonalElevation = 0.dp,
        properties = properties,
    )
}

@Composable
internal fun QhInfoButton(label: String, detail: String) {
    var open by rememberSaveable { mutableStateOf(false) }
    QhIconButton({ open = true }) {
        QhIcon(QhIcons.Filled.Info, contentDescription = label, tint = MutedStrong)
    }
    if (open) QhAlertDialog(
        onDismissRequest = { open = false },
        title = { Text(label) },
        text = { Text(detail) },
        confirmButton = { QhTextButton({ open = false }) { Text("知道了") } },
    )
}

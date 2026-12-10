package com.qinghui.tasks.design

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.qinghui.tasks.QhInputSheetWindow
import com.qinghui.tasks.interaction.QhInteractionRules

/**
 * Centered modal host that owns the full-window scrim.
 *
 * The dialog window is edge-to-edge and drops the platform dim, so the same
 * scrim fades across the page, status bar and navigation bar. Callers provide
 * only the card content; clicks outside it dismiss through the shared scrim.
 */
@Composable
internal fun QhCenteredDialog(
    onDismissRequest: () -> Unit,
    dark: Boolean,
    dismissOnBackPress: Boolean = true,
    dismissOnClickOutside: Boolean = true,
    content: @Composable () -> Unit,
) {
    Dialog(
        onDismissRequest = onDismissRequest,
        properties = DialogProperties(
            dismissOnBackPress = dismissOnBackPress,
            dismissOnClickOutside = false,
            usePlatformDefaultWidth = false,
            decorFitsSystemWindows = false,
        ),
    ) {
        QhInputSheetWindow(
            drawOwnScrim = true,
            lightStatus = !dark,
            lightNavigation = !dark,
        )
        Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
            QhScrim(
                alpha = QhInteractionRules.scrimAlpha("dialog"),
                onClick = onDismissRequest.takeIf { dismissOnClickOutside },
                onClickLabel = "关闭对话框",
            )
            content()
        }
    }
}

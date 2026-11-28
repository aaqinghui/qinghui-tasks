package com.qinghui.tasks.design

import androidx.compose.material3.SnackbarDuration
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.SnackbarResult
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import com.qinghui.tasks.interaction.QhInteractionRules
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

@Composable
internal fun QhSnackbarHost(
    hostState: SnackbarHostState,
    modifier: Modifier = Modifier,
) {
    SnackbarHost(hostState = hostState, modifier = modifier) { data ->
        QhSnackbar(
            message = data.visuals.message,
            actionLabel = data.visuals.actionLabel,
            onAction = { data.performAction() },
        )
    }
}

internal suspend fun SnackbarHostState.showQhSnackbar(
    message: String,
    actionLabel: String? = null,
    withDismissAction: Boolean = false,
    durationMillis: Int = QhInteractionRules.completionFeedbackMillis,
): SnackbarResult = coroutineScope {
    val timer = launch {
        delay(durationMillis.toLong())
        currentSnackbarData?.dismiss()
    }
    try {
        showSnackbar(
            message = message,
            actionLabel = actionLabel,
            withDismissAction = withDismissAction,
            duration = SnackbarDuration.Indefinite,
        )
    } finally {
        timer.cancel()
    }
}

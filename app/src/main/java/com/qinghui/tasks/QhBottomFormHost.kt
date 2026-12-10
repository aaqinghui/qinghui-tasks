package com.qinghui.tasks

import com.qinghui.tasks.interaction.QhControlPolicy
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.tween
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.WindowInsetsSides
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.only
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.material3.Surface
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.qinghui.tasks.design.QhScrim
import com.qinghui.tasks.interaction.QhInteractionRules

/**
 * Full-window bottom form host.
 *
 * The dialog window is always edge-to-edge and draws exactly one scrim, so the
 * dim covers the status and navigation bar areas. The panel keeps its own
 * entrance; the scrim fades independently over quickMs.
 */
@Composable
internal fun QhBottomFormHost(
    onDismiss: () -> Unit,
    dismissOnBackdrop: Boolean,
    panelModifier: Modifier,
    shape: Shape,
    color: Color,
    viewportModifier: Modifier = Modifier,
    entryOffset: Dp = QhControlPolicy.formEnterOffsetDp.dp,
    shadowElevation: Dp = 0.dp,
    content: @Composable () -> Unit,
) {
    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(
            dismissOnClickOutside = false,
            usePlatformDefaultWidth = false,
            decorFitsSystemWindows = false,
        ),
    ) {
        // The window owns the IME and must not add the platform's default dim on
        // top of our scrim. Status bar icons stay theme-driven at 32% black.
        val dark = color.luminance() < 0.5f
        QhInputSheetWindow(drawOwnScrim = true, lightStatus = !dark, lightNavigation = !dark)
        val offset = remember(entryOffset) { Animatable(entryOffset.value) }
        if (entryOffset > 0.dp) {
            LaunchedEffect(entryOffset) {
                offset.animateTo(0f, tween(QhControlPolicy.formEnterMillis, easing = FastOutSlowInEasing))
            }
        }
        Box(Modifier.fillMaxSize()) {
            QhScrim(
                alpha = QhInteractionRules.scrimAlpha("bottomSheet"),
                onClick = if (dismissOnBackdrop) onDismiss else null,
                onClickLabel = "关闭面板",
            )
            Box(
                Modifier.fillMaxSize()
                    .windowInsetsPadding(WindowInsets.safeDrawing.only(WindowInsetsSides.Horizontal))
                    .statusBarsPadding()
                    .then(viewportModifier)
                    .clipToBounds(),
                contentAlignment = Alignment.BottomCenter,
            ) {
                Surface(
                    modifier = panelModifier
                        // A tap on empty panel space must not reach the scrim behind it.
                        .pointerInput(Unit) {
                            awaitPointerEventScope { while (true) { awaitPointerEvent() } }
                        }
                        .graphicsLayer { translationY = offset.value.dp.toPx() },
                    shape = shape,
                    color = color,
                    shadowElevation = shadowElevation,
                ) {
                    // Keep the panel background continuous behind the navigation
                    // bar; only its content avoids the gesture area.
                    Box(Modifier.fillMaxWidth().navigationBarsPadding()) { content() }
                }
            }
        }
    }
}

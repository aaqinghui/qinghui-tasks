package com.qinghui.tasks

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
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
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.qinghui.tasks.interaction.QhInteractionRules

@Composable
internal fun QhBottomFormHost(
    onDismiss: () -> Unit,
    dismissOnBackdrop: Boolean,
    panelModifier: Modifier,
    shape: Shape,
    backdrop: Color,
    color: Color,
    viewportModifier: Modifier = Modifier,
    edgeToEdge: Boolean = false,
    entryOffset: Dp = 0.dp,
    shadowElevation: Dp = 0.dp,
    content: @Composable () -> Unit,
) {
    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(
            dismissOnClickOutside = dismissOnBackdrop,
            usePlatformDefaultWidth = false,
            decorFitsSystemWindows = !edgeToEdge,
        ),
    ) {
        // The quick-input window owns the IME. Existing nested date forms keep the platform window.
        if (edgeToEdge) QhInputSheetWindow()
        val offset = remember(entryOffset) { Animatable(entryOffset.value) }
        if (entryOffset > 0.dp) {
            LaunchedEffect(entryOffset) {
                offset.animateTo(0f, tween(QhInteractionRules.standardMillis, easing = FastOutSlowInEasing))
            }
        }
        Box(Modifier.fillMaxSize()) {
            val dismiss = if (dismissOnBackdrop) {
                Modifier.clickable(
                    interactionSource = remember { MutableInteractionSource() },
                    indication = null,
                    onClick = onDismiss,
                )
            } else Modifier
            Box(Modifier.matchParentSize().background(backdrop).then(dismiss))
            Box(
                Modifier.fillMaxSize().then(viewportModifier).clipToBounds(),
                contentAlignment = Alignment.BottomCenter,
            ) {
                Surface(
                    modifier = panelModifier.graphicsLayer { translationY = offset.value.dp.toPx() },
                    shape = shape,
                    color = color,
                    shadowElevation = shadowElevation,
                    content = content,
                )
            }
        }
    }
}

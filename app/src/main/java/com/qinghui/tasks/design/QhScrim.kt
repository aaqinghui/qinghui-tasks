package com.qinghui.tasks.design

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import com.qinghui.tasks.interaction.QhInteractionRules

/**
 * One full-window scrim for every modal host.
 *
 * The scrim only fades opacity and never shares the panel's travel. Callers draw
 * it as a sibling of the panel inside a full-screen window, so it also covers
 * the status bar and navigation bar areas.
 */
@Composable
internal fun QhScrim(
    alpha: Float,
    modifier: Modifier = Modifier,
    onClick: (() -> Unit)? = null,
    onClickLabel: String = "关闭",
) {
    val progress = remember { Animatable(0f) }
    LaunchedEffect(alpha) {
        progress.animateTo(alpha, tween(QhInteractionRules.scrimMillis, easing = FastOutSlowInEasing))
    }
    val dismiss = if (onClick != null) {
        Modifier.clickable(
            interactionSource = remember { MutableInteractionSource() },
            indication = null,
            onClickLabel = onClickLabel,
            onClick = onClick,
        )
    } else {
        Modifier
    }
    Box(
        modifier.fillMaxSize()
            .graphicsLayer { this.alpha = progress.value }
            .background(Color.Black)
            .then(dismiss),
    )
}

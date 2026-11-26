package com.qinghui.tasks

import androidx.compose.animation.EnterTransition
import androidx.compose.animation.ExitTransition
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInHorizontally
import androidx.compose.animation.slideOutHorizontally
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier

@Composable
internal fun PageTransition(
    visible: Boolean,
    content: @Composable () -> Unit,
) {
    val pushedByDrawer = LocalDrawerMoving.current
    AnimatedVisibility(
        visible = visible,
        modifier = Modifier.fillMaxSize(),
        enter = if (pushedByDrawer) EnterTransition.None else fadeIn(tween(160)) + slideInHorizontally(tween(220)) { it / 12 },
        exit = if (pushedByDrawer) ExitTransition.None else fadeOut(tween(100)) + slideOutHorizontally(tween(150)) { -it / 14 },
    ) {
        content()
    }
}

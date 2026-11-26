package com.qinghui.tasks

import androidx.activity.compose.BackHandler
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import com.qinghui.tasks.design.qhChildPageParent
import com.qinghui.tasks.design.QhChildPageHost
import com.qinghui.tasks.design.QhChildPageMotion
import com.qinghui.tasks.design.QhPageBackGesture

internal class ShellPageLayers {
    val pages = mutableStateListOf<QhChildPageMotion<*>>()
}

internal val LocalPageLayers = staticCompositionLocalOf<ShellPageLayers?> { null }
private val LocalPageMotion = staticCompositionLocalOf<QhChildPageMotion<Unit>?> { null }
private val LocalPageLeaving = compositionLocalOf { false }

@Composable
internal fun Modifier.qhShellPageParent(page: QhChildPageMotion<*>? = null): Modifier {
    val layers = LocalPageLayers.current ?: return this
    val index = if (page == null) -1 else layers.pages.indexOf(page)
    val above = layers.pages.getOrNull(index + 1)?.takeUnless { it === page } ?: return this
    return qhChildPageParent(above, active = true)
}

@Composable
internal fun Modifier.qhShellPageLayer(motion: QhChildPageMotion<*>): Modifier {
    if (motion.displayed == null) return this
    val layers = LocalPageLayers.current
    DisposableEffect(motion, layers) {
        layers?.pages?.add(motion)
        onDispose { layers?.pages?.remove(motion) }
    }
    return qhShellPageParent(motion)
}

@Composable
internal fun PageBackHandler(predictive: Boolean = true, onBack: () -> Unit) {
    val motion = LocalPageMotion.current
    if (LocalPageLeaving.current) BackHandler { }
    else if (motion != null && predictive) QhPageBackGesture(motion, onBack = onBack)
    else BackHandler(onBack = onBack)
}

@Composable
internal fun PageTransition(
    visible: Boolean,
    onBack: (() -> Unit)? = null,
    content: @Composable () -> Unit,
) {
    var retained by remember { mutableStateOf(false) }
    if (!visible && !retained) return
    val drawerOwnsEntry = LocalDrawerMoving.current
    val motion = remember { QhChildPageMotion(Unit, atRest = drawerOwnsEntry) }
    val keepUntilExit = visible || motion.displayed != null
    SideEffect {
        if (visible && motion.displayed == null) motion.open(Unit)
        retained = keepUntilExit
    }
    QhChildPageHost(motion, if (visible) Unit else null, handleBack = false, onBack = {},
        modifier = Modifier.qhShellPageLayer(motion)) {
        CompositionLocalProvider(LocalPageMotion provides motion, LocalPageLeaving provides !visible) {
            if (onBack != null) PageBackHandler(onBack = onBack)
            content()
        }
    }
}

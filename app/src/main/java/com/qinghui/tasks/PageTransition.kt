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
    // The overlay registers after composition. Inheriting the first child's shift
    // before registration can cancel the new overlay's own off-screen offset.
    if (page != null && index == -1) return this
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
    if (LocalPageLeaving.current) return
    val motion = LocalPageMotion.current
    if (motion != null && predictive) QhPageBackGesture(motion, onBack = onBack)
    else BackHandler(onBack = onBack)
}

@Composable
internal fun PageTransition(
    visible: Boolean,
    onBack: (() -> Unit)? = null,
    predictiveBack: Boolean = true,
    content: @Composable () -> Unit,
) {
    // The child host owns the exit lifetime; don't keep a second retained flag that can outlive it.
    val motion = remember { QhChildPageMotion(Unit, atRest = false) }
    SideEffect {
        if (visible && motion.displayed == null) motion.open(Unit)
    }
    QhChildPageHost(motion, if (visible) Unit else null, handleBack = false, onBack = {},
        modifier = Modifier.qhShellPageLayer(motion), backgroundColor = Canvas) {
        CompositionLocalProvider(LocalPageMotion provides motion, LocalPageLeaving provides !visible) {
            if (onBack != null && visible) PageBackHandler(predictive = predictiveBack, onBack = onBack)
            content()
        }
    }
}

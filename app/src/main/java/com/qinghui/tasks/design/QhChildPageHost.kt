package com.qinghui.tasks.design

import androidx.activity.compose.PredictiveBackHandler
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.tween
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.MotionDurationScale
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.hideFromAccessibility
import androidx.compose.ui.unit.LayoutDirection
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.awaitCancellation
import kotlinx.coroutines.launch
import kotlin.coroutines.coroutineContext
import kotlin.math.abs
import kotlin.math.roundToInt

/** Only the navigation stack commits a pop. Keep the same child composed until its exit finishes. */
@Stable
internal class QhChildPageMotion<T : Any>(initial: T?) {
    var displayed by mutableStateOf(initial)
        private set
    var returnedFrom by mutableStateOf<T?>(null)
        private set
    internal val progress = Animatable(if (initial == null) 0f else 1f)

    fun open(page: T) {
        returnedFrom = null
        displayed = page
    }

    fun focusRestored() { returnedFrom = null }

    internal suspend fun settle(target: Float) {
        val duration = (QhMotion.Emphasized * abs(target - progress.value)).roundToInt()
        progress.animateTo(target, tween(duration))
    }

    internal fun finishReturn() {
        returnedFrom = displayed
        displayed = null
    }
}

@Composable
internal fun Modifier.qhChildPageParent(motion: QhChildPageMotion<*>, active: Boolean): Modifier {
    if (!active) return this
    val direction = if (LocalLayoutDirection.current == LayoutDirection.Ltr) 1f else -1f
    return graphicsLayer { translationX = -direction * size.width * 0.25f * motion.progress.value }
        .clearAndSetSemantics { hideFromAccessibility() }
}

@Composable
internal fun <T : Any> QhChildPageHost(
    motion: QhChildPageMotion<T>,
    destination: T?,
    handleBack: Boolean,
    onBack: () -> Unit,
    content: @Composable (T) -> Unit,
) {
    val page = motion.displayed ?: return
    val scope = rememberCoroutineScope()
    val currentDestination by rememberUpdatedState(destination)
    val direction = if (LocalLayoutDirection.current == LayoutDirection.Ltr) 1f else -1f
    LaunchedEffect(destination, motion) {
        if (destination != null) motion.settle(1f)
        else {
            motion.settle(0f)
            motion.finishReturn()
        }
    }
    PredictiveBackHandler(enabled = handleBack) { events ->
        if (currentDestination == null) {
            events.collect {}
            return@PredictiveBackHandler
        }
        val start = motion.progress.value
        val animateGesture = coroutineContext[MotionDurationScale]?.scaleFactor != 0f
        try {
            events.collect { event ->
                if (animateGesture) motion.progress.snapTo(start * (1f - event.progress.coerceIn(0f, 1f)))
            }
            if (currentDestination == page) onBack()
        } catch (cancelled: CancellationException) {
            if (currentDestination == page) scope.launch { motion.settle(1f) }
            throw cancelled
        }
    }
    Box(Modifier.fillMaxSize().pointerInput(Unit) { awaitCancellation() }) {
        val accessibility = if (destination == null) Modifier.clearAndSetSemantics { hideFromAccessibility() } else Modifier
        Box(Modifier.fillMaxSize().graphicsLayer {
            translationX = direction * size.width * (1f - motion.progress.value)
        }.then(accessibility)) { key(page) { content(page) } }
        if (destination == null) Box(Modifier.matchParentSize().pointerInput(Unit) { awaitCancellation() })
    }
}

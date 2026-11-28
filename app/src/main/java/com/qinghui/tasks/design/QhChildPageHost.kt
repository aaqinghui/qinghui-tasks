package com.qinghui.tasks.design

import androidx.activity.compose.PredictiveBackHandler
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Modifier
import androidx.compose.ui.MotionDurationScale
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.onGloballyPositioned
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
internal class QhChildPageMotion<T : Any>(initial: T?, atRest: Boolean = initial != null) {
    var displayed by mutableStateOf(initial)
        private set
    var returnedFrom by mutableStateOf<T?>(null)
        private set
    var pendingOpen by mutableStateOf(false)
        private set
    internal val progress = Animatable(if (atRest) 1f else 0f)

    fun open(page: T) {
        returnedFrom = null
        displayed = page
        pendingOpen = true
    }

    fun focusRestored() { returnedFrom = null }

    internal suspend fun settle(target: Float) {
        if (target != progress.value) progress.animateTo(target, qhPageTween(abs(target - progress.value)))
    }

    internal fun finishReturn() {
        returnedFrom = displayed
        displayed = null
    }

    internal suspend fun resetForPendingOpen() {
        if (!pendingOpen) return
        progress.snapTo(0f)
        pendingOpen = false
    }
}

internal fun qhPageTween(distance: Float = 1f) =
    tween<Float>((QhMotion.Emphasized * distance.coerceIn(0f, 1f)).roundToInt())

internal const val QhChildPageParentShift = 1f

@Composable
internal fun Modifier.qhChildPageParent(motion: QhChildPageMotion<*>, active: Boolean): Modifier {
    if (!active) return this
    val direction = if (LocalLayoutDirection.current == LayoutDirection.Ltr) 1f else -1f
    return graphicsLayer {
        translationX = -direction * size.width * QhChildPageParentShift * motion.progress.value
    }
        .clearAndSetSemantics { hideFromAccessibility() }
}

@Composable
internal fun <T : Any> QhChildPageHost(
    motion: QhChildPageMotion<T>,
    destination: T?,
    handleBack: Boolean,
    onBack: () -> Unit,
    modifier: Modifier = Modifier,
    backgroundColor: Color = Color.Transparent,
    parent: (@Composable () -> Unit)? = null,
    content: @Composable (T) -> Unit,
) {
    val page = motion.displayed
    if (page == null && parent == null) return
    val currentDestination by rememberUpdatedState(destination)
    val direction = if (LocalLayoutDirection.current == LayoutDirection.Ltr) 1f else -1f
    var laidOutPage by remember { mutableStateOf<T?>(null) }
    LaunchedEffect(destination, motion, laidOutPage, page, motion.pendingOpen) {
        if (page == null) return@LaunchedEffect
        if (destination != null) motion.resetForPendingOpen()
        if (destination == null) {
            motion.settle(0f)
            motion.finishReturn()
        } else if (laidOutPage == page) {
            // The child must have one measured frame at its off-screen position before
            // animation starts. Otherwise first composition cost consumes the leading
            // portion of the tween and the first visible frame jumps into the transition.
            withFrameNanos { }
            motion.settle(1f)
        }
    }
    if (handleBack) {
        QhPageBackGesture(motion, active = page != null && destination != null) {
            if (currentDestination == page) onBack()
        }
    }
    Box(modifier.fillMaxSize()) {
        parent?.let { parentContent ->
            val parentSemantics = if (page == null) {
                Modifier
            } else {
                Modifier.clearAndSetSemantics { hideFromAccessibility() }
            }
            Box(
                Modifier.fillMaxSize().graphicsLayer {
                    translationX = -direction * size.width * QhChildPageParentShift *
                        (if (page != null) motion.progress.value else 0f)
                }.then(parentSemantics),
            ) { parentContent() }
        }
        if (page != null) {
            Box(Modifier.fillMaxSize().pointerInput(Unit) { awaitCancellation() }) {
                val accessibility = if (destination == null) {
                    Modifier.clearAndSetSemantics { hideFromAccessibility() }
                } else {
                    Modifier
                }
                Box(Modifier.fillMaxSize().graphicsLayer {
                    translationX = direction * size.width * (1f - motion.progress.value)
                }.background(backgroundColor).onGloballyPositioned {
                    if (laidOutPage != page) laidOutPage = page
                }.then(accessibility)) { key(page) { content(page) } }
                if (destination == null) Box(Modifier.matchParentSize().pointerInput(Unit) { awaitCancellation() })
            }
        }
    }
}

@Composable
internal fun QhPageBackGesture(motion: QhChildPageMotion<*>, active: Boolean = true, onBack: () -> Unit) {
    val stillActive by rememberUpdatedState(active)
    val latestBack by rememberUpdatedState(onBack)
    val scope = rememberCoroutineScope()
    PredictiveBackHandler { events ->
        if (!stillActive) {
            events.collect {}
            return@PredictiveBackHandler
        }
        val start = motion.progress.value
        val animateGesture = coroutineContext[MotionDurationScale]?.scaleFactor != 0f
        try {
            events.collect { event ->
                if (animateGesture) motion.progress.snapTo(start * (1f - event.progress.coerceIn(0f, 1f)))
            }
            if (stillActive) latestBack()
        } catch (cancelled: CancellationException) {
            if (stillActive && motion.displayed != null) scope.launch { motion.settle(1f) }
            throw cancelled
        }
    }
}

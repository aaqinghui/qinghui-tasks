// Bottom task-detail sheet with peek/read/edit modes. DetailExpansion is the shared drag state:
// it follows the finger, then settles from position or fling; tapping the handle opens full
// height (and the IME while editing). During editing the IME is the animation clock for both
// sheet height and status-bar padding.
// Scrim and system-bar icon contrast derive from the current backdrop; the scrim enters
// independently of the sheet travel. Harmony counterpart: components/QhTaskDetailSheet.ets.
package com.qinghui.tasks

import com.qinghui.tasks.interaction.QhControlPolicy
import com.qinghui.tasks.interaction.QhInteractionRules

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.animate
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.Orientation
import androidx.compose.foundation.gestures.detectDragGestures
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Surface as MaterialSurface
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.input.pointer.util.VelocityTracker
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.compositeOver
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.layout.positionInWindow
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.lerp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.qinghui.tasks.design.QhMotion
import com.qinghui.tasks.design.QhRadius
import com.qinghui.tasks.design.qhContrastRatio
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlin.math.min

internal enum class TaskDetailMode { Peek, Read, Edit }
internal enum class TaskTextPart { Title, Note }

// Single expansion value: drag mutates it directly, settle animates it, and callers derive sheet
// height, scrim and status-bar padding from it.
@Stable
private class DetailExpansion(expanded: Boolean) {
    var fraction by mutableFloatStateOf(if (expanded) 1f else 0f)
        private set
    private var settling: Job? = null
    val isSettling get() = settling?.isActive == true

    fun interrupt() {
        settling?.cancel()
    }

    fun dragBy(deltaY: Float, travel: Float) {
        fraction = (fraction - deltaY / travel).coerceIn(0f, 1f)
    }

    fun settle(scope: CoroutineScope, open: Boolean, onSettled: () -> Unit = {}) {
        interrupt()
        val target = if (open) 1f else 0f
        settling = scope.launch {
            if (fraction != target) {
                animate(fraction, target, animationSpec = tween(QhMotion.Emphasized)) { value, _ -> fraction = value }
            }
            onSettled()
        }
    }
}

private fun Modifier.dragDetail(
    enabled: Boolean,
    expansion: DetailExpansion,
    travel: Float,
    scope: CoroutineScope,
    onFull: () -> Unit,
): Modifier = pointerInput(enabled, travel, expansion, scope) {
    if (!enabled || travel <= 0f) return@pointerInput
    // Cap the threshold at half the travel so short peeks still require a real gesture.
    val threshold = min(QhControlPolicy.detailThresholdMin.dp.toPx(), travel / 2)
    val flingSpeed = QhControlPolicy.detailFling.dp.toPx()
    val velocity = VelocityTracker()
    var displacement = 0f
    detectDragGestures(
        orientationLock = Orientation.Vertical,
        shouldAwaitTouchSlop = { !expansion.isSettling },
        onDragStart = { down, _, _ ->
            expansion.interrupt()
            velocity.resetTracking()
            velocity.addPosition(down.uptimeMillis, Offset.Zero)
            displacement = 0f
        },
        onDrag = { change, delta ->
            displacement += delta.y
            velocity.addPosition(change.uptimeMillis, Offset(0f, displacement))
            expansion.dragBy(delta.y, travel)
        },
        onDragEnd = { up ->
            velocity.addPosition(up.uptimeMillis, Offset(0f, displacement))
            val speed = velocity.calculateVelocity().y
            val open = when {
                speed <= -flingSpeed -> true
                speed >= flingSpeed -> false
                else -> expansion.fraction * travel >= threshold
            }
            expansion.settle(scope, open) { if (open) onFull() }
        },
        onDragCancel = { expansion.settle(scope, open = false) },
    )
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun QhTaskDetailSheet(
    canExpand: Boolean,
    editing: Boolean = false,
    expanded: Boolean,
    closing: Boolean,
    color: Color,
    corner: Dp,
    onExpand: () -> Unit,
    onBack: () -> Unit,
    onClosed: () -> Unit,
    overlay: @Composable BoxScope.(rootTop: Float) -> Unit,
    content: @Composable ColumnScope.(fillDocument: Boolean, editReveal: Float) -> Unit,
) {
    val latestClosed by rememberUpdatedState(onClosed)
    Dialog(onDismissRequest = onBack,
        properties = DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false)) {
        val reveal = remember { Animatable(0f) }
        // The scrim has its own short entrance, so a half-risen sheet already
        // shows the full reading shade instead of darkening in step with travel.
        val scrimReveal = remember { Animatable(0f) }
        var laidOut by remember { mutableStateOf(false) }
        LaunchedEffect(closing, laidOut) {
            if (!laidOut) return@LaunchedEffect
            reveal.animateTo(if (closing) 0f else 1f, tween(QhMotion.Sheet, easing = FastOutSlowInEasing))
            if (closing) latestClosed()
        }
        LaunchedEffect(closing, laidOut) {
            if (!laidOut) return@LaunchedEffect
            if (closing) {
                delay(120)
                scrimReveal.animateTo(0f, tween(QhInteractionRules.scrimMillis, easing = FastOutSlowInEasing))
            } else {
                scrimReveal.animateTo(1f, tween(QhInteractionRules.scrimMillis, easing = FastOutSlowInEasing))
            }
        }
        val expansion = remember { DetailExpansion(expanded) }
        val scope = rememberCoroutineScope()
        val latestExpand by rememberUpdatedState(onExpand)
        var expandNow by remember(editing) { mutableStateOf(false) }
        val editReveal = qhImeReveal(canExpand && editing, expandNow)
        LaunchedEffect(expanded, editing, closing) {
            if (closing || editing) expansion.interrupt() else if (expanded) expansion.settle(scope, open = true)
        }
        val density = LocalDensity.current
        // Editing may demand full height before the IME finishes; the larger reveal wins.
        val progress = if (editing && canExpand) maxOf(expansion.fraction, editReveal) else expansion.fraction
        val peekScrim = QhInteractionRules.taskDetailScrimAlpha(1f, 0f)
        // System icon contrast follows the backdrop actually drawn behind the bars.
        val backdrop = if (expanded) color else Color.Black.copy(alpha = peekScrim).compositeOver(Surface)
        QhInputSheetWindow(
            drawOwnScrim = true,
            lightStatus = qhContrastRatio(Color.Black, backdrop) > qhContrastRatio(Color.White, backdrop),
            lightNavigation = qhContrastRatio(Color.Black, color) > qhContrastRatio(Color.White, color),
        )
        Box(Modifier.fillMaxSize().onGloballyPositioned { if (!laidOut) laidOut = true }) {
            Box(Modifier.matchParentSize()
                .drawBehind {
                    drawRect(Color.Black.copy(alpha = QhInteractionRules.taskDetailScrimAlpha(scrimReveal.value, progress)))
                }
                .clickable(interactionSource = remember { MutableInteractionSource() }, indication = null,
                    onClickLabel = "关闭任务详情", onClick = onBack))
            BoxWithConstraints(
                Modifier.fillMaxSize().windowInsetsPadding(WindowInsets.safeDrawing.only(WindowInsetsSides.Horizontal)).qhInputSheetViewport(),
                contentAlignment = Alignment.BottomCenter,
            ) {
                val status = WindowInsets.statusBars.asPaddingValues().calculateTopPadding()
                val compactCap = QhInteractionRules.taskDetailCompactCap(
                    maxHeight.value,
                    status.value,
                    canExpand,
                ).dp
                // Peek height is measured once from content; full height is derived from the
                // window viewport so the IME can shrink the available area.
                var peekPixels by remember { mutableIntStateOf(0) }
                var peekViewport by remember { mutableIntStateOf(0) }
                var rootTop by remember { mutableFloatStateOf(0f) }
                val fullPx = constraints.maxHeight
                val peek = with(density) { peekPixels.coerceIn(0, fullPx).toDp() }
                val travel = (fullPx - peekPixels).coerceAtLeast(0).toFloat()
                val fillDocument = expanded || progress > 0f
                val height = if (fillDocument) {
                    val sheetHeight = when {
                        peekPixels == 0 -> maxHeight
                        editing -> with(density) {
                            (fullPx - (peekViewport - peekPixels).coerceAtLeast(0) * (1f - progress))
                                .coerceIn(0f, fullPx.toFloat()).toDp()
                        }
                        else -> lerp(peek, maxHeight, progress)
                    }
                    Modifier.height(sheetHeight)
                } else {
                    Modifier.heightIn(min = if (canExpand) minOf(216.dp, compactCap) else 0.dp, max = compactCap)
                }
                Box(Modifier.matchParentSize().onGloballyPositioned { rootTop = it.positionInWindow().y })
                MaterialSurface(
                    modifier = Modifier.fillMaxWidth().then(height)
                        .onSizeChanged {
                            if (!fillDocument) {
                                peekPixels = it.height
                                peekViewport = fullPx
                            }
                        }
                        .graphicsLayer { translationY = (1f - reveal.value) * size.height }
                        .dragDetail(canExpand && !expanded && !closing && peekPixels > 0, expansion, travel, scope) { latestExpand() }
                        .testTag("editor-sheet"),
                    shape = RoundedCornerShape(topStart = corner * (1f - progress), topEnd = corner * (1f - progress)),
                    color = color,
                ) {
                    Column((if (fillDocument) Modifier.fillMaxSize() else Modifier.fillMaxWidth())
                        .padding(top = status * progress).navigationBarsPadding()) {
                        if (progress < 1f) {
                            // The handle is the keyboard/TalkBack path to full height; while
                            // editing it also requests the IME expansion.
                            val handle = if (canExpand) Modifier.height(QhControlPolicy.detailHandle.dp * (1f - progress))
                                .semantics { contentDescription = "全屏查看" }
                                .clickable(role = Role.Button) { if (editing) expandNow = true else onExpand() } else Modifier.height(QhControlPolicy.detailCompactHandle.dp)
                            Box(Modifier.fillMaxWidth().then(handle), contentAlignment = Alignment.Center) {
                                Box(Modifier.width(36.dp).height(4.dp).clip(RoundedCornerShape(QhRadius.pill)).background(Line))
                            }
                        }
                        content(fillDocument, editReveal)
                    }
                }
                overlay(rootTop)
            }
        }
    }
}

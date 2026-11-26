package com.qinghui.tasks

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.Orientation
import androidx.compose.foundation.gestures.draggable
import androidx.compose.foundation.gestures.rememberDraggableState
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Surface as MaterialSurface
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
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

internal enum class TaskDetailMode { Peek, Read, Edit }
internal enum class TaskTextPart { Title, Note }

@Composable
internal fun QhTaskDetailSheet(
    canExpand: Boolean,
    expanded: Boolean,
    closing: Boolean,
    color: Color,
    corner: Dp,
    onExpand: () -> Unit,
    onBack: () -> Unit,
    onClosed: () -> Unit,
    overlay: @Composable BoxScope.(rootTop: Float) -> Unit,
    content: @Composable ColumnScope.() -> Unit,
) {
    val latestClosed by rememberUpdatedState(onClosed)
    Dialog(onDismissRequest = onBack,
        properties = DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false)) {
        val reveal = remember { Animatable(0f) }
        LaunchedEffect(closing) {
            reveal.animateTo(if (closing) 0f else 1f, tween(QhMotion.Sheet, easing = FastOutSlowInEasing))
            if (closing) latestClosed()
        }
        val expansion by animateFloatAsState(if (expanded) 1f else 0f, tween(QhMotion.Emphasized), label = "任务详情高度")
        val backdrop = if (expanded) color else Color.Black.copy(alpha = 0.28f).compositeOver(Surface)
        QhInputSheetWindow(
            drawOwnScrim = true,
            lightStatus = qhContrastRatio(Color.Black, backdrop) > qhContrastRatio(Color.White, backdrop),
            lightNavigation = qhContrastRatio(Color.Black, color) > qhContrastRatio(Color.White, color),
        )
        Box(Modifier.fillMaxSize()) {
            Box(Modifier.matchParentSize()
                .drawBehind { drawRect(Color.Black.copy(alpha = 0.28f * reveal.value * (1f - expansion))) }
                .clickable(interactionSource = remember { MutableInteractionSource() }, indication = null,
                    onClickLabel = "关闭任务详情", onClick = onBack))
            BoxWithConstraints(
                Modifier.fillMaxSize().windowInsetsPadding(WindowInsets.safeDrawing.only(WindowInsetsSides.Horizontal)).imePadding(),
                contentAlignment = Alignment.BottomCenter,
            ) {
                val density = LocalDensity.current
                val status = WindowInsets.statusBars.asPaddingValues().calculateTopPadding()
                val compactCap = minOf(maxHeight * (if (canExpand) 0.78f else 0.95f), (maxHeight - status).coerceAtLeast(0.dp))
                var peekPixels by remember { mutableIntStateOf(0) }
                var dragPixels by remember { mutableFloatStateOf(0f) }
                var rootTop by remember { mutableFloatStateOf(0f) }
                val threshold = with(density) { 36.dp.toPx() }
                val drag = rememberDraggableState { delta -> dragPixels = (dragPixels - delta).coerceAtLeast(0f) }
                val peek = with(density) { peekPixels.toDp() }.coerceIn(0.dp, maxHeight)
                val height = if (expanded) Modifier.height(lerp(if (peekPixels == 0) maxHeight else peek, maxHeight, expansion))
                    else Modifier.heightIn(min = if (canExpand) minOf(216.dp, compactCap) else 0.dp, max = compactCap)
                Box(Modifier.matchParentSize().onGloballyPositioned { rootTop = it.positionInWindow().y })
                MaterialSurface(
                    modifier = Modifier.fillMaxWidth().then(height).onSizeChanged { if (!expanded) peekPixels = it.height }
                        .graphicsLayer { translationY = (1f - reveal.value) * size.height }
                        .draggable(state = drag, orientation = Orientation.Vertical, enabled = canExpand && !expanded && !closing,
                            onDragStarted = { dragPixels = 0f },
                            onDragStopped = { velocity ->
                                if (dragPixels >= threshold || velocity < -threshold * 10) onExpand()
                                dragPixels = 0f
                            })
                        .testTag("editor-sheet"),
                    shape = RoundedCornerShape(topStart = corner * (1f - expansion), topEnd = corner * (1f - expansion)),
                    color = color,
                ) {
                    Column((if (expanded) Modifier.fillMaxSize() else Modifier.fillMaxWidth())
                        .padding(top = status * expansion).navigationBarsPadding()) {
                        if (!expanded) {
                            val handle = if (canExpand) Modifier.height(32.dp)
                                .semantics { contentDescription = "全屏查看" }
                                .clickable(role = Role.Button, onClick = onExpand) else Modifier.height(14.dp)
                            Box(Modifier.fillMaxWidth().then(handle), contentAlignment = Alignment.Center) {
                                Box(Modifier.width(36.dp).height(4.dp).clip(RoundedCornerShape(QhRadius.pill)).background(Line))
                            }
                        }
                        content()
                    }
                }
                overlay(rootTop)
            }
        }
    }
}

package com.qinghui.tasks.design

import android.view.WindowManager
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.ScrollState
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Surface
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.layout.boundsInWindow
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.compose.ui.window.DialogWindowProvider
import androidx.core.view.WindowCompat
import com.qinghui.tasks.Line
import com.qinghui.tasks.appearance.QhRole
import com.qinghui.tasks.appearance.qhStyle

/** The window owns system Back. Only a touch outside the menu dismisses the whole hierarchy. */
@Composable
internal fun QhAnchoredMenuWindow(
    anchor: Rect,
    scrollState: ScrollState,
    modifier: Modifier,
    onBack: () -> Unit,
    onOutside: () -> Unit,
    content: @Composable ColumnScope.() -> Unit,
) {
    val style = qhStyle(QhRole.Menu)
    val parentView = LocalView.current
    Dialog(onDismissRequest = onBack, properties = DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false)) {
        val view = LocalView.current
        SideEffect {
            val window = (view.parent as? DialogWindowProvider)?.window ?: return@SideEffect
            window.clearFlags(WindowManager.LayoutParams.FLAG_DIM_BEHIND)
            window.setWindowAnimations(0)
            val hostWindow = (parentView.context as? android.app.Activity)?.window
            if (hostWindow != null) {
                val source = WindowCompat.getInsetsController(hostWindow, parentView)
                WindowCompat.getInsetsController(window, view).apply {
                    isAppearanceLightStatusBars = source.isAppearanceLightStatusBars
                    isAppearanceLightNavigationBars = source.isAppearanceLightNavigationBars
                }
            }
        }
        var viewport by remember { mutableStateOf(Rect.Zero) }
        Box(Modifier.fillMaxSize()) {
            Box(Modifier.matchParentSize().clickable(remember { MutableInteractionSource() }, indication = null, onClick = onOutside))
            BoxWithConstraints(Modifier.fillMaxSize().safeDrawingPadding().onGloballyPositioned { viewport = it.boundsInWindow() }) {
                if (viewport != Rect.Zero && anchor != Rect.Zero) {
                    val rtl = LocalLayoutDirection.current == LayoutDirection.Rtl
                    val density = LocalDensity.current
                    val edge = QhSpacing.xxs
                    val width = minOf(QhControl.menuWidth, (maxWidth - edge * 2).coerceAtLeast(1.dp))
                    val leading = with(density) {
                        if (rtl) (viewport.right - anchor.left).toDp() else (anchor.right - viewport.left).toDp()
                    }
                    val x = (leading - width).coerceIn(edge.coerceAtMost(maxWidth - width), maxWidth - width)
                    val top = with(density) { (anchor.top - viewport.top).toDp() }.coerceIn(0.dp, maxHeight)
                    val below = with(density) { (anchor.bottom - viewport.top).toDp() + edge }.coerceIn(0.dp, maxHeight)
                    val useAbove = maxHeight - below < minOf(240.dp, top)
                    val area = if (useAbove) (top - edge).coerceAtLeast(0.dp) else maxHeight - below
                    Box(Modifier.offset(x = x, y = if (useAbove) 0.dp else below).width(width).height(area),
                        contentAlignment = if (useAbove) Alignment.BottomStart else Alignment.TopStart) {
                        Surface(modifier = Modifier.fillMaxWidth().heightIn(max = area),
                            color = com.qinghui.tasks.Surface, shape = style.shape(QhRadius.md),
                            shadowElevation = QhSpacing.xxs, border = BorderStroke(QhBorder.hairline, Line)) {
                            Column(modifier.fillMaxWidth().verticalScroll(scrollState).padding(vertical = QhSpacing.xs), content = content)
                        }
                    }
                }
            }
        }
    }
}

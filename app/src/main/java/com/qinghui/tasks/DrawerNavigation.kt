package com.qinghui.tasks

import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.*
import androidx.compose.material3.DismissibleNavigationDrawer
import androidx.compose.material3.DrawerState
import androidx.compose.material3.DrawerValue
import androidx.compose.runtime.*
import com.qinghui.tasks.design.qhPageTween
import com.qinghui.tasks.interaction.QhInteractionRules
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.testTag
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.launch

internal class DrawerNavigation(
    val drawer: DrawerState,
    private val scope: CoroutineScope,
) {
    var selecting by mutableStateOf(false)
        private set
    private var transition: Job? = null

    // This API accepts our navigation curve and keeps Material's drag anchors and gesture state.
    @Suppress("DEPRECATION")
    private fun move(to: DrawerValue, selected: Boolean = false) {
        transition?.cancel()
        selecting = selected
        val job = scope.launch { drawer.animateTo(to, qhPageTween()) }
        transition = job
        job.invokeOnCompletion { if (transition === job) selecting = false }
    }

    fun open() = move(DrawerValue.Open)
    fun close() = move(DrawerValue.Closed)
    fun select(show: () -> Unit) {
        move(DrawerValue.Closed, selected = true)
        show()
    }
}

@Composable
internal fun rememberDrawerNavigation(drawer: DrawerState): DrawerNavigation {
    val scope = rememberCoroutineScope()
    return remember(drawer, scope) { DrawerNavigation(drawer, scope) }
}

internal val LocalDrawerMoving = compositionLocalOf { false }

@Composable
internal fun DrawerNavigationHost(
    navigation: DrawerNavigation,
    gesturesEnabled: Boolean,
    drawerContent: @Composable () -> Unit,
    overlay: @Composable () -> Unit = {},
    content: @Composable () -> Unit,
) {
    val state = navigation.drawer
    var drawerWidth by remember { mutableIntStateOf(0) }
    val layers = remember { ShellPageLayers() }
    CompositionLocalProvider(LocalPageLayers provides layers, LocalDrawerMoving provides navigation.selecting) {
        Box(Modifier.fillMaxSize()) {
            DismissibleNavigationDrawer(
                drawerState = state,
                gesturesEnabled = state.isOpen || gesturesEnabled,
                drawerContent = {
                    Box(Modifier.onSizeChanged { drawerWidth = it.width }.testTag("navigation-drawer")) { drawerContent() }
                },
            ) {
                Box(Modifier.fillMaxSize().testTag("drawer-destination")) {
                    content()
                    // Keep the scrim until the sheet has finished closing. targetValue flips to
                    // Closed immediately on select, so using it alone removes the dim layer while
                    // the drawer is still covering the page and flashes the destination.
                    if (state.currentValue != DrawerValue.Closed || state.targetValue != DrawerValue.Closed) {
                        Box(Modifier.matchParentSize().drawBehind {
                            val offset = state.currentOffset
                            if (drawerWidth > 0 && offset.isFinite()) {
                                val progress = (1f + offset / drawerWidth).coerceIn(0f, 1f)
                                drawRect(Color.Black.copy(alpha = QhInteractionRules.scrimAlpha("drawer") * progress))
                            }
                        }.clickable(remember { MutableInteractionSource() }, indication = null, onClickLabel = "关闭侧栏") {
                            navigation.close()
                        })
                    }
                }
            }
            // Full-screen tools selected from the drawer sit above the sheet, matching
            // HarmonyOS NavDestination order. The drawer still closes in the same frame.
            overlay()
        }
    }
}

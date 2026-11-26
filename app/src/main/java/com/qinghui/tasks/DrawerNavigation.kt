package com.qinghui.tasks

import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.*
import androidx.compose.material3.DismissibleNavigationDrawer
import androidx.compose.material3.DrawerState
import androidx.compose.material3.DrawerValue
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.testTag
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.launch

internal enum class DrawerPage { Tasks, Search, Settings, Management, Completed, Trash }

internal class DrawerNavigation(
    val drawer: DrawerState,
    private val scope: CoroutineScope,
    savedPage: MutableState<DrawerPage?>,
) {
    var page by savedPage
        private set
    var moving by mutableStateOf(false)
        private set
    private var transition: Job? = null

    private var motionId = 0

    private fun move(block: suspend () -> Unit) {
        val id = ++motionId
        transition?.cancel()
        moving = true
        transition = scope.launch {
            try {
                block()
            } finally {
                if (motionId == id) moving = false
            }
        }
    }

    fun select(destination: DrawerPage, show: () -> Unit) {
        page = destination
        show()
        move { drawer.close() }
    }

    fun back(from: DrawerPage, leave: () -> Unit) {
        if (page != from) {
            leave()
            return
        }
        move {
            drawer.open()
            if (page == from) {
                page = null
                leave()
            }
        }
    }

    fun leaveTaskRoute() {
        if (page == DrawerPage.Tasks) page = null
    }
}

@Composable
internal fun rememberDrawerNavigation(drawer: DrawerState): DrawerNavigation {
    val scope = rememberCoroutineScope()
    val page = rememberSaveable { mutableStateOf<DrawerPage?>(null) }
    return remember(drawer, scope) { DrawerNavigation(drawer, scope, page) }
}

private val LocalDrawerNavigation = staticCompositionLocalOf<DrawerNavigation?> { null }
internal val LocalDrawerMoving = compositionLocalOf { false }

@Composable
internal fun drawerPageBack(page: DrawerPage, leave: () -> Unit): () -> Unit {
    val navigation = LocalDrawerNavigation.current
    return { if (navigation == null) leave() else navigation.back(page, leave) }
}

@Composable
internal fun DrawerNavigationHost(
    navigation: DrawerNavigation,
    gesturesEnabled: Boolean,
    drawerContent: @Composable () -> Unit,
    content: @Composable () -> Unit,
) {
    val state = navigation.drawer
    val scope = rememberCoroutineScope()
    var drawerWidth by remember { mutableIntStateOf(0) }
    CompositionLocalProvider(LocalDrawerNavigation provides navigation, LocalDrawerMoving provides (navigation.moving || state.isOpen)) {
        DismissibleNavigationDrawer(
            drawerState = state,
            gesturesEnabled = state.isOpen || gesturesEnabled,
            drawerContent = {
                Box(Modifier.onSizeChanged { drawerWidth = it.width }.testTag("navigation-drawer")) { drawerContent() }
            },
        ) {
            Box(Modifier.fillMaxSize().testTag("drawer-destination")) {
                content()
                if (state.currentValue == DrawerValue.Open || state.targetValue == DrawerValue.Open) {
                    Box(Modifier.matchParentSize().drawBehind {
                        val offset = state.currentOffset
                        if (drawerWidth > 0 && offset.isFinite()) {
                            val progress = (1f + offset / drawerWidth).coerceIn(0f, 1f)
                            drawRect(Color.Black.copy(alpha = 0.28f * progress))
                        }
                    }.clickable(remember { MutableInteractionSource() }, indication = null, onClickLabel = "关闭侧栏") {
                        scope.launch { state.close() }
                    })
                }
            }
        }
    }
}

package com.qinghui.tasks

import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.lazy.LazyListLayoutInfo
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.hideFromAccessibility
import androidx.compose.ui.unit.Density
import com.qinghui.tasks.interaction.QhInteractionRules

// docs/AGENT_PAGE_UX.md; the ArkUI counterpart is AgentPage.ets's retained chat and message list.
@Stable
internal class AgentConversationScroll(val listState: LazyListState) {
    var following by mutableStateOf(true)
        private set
    private var stoppingUserScroll = false

    fun followLatest() {
        following = true
        if (listState.isScrollInProgress) {
            // Explicitly returning to the tail takes precedence over an unfinished fling.
            stoppingUserScroll = true
            requestTail(listState.layoutInfo.totalItemsCount)
        }
    }

    fun onInputFocused() {
        // A larger viewport may already have exposed the tail since the last user scroll.
        if (listState.layoutInfo.totalItemsCount > 0 && !listState.canScrollForward) {
            followLatest()
        }
    }

    fun beforeOpenSubpage() {
        if (!listState.isScrollInProgress) return
        if (!stoppingUserScroll) following = !listState.canScrollForward
        stoppingUserScroll = true
        listState.requestScrollToItem(listState.firstVisibleItemIndex, listState.firstVisibleItemScrollOffset)
    }

    suspend fun observeViewport(density: Density) {
        var userWasScrolling = false
        snapshotFlow { Triple(listState.layoutInfo, listState.isScrollInProgress, following) }
            .collect { (layout, scrolling, wasFollowing) ->
                val userScrollFinished = userWasScrolling && !scrolling && !stoppingUserScroll
                userWasScrolling = scrolling && !stoppingUserScroll
                if (!scrolling) stoppingUserScroll = false
                following = QhInteractionRules.agentFollowLatest(
                    wasFollowing,
                    userScrollFinished,
                    if (userScrollFinished) layout.distanceToEndDp(density) else 0f,
                )
                if (following && !scrolling && listState.canScrollForward) {
                    // A layout request keeps own scrolls out of isScrollInProgress. It can pin
                    // the tail on every viewport change without interrupting or reclassifying a drag.
                    requestTail(layout.totalItemsCount)
                }
            }
    }

    private fun requestTail(itemCount: Int) {
        if (itemCount > 0) listState.requestScrollToItem(itemCount - 1, Int.MAX_VALUE)
    }
}

@Composable
internal fun AgentConversationViewport(
    visible: Boolean,
    active: Boolean,
    scroll: AgentConversationScroll,
    modifier: Modifier = Modifier,
    content: @Composable () -> Unit,
) {
    val density = LocalDensity.current
    LaunchedEffect(active, visible, scroll, density) {
        if (active && visible) scroll.observeViewport(density)
    }
    val accessibility = if (visible) Modifier else Modifier.clearAndSetSemantics { hideFromAccessibility() }
    Layout(content = content, modifier = modifier.fillMaxSize().then(accessibility)) { measurables, constraints ->
        // Keep the LazyColumn and visible message compositions alive under assistant subpages.
        // Skipping hidden layout also preserves the anchor when the shell removes its bottom bar.
        val conversation = if (visible) measurables.single().measure(constraints) else null
        layout(constraints.maxWidth, constraints.maxHeight) {
            conversation?.placeRelative(0, 0)
        }
    }
}

private fun LazyListLayoutInfo.distanceToEndDp(density: Density): Float {
    val last = visibleItemsInfo.lastOrNull()
    if (last == null || last.index != totalItemsCount - 1) return Float.POSITIVE_INFINITY
    val trailingPixels = last.offset + last.size + afterContentPadding - viewportEndOffset
    return with(density) { trailingPixels.coerceAtLeast(0).toDp().value }
}

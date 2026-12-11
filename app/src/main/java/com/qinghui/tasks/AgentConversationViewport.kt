package com.qinghui.tasks

import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.lazy.LazyListLayoutInfo
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.MutableState
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.hideFromAccessibility
import androidx.compose.ui.unit.Density
import com.qinghui.tasks.interaction.QhInteractionRules

// docs/AGENT_PAGE_UX.md; the ArkUI counterpart is AgentPage.ets's retained chat and message list.
@Composable
internal fun AgentConversationViewport(
    visible: Boolean,
    active: Boolean,
    listState: LazyListState,
    followLatest: MutableState<Boolean>,
    modifier: Modifier = Modifier,
    content: @Composable () -> Unit,
) {
    val density = LocalDensity.current
    LaunchedEffect(active, visible, listState, density, followLatest) {
        if (!active || !visible) return@LaunchedEffect
        var userWasScrolling = false
        snapshotFlow { Triple(listState.layoutInfo, listState.isScrollInProgress, followLatest.value) }
            .collect { (layout, scrolling, wasFollowing) ->
                val userScrollFinished = userWasScrolling && !scrolling
                userWasScrolling = scrolling
                val follow = QhInteractionRules.agentFollowLatest(
                    wasFollowing,
                    userScrollFinished,
                    if (userScrollFinished) layout.distanceToEndDp(density) else 0f,
                )
                if (follow != wasFollowing) followLatest.value = follow
                if (follow && !scrolling && listState.canScrollForward && layout.totalItemsCount > 0) {
                    // A layout request keeps own scrolls out of isScrollInProgress. It can pin
                    // the tail on every viewport change without interrupting or reclassifying a drag.
                    listState.requestScrollToItem(layout.totalItemsCount - 1, Int.MAX_VALUE)
                }
            }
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

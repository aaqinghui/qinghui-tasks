package com.qinghui.tasks.design

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.pulltorefresh.PullToRefreshState
import androidx.compose.material3.pulltorefresh.pullToRefresh
import androidx.compose.material3.pulltorefresh.rememberPullToRefreshState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.graphics.GraphicsLayerScope
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.semantics.ProgressBarRangeInfo
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.progressBarRangeInfo
import androidx.compose.ui.unit.dp
import com.qinghui.tasks.Line
import com.qinghui.tasks.MutedStrong
import com.qinghui.tasks.Surface
import com.qinghui.tasks.interaction.QhInteractionRules
import kotlinx.coroutines.flow.distinctUntilChanged

// Material consumes 0.5x of the raw drag. Compensate the threshold so the
// gesture triggers at the same raw distance as Harmony's 48vp / 0.65 setting.
private val MaterialPullThreshold =
    QhInteractionRules.pullRefreshTriggerDistance.dp *
        (0.5f / QhInteractionRules.pullRefreshResistance)

@Composable
internal fun QhPullToRefresh(
    refreshing: Boolean,
    onRefresh: () -> Unit,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
    content: @Composable BoxScope.() -> Unit,
) {
    val state = rememberPullToRefreshState()
    var indicatorActive by remember { mutableStateOf(refreshing) }
    LaunchedEffect(state, refreshing) {
        if (refreshing) {
            indicatorActive = true
        } else {
            snapshotFlow { state.distanceFraction > 0f }
                .distinctUntilChanged()
                .collect { indicatorActive = it }
        }
    }
    Box(
        modifier = modifier
            .fillMaxSize()
            .clipToBounds()
            .pullToRefresh(
                isRefreshing = refreshing,
                state = state,
                enabled = enabled,
                threshold = MaterialPullThreshold,
                onRefresh = onRefresh,
            ),
    ) {
        Box(
            modifier = Modifier
                .fillMaxSize()
                .graphicsLayer {
                    translationY = contentOffsetPx(state, refreshing)
                },
        ) {
            content()
        }

        Row(
            modifier = Modifier
                .align(Alignment.TopCenter)
                .graphicsLayer {
                    val pullFraction = visibleFraction(state, refreshing)
                    translationY = contentOffsetPx(state, refreshing) -
                        QhInteractionRules.pullRefreshIndicatorHeight.dp.toPx()
                    alpha = if (refreshing || pullFraction > 0f) 1f else 0f
                }
                .clearAndSetSemantics {
                    if (refreshing) {
                        contentDescription = "同步中…"
                        progressBarRangeInfo = ProgressBarRangeInfo.Indeterminate
                    }
                }
                .height(QhInteractionRules.pullRefreshIndicatorHeight.dp)
                .clip(RoundedCornerShape(QhRadius.pill))
                .background(Surface)
                .border(QhBorder.hairline, Line, RoundedCornerShape(QhRadius.pill))
                .padding(horizontal = QhSpacing.md),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(QhSpacing.xs),
        ) {
            QhSpinner(active = indicatorActive)
            Text(
                text = "同步中…",
                color = MutedStrong,
                style = MaterialTheme.typography.labelMedium,
            )
        }
    }
}

private fun GraphicsLayerScope.visibleFraction(
    state: PullToRefreshState,
    refreshing: Boolean,
): Float = if (refreshing) {
    state.distanceFraction.coerceAtLeast(1f)
} else {
    state.distanceFraction
}

private fun GraphicsLayerScope.contentOffsetPx(
    state: PullToRefreshState,
    refreshing: Boolean,
): Float {
    val offset = QhInteractionRules.pullRefreshTriggerDistance.dp * visibleFraction(state, refreshing)
    return minOf(
        offset,
        QhInteractionRules.pullRefreshMaxDistance.dp,
    ).toPx()
}

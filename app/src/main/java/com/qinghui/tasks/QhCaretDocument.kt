package com.qinghui.tasks

import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.ScrollState
import androidx.compose.foundation.gestures.BringIntoViewSpec
import androidx.compose.foundation.gestures.LocalBringIntoViewSpec
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.layout.LayoutCoordinates
import androidx.compose.ui.layout.layout
import androidx.compose.ui.layout.onGloballyPositioned
import kotlin.math.roundToInt

/** Keeps an insertion line inside one scrolling document as the IME changes its measured height. */
internal class QhCaretViewport(private val scroll: ScrollState) {
    private var document: LayoutCoordinates? = null
    private var field: LayoutCoordinates? = null
    private var owner: Any? = null
    private var line: Rect? = null
    private var margin = 0f
    private var height = 0
    private var revealEnabled = true
    private var lastLine: Rect? = null
    val ownsCaret get() = owner != null

    fun positioned(coordinates: LayoutCoordinates) {
        document = coordinates
        reveal()
    }

    fun update(owner: Any, coordinates: LayoutCoordinates?, line: Rect?, margin: Float) {
        this.owner = owner
        field = coordinates
        this.line = line
        this.margin = margin
        reveal()
    }

    fun release(owner: Any) {
        if (this.owner !== owner) return
        this.owner = null
        field = null
        line = null
        lastLine = null
    }

    fun resize(newHeight: Int, allowReveal: Boolean) {
        if (height == newHeight && revealEnabled == allowReveal) return
        val needsReveal = newHeight < height || !revealEnabled
        height = newHeight
        revealEnabled = allowReveal
        if (allowReveal) reveal(force = needsReveal)
    }

    private fun reveal(force: Boolean = false) {
        if (!revealEnabled) return
        val content = document?.takeIf { it.isAttached } ?: return
        val text = field?.takeIf { it.isAttached } ?: return
        val caret = line ?: return
        if (height <= 0) return
        // Content coordinates stay constant while the reader scrolls by hand.
        val bounds = caret.translate(content.localPositionOf(text, Offset.Zero))
        if (!force && lastLine == bounds) return
        lastLine = bounds
        val pad = minOf(margin, ((height - bounds.height) / 2).coerceAtLeast(0f))
        val top = (bounds.top - pad).toInt()
        val bottom = (bounds.bottom + pad).roundToInt()
        val offset = scroll.value
        val delta = when {
            top < offset -> top - offset
            bottom > offset + height -> bottom - offset - height
            else -> 0
        }
        if (delta != 0) scroll.dispatchRawDelta(delta.toFloat())
    }
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
internal fun QhCaretDocument(
    modifier: Modifier,
    scrollable: Boolean,
    revealCaret: Boolean = true,
    contentModifier: Modifier = Modifier,
    scroll: ScrollState = rememberScrollState(),
    content: @Composable ColumnScope.(QhCaretViewport) -> Unit,
) {
    val viewport = remember(scroll) { QhCaretViewport(scroll) }
    val platformSpec = LocalBringIntoViewSpec.current
    val spec = remember(viewport, platformSpec) {
        object : BringIntoViewSpec by platformSpec {
            override fun calculateScrollDistance(offset: Float, size: Float, containerSize: Float): Float =
                if (viewport.ownsCaret) 0f else platformSpec.calculateScrollDistance(offset, size, containerSize)
        }
    }
    CompositionLocalProvider(LocalBringIntoViewSpec provides spec) {
        Column(modifier.layout { measurable, constraints ->
            val child = measurable.measure(constraints)
            layout(child.width, child.height) {
                // verticalScroll has measured its new range. Place this frame at the corrected offset.
                viewport.resize(child.height, revealCaret)
                child.placeRelative(0, 0)
            }
        }.verticalScroll(scroll, enabled = scrollable)
            .onGloballyPositioned(viewport::positioned).then(contentModifier)) { content(viewport) }
    }
}

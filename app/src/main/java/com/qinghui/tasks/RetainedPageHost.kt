package com.qinghui.tasks

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.unit.Constraints
import kotlinx.coroutines.delay

internal val LocalMainPageActive = compositionLocalOf { true }

/** Retains visited tabs; only the selected page is placed, drawn, or hit-tested. */
@Composable
internal fun <T : Any> RetainedPageHost(
    selected: T,
    pages: List<T>,
    pageKey: (T) -> String,
    modifier: Modifier = Modifier,
    interactionsEnabled: Boolean = true,
    preloadPages: List<T> = pages,
    content: @Composable (T) -> Unit,
) {
    var preparedKeys by rememberSaveable { mutableStateOf(emptyList<String>()) }
    val selectedKey = pageKey(selected)
    val composedPages = (pages + selected).distinct().filter {
        it == selected || pageKey(it) in preparedKeys
    }
    SideEffect {
        if (selectedKey !in preparedKeys) preparedKeys = preparedKeys + selectedKey
    }
    // Warm one tab per idle interval, after the current screen's first frames.
    LaunchedEffect(preloadPages) {
        withFrameNanos { }
        withFrameNanos { }
        for (page in preloadPages) {
            delay(80)
            val key = pageKey(page)
            if (key !in preparedKeys) preparedKeys = preparedKeys + key
        }
    }
    val measurementCache = remember { PageMeasurementCache() }
    Layout(
        modifier = modifier,
        content = {
            composedPages.forEach { page ->
                val key = pageKey(page)
                key(key) {
                    CompositionLocalProvider(
                        LocalMainPageActive provides (page == selected && interactionsEnabled),
                    ) {
                        Box(Modifier.fillMaxSize().testTag("main-page-$key")) { content(page) }
                    }
                }
            }
        },
    ) { measurables, constraints ->
        if (constraints != measurementCache.constraints) {
            measurementCache.keys.clear()
            measurementCache.constraints = constraints
        }
        val selectedIndex = composedPages.indexOf(selected)
        val selectedPage = measurables[selectedIndex].measure(constraints)
        measurementCache.keys += selectedKey
        measurables.forEachIndexed { index, measurable ->
            val key = pageKey(composedPages[index])
            if (key !in measurementCache.keys) {
                measurable.measure(constraints)
                measurementCache.keys += key
            }
        }
        layout(selectedPage.width, selectedPage.height) {
            selectedPage.placeRelative(0, 0)
        }
    }
}

private class PageMeasurementCache {
    var constraints: Constraints? = null
    val keys = mutableSetOf<String>()
}


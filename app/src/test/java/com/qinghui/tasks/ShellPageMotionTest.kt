package com.qinghui.tasks

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.LayoutCoordinates
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.unit.LayoutDirection
import androidx.test.ext.junit.runners.AndroidJUnit4
import com.qinghui.tasks.design.QhChildPageMotion
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

@RunWith(AndroidJUnit4::class)
@Config(sdk = [35], qualifiers = "ldltr-w390dp-h844dp")
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class ShellPageMotionTest {
    @get:Rule val compose = createComposeRule()

    @Test fun secondPageTransitionStartsOffscreenBeforeItRegistersLtr() =
        verifySecondPageStartsOffscreen(LayoutDirection.Ltr)

    @Test fun secondPageTransitionStartsOffscreenBeforeItRegistersRtl() =
        verifySecondPageStartsOffscreen(LayoutDirection.Rtl)

    // Every secondary page uses PageTransition. A new sibling must not inherit the source
    // layer's shift during its unregistered first composition, in either layout direction.
    private fun verifySecondPageStartsOffscreen(direction: LayoutDirection) {
        var sourceVisible by mutableStateOf(true)
        var destinationVisible by mutableStateOf(false)
        var destinationWidth = 0f
        var firstDestinationX: Float? = null

        compose.setContent {
            CompositionLocalProvider(LocalLayoutDirection provides direction) {
                Box(Modifier.fillMaxSize()) {
                    PageTransition(visible = sourceVisible) {
                        Box(Modifier.fillMaxSize())
                    }
                    PageTransition(visible = destinationVisible) {
                        Box(Modifier.fillMaxSize().onGloballyPositioned {
                            destinationWidth = it.size.width.toFloat()
                            if (firstDestinationX == null) {
                                firstDestinationX = it.localToRoot(Offset.Zero).x
                            }
                        })
                    }
                }
            }
        }
        compose.waitForIdle()

        compose.mainClock.autoAdvance = false
        compose.runOnIdle { destinationVisible = true }
        compose.mainClock.advanceTimeByFrame()
        compose.runOnIdle {
            assertTrue(destinationWidth > 0f)
            val expectedX = if (direction == LayoutDirection.Ltr) destinationWidth else -destinationWidth
            assertEquals(expectedX, checkNotNull(firstDestinationX), 1f)
        }
        compose.mainClock.autoAdvance = true
        compose.waitForIdle()
    }

    @Test fun archivePushStartsOffscreenAboveCompletedOptions() {
        val settings = QhChildPageMotion(Unit)
        val archive = QhChildPageMotion(Unit, atRest = false)
        val layers = ShellPageLayers().apply { pages.add(settings) }
        lateinit var archiveContent: LayoutCoordinates

        compose.setContent {
            CompositionLocalProvider(LocalPageLayers provides layers) {
                // Model the first composition, before qhShellPageLayer's effect registers the archive.
                Box(Modifier.fillMaxSize().qhShellPageParent(archive)) {
                    Box(
                        Modifier.fillMaxSize()
                            .graphicsLayer { translationX = size.width }
                            .onGloballyPositioned { archiveContent = it },
                    )
                }
            }
        }
        compose.runOnIdle {
            val width = archiveContent.size.width.toFloat()
            assertTrue(width > 0f)
            assertEquals(width, archiveContent.localToRoot(Offset.Zero).x, 1f)
        }
    }
}

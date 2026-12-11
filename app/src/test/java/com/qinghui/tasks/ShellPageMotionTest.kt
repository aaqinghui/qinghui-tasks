package com.qinghui.tasks

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.LayoutCoordinates
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.test.junit4.v2.createComposeRule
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

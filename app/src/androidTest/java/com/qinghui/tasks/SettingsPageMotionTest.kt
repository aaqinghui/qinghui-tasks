package com.qinghui.tasks

import androidx.activity.BackEventCompat
import androidx.activity.ComponentActivity
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.graphics.toPixelMap
import androidx.compose.ui.layout.LayoutCoordinates
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.captureToImage
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performClick
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.test.ext.junit.runners.AndroidJUnit4
import com.qinghui.tasks.design.QhChildPageHost
import com.qinghui.tasks.design.QhChildPageMotion
import com.qinghui.tasks.design.qhChildPageParent
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

@RunWith(AndroidJUnit4::class)
class SettingsPageMotionTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @Test fun pushAndPredictiveReturnShareTheSameTwoPositions() = verify(LayoutDirection.Ltr)

    @Test fun rightToLeftMirrorsBothPagesAndCancellationKeepsTheChild() = verify(LayoutDirection.Rtl)

    @Test fun opaqueChildSurfaceCoversTheFirstPushFrame() {
        val motion = QhChildPageMotion<String>(null)
        var destination by mutableStateOf<String?>(null)
        compose.setContent {
            Box(Modifier.fillMaxSize().background(Color.Red)) {
                QhChildPageHost(
                    motion = motion,
                    destination = destination,
                    handleBack = false,
                    onBack = {},
                    backgroundColor = Color.Blue,
                ) {
                    Box(Modifier.fillMaxSize())
                }
            }
        }
        compose.mainClock.autoAdvance = false
        compose.runOnIdle {
            motion.open("child")
            destination = "child"
        }
        compose.mainClock.advanceTimeBy(160)
        val image = compose.onRoot().captureToImage()
        val pixel = image.toPixelMap()[image.width - 8, image.height / 2]
        assertEquals(Color.Blue.toArgb(), pixel.toArgb())
        compose.mainClock.autoAdvance = true
    }

    @Test fun childSurfaceDoesNotCoverTheRetainedParentDuringPush() {
        val motion = QhChildPageMotion<String>(null)
        var destination by mutableStateOf<String?>(null)
        compose.setContent {
            QhChildPageHost(
                motion = motion,
                destination = destination,
                handleBack = false,
                onBack = {},
                backgroundColor = Color.Blue,
                parent = { Box(Modifier.fillMaxSize().background(Color.Red)) },
            ) {
                Box(Modifier.fillMaxSize())
            }
        }
        compose.mainClock.autoAdvance = false
        compose.runOnIdle {
            motion.open("child")
            destination = "child"
        }
        compose.mainClock.advanceTimeBy(160)
        val image = compose.onRoot().captureToImage()
        val pixels = image.toPixelMap()
        assertEquals(Color.Red.toArgb(), pixels[8, image.height / 2].toArgb())
        assertEquals(Color.Blue.toArgb(), pixels[image.width - 8, image.height / 2].toArgb())
        compose.mainClock.autoAdvance = true
    }

    @Test fun reopeningAfterAnOpenChildStartsFromZeroInsteadOfJumping() {
        val motion = QhChildPageMotion<String>(null)
        var destination by mutableStateOf<String?>(null)
        lateinit var child: LayoutCoordinates
        compose.setContent {
            QhChildPageHost(
                motion = motion,
                destination = destination,
                handleBack = false,
                onBack = {},
            ) {
                Box(Modifier.fillMaxSize().onGloballyPositioned { child = it })
            }
        }
        compose.mainClock.autoAdvance = false
        compose.runOnIdle {
            motion.open("first")
            destination = "first"
        }
        compose.mainClock.advanceTimeBy(400)
        compose.runOnIdle {
            motion.open("second")
            destination = "second"
        }
        compose.mainClock.advanceTimeBy(160)
        compose.runOnIdle {
            val width = child.size.width.toFloat()
            val left = child.localToRoot(Offset.Zero).x
            assertTrue("再次打开子页应从屏外重新推入，而不是直接跳到原位", left > 0f && left < width)
        }
        compose.mainClock.autoAdvance = true
    }

    @Test fun drawerSelectionAndOldPagesUseOneTransitionAtATime() {
        val layers = ShellPageLayers()
        var visible by mutableStateOf(false)
        var choosingFromDrawer by mutableStateOf(false)
        var exits = 0
        lateinit var parent: LayoutCoordinates
        lateinit var child: LayoutCoordinates
        compose.setContent {
            CompositionLocalProvider(LocalPageLayers provides layers, LocalDrawerMoving provides choosingFromDrawer) {
                Box {
                    Box(Modifier.fillMaxSize().qhShellPageParent().onGloballyPositioned { parent = it })
                    PageTransition(visible, onBack = { exits++; visible = false }) {
                        Box(Modifier.fillMaxSize().onGloballyPositioned { child = it })
                    }
                }
            }
        }
        compose.mainClock.autoAdvance = false
        compose.runOnIdle { visible = true }
        compose.mainClock.advanceTimeBy(160)
        compose.runOnIdle {
            val width = child.size.width.toFloat()
            val left = child.localToRoot(Offset.Zero).x
            assertTrue("整屏子页有推入途中位置", left > 0 && left < width)
            assertEquals(-(width - left), parent.localToRoot(Offset.Zero).x, 2f)
        }
        compose.mainClock.advanceTimeBy(400)
        compose.runOnIdle { compose.activity.onBackPressedDispatcher.onBackPressed() }
        compose.mainClock.advanceTimeBy(160)
        compose.runOnIdle { assertTrue(child.localToRoot(Offset.Zero).x > 0) }
        compose.mainClock.advanceTimeBy(400)
        compose.runOnIdle { assertEquals(1, exits); assertEquals(0, layers.pages.size) }
        compose.runOnIdle { choosingFromDrawer = true; visible = true }
        compose.mainClock.advanceTimeBy(160)
        compose.runOnIdle {
            val width = child.size.width.toFloat()
            val left = child.localToRoot(Offset.Zero).x
            assertTrue("侧栏选择整屏页面时，目的地也参与同一次推入", left > 0f && left < width)
        }
        compose.mainClock.autoAdvance = true
    }

    @Test fun pageTransitionCoversTheFirstPushFrame() {
        var visible by mutableStateOf(false)
        var canvasArgb = 0
        compose.setContent {
            val canvas = Canvas
            SideEffect { canvasArgb = canvas.toArgb() }
            Box(Modifier.fillMaxSize().background(Color.Red)) {
                PageTransition(visible = visible, onBack = { visible = false }) {
                    Box(Modifier.fillMaxSize().testTag("archive-page"))
                }
            }
        }
        compose.mainClock.autoAdvance = false
        compose.runOnIdle { visible = true }
        compose.mainClock.advanceTimeBy(160)
        val image = compose.onRoot().captureToImage()
        val pixel = image.toPixelMap()[image.width - 8, image.height / 2]
        assertEquals(canvasArgb, pixel.toArgb())
        compose.mainClock.autoAdvance = true
    }

    @Test fun closedPageNoLongerInterceptsTheUnderlyingContent() {
        var visible by mutableStateOf(true)
        var clicks = 0
        compose.setContent {
            Box(Modifier.fillMaxSize()) {
                Box(
                    Modifier.fillMaxSize().testTag("underlay").clickable { clicks++ },
                )
                PageTransition(visible = visible, onBack = { visible = false }) {
                    Box(Modifier.fillMaxSize().testTag("page-transition-child"))
                }
            }
        }
        compose.waitForIdle()
        compose.onNodeWithTag("page-transition-child").assertExists()

        compose.mainClock.autoAdvance = false
        compose.runOnIdle { compose.activity.onBackPressedDispatcher.onBackPressed() }
        compose.mainClock.advanceTimeBy(400)
        compose.mainClock.advanceTimeByFrame()

        compose.onNodeWithTag("page-transition-child").assertDoesNotExist()
        compose.onNodeWithTag("underlay").performClick()
        assertEquals(1, clicks)
        compose.mainClock.autoAdvance = true
    }

    private fun verify(direction: LayoutDirection) {
        val motion = QhChildPageMotion<String>(null)
        var destination by mutableStateOf<String?>(null)
        var popped = 0
        lateinit var parent: LayoutCoordinates
        lateinit var child: LayoutCoordinates
        compose.setContent {
            CompositionLocalProvider(LocalLayoutDirection provides direction) {
                Box(Modifier.fillMaxSize()) {
                    Box(Modifier.fillMaxSize().qhChildPageParent(motion, motion.displayed != null)
                        .onGloballyPositioned { parent = it })
                    QhChildPageHost(motion, destination, handleBack = true, onBack = {
                        popped++
                        destination = null
                    }) {
                        Box(Modifier.fillMaxSize().onGloballyPositioned { child = it })
                    }
                }
            }
        }
        val sign = if (direction == LayoutDirection.Ltr) 1f else -1f
        fun assertLayers(progress: Float) = compose.runOnIdle {
            val width = parent.size.width.toFloat()
            assertEquals(-sign * width * progress, parent.localToRoot(Offset.Zero).x, 2f)
            assertEquals(sign * width * (1f - progress), child.localToRoot(Offset.Zero).x, 2f)
            val parentX = parent.localToRoot(Offset.Zero).x
            val childX = child.localToRoot(Offset.Zero).x
            assertEquals(
                "父页退场边缘与新页进场边缘应首尾相接",
                if (sign > 0) parentX + width else parentX,
                if (sign > 0) childX else childX + width,
                2f,
            )
        }
        val dispatcher = compose.activity.onBackPressedDispatcher
        fun gesture(fraction: Float) = BackEventCompat(0f, 400f, fraction, BackEventCompat.EDGE_LEFT)

        compose.mainClock.autoAdvance = false
        compose.runOnIdle { motion.open("child"); destination = "child" }
        compose.mainClock.advanceTimeBy(160)
        val partial = compose.runOnIdle { motion.progress.value }
        assertTrue("Expected an intermediate push frame, got $partial", partial > 0f && partial < 1f)
        assertLayers(partial)
        compose.mainClock.advanceTimeBy(400)
        assertLayers(1f)
        compose.mainClock.autoAdvance = true
        compose.runOnIdle { dispatcher.dispatchOnBackStarted(gesture(0f)) }
        compose.runOnIdle { dispatcher.dispatchOnBackProgressed(gesture(0.6f)) }
        compose.waitUntil(4_000) { kotlin.math.abs(motion.progress.value - 0.4f) < 0.005f }
        assertLayers(0.4f)
        compose.runOnIdle { dispatcher.dispatchOnBackProgressed(gesture(0.2f)) }
        compose.waitUntil(4_000) { kotlin.math.abs(motion.progress.value - 0.8f) < 0.005f }
        assertLayers(0.8f)
        compose.runOnIdle { dispatcher.dispatchOnBackCancelled() }
        compose.waitForIdle()
        assertLayers(1f)
        compose.runOnIdle { assertEquals(0, popped); assertEquals("child", destination) }

        compose.mainClock.autoAdvance = false
        compose.runOnIdle { dispatcher.onBackPressed() }
        compose.mainClock.advanceTimeBy(160)
        val reverse = compose.runOnIdle { motion.progress.value }
        assertTrue("Expected an intermediate return frame, got $reverse", reverse > 0f && reverse < 1f)
        assertLayers(reverse)
        compose.mainClock.advanceTimeBy(400)
        compose.runOnIdle {
            assertEquals(1, popped)
            assertNull(motion.displayed)
            assertNotNull(motion.returnedFrom)
            assertEquals(0f, parent.localToRoot(Offset.Zero).x, 1f)
        }
        compose.mainClock.autoAdvance = true
    }
}

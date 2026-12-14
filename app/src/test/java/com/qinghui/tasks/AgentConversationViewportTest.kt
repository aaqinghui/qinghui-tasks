package com.qinghui.tasks

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.material3.Text
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertIsNotDisplayed
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.swipeDown
import androidx.compose.ui.unit.dp
import androidx.test.ext.junit.runners.AndroidJUnit4
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.annotation.Config

@RunWith(AndroidJUnit4::class)
@Config(sdk = [35], qualifiers = "w390dp-h844dp-xxhdpi")
class AgentConversationViewportTest {
    @get:Rule
    val compose = createComposeRule()

    private val list = LazyListState()
    private val scroll = AgentConversationScroll(list)
    private val viewportHeight = mutableStateOf(420.dp)
    private val chatVisible = mutableStateOf(true)
    private val draft = mutableStateOf("未发送的草稿")
    private var messageCount = 25
    private var latestMessageHeight = 480.dp
    private var disposedConversations = 0

    @Test
    fun longLatestReplyStaysPinnedAsTheViewportChanges() {
        mountConversation()
        assertPinned()
        for (height in listOf(350.dp, 260.dp, 220.dp, 420.dp)) {
            compose.runOnIdle { viewportHeight.value = height }
            assertPinned()
        }
    }

    @Test
    fun resizingWhileReadingHistoryKeepsTheSameAnchor() {
        mountConversation()
        val anchor = scrollIntoHistory()

        compose.runOnIdle { viewportHeight.value = 220.dp }
        assertReading(anchor)
        compose.runOnIdle { viewportHeight.value = 420.dp }
        assertReading(anchor)
    }

    @Test
    fun focusingAfterExpansionReexposesTheTailWhenTheViewportShrinksAgain() {
        messageCount = 6
        latestMessageHeight = 52.dp
        viewportHeight.value = 220.dp
        mountConversation()
        scrollIntoHistory()

        compose.runOnIdle { viewportHeight.value = 420.dp }
        compose.runOnIdle {
            assertFalse(scroll.following)
            assertFalse(list.canScrollForward)
            scroll.onInputFocused()
            viewportHeight.value = 220.dp
        }
        assertPinned()
    }

    @Test
    fun backToLatestTakesPriorityOverAnUnfinishedFling() {
        mountConversation()
        scrollIntoHistory()
        whileFlinging { scroll.followLatest() }
        assertPinned()
    }

    @Test
    fun returningFromHistoryReusesTheConversationAndItsAnchor() {
        mountConversation()
        var anchor = 0 to 0
        whileFlinging {
            anchor = list.firstVisibleItemIndex to list.firstVisibleItemScrollOffset
            scroll.beforeOpenSubpage()
            chatVisible.value = false
            viewportHeight.value = 480.dp
        }
        compose.onNodeWithText("历史记录").assertIsDisplayed()
        compose.onNodeWithTag("conversation").assertIsNotDisplayed()
        compose.runOnIdle {
            assertEquals(0, disposedConversations)
            chatVisible.value = true
            viewportHeight.value = 420.dp
        }

        assertReading(anchor)
        compose.onNodeWithText("未发送的草稿").assertIsDisplayed()
    }

    @Test
    fun keyboardClosingAndReopeningKeepsTheDraftAndReadingAnchor() {
        mountConversation()
        val anchor = scrollIntoHistory()
        compose.runOnIdle { draft.value = "输入到一半的草稿" }

        compose.mainClock.autoAdvance = false
        try {
            compose.runOnIdle { viewportHeight.value = 240.dp }
            compose.mainClock.advanceTimeByFrame()
            compose.runOnIdle { viewportHeight.value = 420.dp }
            compose.mainClock.advanceTimeByFrame()
        } finally {
            compose.mainClock.autoAdvance = true
        }
        compose.waitForIdle()

        assertReading(anchor)
        compose.onNodeWithText("输入到一半的草稿").assertIsDisplayed()
        compose.runOnIdle { assertEquals(0, disposedConversations) }
    }

    @Test
    fun subpageTakingTheKeyboardKeepsTheConversationDraftAndAnchor() {
        mountConversation()
        val anchor = scrollIntoHistory()
        compose.runOnIdle { draft.value = "子页期间保留的草稿" }

        compose.mainClock.autoAdvance = false
        try {
            compose.runOnIdle { viewportHeight.value = 220.dp }
            compose.mainClock.advanceTimeByFrame()
            compose.runOnIdle { chatVisible.value = false }
            compose.mainClock.advanceTimeByFrame()
            compose.onNodeWithText("历史记录").assertIsDisplayed()
            compose.runOnIdle {
                viewportHeight.value = 420.dp
                chatVisible.value = true
            }
            compose.mainClock.advanceTimeByFrame()
        } finally {
            compose.mainClock.autoAdvance = true
        }
        compose.waitForIdle()

        assertReading(anchor)
        compose.onNodeWithText("子页期间保留的草稿").assertIsDisplayed()
        compose.runOnIdle { assertEquals(0, disposedConversations) }
    }

    @Test
    fun lateViewportUpdateAfterReopeningDoesNotMoveTheReadingAnchor() {
        mountConversation()
        val anchor = scrollIntoHistory()
        compose.runOnIdle { draft.value = "迟到回调后的草稿" }

        compose.runOnIdle { viewportHeight.value = 220.dp }
        compose.runOnIdle { viewportHeight.value = 420.dp }
        // The old hide arrives after the input has been reopened.
        compose.runOnIdle { viewportHeight.value = 220.dp }

        assertReading(anchor)
        compose.onNodeWithText("迟到回调后的草稿").assertIsDisplayed()
    }

    private fun mountConversation() {
        compose.setContent {
            Box(Modifier.width(300.dp).height(viewportHeight.value)) {
                AgentConversationViewport(
                    visible = chatVisible.value,
                    active = chatVisible.value,
                    scroll = scroll,
                ) {
                    DisposableEffect(Unit) {
                        onDispose { disposedConversations++ }
                    }
                    Column(Modifier.fillMaxSize()) {
                        LazyColumn(Modifier.weight(1f).testTag("conversation"), state = list) {
                            items(messageCount, key = { it }) { index ->
                                Box(Modifier.fillMaxWidth().height(
                                    if (index == messageCount - 1) latestMessageHeight else 52.dp,
                                )) {
                                    Text("消息 ${index + 1}")
                                }
                            }
                        }
                        Text(draft.value, Modifier.height(52.dp))
                    }
                }
                if (!chatVisible.value) Text("历史记录")
            }
        }
        assertPinned()
    }

    private fun scrollIntoHistory(): Pair<Int, Int> {
        compose.onNodeWithTag("conversation").performTouchInput { swipeDown(durationMillis = 400) }
        return compose.runOnIdle {
            assertFalse(scroll.following)
            assertTrue(list.canScrollForward)
            list.firstVisibleItemIndex to list.firstVisibleItemScrollOffset
        }
    }

    private fun whileFlinging(action: () -> Unit) {
        compose.mainClock.autoAdvance = false
        try {
            compose.onNodeWithTag("conversation").performTouchInput { swipeDown(durationMillis = 100) }
            compose.mainClock.advanceTimeByFrame()
            compose.runOnIdle {
                assertTrue(list.isScrollInProgress)
                action()
            }
        } finally {
            compose.mainClock.autoAdvance = true
        }
    }

    private fun assertPinned() {
        compose.runOnIdle {
            assertTrue(scroll.following)
            assertFalse(list.canScrollForward)
            assertEquals(messageCount - 1, list.layoutInfo.visibleItemsInfo.last().index)
        }
    }

    private fun assertReading(anchor: Pair<Int, Int>) {
        compose.runOnIdle {
            assertFalse(scroll.following)
            assertEquals(anchor, list.firstVisibleItemIndex to list.firstVisibleItemScrollOffset)
        }
    }
}

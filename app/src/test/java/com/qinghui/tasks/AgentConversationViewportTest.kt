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
    private val viewportHeight = mutableStateOf(420.dp)
    private val chatVisible = mutableStateOf(true)
    private val following = mutableStateOf(true)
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
    fun returningFromHistoryReusesTheConversationAndItsAnchor() {
        mountConversation()
        val anchor = scrollIntoHistory()

        compose.runOnIdle {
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

    private fun mountConversation() {
        compose.setContent {
            Box(Modifier.width(300.dp).height(viewportHeight.value)) {
                AgentConversationViewport(
                    visible = chatVisible.value,
                    active = chatVisible.value,
                    listState = list,
                    followLatest = following,
                ) {
                    DisposableEffect(Unit) {
                        onDispose { disposedConversations++ }
                    }
                    Column(Modifier.fillMaxSize()) {
                        LazyColumn(Modifier.weight(1f).testTag("conversation"), state = list) {
                            items(25, key = { it }) { index ->
                                Box(Modifier.fillMaxWidth().height(if (index == 24) 480.dp else 52.dp)) {
                                    Text("消息 ${index + 1}")
                                }
                            }
                        }
                        Text("未发送的草稿", Modifier.height(52.dp))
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
            assertFalse(following.value)
            assertTrue(list.canScrollForward)
            list.firstVisibleItemIndex to list.firstVisibleItemScrollOffset
        }
    }

    private fun assertPinned() {
        compose.runOnIdle {
            assertTrue(following.value)
            assertFalse(list.canScrollForward)
            assertEquals(24, list.layoutInfo.visibleItemsInfo.last().index)
        }
    }

    private fun assertReading(anchor: Pair<Int, Int>) {
        compose.runOnIdle {
            assertFalse(following.value)
            assertEquals(anchor, list.firstVisibleItemIndex to list.firstVisibleItemScrollOffset)
        }
    }
}

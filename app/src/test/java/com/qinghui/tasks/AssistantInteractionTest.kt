package com.qinghui.tasks

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.width
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.flow.MutableSharedFlow
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35])
class AssistantInteractionTest {
    @get:Rule val compose = createComposeRule()

    @Test fun onlyLongPressOpensMessageActions() {
        var taps = 0
        var menus = 0
        compose.setContent {
            AgentMessageRow(
                message = AgentChatMessage(id = "a", user = false, text = "助手回复"),
                markdown = null, onTap = { taps++ }, onLongPress = { menus++ }, onOpenLink = {},
            )
        }
        val reply = compose.onNodeWithText("助手回复")
        reply.performTouchInput { click() }
        compose.runOnIdle { assertEquals(1, taps); assertEquals(0, menus) }
        reply.performTouchInput { down(center); cancel() }
        compose.runOnIdle { assertEquals(0, menus) }
        reply.performTouchInput { longClick() }
        compose.runOnIdle { assertEquals(1, taps); assertEquals(1, menus) }
    }

    @Test fun resultOverridesStaleApprovalWithoutChangingMessageId() {
        val call = androidx.compose.runtime.mutableStateOf(
            AgentToolCallView(callId = "one", name = "task_create", status = "pending")
        )
        compose.setContent {
            AgentMessageRow(
                message = AgentChatMessage("same", false, "", toolCalls = listOf(call.value)),
                markdown = null, pendingApprovalCallId = "one", onOpenLink = {},
            )
        }
        compose.onNodeWithText("等待确认", useUnmergedTree = true).assertIsDisplayed()
        compose.runOnIdle { call.value = call.value.copy(status = "done") }
        compose.onNodeWithText("等待确认", useUnmergedTree = true).assertDoesNotExist()
        compose.onNodeWithText("已完成", useUnmergedTree = true).assertIsDisplayed()
    }

    @Test fun completedDisclosureStaysBesideCount() {
        compose.setContent {
            Column(Modifier.width(340.dp)) {
                TaskSectionHeader("已完成", 13, Green, expanded = false, onToggle = {})
            }
        }
        val count = compose.onNodeWithText("13", useUnmergedTree = true).getUnclippedBoundsInRoot()
        val action = compose.onNodeWithText("展开", useUnmergedTree = true).getUnclippedBoundsInRoot()
        assertTrue(action.left >= count.right && action.left - count.right <= 12.dp)
    }

    @Test fun failedSendDuringPageReplacementIsRecoverableWithoutAReplay() {
        val events = MutableSharedFlow<JSONObject>(extraBufferCapacity = 4)
        val model = AgentDraftsModel()
        compose.runOnIdle {
            val first = model.forWorkspace(1, events)
            first.recordSend("A", "old", "旧输入")
            val next = model.forWorkspace(2, events)
            next.recordSend("A", "new", "本轮")
            assertEquals(1, events.subscriptionCount.value)
            assertTrue(events.tryEmit(JSONObject("""{"type":"agentRun","phase":"failed","conversationId":"A","requestId":"new"}""")))
        }
        compose.runOnIdle {
            val recreated = model.forWorkspace(2, events)
            assertTrue(recreated.matchesRequest("A", "new"))
            assertFalse(recreated.matchesRequest("A", "old"))
            assertTrue(recreated.restore("A"))
            assertEquals("本轮", recreated.draft("A"))
            recreated.recordSend("A", "again", "离线输入")
            assertTrue(events.tryEmit(JSONObject("""{"type":"agentError","code":"OFFLINE"}""")))
        }
        compose.runOnIdle {
            val recreated = model.forWorkspace(2, events)
            assertTrue(recreated.restore("A"))
            assertEquals("离线输入", recreated.draft("A"))
        }
    }
}

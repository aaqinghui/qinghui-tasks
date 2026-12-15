package com.qinghui.tasks

import kotlinx.coroutines.flow.MutableSharedFlow
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class AgentComposerDraftsTest {
    @Test
    fun draftsDoNotFollowConversationSwitches() {
        val state = AgentComposerDrafts()
        state.edit("A", "A 的草稿")
        assertEquals("", state.draft("B"))
        state.edit("B", "B 的草稿")
        assertEquals("A 的草稿", state.draft("A"))
        assertEquals("B 的草稿", state.draft("B"))
    }

    @Test
    fun onlyMatchingFailureCanRestoreInputAndItNeverOverwritesDraft() {
        val state = AgentComposerDrafts()
        state.recordSend("A", "request-2", "本轮输入")
        assertFalse(state.finish("A", "request-1", failed = true))
        assertFalse(state.finish("B", "request-2", failed = true))
        assertTrue(state.finish("A", "request-2", failed = true))
        state.edit("A", "新的草稿")
        assertFalse(state.restore("A"))
        state.edit("A", "")
        assertTrue(state.restore("A"))
        assertEquals("本轮输入", state.draft("A"))
        assertEquals("", state.draft("B"))
    }

    @Test
    fun offlineRejectionOnlyRestoresTheMatchingConversationOnce() {
        val state = AgentComposerDrafts()
        state.recordSend("A", "new", "重试内容")
        state.rejectBeforeSubmit("B")
        assertFalse(state.canRestore("A"))
        state.rejectBeforeSubmit("A")
        assertTrue(state.restore("A"))
        assertEquals("重试内容", state.draft("A"))
        assertFalse(state.restore("A"))
    }

    @Test
    fun recreatedPageRecoversDraftAndPendingSendButNewWorkspaceDoesNot() {
        val events = MutableSharedFlow<JSONObject>()
        val model = AgentDraftsModel()
        val first = model.forWorkspace(1, events)
        first.edit("A", "未发送")
        first.recordSend("B", "old", "已发送")
        val recreated = model.forWorkspace(1, events)
        assertEquals("未发送", recreated.draft("A"))
        assertTrue(recreated.finish("B", "old", failed = true))
        assertTrue(recreated.canRestore("B"))
        val next = model.forWorkspace(2, events)
        assertEquals("", next.draft("A"))
        assertFalse(next.canRestore("B"))
        next.recordSend("B", "new", "新工作区")
        assertFalse(next.finish("B", "old", failed = true))
        assertTrue(next.finish("B", "new", failed = true))
        assertTrue(next.restore("B"))
        assertEquals("新工作区", next.draft("B"))
    }
}

package com.qinghui.tasks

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
}

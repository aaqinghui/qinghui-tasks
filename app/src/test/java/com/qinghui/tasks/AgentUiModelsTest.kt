package com.qinghui.tasks

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Test

class AgentUiModelsTest {
    @Test
    fun thinkingClampMirrorsPiOrder() {
        assertEquals("high", AgentThinkingLevels.clamp("medium", listOf("low", "high", "max")))
        assertEquals("low", AgentThinkingLevels.clamp("low", listOf("low", "high", "max")))
        assertEquals("max", AgentThinkingLevels.clamp("xhigh", listOf("low", "high", "max")))
        assertEquals("off", AgentThinkingLevels.clamp("off", listOf("off", "high")))
        assertEquals("low", AgentThinkingLevels.clamp("max", listOf("low")))
        assertEquals("medium", AgentThinkingLevels.clamp("medium", emptyList()))
    }

    @Test
    fun thinkingLabelsCoverEverySupportedLevel() {
        assertEquals("关闭", AgentThinkingLevels.label("off"))
        assertEquals("最小", AgentThinkingLevels.label("minimal"))
        assertEquals("低", AgentThinkingLevels.label("low"))
        assertEquals("中", AgentThinkingLevels.label("medium"))
        assertEquals("高", AgentThinkingLevels.label("high"))
        assertEquals("极高", AgentThinkingLevels.label("xhigh"))
        assertEquals("最大", AgentThinkingLevels.label("max"))
    }

    @Test
    fun toolStatusLabelsMatchSharedContract() {
        assertEquals("执行中", tool("pending").statusLabel())
        val write = tool("pending").copy(name = "task_create")
        assertEquals(false, tool("pending").awaitsApproval("call"))
        assertEquals(true, write.awaitsApproval("call"))
        assertEquals(false, write.awaitsApproval("other"))
        for (terminal in listOf("done", "failed", "rejected", "cancelled")) {
            assertEquals(false, write.copy(status = terminal).awaitsApproval("call"))
        }
        assertEquals("执行中", tool("running").statusLabel())
        assertEquals("已完成", tool("done").statusLabel())
        assertEquals("失败", tool("failed").statusLabel())
        assertEquals("已拒绝", tool("rejected").statusLabel())
        assertEquals("未完成", tool("unknown").statusLabel())
    }

    @Test
    fun taskCompleteLabelFollowsCompletedArgument() {
        val complete = AgentToolCallView(
            callId = "1",
            name = "task_complete",
            arguments = org.json.JSONObject().put("completed", true),
            status = "done",
        )
        val restore = complete.copy(arguments = org.json.JSONObject().put("completed", false))
        assertEquals("完成任务", complete.label)
        assertEquals("恢复任务", restore.label)
    }

    @Test
    fun promptValidationRejectsEmptyAndTooLongValues() {
        assertNull(validateAgentPrompt("交周报", "明天下午三点提醒我交周报"))
        assertNotNull(validateAgentPrompt("", "内容"))
        assertNotNull(validateAgentPrompt("标签", ""))
        assertNotNull(validateAgentPrompt("字".repeat(21), "内容"))
        assertNotNull(validateAgentPrompt("标签", "字".repeat(2001)))
    }

    private fun tool(status: String): AgentToolCallView = AgentToolCallView(
        callId = "call",
        name = "task_list",
        status = status,
    )
}

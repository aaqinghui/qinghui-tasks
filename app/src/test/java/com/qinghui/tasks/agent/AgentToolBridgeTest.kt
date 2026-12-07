package com.qinghui.tasks.agent

import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class AgentToolBridgeTest {
    private fun executor(): AgentToolExecutor =
        AgentToolExecutor(InMemoryAgentToolStore())

    private val createJson = """
        {"title":"桥任务","projectId":"work","categoryId":"work","dueDate":"2026-12-08","dueTime":"15:00"}
    """.trimIndent()

    @Test
    fun createsTaskThroughJsonBridge() {
        val raw = AgentToolBridge.call(executor(), "task_create", createJson, "bridge-1", true)
        val result = JSONObject(raw)
        assertTrue(result.getBoolean("ok"))
        val task = result.getJSONObject("data").getJSONObject("task")
        assertEquals("桥任务", task.getString("title"))
        assertEquals("work", task.getString("projectId"))
    }

    @Test
    fun replaysSameOperationThroughJsonBridge() {
        val executor = executor()
        val first = JSONObject(AgentToolBridge.call(executor, "task_create", createJson, "bridge-1", true))
        val second = JSONObject(AgentToolBridge.call(executor, "task_create", createJson, "bridge-1", true))
        assertEquals(first.getJSONObject("data").getJSONObject("task").getString("id"),
            second.getJSONObject("data").getJSONObject("task").getString("id"))
        assertTrue(second.getJSONObject("data").getBoolean("replayed"))
    }

    @Test
    fun rejectsUnknownProject() {
        val raw = AgentToolBridge.call(
            executor(), "task_create",
            """{"title":"桥任务","projectId":"missing"}""",
            "bridge-2", true,
        )
        val result = JSONObject(raw)
        assertFalse(result.getBoolean("ok"))
        assertEquals("PROJECT_NOT_FOUND", result.getString("code"))
    }

    @Test
    fun rejectsWriteWithoutApproval() {
        val raw = AgentToolBridge.call(executor(), "task_create", createJson, "bridge-3", false)
        val result = JSONObject(raw)
        assertFalse(result.getBoolean("ok"))
        assertEquals("APPROVAL_REQUIRED", result.getString("code"))
    }
}

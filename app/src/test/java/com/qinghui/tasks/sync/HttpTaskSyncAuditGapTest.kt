package com.qinghui.tasks.sync

import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskBackup
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class HttpTaskSyncAuditGapTest {
    @Test
    fun timezoneAndAllDaySurvivePushPullAndBackup() {
        val task = Task(
            id = "sample", title = "跨时区任务", dueDate = "2026-12-10", dueTime = "09:30",
            timezone = "America/New_York", allDay = false,
        )
        val raw = task.toHttpJson(null)
        assertEquals("America/New_York", raw.getString("timezone"))
        assertFalse(raw.getBoolean("allDay"))

        val pulled = taskFromHttp(raw, 0)
        assertEquals("America/New_York", pulled.timezone)
        assertFalse(pulled.allDay)

        val encoded = TaskBackup.encode(listOf(task), emptyList(), emptyList(), emptyList(), emptyList())
        val restored = TaskBackup.decode(encoded).tasks.single()
        assertEquals("America/New_York", restored.timezone)
        assertFalse(restored.allDay)
    }

    @Test
    fun missingServerFieldsFallBackToDerivedValues() {
        val raw = JSONObject()
            .put("id", "legacy")
            .put("title", "旧任务")
            .put("dueDate", "2026-12-10")
        val task = taskFromHttp(raw, 0)
        assertTrue(task.allDay)
        assertEquals("", task.timezone)

        val timed = raw.put("dueTime", "08:00")
        assertFalse(taskFromHttp(timed, 0).allDay)
    }

    @Test
    fun cancelledStatusMapsToAbandonedAndBack() {
        val raw = JSONObject()
            .put("id", "cancelled")
            .put("title", "已放弃")
            .put("status", "cancelled")
            .put("completed", false)
        val pulled = taskFromHttp(raw, 0)
        assertEquals("abandoned", pulled.kanbanStatus)
        assertFalse(pulled.completed)
        assertEquals("cancelled", pulled.toHttpJson(null).getString("status"))

        val completed = raw.put("status", "completed").put("completed", true)
        val done = taskFromHttp(completed, 0)
        assertEquals("", done.kanbanStatus)
        assertTrue(done.completed)
        assertEquals("completed", done.toHttpJson(null).getString("status"))
    }
}

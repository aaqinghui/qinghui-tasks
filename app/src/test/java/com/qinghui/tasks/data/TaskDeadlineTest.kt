package com.qinghui.tasks.data

import com.qinghui.tasks.sync.taskFromHttp
import com.qinghui.tasks.sync.toHttpJson
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.LocalDate

class TaskDeadlineTest {
    @Test
    fun legacyHttpAndBackupKeepDeadlineWhileExplicitNullClearsIt() {
        val task = Task(id = "sample", title = "测试", deadlineDate = "2026-11-29")
        val raw = task.toHttpJson(null)
        assertEquals(task.deadlineDate, taskFromHttp(raw, 0).deadlineDate)
        raw.remove("deadlineDate")
        assertEquals(task.deadlineDate, taskFromHttp(raw, 0, task).deadlineDate)
        assertEquals("", taskFromHttp(raw.put("deadlineDate", JSONObject.NULL), 0, task).deadlineDate)

        val encoded = TaskBackup.encode(listOf(task), emptyList(), emptyList(), emptyList(), emptyList())
        val backup = JSONObject(encoded.toString(Charsets.UTF_8))
        val row = backup.getJSONArray("tasks").getJSONObject(0)
        assertEquals(task.deadlineDate, TaskBackup.decode(encoded).tasks.single().deadlineDate)
        row.remove("deadlineDate")
        val previous = mapOf(task.id to task)
        assertEquals("", TaskBackup.decode(backup.toString().toByteArray()).tasks.single().deadlineDate)
        assertEquals(task.deadlineDate, TaskBackup.decode(backup.toString().toByteArray(), previous).tasks.single().deadlineDate)
        row.put("deadlineDate", JSONObject.NULL)
        assertEquals("", TaskBackup.decode(backup.toString().toByteArray(), previous).tasks.single().deadlineDate)
    }

    @Test
    fun projectedDeadlineKeepsOriginalDayOffsetAndClearIsPerOccurrence() {
        val series = Task(
            title = "重复任务", dueDate = "2026-11-25", deadlineDate = "2026-11-27",
            repeatJson = """{"enabled":true,"type":"daily"}""",
        )
        val original = LocalDate.parse("2026-11-26")
        val occurrence = requireNotNull(series.repeatOccurrence(original))
        assertEquals("2026-11-28", occurrence.deadlineDate)
        val moved = series.withRepeatInstanceEdits(original.toString(), occurrence.copy(dueDate = "2026-12-01"))
        assertEquals("2026-11-28", moved.repeatOccurrence(original)?.deadlineDate)
        assertFalse(moved.repeatConfiguration!!.getJSONObject("instances").getJSONObject(original.toString()).has("deadlineDate"))
        val cleared = moved.withRepeatInstanceEdits(original.toString(), occurrence.copy(deadlineDate = ""))
        val override = cleared.repeatConfiguration!!.getJSONObject("instances").getJSONObject(original.toString())
        assertTrue(override.has("deadlineDate") && override.isNull("deadlineDate"))
        assertEquals("", cleared.repeatOccurrence(original)?.deadlineDate)
        assertEquals("2026-11-29", cleared.repeatOccurrence(original.plusDays(1))?.deadlineDate)
    }
}

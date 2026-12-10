package com.qinghui.tasks

import com.qinghui.tasks.data.EXTERNAL_CALENDAR_ID_PREFIX
import com.qinghui.tasks.data.Task
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class GlobalTaskSearchTest {
    @Test
    fun `title finds workspace tasks across dates and lists and ignores surrounding whitespace`() {
        val today = Task(id = "today", title = "验收合成甲", dueDate = "2026-11-26", updatedAt = 30L)
        val future = Task(id = "future", title = "验收合成乙", projectId = "other-list", dueDate = "2027-01-07", updatedAt = 20L)
        val completed = Task(id = "done", title = "已完成验收合成", completed = true, updatedAt = 10L)
        val deleted = today.copy(id = "deleted", deleted = true)
        val external = future.copy(id = "${EXTERNAL_CALENDAR_ID_PREFIX}synthetic")
        val tasks = listOf(today, future, completed, deleted, external)

        assertEquals(
            listOf(today, future, completed),
            searchTasksAndOrganization("  验收合成\u3000", tasks, emptyList(), emptyList()).tasks,
        )
        assertEquals(
            listOf(future),
            searchTasksAndOrganization(future.title, tasks, emptyList(), emptyList()).tasks,
        )
    }

    @Test
    fun `read-only external events stay out of the task search domain`() {
        val external = Task(
            id = "${EXTERNAL_CALENDAR_ID_PREFIX}read-only",
            title = "只读日程",
            projectId = "external",
            categoryId = "external",
            externalCalendarColor = "#336699",
        )

        val result = searchTasksAndOrganization(
            "只读日程",
            listOf(external),
            emptyList(),
            emptyList(),
        )

        assertTrue(result.tasks.isEmpty())
    }

    @Test
    fun `default board status is searchable by its visible column name`() {
        val defaultStatus = Task(id = "doing", title = "看板默认列")
        val explicit = Task(id = "review", title = "看板评审列", kanbanStatus = "doing")

        val result = searchTasksAndOrganization(
            "进行中",
            listOf(defaultStatus, explicit),
            emptyList(),
            emptyList(),
        )

        assertEquals(listOf(defaultStatus, explicit), result.tasks)
    }
}

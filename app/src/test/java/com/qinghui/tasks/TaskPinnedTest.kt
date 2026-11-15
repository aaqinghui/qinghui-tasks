package com.qinghui.tasks

import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskBackup
import com.qinghui.tasks.data.TaskCategory
import com.qinghui.tasks.data.TaskKanbanStatus
import com.qinghui.tasks.data.TaskProject
import com.qinghui.tasks.data.repeatOccurrences
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class TaskPinnedTest {
    @Test
    fun `pinned task sorts before unpinned and completed stays last`() {
        val pinned = Task(id = "pinned", title = "置顶", dueDate = "2026-12-31", pinned = true)
        val ordinary = Task(id = "ordinary", title = "普通", dueDate = "2026-11-15")
        val completed = Task(id = "completed", title = "完成", dueDate = "2026-11-14", completed = true)
        val tasks = listOf(ordinary, completed, pinned)
        val sorted = tasks.sortedWith(
            taskListComparator(TaskSortMode.Date, tasks.associateBy { it.id }),
        )

        assertEquals(listOf("pinned", "ordinary", "completed"), sorted.map { it.id })
    }

    @Test
    fun `repeat occurrence inherits pinned state from its series`() {
        val series = Task(
            id = "series",
            title = "每日复盘",
            dueDate = "2026-11-15",
            repeatJson = """{"enabled":true,"type":"daily"}""",
            pinned = true,
        )
        val occurrence = series.repeatOccurrences(
            java.time.LocalDate.parse("2026-11-15"),
            java.time.LocalDate.parse("2026-11-15"),
        ).single()
        val tasks = listOf(series, occurrence)
        val sorted = tasks.sortedWith(
            taskListComparator(TaskSortMode.Date, tasks.associateBy { it.id }),
        )

        assertTrue(occurrence.pinned)
        assertTrue(sorted.all { it.pinned })
    }

    @Test
    fun `pinned survives backup and SiYuan serialization`() {
        val task = Task(
            id = "backup-pin",
            title = "置顶备份",
            dueDate = "2026-11-15",
            pinned = true,
            createdAt = "2026-11-15T08:00:00Z",
            dirty = false,
        )
        val backup = TaskBackup.encode(
            tasks = listOf(task),
            categories = TaskCategory.defaultCategories,
            projects = TaskProject.defaultProjects,
            kanbanStatuses = TaskKanbanStatus.defaultStatuses,
            projectFolders = emptyList(),
        )
        val decodedBackup = TaskBackup.decode(backup).tasks.single()
        val decodedSiYuan = Task.fromSiYuan(task.id, task.asSiYuanJson())

        assertTrue(decodedBackup.pinned)
        assertTrue(decodedSiYuan.pinned)
        assertFalse(task.withPinned(false).pinned)
        assertTrue(task.withPinned(false).dirty)
    }

    @Test
    fun `remote copy detection protects HTTP tasks from hard deletion`() {
        val httpTask = Task(
            id = "http-task",
            title = "服务器任务",
            httpRemoteJson = """{"id":"http-task"}""",
            serverVersion = 4,
        )

        assertTrue(httpTask.hasRemoteCopy)
        assertFalse(Task(id = "local-only", title = "本地任务").hasRemoteCopy)
    }
}

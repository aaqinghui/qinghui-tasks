package com.qinghui.tasks.data

import com.qinghui.tasks.TaskTab
import com.qinghui.tasks.manualSortProjectId
import com.qinghui.tasks.sync.taskFromHttp
import com.qinghui.tasks.sync.toHttpJson
import kotlinx.coroutines.runBlocking
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test

class TaskManualOrderTest {
    @Test
    fun ordersNonzeroThenZeroWithUtf16TiesAndPreservesBucketsAndHierarchy() {
        val tasks = listOf(
            row("a", 2048), row("b"), row("c", 1024),
            row("子乙", parent = "c"), row("子甲", 1, parent = "c"),
            row("pinned").copy(pinned = true),
            row("completed", 1).copy(completed = true),
            row("😀", 4096), row("\uE000", 4096), row("negative", -10),
        )
        assertEquals(
            listOf("pinned", "negative", "c", "子甲", "子乙", "a", "😀", "\uE000", "b", "completed"),
            tasksInManualOrder(tasks).map { it.id },
        )
    }

    @Test
    fun usesOneRankInAGapAndDoesNotWriteAnUnchangedDrop() {
        val a = row("a", 1024)
        val b = row("b", 2048)
        val c = row("c", 3072)
        val rows = listOf(a, b, c)
        val move = planTaskReorder(rows, TaskReorder(c.id, b.id, a.manualGroup(), beforeAnchor = true))
        assertEquals(listOf("c" to 1536L), move.edits.map { it.after.id to it.after.sortOrder })
        assertTrue(planTaskReorder(rows, TaskReorder(a.id, b.id, a.manualGroup(), true)).edits.isEmpty())
    }

    @Test
    fun compactsOnlyChangedSiblingsWhenZeroTailOrGapIsExhausted() {
        val a = row("a", 1024)
        val b = row("b")
        val c = row("c")
        val unrelated = listOf(
            row("x", 777, parent = a.id),
            row("pin", 43).copy(pinned = true),
            row("done", 22).copy(completed = true),
            row("other", 33).copy(projectId = "other"),
        )
        val rows = listOf(a, b, c) + unrelated
        val first = planTaskReorder(rows, TaskReorder(b.id, c.id, b.manualGroup(), beforeAnchor = false))
        assertEquals(listOf("c" to 2048L, "b" to 3072L), first.edits.map { it.after.id to it.after.sortOrder })
        assertThrows(IllegalStateException::class.java) {
            planTaskReorder(rows, TaskReorder(a.id, "pin", a.manualGroup(), beforeAnchor = true))
        }
        val withFullTail = listOf(row("first", 1), row("last", 9_007_199_254_740_991L))
        val second = planTaskReorder(withFullTail, TaskReorder("first", "last", a.manualGroup(), false))
        assertEquals(listOf(1024L, 2048L), second.edits.map { it.after.sortOrder })
    }

    @Test
    fun keepsOrderInBackupSiyuanAndHttpIncludingExplicitZero() {
        val task = row("sync", 9_007_199_254_740_991L).copy(serverVersion = 4)
        val bytes = TaskBackup.encode(listOf(task), emptyList(), TaskProject.defaultProjects, emptyList(), emptyList())
        val backup = JSONObject(String(bytes))
        val entity = backup.getJSONArray("tasks").getJSONObject(0)
        assertEquals(task.sortOrder, entity.getLong("sortOrder"))
        assertFalse(entity.has("sort"))
        assertEquals(task.sortOrder, TaskBackup.decode(bytes).tasks.single().sortOrder)
        entity.remove("sortOrder")
        entity.put("sort", "2048")
        assertEquals(2048L, TaskBackup.decode(backup.toString().toByteArray()).tasks.single().sortOrder)
        entity.remove("sort")
        assertEquals(0L, TaskBackup.decode(backup.toString().toByteArray()).tasks.single().sortOrder)

        val siyuan = task.asSiYuanJson()
        assertEquals(task.sortOrder, siyuan.getLong("sort"))
        assertEquals(task.sortOrder, Task.fromSiYuan(task.id, siyuan).sortOrder)
        for (order in listOf(task.sortOrder, 0L)) {
            val push = task.copy(sortOrder = order).toHttpJson(null)
            assertEquals(order, push.getLong("sortOrder"))
            assertTrue(push.getBoolean("sortOrderExplicit"))
            push.remove("sortOrderExplicit")
            val pull = taskFromHttp(push, 17L)
            assertEquals(order, pull.sortOrder)
            assertEquals(4L, pull.serverVersion)
            assertEquals(17L, pull.serverRevision)
        }
        assertNull(parseTaskSortOrder("9007199254740992"))
        assertNull(parseTaskSortOrder("12.5"))
    }

    @Test
    fun manualModeBelongsToAConcreteListOrInbox() {
        assertEquals("inbox", manualSortProjectId(TaskTab.Inbox, "全部", false))
        assertEquals("project", manualSortProjectId(TaskTab.Lists, "project", false))
        assertNull(manualSortProjectId(TaskTab.Lists, "全部", false))
        assertNull(manualSortProjectId(TaskTab.Lists, "project", true))
        assertNull(manualSortProjectId(TaskTab.Today, "project", false))
    }

    @Test
    fun pendingEditFromClearedWorkspaceIsRejected() = runBlocking {
        val oldGeneration = TaskWorkspace.generation.value
        TaskWorkspace.clear { }
        assertThrows(IllegalStateException::class.java) {
            runBlocking { TaskWorkspace.edit(oldGeneration) { throw AssertionError("Unexpected write") } }
        }
        assertEquals("current", TaskWorkspace.edit(TaskWorkspace.generation.value) { "current" })
    }

    private fun row(id: String, rank: Long = 0L, parent: String? = null) =
        Task(id = id, title = id, sortOrder = rank, parentId = parent)
}

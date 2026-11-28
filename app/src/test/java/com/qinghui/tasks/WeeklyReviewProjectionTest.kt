package com.qinghui.tasks

import com.qinghui.tasks.commands.moveToBoardColumn
import com.qinghui.tasks.commands.selectionId
import com.qinghui.tasks.commands.undoBoardMove
import com.qinghui.tasks.data.DayPlanItem
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskBackup
import com.qinghui.tasks.data.TaskRowEdit
import com.qinghui.tasks.sync.taskFromHttp
import com.qinghui.tasks.sync.toHttpJson
import org.junit.Assert.assertEquals
import org.junit.Test
import java.time.LocalDate
import java.time.ZoneId

class WeeklyReviewProjectionTest {
    @Test
    fun weekLabelShowsOnlyTheDatePartsNeededToIdentifyBothEnds() {
        val today = LocalDate.of(2026, 11, 26)
        fun week(start: String): String {
            val date = LocalDate.parse(start)
            return reviewWeekLabel(date, date.plusDays(6), today)
        }
        assertEquals("11月23日 – 29日", week("2026-11-23"))
        assertEquals("11月30日 – 12月6日", week("2026-11-30"))
        assertEquals("12月28日 – 2027年1月3日", week("2026-12-28"))
        assertEquals("2025年11月24日 – 30日", week("2025-11-24"))
    }

    @Test
    fun weekUsesCompletionTimeIncludingMovedRepeatInstancesAndPendingPlans() {
        val monday = LocalDate.parse("2026-11-23")
        val zone = ZoneId.of("Asia/Shanghai")
        val doneAt = monday.plusDays(1).atTime(1, 0).atZone(zone).toInstant().toEpochMilli()
        val done = Task(id = "done", title = "已完成", dueDate = "2026-10-01").withCompletion(true, doneAt)
        val deadline = Task(id = "due", title = "到期", deadlineDate = "2026-11-30")
        val unfinished = Task(id = "planned", title = "临时计划")
        val repeating = Task(
            id = "series", title = "重复", dueDate = "2026-11-26", deadlineDate = "2026-11-27",
            repeatJson = """{"enabled":true,"type":"daily","interval":10,"instances":{"2026-11-26":{"date":"2026-12-02","completed":true,"completedTime":$doneAt}}}""",
        )
        val groups = projectWeeklyReview(
            listOf(done, deadline, unfinished, repeating),
            listOf(DayPlanItem(unfinished.id), DayPlanItem(repeating.id, "2026-11-26")),
            monday, zone,
        ).single()
        assertEquals(setOf("done", "series::2026-11-26"), groups.completed.map { it.id }.toSet())
        assertEquals(listOf("planned"), groups.unfinished.map { it.id })
        assertEquals(listOf("due"), groups.nextDeadlines.map { it.id })
    }

    @Test
    fun completionTimeStaysOnRetryAndBoardUndoRestoresIt() {
        val firstCompletion = 1_790_000_000_000L
        val task = Task(title = "已完成").withCompletion(true, firstCompletion)
        val moved = task.moveToBoardColumn(task.selectionId(), "")
        val restored = TaskRowEdit(task, moved).undoBoardMove(task.selectionId(), moved.copy(note = "另一次编辑"))
        assertEquals("另一次编辑", restored.note)
        assertEquals(firstCompletion, restored.completedAt)
        assertEquals(firstCompletion, task.withCompletion(true, firstCompletion + 9_000).completedAt)
        assertEquals(firstCompletion, taskFromHttp(restored.toHttpJson(null), 10).completedAt)
        val backup = TaskBackup.encode(listOf(restored), emptyList(), emptyList(), emptyList(), emptyList())
        assertEquals(firstCompletion, TaskBackup.decode(backup).tasks.single().completedAt)
    }
}

package com.qinghui.tasks.commands

import com.qinghui.tasks.data.ProjectTag
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskKanbanStatus
import com.qinghui.tasks.data.TaskProject
import com.qinghui.tasks.data.TaskTagIds
import com.qinghui.tasks.data.repeatOccurrence
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertThrows
import org.junit.Test
import java.time.LocalDate

class TaskOrganizationPlannerTest {
    private val start = LocalDate.parse("2026-11-26")
    private val target = start.plusDays(7)
    private val task = Task(
        id = "test-task",
        title = "跨日任务",
        dueDate = start.toString(),
        dueTime = "22:00",
        endDate = start.plusDays(2).toString(),
        endTime = "08:00",
        reminderTimesJson = """["21:00"]""",
        serverVersion = 6,
        httpConflictRemoteJson = """{"title":"远端标题"}""",
    )

    @Test
    fun rescheduleKeepsWallTimesDurationAndServerBaseVersion() {
        val edited = reschedule(task).edits.single().after
        assertEquals(
            task.copy(dueDate = target.toString(), endDate = target.plusDays(2).toString()),
            edited,
        )
        val endOnly = task.copy(dueDate = "", dueTime = "")
        assertEquals(
            endOnly.copy(endDate = target.toString()),
            reschedule(endOnly).edits.single().after,
        )
        val undated = task.copy(dueDate = "", dueTime = "", endDate = "", endTime = "")
        assertEquals(undated.copy(dueDate = target.toString()), reschedule(undated).edits.single().after)
        assertEquals(0, reschedule(task, start).count)
    }

    @Test
    fun appliesTwoOccurrenceOverridesWithoutReanchoringOrFreezingInheritedFields() {
        val series = task.copy(repeatJson = """{"enabled":true,"type":"daily"}""")
        val dates = listOf(start, start.plusDays(1))
        val batch = planTaskOrganization(
            dates.map { series.repeatOccurrence(it)!!.selectionId() }.toSet(), listOf(series),
            TaskOrganizationAction.Reschedule(target), null, emptyList(), false,
        )
        val edited = batch.edits.single().after
        assertEquals(2, batch.count)
        assertEquals(series.dueDate, edited.dueDate)
        val untouched = edited.repeatOccurrence(start.plusDays(2))
        assertEquals(start.plusDays(2).toString(), untouched?.dueDate)
        assertEquals(start.plusDays(4).toString(), untouched?.endDate)
        val states = JSONObject(edited.repeatJson).getJSONObject("instances")
        for (date in dates) {
            assertEquals(setOf("date", "endDate", "modifiedAt"), states.getJSONObject(date.toString()).keys().asSequence().toSet())
            assertEquals(target.plusDays(2).toString(), edited.repeatOccurrence(date)?.endDate)
            assertEquals(series.dueTime, edited.repeatOccurrence(date)?.dueTime)
        }
        assertThrows(IllegalStateException::class.java) { reschedule(series) }
        assertEquals(
            target.toString(),
            reschedule(series, includeSeries = true).edits.single().after.dueDate,
        )
    }

    @Test
    fun moveUsesDestinationMetadataAndPreservesExplicitOccurrenceProject() {
        val source = task.copy(
            projectId = "source", kanbanStatus = "source-only", parentId = "parent", sortOrder = 4096L,
            tagIdsJson = TaskTagIds.encode(listOf("shared", "source-only")),
            repeatJson = """{"enabled":true,"type":"daily","instances":{
                "$start":{"tagIds":["shared","source-only"],"kanbanStatus":"source-only"},
                "${start.plusDays(1)}":{"projectId":"other","tagIds":["other-tag"],"kanbanStatus":"other-column"}
            }}""",
        )
        val project = TaskProject("destination", "目标", "#5479D4", tags = listOf(ProjectTag("shared", "通用")))
        val statuses = listOf(TaskKanbanStatus("source-only", "旧列", "#5479D4", projectId = source.projectId))
        val batch = planTaskOrganization(
            setOf(source.selectionId()), listOf(source),
            TaskOrganizationAction.Move(project.id), project, statuses, includeSeries = true,
        )
        val moved = batch.edits.single().after
        assertEquals(listOf("shared"), moved.tagIds)
        assertEquals("", moved.kanbanStatus)
        assertEquals(source.parentId, moved.parentId)
        assertEquals(0L, moved.sortOrder)
        assertEquals(project.id, moved.repeatOccurrence(start)?.projectId)
        assertEquals(listOf("shared"), moved.repeatOccurrence(start)?.tagIds)
        assertEquals("", moved.repeatOccurrence(start)?.kanbanStatus)
        assertEquals("other", moved.repeatOccurrence(start.plusDays(1))?.projectId)
        assertEquals(listOf("other-tag"), moved.repeatOccurrence(start.plusDays(1))?.tagIds)

        val inPlace = planTaskOrganization(
            setOf(moved.selectionId()), listOf(moved),
            TaskOrganizationAction.Move(project.id), project, statuses, includeSeries = false,
        )
        assertEquals(0, inPlace.count)
    }

    @Test
    fun undoKeepsLaterTitleAndServerAcknowledgmentAndRejectsAnotherDateChange() {
        val batch = reschedule(task)
        val current = batch.edits.single().after.copy(
            title = "后来编辑", dirty = false, serverVersion = 7, createdAt = "2026-11-26T10:00:00Z",
        )
        val restored = planUndoTaskOrganization(batch, listOf(current)).edits.single().after
        assertEquals(current.copy(dueDate = task.dueDate, endDate = task.endDate), restored)
        assertThrows(IllegalStateException::class.java) {
            planUndoTaskOrganization(batch, listOf(current.copy(dueDate = target.plusDays(1).toString())))
        }
    }

    private fun reschedule(task: Task, date: LocalDate = target, includeSeries: Boolean = false) =
        planTaskOrganization(
            setOf(task.selectionId()), listOf(task),
            TaskOrganizationAction.Reschedule(date), null, emptyList(), includeSeries,
        )
}

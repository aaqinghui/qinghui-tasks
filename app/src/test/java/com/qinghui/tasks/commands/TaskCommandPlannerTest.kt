package com.qinghui.tasks.commands

import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.repeatOccurrence
import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.LocalDate

class TaskCommandPlannerTest {
    @Test
    fun completingReminderTaskCancelsReminderAndCanUndo() {
        val task = Task(title = "提醒任务", dueDate = "2026-11-17", dueTime = "09:00")

        val plan = planTaskCompletion(task, listOf(task))

        assertEquals(task.id, plan.cancelTaskId)
        assertTrue(plan.updatedTask.completed)
        assertEquals(plan.updatedTask, plan.undoTask)
        assertNull(plan.reminderTask)
    }

    @Test
    fun completingRepeatOccurrenceUpdatesSeriesAndKeepsFutureReminders() {
        val series = repeatSeries()
        val occurrence = requireNotNull(series.repeatOccurrence(LocalDate.parse("2026-11-18")))

        val plan = planTaskCompletion(occurrence, listOf(series))

        assertEquals(series.id, plan.updatedTask.id)
        assertNull(plan.cancelTaskId)
        assertEquals(series.id, plan.reminderTask?.id)
        assertEquals("2026-11-18", plan.undoTask?.repeatInstanceDate)
    }

    @Test
    fun skipRepeatOccurrenceExcludesOnlySelectedDate() {
        val series = repeatSeries()
        val occurrence = requireNotNull(series.repeatOccurrence(LocalDate.parse("2026-11-18")))

        val plan = planSkipRepeatOccurrence(occurrence, listOf(series))

        requireNotNull(plan)
        val repeat = JSONObject(plan.updatedSeries.repeatJson)
        assertEquals("2026-11-18", repeat.getJSONArray("excludeDates").getString(0))
        assertEquals(series.id, plan.cancelTaskId)
    }

    @Test
    fun deletingOneRepeatOccurrenceSkipsItWithoutTombstone() {
        val series = repeatSeries()
        val occurrence = requireNotNull(series.repeatOccurrence(LocalDate.parse("2026-11-18")))

        val plan = planTaskDeletion(occurrence, listOf(series), deleteSeries = false, preserveDeleted = true)

        assertEquals("已跳过本次重复任务", plan.message)
        assertEquals(series.id, plan.updatedSeries?.id)
        assertNull(plan.taskToDelete)
    }

    @Test
    fun deletingSeriesTargetsSeriesAndKeepsProviderMessage() {
        val series = repeatSeries().copy(baselineJson = "{}")
        val occurrence = requireNotNull(series.repeatOccurrence(LocalDate.parse("2026-11-18")))

        val plan = planTaskDeletion(occurrence, listOf(series), deleteSeries = true, preserveDeleted = false)

        assertEquals(series, plan.taskToDelete)
        assertEquals("已标记删除，下次同步时会从云端清单移除", plan.message)
        assertNull(plan.updatedSeries)
    }

    @Test
    fun movingOverdueRepeatOccurrenceShiftsDateAndEndDate() {
        val series = repeatSeries()
        val occurrence = requireNotNull(series.repeatOccurrence(LocalDate.parse("2026-11-16"))).copy(
            endDate = "2026-11-17",
        )

        val plan = planOverdueTaskMoves(
            overdueTasks = listOf(occurrence),
            allTasks = listOf(series),
            targetDate = LocalDate.parse("2026-11-18"),
        )

        assertEquals(1, plan.tasksToSave.size)
        assertEquals(series.id, plan.tasksToSave.single().id)
        assertEquals(series.id, plan.reminderTasks.single().id)
        val instance = JSONObject(plan.tasksToSave.single().repeatJson)
            .getJSONObject("instances")
            .getJSONObject("2026-11-16")
        assertEquals("2026-11-18", instance.getString("date"))
        assertEquals("2026-11-19", instance.getString("endDate"))
    }

    private fun repeatSeries(): Task = Task(
        title = "每日提醒",
        dueDate = "2026-11-16",
        dueTime = "09:00",
        reminderTimesJson = JSONArray().put("09:00").toString(),
        repeatJson = JSONObject()
            .put("enabled", true)
            .put("type", "daily")
            .put("interval", 1)
            .toString(),
    )
}

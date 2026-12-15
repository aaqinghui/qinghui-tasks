package com.qinghui.tasks.commands

import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.repeatOccurrence
import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.LocalDate

class TaskCommandPlannerTest {
    @Test
    fun completingTaskBuildsAnEditFromTheCurrentRow() {
        val task = Task(title = "提醒任务", dueDate = "2026-11-17", dueTime = "09:00")

        val batch = planTaskCompletion(task, listOf(task))

        assertEquals(1, batch.count)
        assertTrue(batch.edits.single().after.completed)
    }

    @Test
    fun completingRepeatOccurrenceUpdatesTheCurrentSeries() {
        val series = repeatSeries()
        val occurrence = requireNotNull(series.repeatOccurrence(LocalDate.parse("2026-11-18")))

        val batch = planTaskCompletion(occurrence, listOf(series))

        assertEquals(1, batch.count)
        val updated = batch.edits.single().after
        assertEquals(series.id, updated.id)
        assertTrue(requireNotNull(updated.repeatOccurrence(LocalDate.parse("2026-11-18"))).completed)
    }

    @Test
    fun completionKeepsNewerFieldsFromTheDatabaseRow() {
        val snapshot = Task(id = "a", title = "旧标题", note = "旧备注")
        val current = snapshot.copy(
            title = "同步后的标题",
            note = "同步后的备注",
            updatedAt = snapshot.updatedAt + 10,
        )

        val after = planTaskCompletion(snapshot, listOf(current)).edits.single().after

        assertEquals("同步后的标题", after.title)
        assertEquals("同步后的备注", after.note)
        assertTrue(after.completed)
    }

    @Test
    fun completionDoesNotReverseOrTouchAnAlreadyReachedTargetState() {
        val snapshot = Task(id = "a", title = "A", completed = false)
        assertEquals(0, planTaskCompletion(snapshot, listOf(snapshot.copy(completed = true))).count)
        assertEquals(
            0,
            planTaskCompletion(snapshot.copy(completed = true), listOf(snapshot.copy(completed = false))).count,
        )
        assertEquals(0, planTaskCompletion(snapshot, listOf(snapshot.copy(deleted = true))).count)
    }

    @Test
    fun undoCompletionUsesTheCurrentRowAndRefusesAVersionMismatch() {
        val current = Task(
            id = "a",
            title = "并发编辑后的标题",
            note = "并发编辑后的备注",
            completed = true,
            localVersion = 4,
        )

        val applied = planCompletionUndo(current, listOf(current))
        assertEquals(1, applied.count)
        val after = applied.edits.single().after
        assertFalse(after.completed)
        assertEquals("并发编辑后的标题", after.title)
        assertEquals("并发编辑后的备注", after.note)

        val staleReceipt = current.copy(localVersion = 3)
        assertEquals(0, planCompletionUndo(staleReceipt, listOf(current)).count)
        val alreadyUndone = current.copy(completed = false)
        assertEquals(0, planCompletionUndo(alreadyUndone, listOf(alreadyUndone)).count)
    }

    @Test
    fun undoRepeatOccurrenceClearsOnlyTheCompletedInstance() {
        val series = repeatSeries()
            .withRepeatInstanceCompletion("2026-11-18", true)
            .copy(localVersion = 7)
        val occurrence = requireNotNull(series.repeatOccurrence(LocalDate.parse("2026-11-18")))

        val applied = planCompletionUndo(occurrence, listOf(series))

        assertEquals(1, applied.count)
        val updated = applied.edits.single().after
        val instances = JSONObject(updated.repeatJson).getJSONObject("instances")
        assertFalse(instances.getJSONObject("2026-11-18").getBoolean("completed"))
        assertEquals(series.id, updated.id)

        val staleReceipt = occurrence.copy(localVersion = 6)
        assertEquals(0, planCompletionUndo(staleReceipt, listOf(series)).count)
    }

    @Test
    fun skipRepeatOccurrenceExcludesOnlySelectedDate() {
        val series = repeatSeries()
        val occurrence = requireNotNull(series.repeatOccurrence(LocalDate.parse("2026-11-18")))

        val edit = planSkipRepeatOccurrence(occurrence, listOf(series)).edits.single()

        val repeat = JSONObject(edit.after.repeatJson)
        assertEquals("2026-11-18", repeat.getJSONArray("excludeDates").getString(0))
        assertEquals(series.id, edit.after.id)
    }

    @Test
    fun skippingFromAStaleViewPreservesOtherRecentSeriesEdits() {
        val series = repeatSeries()
        val occurrence = requireNotNull(series.repeatOccurrence(LocalDate.parse("2026-11-18")))
        val current = series.copy(title = "同步后的名称", note = "同步后的描述")
            .withRepeatInstanceCompletion("2026-11-19", true).copy(localVersion = 8)

        val edit = planSkipRepeatOccurrence(occurrence, listOf(current)).edits.single()

        assertEquals(current, edit.before)
        assertEquals("同步后的名称", edit.after.title)
        assertEquals("同步后的描述", edit.after.note)
        assertEquals(8L, edit.after.localVersion)
        assertFalse(edit.after.deleted)
        assertTrue(requireNotNull(edit.after.repeatOccurrence(LocalDate.parse("2026-11-19"))).completed)
        assertNull(edit.after.repeatOccurrence(LocalDate.parse("2026-11-18")))
    }

    @Test
    fun staleOccurrenceCannotReviveDeletedSeriesOrChangeAReplacementRule() {
        val series = repeatSeries()
        val occurrence = requireNotNull(series.repeatOccurrence(LocalDate.parse("2026-11-18")))
        val tombstone = series.copy(deleted = true)
        val noRepeat = series.copy(repeatJson = "")
        val alreadySkipped = series.withRepeatInstanceSkipped("2026-11-18")
        listOf(tombstone, noRepeat, alreadySkipped).forEach {
            assertTrue(planSkipRepeatOccurrence(occurrence, listOf(it)).edits.isEmpty())
        }
    }

    @Test
    fun deletingUsingAnExistingProviderKeepsItsMessage() {
        val series = repeatSeries().copy(baselineJson = "{}")

        assertEquals("已标记删除，下次同步时会从云端清单移除", taskDeletionMessage(series, preserveDeleted = false))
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

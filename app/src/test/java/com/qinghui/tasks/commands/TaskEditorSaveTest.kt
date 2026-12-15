package com.qinghui.tasks.commands

import com.qinghui.tasks.data.Task
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test

class TaskEditorSaveTest {
    private val opened = Task(id = "task", title = "开会", dueDate = "2027-01-12", dueTime = "15:00")

    @Test
    fun savingNotePreservesCompletionFromNotification() {
        val current = opened.withCompletion(true).copy(localVersion = 2, serverVersion = 3)
        val saved = planTaskEditorSave(opened, opened.copy(note = "新备注"), listOf(current)).edits.single().after

        assertEquals("新备注", saved.note)
        assertTrue(saved.completed)
        assertEquals(current.completedAt, saved.completedAt)
        assertEquals(current.serverVersion, saved.serverVersion)
    }

    @Test
    fun competingEditsToSameFieldAreNotOverwritten() {
        assertThrows(IllegalStateException::class.java) {
            planTaskEditorSave(opened, opened.copy(title = "草稿标题"), listOf(opened.copy(title = "新标题")))
        }
        assertThrows(IllegalStateException::class.java) {
            planTaskEditorSave(opened, opened.copy(note = "草稿"), listOf(opened.copy(deleted = true)))
        }
    }

    @Test
    fun noteOnlyEditKeepsAlarmsButMovingOrCompletingChangesPlan() {
        assertFalse(editorChangesReminderPlan(opened, opened.copy(note = "更新"), null))
        assertTrue(editorChangesReminderPlan(opened, opened.copy(dueTime = "16:00"), null))
        assertTrue(editorChangesReminderPlan(opened, opened.withCompletion(true), null))
    }

    @Test
    fun concurrentProjectMovesCannotMixProjectScopedFields() {
        val moved = opened.copy(projectId = "other")
        for (changed in listOf(opened.copy(tagIdsJson = """["private"]"""), opened.copy(kanbanStatus = "custom"))) {
            assertThrows(IllegalStateException::class.java) { planTaskEditorSave(opened, changed, listOf(moved)) }
            assertThrows(IllegalStateException::class.java) { planTaskEditorSave(opened, moved, listOf(changed)) }
        }
        val edited = opened.copy(note = "保留")
        assertEquals(moved.copy(note = "保留"), planTaskEditorSave(opened, edited, listOf(moved)).edits.single().after)
    }
}

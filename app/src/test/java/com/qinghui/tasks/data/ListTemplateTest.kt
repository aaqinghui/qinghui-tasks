package com.qinghui.tasks.data

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Test
import java.time.LocalDate

class ListTemplateTest {
    @Test
    fun templateRoundTripKeepsHierarchyOffsetsTimesAndChecklistWithFreshIds() {
        val parent = Task(
            id = "parent", title = "父任务", completed = true, note = "备注", priority = TaskPriority.HIGH,
            dueDate = "2026-11-25", dueTime = "09:15", endDate = "2026-11-27", endTime = "10:30",
            deadlineDate = "2026-11-24", reminderTimesJson = """["08:00"]""",
            checklistItemsJson = TaskChecklistItems.encode(listOf(TaskChecklistItem("check", "留发票", true))),
        )
        val child = Task(id = "child", title = "检查", parentId = parent.id)
        val template = captureListTemplate("模板", listOf(child, parent), LocalDate.parse("2026-11-26")).toJson().toListTemplate()
        val base = LocalDate.parse("2026-12-01")
        val first = template.instantiate("first", base)
        val second = template.instantiate("second", base)
        assertEquals(listOf("父任务", "检查"), first.map { it.title })
        assertEquals(first[0].id, first[1].parentId)
        assertEquals("2026-11-30", first[0].dueDate)
        assertEquals("2026-12-02", first[0].endDate)
        assertEquals("2026-11-29", first[0].deadlineDate)
        assertEquals("09:15", first[0].dueTime)
        assertEquals("10:30", first[0].endTime)
        assertEquals("""["08:00"]""", first[0].reminderTimesJson)
        assertEquals("留发票", first[0].checklistItems.single().title)
        assertFalse(first[0].checklistItems.single().completed)
        assertFalse(first[0].completed)
        assertNotEquals("check", first[0].checklistItems.single().id)
        assertNotEquals(first[0].id, second[0].id)
    }
    @Test
    fun portableBackupRoundTripsPlanningObjectsWithoutServerVersions() {
        val dayPlan = BackupOrganizerEntry("dayPlan", "2026-11-26",
            dayPlanJson(listOf(DayPlanItem("first"), DayPlanItem("series", "2026-11-26"))).toString())
        val template = BackupOrganizerEntry("listTemplate", "template",
            captureListTemplate("验收模板", listOf(Task(title = "检查")), LocalDate.parse("2026-11-26")).toJson().toString())
        val columns = BackupOrganizerEntry("boardColumns", "list",
            listOf(TaskKanbanStatus("waiting__review", "等审核", "#4772FA", sort = 20)).boardData().toString())
        val entries = listOf(dayPlan, template, columns)
        val bytes = TaskBackup.encode(emptyList(), emptyList(), emptyList(), emptyList(), emptyList(), organizer = entries)
        assertEquals(entries, TaskBackup.decode(bytes).organizer)
    }
}

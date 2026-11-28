package com.qinghui.tasks.data

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.json.JSONArray
import org.json.JSONObject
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
        val root = JSONObject(bytes.toString(Charsets.UTF_8))
        assertEquals(3, root.getJSONArray("organizer").length())
        assertEquals(1, root.getJSONArray("dayPlans").length())
        assertEquals(1, root.getJSONArray("listTemplates").length())
        assertEquals(1, root.getJSONArray("boardColumns").length())
    }

    @Test
    fun backupReadsLegacyHarmonyOrganizerFields() {
        val dayPlan = JSONObject().put("id", "2026-11-26")
            .put("data", dayPlanJson(listOf(DayPlanItem("first"))))
        val template = JSONObject().put("id", "template")
            .put("data", captureListTemplate(
                "验收模板",
                listOf(Task(title = "检查")),
                LocalDate.parse("2026-11-26"),
            ).toJson())
        val board = JSONObject().put("id", "list")
            .put("data", JSONObject().put("columns", JSONArray()))
        val root = JSONObject()
            .put("format", "qinghui.tasks.backup")
            .put("version", 1)
            .put("exportedAt", "2026-11-26T00:00:00Z")
            .put("tasks", JSONArray())
            .put("categories", JSONArray())
            .put("projects", JSONArray())
            .put("dayPlans", JSONArray().put(dayPlan))
            .put("listTemplates", JSONArray().put(template))
            .put("boardColumns", JSONArray().put(board))
        val organizer = TaskBackup.decode(root.toString().toByteArray()).organizer
        assertTrue(organizer.any { it.kind == "dayPlan" && it.id == "2026-11-26" })
        assertTrue(organizer.any { it.kind == "listTemplate" && it.id == "template" })
        assertTrue(organizer.any { it.kind == "boardColumns" && it.id == "list" })
    }

    @Test
    fun projectAndTagOrganizerPayloadsCarryPresentationAndTombstoneState() {
        val project = TaskProject("list", "阅读", "#123456", archived = true)
        val projectData = organizerProjectData(project)
        assertEquals("#123456", projectData.getString("color"))
        assertTrue(projectData.getBoolean("archived"))

        val tag = ProjectTag("tag", "发票", "#654321")
        val deleted = tag.organizerData("inbox", deleted = true)
        assertTrue(deleted.getBoolean("deleted"))
        assertEquals("inbox", deleted.getString("projectId"))
    }
}

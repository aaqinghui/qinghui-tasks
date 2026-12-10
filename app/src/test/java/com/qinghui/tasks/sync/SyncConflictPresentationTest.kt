package com.qinghui.tasks.sync

import com.qinghui.tasks.data.ProjectTag
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskCategory
import com.qinghui.tasks.data.TaskKanbanStatus
import com.qinghui.tasks.data.TaskPriority
import com.qinghui.tasks.data.TaskProject
import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class SyncConflictPresentationTest {
    @Test
    fun comparesFieldsUsingSharedPolicyOrderAndTagNames() {
        val remote = JSONObject()
            .put("id", "task-1")
            .put("title", "服务器标题")
            .put("note", "服务器备注")
            .put("dueDate", "2026-01-02")
            .put("priority", "low")
            .put("completed", true)
            .put("version", 2)
            .put("updatedBy", "device-b")
            .put("tagIds", JSONArray().put("tag-b"))
        val task = Task(
            id = "task-1",
            title = "手机标题",
            note = "手机备注",
            dueDate = "2026-01-01",
            tagIdsJson = """["tag-a"]""",
            priority = TaskPriority.HIGH,
            httpConflictRemoteJson = remote.toString(),
            serverVersion = 2,
        )
        val projects = listOf(
            TaskProject(
                id = "inbox",
                name = "收集箱",
                color = "#4772FA",
                tags = listOf(
                    ProjectTag(id = "tag-a", name = "工作"),
                    ProjectTag(id = "tag-b", name = "生活"),
                ),
            ),
        )

        val rows = syncConflictRows(task, projects).associateBy { it.label }

        assertEquals("手机标题", rows.getValue("标题").local)
        assertEquals("服务器标题", rows.getValue("标题").remote)
        assertEquals("高", rows.getValue("优先级").local)
        assertEquals("低", rows.getValue("优先级").remote)
        assertEquals("工作", rows.getValue("标签").local)
        assertEquals("生活", rows.getValue("标签").remote)
        assertTrue("完成状态" in rows)
    }

    @Test
    fun remoteDeletionIsShownWithoutParsingAPartialEntity() {
        val task = Task(
            id = "task-1",
            title = "手机标题",
            httpConflictRemoteDeleted = true,
        )

        val rows = syncConflictRows(task, emptyList())

        assertEquals(listOf("任务状态"), rows.map { it.label })
        assertEquals("服务器已删除", rows.single().remote)
    }

    @Test
    fun comparesProjectCategoryScheduleLinkPinRepeatAndBoardStatus() {
        val remote = JSONObject()
            .put("id", "task-1")
            .put("title", "任务")
            .put("projectId", "inbox")
            .put("categoryId", "life")
            .put("endDate", "2026-01-04")
            .put("endTime", "11:00")
            .put("url", "https://remote.example")
            .put("pinned", false)
            .put("repeat", JSONObject().put("enabled", true).put("type", "weekly").put("interval", 2))
            .put("kanbanColumnId", "inbox__done")
            .put("version", 2)
        val task = Task(
            id = "task-1",
            title = "任务",
            projectId = "work",
            categoryId = "work-category",
            endDate = "2026-01-03",
            endTime = "10:00",
            url = "https://local.example",
            pinned = true,
            repeatJson = """{"enabled":true,"type":"daily","interval":1}""",
            kanbanStatus = "doing",
            httpConflictRemoteJson = remote.toString(),
            serverVersion = 2,
        )
        val projects = listOf(
            TaskProject(id = "inbox", name = "收集箱", color = "#4772FA"),
            TaskProject(id = "work", name = "工作清单", color = "#336699"),
        )
        val categories = listOf(
            TaskCategory(id = "life", name = "生活", color = "#27AE60"),
            TaskCategory(id = "work-category", name = "工作", color = "#E67E22"),
        )
        val statuses = listOf(
            TaskKanbanStatus(id = "doing", name = "进行中", color = "#4772FA", sort = 0),
            TaskKanbanStatus(id = "done", name = "已完成", color = "#27AE60", sort = 1),
        )

        val rows = syncConflictRows(task, projects, categories, statuses).associateBy { it.label }

        assertEquals("工作清单", rows.getValue("清单").local)
        assertEquals("收集箱", rows.getValue("清单").remote)
        assertEquals("工作", rows.getValue("分类").local)
        assertEquals("生活", rows.getValue("分类").remote)
        assertEquals("2026-01-03 10:00", rows.getValue("结束时间").local)
        assertEquals("2026-01-04 11:00", rows.getValue("结束时间").remote)
        assertEquals("https://local.example", rows.getValue("链接").local)
        assertEquals("已置顶", rows.getValue("置顶").local)
        assertEquals("未置顶", rows.getValue("置顶").remote)
        assertEquals("每天", rows.getValue("重复").local)
        assertEquals("每 2 周", rows.getValue("重复").remote)
        assertEquals("进行中", rows.getValue("看板状态").local)
        assertEquals("已完成", rows.getValue("看板状态").remote)
    }
}

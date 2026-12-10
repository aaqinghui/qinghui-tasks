package com.qinghui.tasks.sync

import com.qinghui.tasks.data.ProjectTag
import com.qinghui.tasks.data.Task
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
}

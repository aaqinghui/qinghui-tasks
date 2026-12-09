package com.qinghui.tasks.agent

import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Test

class AgentToolExecutorTest {
    private fun executor(
        store: InMemoryAgentToolStore = InMemoryAgentToolStore(),
        clock: () -> Long = { 1_800_000_000_000L },
    ): Pair<AgentToolExecutor, InMemoryAgentToolStore> =
        AgentToolExecutor(store, clock) to store

    private fun createArgs(
        title: String = "交周报",
        projectId: String = "work",
        categoryId: String? = "work",
        dueTime: String? = "15:00",
        reminderTimes: List<String>? = null,
    ): Map<String, Any?> = buildMap {
        put("title", title)
        put("projectId", projectId)
        if (categoryId != null) put("categoryId", categoryId)
        put("priority", "high")
        if (dueTime != null) {
            put("dueDate", "2026-12-08")
            put("dueTime", dueTime)
        }
        if (reminderTimes != null) put("reminderTimes", reminderTimes)
    }

    private fun create(
        executor: AgentToolExecutor,
        operationId: String = "create-1",
        args: Map<String, Any?> = createArgs(),
    ): AgentToolResult = runBlocking {
        executor.execute(
            AgentToolCall(
                name = "task_create",
                arguments = args,
                operationId = operationId,
                approval = AgentApproval.PREVIEW_CONFIRMED,
            ),
        )
    }

    private fun taskFrom(result: AgentToolResult): Map<*, *> {
        assertTrue("expected success, got ${result.code}: ${result.message}", result.ok)
        return result.data["task"] as Map<*, *>
    }

    @Test
    fun metadataListReturnsProjectsAndCategories() = runBlocking {
        val (executor, _) = executor()
        val result = executor.execute(AgentToolCall("metadata_list"))
        assertTrue(result.ok)
        val projects = result.data["projects"] as List<*>
        val categories = result.data["categories"] as List<*>
        assertTrue(projects.isNotEmpty())
        assertTrue(categories.isNotEmpty())
        assertEquals("inbox", (projects.first() as Map<*, *>)["id"])
    }

    @Test
    fun createUsesStartTimeAsDefaultReminder() {
        val (executor, store) = executor()
        val task = taskFrom(create(executor))
        assertEquals("work", task["projectId"])
        assertEquals("work", task["categoryId"])
        assertEquals(listOf("15:00"), task["reminderTimes"])
        assertEquals(1, store.tasks.size)
        assertEquals(AgentOperationStatus.DONE, store.operations["create-1"]?.status)
    }

    @Test
    fun createWithSameOperationIdDoesNotDuplicate() {
        val (executor, store) = executor()
        val first = taskFrom(create(executor))
        val second = taskFrom(create(executor))
        assertEquals(first["id"], second["id"])
        assertEquals(true, create(executor).data["replayed"])
        assertEquals(1, store.tasks.size)
    }

    @Test
    fun createRejectsUnknownProjectWithCandidates() {
        val (executor, _) = executor()
        val result = create(executor, args = createArgs(projectId = "missing"))
        assertFalse(result.ok)
        assertEquals("PROJECT_NOT_FOUND", result.code)
        val projects = result.details["projects"] as List<*>
        assertTrue(projects.isNotEmpty())
    }

    @Test
    fun createRejectsUnknownCategory() {
        val (executor, _) = executor()
        val result = create(executor, args = createArgs(categoryId = "missing"))
        assertFalse(result.ok)
        assertEquals("CATEGORY_NOT_FOUND", result.code)
    }

    @Test
    fun createRequiresPreviewConfirmation() {
        val (executor, _) = executor()
        val result = runBlocking {
            executor.execute(
                AgentToolCall(
                    name = "task_create",
                    arguments = createArgs(),
                    operationId = "create-1",
                    approval = AgentApproval.NONE,
                ),
            )
        }
        assertFalse(result.ok)
        assertEquals("APPROVAL_REQUIRED", result.code)
    }

    @Test
    fun updateRequiresCurrentVersion() {
        val (executor, _) = executor()
        val task = taskFrom(create(executor))
        val result = runBlocking {
            executor.execute(
                AgentToolCall(
                    name = "task_update",
                    arguments = mapOf(
                        "taskId" to task["id"],
                        "expectedVersion" to 99,
                        "patch" to mapOf("title" to "新标题"),
                    ),
                    operationId = "update-1",
                    approval = AgentApproval.PREVIEW_CONFIRMED,
                ),
            )
        }
        assertFalse(result.ok)
        assertEquals("VERSION_CONFLICT", result.code)
    }

    @Test
    fun updateAppliesPatchAndIncrementsVersion() {
        val (executor, store) = executor()
        val created = taskFrom(create(executor))
        val taskId = created["id"] as String
        val result = runBlocking {
            executor.execute(
                AgentToolCall(
                    name = "task_update",
                    arguments = mapOf(
                        "taskId" to taskId,
                        "expectedVersion" to 1,
                        "patch" to mapOf(
                            "title" to "新标题",
                            "note" to "备注",
                            "dueTime" to "16:00",
                        ),
                    ),
                    operationId = "update-1",
                    approval = AgentApproval.PREVIEW_CONFIRMED,
                ),
            )
        }
        assertTrue(result.ok)
        val task = result.data["task"] as Map<*, *>
        assertEquals("新标题", task["title"])
        assertEquals("备注", task["note"])
        assertEquals("16:00", task["dueTime"])
        assertEquals(2L, task["version"])
        assertEquals(2L, store.tasks[taskId]?.version)
    }

    @Test
    fun createRejectsMismatchedLunarRepeat() {
        val (executor, _) = executor()
        val args = createArgs().toMutableMap().apply {
            put("dueDate", "2026-12-13")
            put(
                "repeat",
                mapOf(
                    "enabled" to true,
                    "type" to "yearly_lunar",
                    "lunarMonth" to 11,
                    "lunarDay" to 6,
                    "lunarLeap" to false,
                ),
            )
        }
        val result = create(executor, "create-lunar", args)
        assertFalse(result.ok)
        assertTrue(result.message.contains("不一致"))
    }

    @Test
    fun updateDateSyncsLunarRepeatAnchor() {
        val (executor, _) = executor()
        val created = taskFrom(
            create(
                executor,
                "create-lunar",
                createArgs().toMutableMap().apply {
                    put("dueDate", "2026-12-13")
                    put(
                        "repeat",
                        mapOf(
                            "enabled" to true,
                            "type" to "yearly_lunar",
                            "lunarMonth" to 11,
                            "lunarDay" to 5,
                            "lunarLeap" to false,
                        ),
                    )
                },
            ),
        )
        val result = runBlocking {
            executor.execute(
                AgentToolCall(
                    name = "task_update",
                    arguments = mapOf(
                        "taskId" to created["id"],
                        "expectedVersion" to 1,
                        "patch" to mapOf("dueDate" to "2026-12-20"),
                    ),
                    operationId = "update-lunar",
                    approval = AgentApproval.PREVIEW_CONFIRMED,
                ),
            )
        }
        assertTrue(result.ok)
        val task = result.data["task"] as Map<*, *>
        val repeat = task["repeat"] as Map<*, *>
        assertEquals(11, (repeat["lunarMonth"] as Number).toInt())
        assertEquals(12, (repeat["lunarDay"] as Number).toInt())
        assertEquals("2026-12-20", task["dueDate"])
    }

    @Test
    fun updateRejectsClearingDateOnLunarRepeat() {
        val (executor, _) = executor()
        val created = taskFrom(
            create(
                executor,
                "create-lunar",
                createArgs().toMutableMap().apply {
                    put("dueDate", "2026-12-13")
                    put(
                        "repeat",
                        mapOf(
                            "enabled" to true,
                            "type" to "yearly_lunar",
                            "lunarMonth" to 11,
                            "lunarDay" to 5,
                            "lunarLeap" to false,
                        ),
                    )
                },
            ),
        )
        val result = runBlocking {
            executor.execute(
                AgentToolCall(
                    name = "task_update",
                    arguments = mapOf(
                        "taskId" to created["id"],
                        "expectedVersion" to 1,
                        "patch" to mapOf("dueDate" to null),
                    ),
                    operationId = "update-lunar-clear",
                    approval = AgentApproval.PREVIEW_CONFIRMED,
                ),
            )
        }
        assertFalse(result.ok)
        assertTrue(result.message.contains("农历重复"))
    }

    @Test
    fun completeReconcilesWhenTaskAlreadyCompleted() {
        val (executor, store) = executor()
        val created = taskFrom(create(executor))
        val taskId = created["id"] as String
        val original = store.tasks.getValue(taskId)
        store.tasks[taskId] = original.copy(
            completed = true,
            status = "completed",
            version = original.version + 1,
        )
        val result = runBlocking {
            executor.execute(
                AgentToolCall(
                    name = "task_complete",
                    arguments = mapOf(
                        "taskId" to taskId,
                        "completed" to true,
                        "expectedVersion" to 2,
                    ),
                    operationId = "complete-1",
                    approval = AgentApproval.EXPLICIT_CONFIRMED,
                ),
            )
        }
        assertTrue(result.ok)
        assertEquals(true, result.data["reconciled"])
        assertEquals(true, (result.data["task"] as Map<*, *>)["completed"])
    }

    @Test
    fun deleteReplayReportsAlreadyDeleted() {
        val (executor, _) = executor()
        val created = taskFrom(create(executor))
        val taskId = created["id"] as String
        val args = mapOf("taskId" to taskId, "expectedVersion" to 1)
        val first = runBlocking {
            executor.execute(
                AgentToolCall(
                    name = "task_delete",
                    arguments = args,
                    operationId = "delete-1",
                    approval = AgentApproval.EXPLICIT_CONFIRMED,
                ),
            )
        }
        assertTrue(first.ok)
        assertEquals(false, first.data["alreadyDeleted"])
        val second = runBlocking {
            executor.execute(
                AgentToolCall(
                    name = "task_delete",
                    arguments = args,
                    operationId = "delete-1",
                    approval = AgentApproval.EXPLICIT_CONFIRMED,
                ),
            )
        }
        assertTrue(second.ok)
        assertEquals(true, second.data["alreadyDeleted"])
    }

    @Test
    fun moveRejectsUnknownProject() {
        val (executor, _) = executor()
        val created = taskFrom(create(executor))
        val result = runBlocking {
            executor.execute(
                AgentToolCall(
                    name = "task_move",
                    arguments = mapOf(
                        "taskId" to created["id"],
                        "projectId" to "missing",
                        "expectedVersion" to 1,
                    ),
                    operationId = "move-1",
                    approval = AgentApproval.EXPLICIT_CONFIRMED,
                ),
            )
        }
        assertFalse(result.ok)
        assertEquals("PROJECT_NOT_FOUND", result.code)
    }

    @Test
    fun taskListReportsTruncation() {
        val (executor, store) = executor()
        repeat(3) { index ->
            val args = createArgs(title = "任务$index")
            val result = create(executor, operationId = "create-$index", args = args)
            assertTrue(result.ok)
        }
        val result = runBlocking {
            executor.execute(
                AgentToolCall(
                    name = "task_list",
                    arguments = mapOf("limit" to 2),
                ),
            )
        }
        assertTrue(result.ok)
        assertEquals(2, (result.data["tasks"] as List<*>).size)
        assertEquals(true, result.data["truncated"])
        assertEquals(3, store.tasks.size)
    }

    @Test
    fun taskGetReturnsNotFound() {
        val (executor, _) = executor()
        val result = runBlocking {
            executor.execute(
                AgentToolCall("task_get", mapOf("taskId" to "task_missing")),
            )
        }
        assertFalse(result.ok)
        assertEquals("NOT_FOUND", result.code)
    }

    @Test
    fun updateRejectsUnsupportedField() {
        val (executor, _) = executor()
        val created = taskFrom(create(executor))
        val result = runBlocking {
            executor.execute(
                AgentToolCall(
                    name = "task_update",
                    arguments = mapOf(
                        "taskId" to created["id"],
                        "expectedVersion" to 1,
                        "patch" to mapOf("status" to "completed"),
                    ),
                    operationId = "update-unsupported",
                    approval = AgentApproval.PREVIEW_CONFIRMED,
                ),
            )
        }
        assertFalse(result.ok)
        assertEquals("INVALID_ARGUMENT", result.code)
    }

    @Test
    fun operationRequiresId() {
        val (executor, _) = executor()
        val result = runBlocking {
            executor.execute(
                AgentToolCall(
                    name = "task_create",
                    arguments = createArgs(),
                    operationId = " ",
                    approval = AgentApproval.PREVIEW_CONFIRMED,
                ),
            )
        }
        assertFalse(result.ok)
        assertEquals("INVALID_ARGUMENT", result.code)
        assertNotNull(result.message)
    }
}

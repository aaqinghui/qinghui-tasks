package com.qinghui.tasks.agent

import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * Locks the Agent tool contract: result shapes, approval gating, operation idempotency,
 * read-only external events, and batch partial success.
 *
 * The Harmony suite (AgentToolExecutor.test.ets) covers the same behaviors. When tool
 * semantics change, update both suites so the platforms cannot drift silently.
 */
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
    fun metadataRequiresExplicitConfirmationBeforeValidation() {
        val (executor, _) = executor()
        for (tool in listOf("project_update", "category_delete", "tag_delete", "filter_delete")) {
            val result = runBlocking {
                executor.execute(AgentToolCall(name = tool, arguments = emptyMap(), operationId = tool,
                    approval = AgentApproval.PREVIEW_CONFIRMED))
            }
            assertEquals(tool, "APPROVAL_REQUIRED", result.code)
        }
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

    @Test
    fun createPersistsChecklistParentKanbanAndSortOrder() {
        val (executor, _) = executor()
        val parent = taskFrom(create(executor, "create-parent", createArgs(title = "父任务")))
        val args = createArgs(title = "子任务").toMutableMap().apply {
            put("parentId", parent["id"])
            put(
                "checklistItems",
                listOf(
                    mapOf("title" to "准备材料"),
                    mapOf("id" to "custom-1", "title" to "发送邮件", "completed" to true),
                ),
            )
            put("kanbanStatus", "  doing  ")
            put("sortOrder", 42)
        }
        val task = taskFrom(create(executor, "create-child", args))
        assertEquals(parent["id"], task["parentId"])
        assertEquals("doing", task["kanbanStatus"])
        assertEquals("doing", task["kanbanColumnId"])
        assertEquals(42, (task["sortOrder"] as Number).toInt())
        val checklist = task["checklistItems"] as List<*>
        assertEquals(2, checklist.size)
        val first = checklist[0] as Map<*, *>
        val second = checklist[1] as Map<*, *>
        assertTrue((first["id"] as String).isNotBlank())
        assertEquals("准备材料", first["title"])
        assertEquals(false, first["completed"])
        assertEquals("custom-1", second["id"])
        assertEquals(true, second["completed"])
    }

    @Test
    fun updateReplacesAndClearsChecklistItems() {
        val (executor, _) = executor()
        val created = taskFrom(
            create(
                executor,
                "create-checklist",
                createArgs().toMutableMap().apply {
                    put("checklistItems", listOf(mapOf("title" to "第一项")))
                },
            ),
        )
        val taskId = created["id"] as String
        val replaced = runBlocking {
            executor.execute(
                AgentToolCall(
                    name = "task_update",
                    arguments = mapOf(
                        "taskId" to taskId,
                        "expectedVersion" to 1,
                        "patch" to mapOf(
                            "checklistItems" to listOf(
                                mapOf("title" to "第二项"),
                                mapOf("title" to "第三项", "completed" to true),
                            ),
                        ),
                    ),
                    operationId = "update-checklist",
                    approval = AgentApproval.PREVIEW_CONFIRMED,
                ),
            )
        }
        assertTrue(replaced.ok)
        assertEquals(2, ((replaced.data["task"] as Map<*, *>)["checklistItems"] as List<*>).size)
        val cleared = runBlocking {
            executor.execute(
                AgentToolCall(
                    name = "task_update",
                    arguments = mapOf(
                        "taskId" to taskId,
                        "expectedVersion" to 2,
                        "patch" to mapOf("checklistItems" to emptyList<Any>()),
                    ),
                    operationId = "update-checklist-clear",
                    approval = AgentApproval.PREVIEW_CONFIRMED,
                ),
            )
        }
        assertTrue(cleared.ok)
        assertEquals(0, ((cleared.data["task"] as Map<*, *>)["checklistItems"] as List<*>).size)
    }

    @Test
    fun checklistValidationRejectsDuplicatesLimitsAndBlankTitles() {
        val (executor, _) = executor()
        val duplicateIds = create(
            executor,
            "create-duplicate",
            createArgs().toMutableMap().apply {
                put(
                    "checklistItems",
                    listOf(
                        mapOf("id" to "same", "title" to "一"),
                        mapOf("id" to "same", "title" to "二"),
                    ),
                )
            },
        )
        assertFalse(duplicateIds.ok)
        assertEquals("INVALID_ARGUMENT", duplicateIds.code)

        val tooMany = create(
            executor,
            "create-too-many",
            createArgs().toMutableMap().apply {
                put("checklistItems", (0 until 101).map { mapOf("title" to "项$it") })
            },
        )
        assertFalse(tooMany.ok)
        assertEquals("INVALID_ARGUMENT", tooMany.code)

        val blankTitle = create(
            executor,
            "create-blank",
            createArgs().toMutableMap().apply {
                put("checklistItems", listOf(mapOf("title" to "   ")))
            },
        )
        assertFalse(blankTitle.ok)
        assertEquals("INVALID_ARGUMENT", blankTitle.code)

        val longTitle = create(
            executor,
            "create-long",
            createArgs().toMutableMap().apply {
                put("checklistItems", listOf(mapOf("title" to "长".repeat(501))))
            },
        )
        assertFalse(longTitle.ok)
        assertEquals("INVALID_ARGUMENT", longTitle.code)
    }

    @Test
    fun parentMustExistAndRejectCycles() {
        val (executor, _) = executor()
        val missing = create(
            executor,
            "create-missing-parent",
            createArgs(title = "无父任务").toMutableMap().apply { put("parentId", "task_missing") },
        )
        assertFalse(missing.ok)
        assertEquals("PARENT_NOT_FOUND", missing.code)

        val first = taskFrom(create(executor, "create-a", createArgs(title = "A")))
        val second = taskFrom(create(executor, "create-b", createArgs(title = "B")))
        val firstId = first["id"] as String
        val secondId = second["id"] as String

        val selfParent = runBlocking {
            executor.execute(
                AgentToolCall(
                    name = "task_update",
                    arguments = mapOf(
                        "taskId" to firstId,
                        "expectedVersion" to 1,
                        "patch" to mapOf("parentId" to firstId),
                    ),
                    operationId = "update-self-parent",
                    approval = AgentApproval.PREVIEW_CONFIRMED,
                ),
            )
        }
        assertFalse(selfParent.ok)
        assertEquals("INVALID_ARGUMENT", selfParent.code)

        val linkSecond = runBlocking {
            executor.execute(
                AgentToolCall(
                    name = "task_update",
                    arguments = mapOf(
                        "taskId" to secondId,
                        "expectedVersion" to 1,
                        "patch" to mapOf("parentId" to firstId),
                    ),
                    operationId = "update-link-second",
                    approval = AgentApproval.PREVIEW_CONFIRMED,
                ),
            )
        }
        assertTrue(linkSecond.ok)

        val cycle = runBlocking {
            executor.execute(
                AgentToolCall(
                    name = "task_update",
                    arguments = mapOf(
                        "taskId" to firstId,
                        "expectedVersion" to 1,
                        "patch" to mapOf("parentId" to secondId),
                    ),
                    operationId = "update-cycle",
                    approval = AgentApproval.PREVIEW_CONFIRMED,
                ),
            )
        }
        assertFalse(cycle.ok)
        assertEquals("INVALID_ARGUMENT", cycle.code)
        assertTrue(cycle.message.contains("循环"))
    }

    @Test
    fun kanbanStatusAndSortOrderValidation() {
        val (executor, _) = executor()
        val created = taskFrom(create(executor))
        val taskId = created["id"] as String
        val tooLong = runBlocking {
            executor.execute(
                AgentToolCall(
                    name = "task_update",
                    arguments = mapOf(
                        "taskId" to taskId,
                        "expectedVersion" to 1,
                        "patch" to mapOf("kanbanStatus" to "x".repeat(65)),
                    ),
                    operationId = "update-kanban-long",
                    approval = AgentApproval.PREVIEW_CONFIRMED,
                ),
            )
        }
        assertFalse(tooLong.ok)
        assertEquals("INVALID_ARGUMENT", tooLong.code)

        val unknown = runBlocking {
            executor.execute(
                AgentToolCall(
                    name = "task_update",
                    arguments = mapOf(
                        "taskId" to taskId,
                        "expectedVersion" to 1,
                        "patch" to mapOf("kanbanStatus" to "missing-column"),
                    ),
                    operationId = "update-kanban-unknown",
                    approval = AgentApproval.PREVIEW_CONFIRMED,
                ),
            )
        }
        assertFalse(unknown.ok)
        assertEquals("INVALID_ARGUMENT", unknown.code)

        val negative = runBlocking {
            executor.execute(
                AgentToolCall(
                    name = "task_update",
                    arguments = mapOf(
                        "taskId" to taskId,
                        "expectedVersion" to 1,
                        "patch" to mapOf("sortOrder" to -1),
                    ),
                    operationId = "update-sort-negative",
                    approval = AgentApproval.PREVIEW_CONFIRMED,
                ),
            )
        }
        assertFalse(negative.ok)
        assertEquals("INVALID_ARGUMENT", negative.code)

        val applied = runBlocking {
            executor.execute(
                AgentToolCall(
                    name = "task_update",
                    arguments = mapOf(
                        "taskId" to taskId,
                        "expectedVersion" to 1,
                        "patch" to mapOf("kanbanStatus" to "done", "sortOrder" to 7),
                    ),
                    operationId = "update-kanban-sort",
                    approval = AgentApproval.PREVIEW_CONFIRMED,
                ),
            )
        }
        assertTrue(applied.ok)
        val task = applied.data["task"] as Map<*, *>
        assertEquals("done", task["kanbanStatus"])
        assertEquals("done", task["kanbanColumnId"])
        assertEquals(7, (task["sortOrder"] as Number).toInt())

        val cleared = runBlocking {
            executor.execute(
                AgentToolCall(
                    name = "task_update",
                    arguments = mapOf(
                        "taskId" to taskId,
                        "expectedVersion" to 2,
                        "patch" to mapOf("kanbanStatus" to ""),
                    ),
                    operationId = "update-kanban-clear",
                    approval = AgentApproval.PREVIEW_CONFIRMED,
                ),
            )
        }
        assertTrue(cleared.ok)
        assertEquals("", (cleared.data["task"] as Map<*, *>)["kanbanStatus"])
        assertEquals(null, (cleared.data["task"] as Map<*, *>)["kanbanColumnId"])
    }

    @Test
    fun taskListSearchesChecklistUrlTagsProjectAndKanban() = runBlocking {
        val (executor, _) = executor()
        val args = createArgs(title = "普通标题").toMutableMap().apply {
            put("url", "https://example.com/report")
            put("checklistItems", listOf(mapOf("title" to "检查发票")))
            put("tagNames", listOf("紧急"))
            put("kanbanStatus", "review")
        }
        assertTrue(create(executor, "create-search", args).ok)

        suspend fun count(query: String): Int {
            val result = executor.execute(AgentToolCall("task_list", mapOf("query" to query)))
            assertTrue(result.ok)
            return (result.data["tasks"] as List<*>).size
        }

        assertEquals(1, count("发票"))
        assertEquals(1, count("report"))
        assertEquals(1, count("紧急"))
        assertEquals(1, count("review"))
        assertEquals(1, count("工作"))
    }

    @Test
    fun taskTimeFieldsStayConsistent() = runBlocking {
        val (executor, _) = executor()
        val created = executor.execute(
            AgentToolCall(
                name = "task_create",
                arguments = mapOf(
                    "title" to "时区任务",
                    "dueDate" to "2026-12-08",
                    "timezone" to "Asia/Tokyo",
                ),
                operationId = "create-time-fields",
                approval = AgentApproval.PREVIEW_CONFIRMED,
            ),
        )
        assertTrue(created.ok)
        val task = created.data["task"] as Map<*, *>
        assertEquals("Asia/Tokyo", task["timezone"])
        assertEquals(true, task["allDay"])

        val taskId = task["id"] as String
        val expectedVersion = (task["version"] as Number).toLong()
        val updated = executor.execute(
            AgentToolCall(
                name = "task_update",
                arguments = mapOf(
                    "taskId" to taskId,
                    "expectedVersion" to expectedVersion,
                    "patch" to mapOf("dueTime" to "09:30"),
                ),
                operationId = "update-time-fields",
                approval = AgentApproval.PREVIEW_CONFIRMED,
            ),
        )
        assertTrue(updated.ok)
        val updatedTask = updated.data["task"] as Map<*, *>
        assertEquals("Asia/Tokyo", updatedTask["timezone"])
        assertEquals(false, updatedTask["allDay"])
        assertEquals("09:30", updatedTask["dueTime"])
    }

    @Test
    fun taskRejectsInvalidTimeZone() = runBlocking {
        val (executor, _) = executor()
        val result = executor.execute(
            AgentToolCall(
                name = "task_create",
                arguments = mapOf("title" to "非法时区", "timezone" to "Mars/Base"),
                operationId = "create-bad-timezone",
                approval = AgentApproval.PREVIEW_CONFIRMED,
            ),
        )
        assertFalse(result.ok)
        assertEquals("INVALID_ARGUMENT", result.code)
    }

    private fun tool(
        executor: AgentToolExecutor,
        name: String,
        args: Map<String, Any?>,
        operationId: String,
        approval: AgentApproval = AgentApproval.EXPLICIT_CONFIRMED,
    ): AgentToolResult = runBlocking {
        executor.execute(AgentToolCall(name, args, operationId, approval))
    }

    private fun deletedTask(
        executor: AgentToolExecutor,
        operationId: String = "trash-create",
    ): Map<*, *> {
        val created = taskFrom(create(executor, operationId))
        val result = tool(
            executor,
            "task_delete",
            mapOf("taskId" to created["id"], "expectedVersion" to created["version"]),
            "$operationId-delete",
        )
        assertTrue("delete failed: ${result.code}", result.ok)
        return created
    }

    @Test
    fun deletedListRestoreAndPurge() {
        val (executor, _) = executor()
        val created = deletedTask(executor)
        val taskId = created["id"] as String

        val listed = tool(executor, "task_list", mapOf("status" to "deleted"), "list-trash")
        assertTrue(listed.ok)
        assertEquals(1, (listed.data["tasks"] as List<*>).size)

        val hidden = tool(executor, "task_get", mapOf("taskId" to taskId), "get-hidden")
        assertFalse(hidden.ok)
        assertEquals("NOT_FOUND", hidden.code)

        val visible = tool(
            executor,
            "task_get",
            mapOf("taskId" to taskId, "includeDeleted" to true),
            "get-trash",
        )
        assertTrue(visible.ok)
        assertEquals(true, (visible.data as Map<*, *>)["deleted"])

        val restored = tool(
            executor,
            "task_restore",
            mapOf("taskId" to taskId, "expectedVersion" to 2),
            "restore-1",
        )
        assertTrue(restored.ok)
        assertEquals(false, (restored.data["task"] as Map<*, *>)["deleted"])

        val trashAfter = tool(executor, "task_list", mapOf("status" to "deleted"), "list-trash-2")
        assertEquals(0, (trashAfter.data["tasks"] as List<*>).size)

        val replay = tool(
            executor,
            "task_restore",
            mapOf("taskId" to taskId, "expectedVersion" to 2),
            "restore-1",
        )
        assertTrue(replay.ok)

        val deletedAgain = tool(
            executor,
            "task_delete",
            mapOf("taskId" to taskId, "expectedVersion" to 3),
            "delete-again",
        )
        assertTrue(deletedAgain.ok)
        val purged = tool(
            executor,
            "task_purge",
            mapOf("taskId" to taskId, "expectedVersion" to 4),
            "purge-1",
        )
        assertTrue(purged.ok)
        assertEquals(true, purged.data["purged"])
        val trashEmpty = tool(executor, "task_list", mapOf("status" to "deleted"), "list-trash-3")
        assertEquals(0, (trashEmpty.data["tasks"] as List<*>).size)
    }

    @Test
    fun restoreRejectsStaleVersion() {
        val (executor, _) = executor()
        val created = deletedTask(executor, "stale-create")
        val result = tool(
            executor,
            "task_restore",
            mapOf("taskId" to created["id"], "expectedVersion" to 1),
            "restore-stale",
        )
        assertFalse(result.ok)
        assertEquals("VERSION_CONFLICT", result.code)
    }

    @Test
    fun batchRescheduleAllowsPartialSuccessAndReplays() {
        val (executor, _) = executor()
        val first = taskFrom(create(executor, "batch-a", createArgs(title = "A")))
        val second = taskFrom(create(executor, "batch-b", createArgs(title = "B")))
        val stale = taskFrom(create(executor, "batch-c", createArgs(title = "C")))
        val bumped = tool(
            executor,
            "task_update",
            mapOf(
                "taskId" to stale["id"],
                "expectedVersion" to 1,
                "patch" to mapOf("title" to "C2"),
            ),
            "batch-bump",
            AgentApproval.PREVIEW_CONFIRMED,
        )
        assertTrue(bumped.ok)

        val args = mapOf(
            "tasks" to listOf(
                mapOf("taskId" to first["id"], "expectedVersion" to 1),
                mapOf("taskId" to second["id"], "expectedVersion" to 1),
                mapOf("taskId" to stale["id"], "expectedVersion" to 1),
            ),
            "dueDate" to "2026-12-20",
            "dueTime" to "09:00",
        )
        val result = tool(executor, "task_batch_reschedule", args, "batch-reschedule")
        assertTrue(result.ok)
        assertEquals(2, (result.data["updated"] as List<*>).size)
        assertEquals(1, (result.data["failed"] as List<*>).size)
        val failure = (result.data["failed"] as List<*>).first() as Map<*, *>
        assertEquals("VERSION_CONFLICT", failure["code"])

        val replay = tool(executor, "task_batch_reschedule", args, "batch-reschedule")
        assertTrue(replay.ok)
        assertEquals(2, (replay.data["updated"] as List<*>).size)
    }

    @Test
    fun batchMoveMovesEveryFreshTask() {
        val (executor, store) = executor()
        val first = taskFrom(create(executor, "move-a", createArgs(title = "A")))
        val second = taskFrom(create(executor, "move-b", createArgs(title = "B")))
        val result = tool(
            executor,
            "task_batch_move",
            mapOf(
                "tasks" to listOf(
                    mapOf("taskId" to first["id"], "expectedVersion" to 1),
                    mapOf("taskId" to second["id"], "expectedVersion" to 1),
                ),
                "projectId" to "inbox",
            ),
            "batch-move",
        )
        assertTrue(result.ok)
        assertEquals(2, (result.data["updated"] as List<*>).size)
        assertEquals("inbox", store.tasks[first["id"] as String]?.projectId)
        assertEquals("inbox", store.tasks[second["id"] as String]?.projectId)
    }

    @Test
    fun projectCategoryTagAndFilterCrud() {
        val (executor, store) = executor()

        val project = tool(
            executor,
            "project_create",
            mapOf("name" to "新清单", "color" to "#112233"),
            "project-create",
        )
        assertTrue("project create: ${project.code}", project.ok)
        val projectMap = project.data["project"] as Map<*, *>
        val projectId = projectMap["id"] as String
        assertEquals("新清单", projectMap["name"])

        val renamed = tool(
            executor,
            "project_update",
            mapOf(
                "projectId" to projectId,
                "expectedVersion" to projectMap["version"],
                "patch" to mapOf("name" to "改名清单", "archived" to true),
            ),
            "project-update",
        )
        assertTrue(renamed.ok)
        assertEquals(true, (renamed.data["project"] as Map<*, *>)["archived"])

        val blockedIcon = tool(
            executor,
            "project_create",
            mapOf("name" to "图标清单", "icon" to "📁"),
            "project-icon",
        )
        assertFalse(blockedIcon.ok)
        assertEquals("UNSUPPORTED_FIELD", blockedIcon.code)

        val category = tool(
            executor,
            "category_create",
            mapOf("name" to "新分类", "color" to "#334455", "icon" to "📚"),
            "category-create",
        )
        assertTrue(category.ok)
        val categoryMap = category.data["category"] as Map<*, *>
        val categoryId = categoryMap["id"] as String

        val bumpedCategory = tool(
            executor,
            "category_update",
            mapOf(
                "categoryId" to categoryId,
                "expectedVersion" to categoryMap["version"],
                "patch" to mapOf("name" to "改名分类"),
            ),
            "category-update",
        )
        assertTrue(bumpedCategory.ok)

        assertTrue(create(executor, "category-use", createArgs(categoryId = categoryId)).ok)
        val inUse = tool(
            executor,
            "category_delete",
            mapOf("categoryId" to categoryId, "expectedVersion" to 2),
            "category-delete-in-use",
        )
        assertFalse(inUse.ok)
        assertEquals("CATEGORY_IN_USE", inUse.code)

        val tag = tool(
            executor,
            "tag_create",
            mapOf("projectId" to "work", "name" to "紧急", "color" to "#AA0000"),
            "tag-create",
        )
        assertTrue("tag create: ${tag.code}", tag.ok)
        val tagMap = tag.data["tag"] as Map<*, *>
        val tagId = tagMap["id"] as String
        assertTrue(
            create(
                executor,
                "tag-task",
                createArgs(title = "带标签").toMutableMap().apply {
                    put("tagNames", listOf("紧急"))
                },
            ).ok,
        )

        val renamedTag = tool(
            executor,
            "tag_update",
            mapOf(
                "tagId" to tagId,
                "expectedVersion" to tagMap["version"],
                "patch" to mapOf("name" to "重要"),
            ),
            "tag-update",
        )
        assertTrue(renamedTag.ok)

        val deletedTag = tool(
            executor,
            "tag_delete",
            mapOf("tagId" to tagId, "expectedVersion" to 2),
            "tag-delete",
        )
        assertTrue(deletedTag.ok)
        assertTrue(store.tasks.values.none { "重要" in it.tagNames })

        val filter = tool(
            executor,
            "filter_create",
            mapOf(
                "name" to "本周高优",
                "criteria" to mapOf(
                    "priority" to "high",
                    "dateScope" to "Next7Days",
                    "includeCompleted" to false,
                ),
            ),
            "filter-create",
        )
        assertTrue("filter create: ${filter.code}", filter.ok)
        val filterMap = filter.data["filter"] as Map<*, *>
        val filterId = filterMap["id"] as String

        val updatedFilter = tool(
            executor,
            "filter_update",
            mapOf(
                "filterId" to filterId,
                "expectedVersion" to filterMap["version"],
                "patch" to mapOf("name" to "本周紧急"),
            ),
            "filter-update",
        )
        assertTrue(updatedFilter.ok)

        val deletedFilter = tool(
            executor,
            "filter_delete",
            mapOf("filterId" to filterId, "expectedVersion" to 2),
            "filter-delete",
        )
        assertTrue(deletedFilter.ok)
        assertTrue(runBlocking { store.metadata().filters.none { it.id == filterId } })
    }

    private fun externalEvent(
        id: String,
        title: String,
        startDate: String,
        startTime: String = "",
        sourceName: String = "飞书",
        location: String = "",
    ): AgentExternalEvent = AgentExternalEvent(
        id = "external::$id",
        title = title,
        location = location,
        startDate = startDate,
        endDate = startDate,
        startTime = startTime,
        endTime = startTime,
        sourceName = sourceName,
        calendarName = "项目日历",
    )

    @Test
    fun taskListReturnsSeparateExternalEvents() = runBlocking {
        val store = InMemoryAgentToolStore(
            tasks = mapOf(
                "task_own" to AgentTask(
                    id = "task_own",
                    title = "交周报",
                    projectId = "work",
                    dueDate = "2026-12-09",
                ),
            ),
            externalEvents = listOf(
                externalEvent("evt_feishu_1", "飞书评审", "2026-12-10", "14:00", location = "会议室 A"),
                externalEvent("evt_ics_1", "外部培训", "2026-12-12", sourceName = "团队 ICS"),
            ),
        )
        val (executor, _) = executor(store)
        val result = executor.execute(
            AgentToolCall(
                name = "task_list",
                arguments = mapOf("from" to "2026-12-01", "to" to "2026-12-31"),
            ),
        )
        assertTrue("expected success, got ${result.code}: ${result.message}", result.ok)
        val tasks = result.data["tasks"] as List<*>
        assertEquals(1, tasks.size)
        assertEquals("task_own", (tasks.first() as Map<*, *>)["id"])
        val events = result.data["externalEvents"] as List<*>
        assertEquals(2, events.size)
        val external = events.first() as Map<*, *>
        assertEquals("external::evt_feishu_1", external["id"])
        assertEquals("飞书评审", external["title"])
        assertEquals("飞书", external["sourceName"])
        assertEquals(true, external["readOnly"])
        val metadata = result.data["external"] as Map<*, *>
        assertEquals("ok", metadata["status"])
        assertEquals(true, metadata["readOnly"])
        assertEquals("2026-12-01", metadata["from"])
        assertEquals("2026-12-31", metadata["to"])
    }

    @Test
    fun taskListFiltersExternalEvents() = runBlocking {
        val store = InMemoryAgentToolStore(
            tasks = mapOf(
                "task_own" to AgentTask(
                    id = "task_own",
                    title = "交周报",
                    projectId = "work",
                    dueDate = "2026-12-09",
                ),
            ),
            externalEvents = listOf(
                externalEvent("evt_1", "飞书评审", "2026-12-10", sourceName = "飞书"),
                externalEvent("evt_2", "外部培训", "2026-12-12", sourceName = "团队 ICS"),
            ),
        )
        val (executor, _) = executor(store)
        val keyword = executor.execute(
            AgentToolCall(
                name = "task_list",
                arguments = mapOf("from" to "2026-12-01", "to" to "2026-12-31", "query" to "飞书"),
            ),
        )
        assertTrue(keyword.ok)
        assertEquals(0, (keyword.data["tasks"] as List<*>).size)
        assertEquals(1, (keyword.data["externalEvents"] as List<*>).size)

        val open = executor.execute(
            AgentToolCall(
                name = "task_list",
                arguments = mapOf("from" to "2026-12-01", "to" to "2026-12-31", "status" to "open"),
            ),
        )
        assertTrue(open.ok)
        assertTrue((open.data["externalEvents"] as List<*>).isEmpty())
        assertEquals("not_included", (open.data["external"] as Map<*, *>)["status"])

        val project = executor.execute(
            AgentToolCall(
                name = "task_list",
                arguments = mapOf("from" to "2026-12-01", "to" to "2026-12-31", "projectId" to "work"),
            ),
        )
        assertTrue(project.ok)
        assertEquals(1, (project.data["tasks"] as List<*>).size)
        assertTrue((project.data["externalEvents"] as List<*>).isEmpty())
    }

    @Test
    fun taskGetReturnsExternalEventEnvelope() = runBlocking {
        val store = InMemoryAgentToolStore(
            externalEvents = listOf(externalEvent("evt_1", "飞书评审", "2026-12-10", "14:00")),
        )
        val (executor, _) = executor(store)
        val result = executor.execute(
            AgentToolCall("task_get", mapOf("taskId" to "external::evt_1")),
        )
        assertTrue("expected success, got ${result.code}: ${result.message}", result.ok)
        assertEquals(true, result.data["readOnly"])
        val external = result.data["externalEvent"] as Map<*, *>
        assertEquals("飞书评审", external["title"])
        assertEquals(true, external["readOnly"])
        assertFalse(result.data.containsKey("task"))
    }

    @Test
    fun writeToolsRejectExternalEventIds() = runBlocking {
        val store = InMemoryAgentToolStore(
            externalEvents = listOf(externalEvent("evt_1", "飞书评审", "2026-12-10", "14:00")),
        )
        val (executor, _) = executor(store)
        val update = executor.execute(
            AgentToolCall(
                name = "task_update",
                arguments = mapOf(
                    "taskId" to "external::evt_1",
                    "expectedVersion" to 1,
                    "patch" to mapOf("title" to "改名"),
                ),
                operationId = "external-update",
                approval = AgentApproval.PREVIEW_CONFIRMED,
            ),
        )
        assertFalse(update.ok)
        assertEquals("READ_ONLY_EXTERNAL_EVENT", update.code)

        val move = executor.execute(
            AgentToolCall(
                name = "task_move",
                arguments = mapOf(
                    "taskId" to "external::evt_1",
                    "projectId" to "inbox",
                    "expectedVersion" to 1,
                ),
                operationId = "external-move",
                approval = AgentApproval.EXPLICIT_CONFIRMED,
            ),
        )
        assertFalse(move.ok)
        assertEquals("READ_ONLY_EXTERNAL_EVENT", move.code)

        val complete = executor.execute(
            AgentToolCall(
                name = "task_complete",
                arguments = mapOf(
                    "taskId" to "external::evt_1",
                    "expectedVersion" to 1,
                    "completed" to true,
                ),
                operationId = "external-complete",
                approval = AgentApproval.EXPLICIT_CONFIRMED,
            ),
        )
        assertFalse(complete.ok)
        assertEquals("READ_ONLY_EXTERNAL_EVENT", complete.code)

        val batch = executor.execute(
            AgentToolCall(
                name = "task_batch_reschedule",
                arguments = mapOf(
                    "tasks" to listOf(mapOf("taskId" to "external::evt_1", "expectedVersion" to 1)),
                    "dueDate" to "2026-12-20",
                ),
                operationId = "external-batch",
                approval = AgentApproval.EXPLICIT_CONFIRMED,
            ),
        )
        assertFalse(batch.ok)
        assertEquals("READ_ONLY_EXTERNAL_EVENT", batch.code)

        val createParent = executor.execute(
            AgentToolCall(
                name = "task_create",
                arguments = mapOf("title" to "子任务", "parentId" to "external::evt_1"),
                approval = AgentApproval.NONE,
            ),
        )
        assertFalse(createParent.ok)
        assertEquals("READ_ONLY_EXTERNAL_EVENT", createParent.code)

        val updateParent = executor.execute(
            AgentToolCall(
                name = "task_update",
                arguments = mapOf(
                    "taskId" to "task_own",
                    "expectedVersion" to 1,
                    "patch" to mapOf("parentId" to "external::evt_1"),
                ),
                approval = AgentApproval.NONE,
            ),
        )
        assertFalse(updateParent.ok)
        assertEquals("READ_ONLY_EXTERNAL_EVENT", updateParent.code)
        assertTrue(store.operations.isEmpty())
    }
}

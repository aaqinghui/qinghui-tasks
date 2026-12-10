package com.qinghui.tasks.agent

import com.qinghui.tasks.data.EXTERNAL_CALENDAR_ID_PREFIX
import com.qinghui.tasks.interaction.QhControlPolicy
import com.qinghui.tasks.syncRepeatAnchorMap
import com.qinghui.tasks.validateLunarRepeat
import java.security.MessageDigest

/**
 * Executes the Pi runtime's tool calls against [AgentToolStore] and returns the stable envelope
 * (`ok`, `code`, `message`, `data`, `details`) consumed by `AgentToolBridge`.
 *
 * Invariants: read-only external ids are rejected before approval is requested, every write needs
 * the approval level declared by the runtime, and writes are idempotent by `operationId` so a
 * retried call replays the stored result instead of mutating again. Shared contract:
 * docs/AGENT_TOOL_AUDIT.md and design/parity/control-policy.json via QhControlPolicy; Harmony
 * counterpart: harmony/entry/src/main/ets/agent/AgentToolExecutor.ets.
 */
class AgentToolExecutor(
    private val store: AgentToolStore,
    private val clock: () -> Long = System::currentTimeMillis,
) {
    /** Never throws: tool failures become `ok=false` envelopes with a stable [AgentToolResult.code]. */
    suspend fun execute(call: AgentToolCall): AgentToolResult {
        return try {
            when (call.name) {
                "metadata_list" -> metadataList()
                "task_list" -> taskList(call)
                "task_get" -> taskGet(call)
                "task_create" -> taskCreate(call)
                "task_update" -> taskUpdate(call)
                "task_complete" -> taskComplete(call)
                "task_move" -> taskMove(call)
                "task_delete" -> taskDelete(call)
                "task_restore" -> taskRestore(call)
                "task_purge" -> taskPurge(call)
                "task_batch_reschedule" -> taskBatchReschedule(call)
                "task_batch_move" -> taskBatchMove(call)
                "project_create" -> projectCreate(call)
                "project_update" -> projectUpdate(call)
                "category_create" -> categoryCreate(call)
                "category_update" -> categoryUpdate(call)
                "category_delete" -> categoryDelete(call)
                "tag_create" -> tagCreate(call)
                "tag_update" -> tagUpdate(call)
                "tag_delete" -> tagDelete(call)
                "filter_create" -> filterCreate(call)
                "filter_update" -> filterUpdate(call)
                "filter_delete" -> filterDelete(call)
                else -> throw invalid("未知工具：${call.name}")
            }
        } catch (failure: AgentToolFailure) {
            AgentToolResult(
                ok = false,
                code = failure.code,
                message = failure.message.orEmpty(),
                details = failure.details,
            )
        } catch (error: Exception) {
            AgentToolResult(
                ok = false,
                code = "INTERNAL",
                message = error.message ?: "工具执行失败",
            )
        }
    }

    private suspend fun metadataList(): AgentToolResult {
        return ok(store.metadata().toMap())
    }

    /**
     * Returns tasks plus a read-only external projection. `externalEvents` are never task rows;
     * `external.status` is one of ok/syncing/cache_miss/not_included/not_configured/error.
     * `available` is false for not_included/not_configured/cache_miss/error; `syncing` reports
     * available with incomplete data, so callers must check `status` before trusting an empty list.
     */
    private suspend fun taskList(call: AgentToolCall): AgentToolResult {
        val args = call.arguments
        val status = args.optionalString("status") ?: "all"
        if (status !in setOf("open", "completed", "all", "deleted")) {
            throw invalid("status 只能是 open、completed、all 或 deleted")
        }
        val limit = args.optionalInt("limit") ?: QhControlPolicy.agentMaxList
        if (limit < 1 || limit > QhControlPolicy.agentMaxListTotal) {
            throw invalid("limit 必须在 1 到 ${QhControlPolicy.agentMaxListTotal} 之间")
        }
        val query = AgentTaskQuery(
            from = args.optionalDate("from"),
            to = args.optionalDate("to"),
            projectId = args.optionalString("projectId"),
            categoryId = args.optionalString("categoryId"),
            status = status,
            query = args.optionalString("query"),
            limit = limit,
        )
        val page = store.listTasks(query)
        return ok(
            mapOf(
                "tasks" to page.tasks.map { it.toMap() },
                "revision" to page.revision,
                "truncated" to page.truncated,
                "externalEvents" to page.externalEvents.map { it.toMap() },
                "external" to mapOf(
                    "status" to page.externalStatus,
                    "from" to page.externalFrom,
                    "to" to page.externalTo,
                    "truncated" to page.externalTruncated,
                    "readOnly" to true,
                    "available" to (page.externalStatus == "ok" || page.externalStatus == "syncing"),
                    "reason" to page.externalReason,
                    "fetchedAt" to page.externalFetchedAt,
                    "coverageFrom" to page.externalCoverageFrom,
                    "coverageTo" to page.externalCoverageTo,
                ),
                "warnings" to page.warnings,
            ),
        )
    }

    /**
     * Accepts a task id or an `external::` id. External ids resolve against the separate calendar
     * cache and return `{externalEvent, readOnly: true}`, never a writable task.
     */
    private suspend fun taskGet(call: AgentToolCall): AgentToolResult {
        val taskId = call.arguments.requireString("taskId")
        if (taskId.startsWith(EXTERNAL_CALENDAR_ID_PREFIX)) {
            val event = store.getExternalEvent(taskId) ?: throw notFound("外部日程不存在")
            return ok(mapOf("externalEvent" to event.toMap(), "readOnly" to true))
        }
        val includeDeleted = call.arguments.optionalBoolean("includeDeleted") ?: false
        val task = store.getTask(taskId, includeDeleted) ?: throw notFound("任务不存在")
        return ok(task.toMap())
    }

    /**
     * Creates with a task id derived from `operationId`, so a retry after a crash finds the saved
     * row or the completed operation instead of inserting a duplicate. A tombstoned row under that
     * id is a conflict: reviving it would undo an explicit user deletion.
     */
    private suspend fun taskCreate(call: AgentToolCall): AgentToolResult {
        // Reject impossible external ids first so no approval sheet is shown for a write that can never apply.
        rejectReadOnlyTaskId(call.arguments.optionalString("parentId").orEmpty())
        requireApproval(call, AgentApproval.PREVIEW_CONFIRMED)
        val operationId = requireOperationId(call)
        val previous = loadOperation(operationId, "task_create")
        if (previous?.status == AgentOperationStatus.DONE) {
            return ok(replayed(previous))
        }
        val taskId = deterministicTaskId(operationId)
        val existing = store.getTask(taskId, includeDeleted = true)
        if (existing != null && !existing.deleted) {
            // A deterministic id that still exists means an earlier attempt committed; return it.
            val result = mergedResult(existing, replayed = true)
            saveDone(previous, operationId, "task_create", taskId, result, call.arguments)
            return ok(result)
        }
        if (existing != null) {
            // The id is tombstoned: reviving it would overwrite the user's explicit deletion.
            throw conflict("该操作创建的任务已删除，请使用新的 operationId")
        }

        val args = call.arguments
        val metadata = store.metadata()
        val projectId = args.optionalString("projectId")?.trim()?.takeIf { it.isNotEmpty() } ?: "inbox"
        validateProject(metadata, projectId)
        val categoryId = args.optionalString("categoryId")?.trim()?.takeIf { it.isNotEmpty() }
        if (categoryId != null) {
            validateCategory(metadata, categoryId)
        }
        val title = args.requireString("title")
        val priority = args.optionalString("priority") ?: "none"
        validatePriority(priority)
        val dueDate = args.optionalDate("dueDate")
        val dueTime = args.optionalClock("dueTime")
        val endDate = args.optionalDate("endDate")
        val endTime = args.optionalClock("endTime")
        val deadlineDate = args.optionalDate("deadlineDate")
        val tagNames = args.stringList("tagNames")
        val reminderTimes = when {
            args.containsKey("reminderTimes") -> args.stringList("reminderTimes").map(::validClock)
            dueTime != null -> listOf(dueTime)
            else -> emptyList()
        }
        val repeat = args.mapValue("repeat")
        validateLunarRepeat(repeat, dueDate.orEmpty())?.let { throw invalid(it) }
        val timezone = args.optionalTimeZone("timezone") ?: java.time.ZoneId.systemDefault().id
        val allDay = args.optionalBoolean("allDay") ?: (dueTime == null && endTime == null)
        val parentId = args.optionalString("parentId")?.trim()?.takeIf { it.isNotEmpty() }
        validateParent(parentId, taskId)
        val now = clock()
        val task = AgentTask(
            id = taskId,
            title = title,
            note = args.optionalString("note") ?: "",
            url = args.optionalString("url"),
            projectId = projectId,
            categoryId = categoryId,
            priority = priority,
            pinned = args.optionalBoolean("pinned") ?: false,
            dueDate = dueDate,
            dueTime = dueTime,
            endDate = endDate,
            endTime = endTime,
            deadlineDate = deadlineDate,
            timezone = timezone,
            allDay = allDay,
            parentId = parentId,
            checklistItems = args.checklistItems("checklistItems"),
            kanbanStatus = args.kanbanStatusValue("kanbanStatus").also { status ->
                validateKanbanStatus(metadata, projectId, status)
            },
            sortOrder = args.optionalSortOrder("sortOrder") ?: 0L,
            tagNames = tagNames,
            reminderTimes = reminderTimes,
            repeat = repeat,
            createdAt = now,
            updatedAt = now,
        )
        savePending(
            previous = previous,
            operationId = operationId,
            tool = "task_create",
            taskId = taskId,
            expectedVersion = null,
            arguments = call.arguments,
        )
        val mutation = store.createTask(task)
        val result = mergedResult(mutation.task, replayed = mutation.replayed)
        saveDone(previous, operationId, "task_create", taskId, result, call.arguments)
        return ok(result)
    }

    /**
     * Reconciles before comparing versions: when the patch already matches the row the call
     * succeeds without a write, so a repeated approval is safe even after a concurrent edit.
     * Otherwise `expectedVersion` must match exactly and the store rejects stale writes.
     */
    private suspend fun taskUpdate(call: AgentToolCall): AgentToolResult {
        rejectReadOnlyTaskId(call.arguments.optionalString("taskId").orEmpty())
        val patchedParentId = call.arguments.mapValue("patch")?.get("parentId") as? String
        rejectReadOnlyTaskId(patchedParentId.orEmpty())
        requireApproval(call, AgentApproval.PREVIEW_CONFIRMED)
        val operationId = requireOperationId(call)
        val previous = loadOperation(operationId, "task_update")
        if (previous?.status == AgentOperationStatus.DONE) {
            return ok(replayed(previous))
        }
        val taskId = call.arguments.requireString("taskId")
        rejectReadOnlyTaskId(taskId)
        val expectedVersion = call.arguments.requireVersion()
        val patch = call.arguments.mapValue("patch") ?: throw invalid("patch 不能为空")
        validatePatch(patch)
        if (patch.isEmpty()) {
            throw invalid("patch 不能为空")
        }
        val current = store.getTask(taskId) ?: throw notFound("任务不存在")
        if (patch.containsKey("parentId")) {
            val parentId = patch.optionalString("parentId")?.trim()?.takeIf { it.isNotEmpty() }
            validateParent(parentId, taskId)
        }
        if (patch.containsKey("repeat")) {
            val dueDate = if (patch.containsKey("dueDate")) {
                (patch["dueDate"] as? String).orEmpty()
            } else {
                current.dueDate.orEmpty()
            }
            validateLunarRepeat(patch.mapValue("repeat"), dueDate)?.let { throw invalid(it) }
        }
        if (patch.containsKey("dueDate") && patch["dueDate"] == null &&
            current.repeat?.get("type") == "yearly_lunar") {
            throw invalid("农历重复需要任务日期")
        }
        val metadata = store.metadata()
        if (patch.containsKey("projectId")) {
            validateProject(metadata, patch.requireString("projectId"))
        }
        if (patch.containsKey("categoryId")) {
            patch.optionalString("categoryId")?.let { validateCategory(metadata, it) }
        }
        if (patch.containsKey("kanbanStatus")) {
            val targetProject = patch.optionalString("projectId")?.takeIf { it.isNotBlank() } ?: current.projectId
            validateKanbanStatus(metadata, targetProject, patch.kanbanStatusValue("kanbanStatus"))
        }
        savePending(previous, operationId, "task_update", taskId, expectedVersion, call.arguments)
        if (patchApplied(current, patch)) {
            val result = mutationResult(current, store.metadata().revision, reconciled = true)
            saveDone(previous, operationId, "task_update", taskId, result, call.arguments)
            return ok(result)
        }
        if (current.version != expectedVersion) {
            throw conflict("任务版本已变化，请重新读取后再试")
        }
        val patched = applyPatch(current, patch, clock())
        val updated = if (patch.containsKey("projectId") && patched.projectId != current.projectId) {
            moveTaskToProject(metadata, patched, patched.projectId)
        } else {
            patched
        }
        val mutation = store.updateTask(updated, expectedVersion)
        val result = mutationResult(mutation.task, mutation.revision, reconciled = false)
        saveDone(previous, operationId, "task_update", taskId, result, call.arguments)
        return ok(result)
    }

    private suspend fun taskComplete(call: AgentToolCall): AgentToolResult {
        rejectReadOnlyTaskId(call.arguments.optionalString("taskId").orEmpty())
        requireApproval(call, AgentApproval.EXPLICIT_CONFIRMED)
        val operationId = requireOperationId(call)
        val previous = loadOperation(operationId, "task_complete")
        if (previous?.status == AgentOperationStatus.DONE) {
            return ok(replayed(previous))
        }
        val taskId = call.arguments.requireString("taskId")
        rejectReadOnlyTaskId(taskId)
        val expectedVersion = call.arguments.requireVersion()
        val completed = call.arguments.requireBoolean("completed")
        val current = store.getTask(taskId) ?: throw notFound("任务不存在")
        savePending(previous, operationId, "task_complete", taskId, expectedVersion, call.arguments)
        if (current.completed == completed) {
            val result = mutationResult(current, store.metadata().revision, reconciled = true)
            saveDone(previous, operationId, "task_complete", taskId, result, call.arguments)
            return ok(result)
        }
        if (current.version != expectedVersion) {
            throw conflict("任务版本已变化，请重新读取后再试")
        }
        val now = clock()
        val updated = current.copy(
            completed = completed,
            status = if (completed) "completed" else "open",
            completedAt = if (completed) now else null,
            updatedAt = now,
        )
        val mutation = store.updateTask(updated, expectedVersion)
        val result = mutationResult(mutation.task, mutation.revision, reconciled = false)
        saveDone(previous, operationId, "task_complete", taskId, result, call.arguments)
        return ok(result)
    }

    private suspend fun taskMove(call: AgentToolCall): AgentToolResult {
        rejectReadOnlyTaskId(call.arguments.optionalString("taskId").orEmpty())
        requireApproval(call, AgentApproval.EXPLICIT_CONFIRMED)
        val operationId = requireOperationId(call)
        val previous = loadOperation(operationId, "task_move")
        if (previous?.status == AgentOperationStatus.DONE) {
            return ok(replayed(previous))
        }
        val taskId = call.arguments.requireString("taskId")
        val projectId = call.arguments.requireString("projectId")
        val expectedVersion = call.arguments.requireVersion()
        val metadata = store.metadata()
        validateProject(metadata, projectId)
        val current = store.getTask(taskId) ?: throw notFound("任务不存在")
        savePending(previous, operationId, "task_move", taskId, expectedVersion, call.arguments)
        if (current.projectId == projectId) {
            val result = mutationResult(current, store.metadata().revision, reconciled = true)
            saveDone(previous, operationId, "task_move", taskId, result, call.arguments)
            return ok(result)
        }
        if (current.version != expectedVersion) {
            throw conflict("任务版本已变化，请重新读取后再试")
        }
        val updated = moveTaskToProject(metadata, current, projectId).copy(updatedAt = clock())
        val mutation = store.updateTask(updated, expectedVersion)
        val result = mutationResult(mutation.task, mutation.revision, reconciled = false)
        saveDone(previous, operationId, "task_move", taskId, result, call.arguments)
        return ok(result)
    }

    private suspend fun taskDelete(call: AgentToolCall): AgentToolResult {
        rejectReadOnlyTaskId(call.arguments.optionalString("taskId").orEmpty())
        requireApproval(call, AgentApproval.EXPLICIT_CONFIRMED)
        val operationId = requireOperationId(call)
        val previous = loadOperation(operationId, "task_delete")
        if (previous?.status == AgentOperationStatus.DONE) {
            return ok(replayed(previous))
        }
        val taskId = call.arguments.requireString("taskId")
        rejectReadOnlyTaskId(taskId)
        val expectedVersion = call.arguments.requireVersion()
        val current = store.getTask(taskId, includeDeleted = true) ?: throw notFound("任务不存在")
        savePending(previous, operationId, "task_delete", taskId, expectedVersion, call.arguments)
        if (current.deleted) {
            val result = mapOf(
                "deleted" to true,
                "alreadyDeleted" to true,
                "revision" to store.metadata().revision,
            )
            saveDone(previous, operationId, "task_delete", taskId, result, call.arguments)
            return ok(result)
        }
        if (current.version != expectedVersion) {
            throw conflict("任务版本已变化，请重新读取后再试")
        }
        val mutation = store.deleteTask(taskId, expectedVersion) ?: throw notFound("任务不存在")
        val result = mapOf(
            "deleted" to true,
            "alreadyDeleted" to false,
            "revision" to mutation.revision,
        )
        saveDone(previous, operationId, "task_delete", taskId, result, call.arguments)
        return ok(result)
    }

    private suspend fun taskRestore(call: AgentToolCall): AgentToolResult {
        rejectReadOnlyTaskId(call.arguments.optionalString("taskId").orEmpty())
        requireApproval(call, AgentApproval.EXPLICIT_CONFIRMED)
        val operationId = requireOperationId(call)
        val previous = loadOperation(operationId, "task_restore")
        if (previous?.status == AgentOperationStatus.DONE) {
            return ok(replayed(previous))
        }
        val taskId = call.arguments.requireString("taskId")
        rejectReadOnlyTaskId(taskId)
        val expectedVersion = call.arguments.requireVersion()
        val current = store.getTask(taskId, includeDeleted = true) ?: throw notFound("任务不存在")
        savePending(previous, operationId, "task_restore", taskId, expectedVersion, call.arguments)
        if (!current.deleted) {
            val result = mutationResult(current, store.metadata().revision, reconciled = true)
            saveDone(previous, operationId, "task_restore", taskId, result, call.arguments)
            return ok(result)
        }
        if (current.version != expectedVersion) {
            throw conflict("任务版本已变化，请重新读取后再试")
        }
        val mutation = store.restoreTask(taskId, expectedVersion)
        val result = mutationResult(mutation.task, mutation.revision, reconciled = false)
        saveDone(previous, operationId, "task_restore", taskId, result, call.arguments)
        return ok(result)
    }

    private suspend fun taskPurge(call: AgentToolCall): AgentToolResult {
        rejectReadOnlyTaskId(call.arguments.optionalString("taskId").orEmpty())
        requireApproval(call, AgentApproval.EXPLICIT_CONFIRMED)
        val operationId = requireOperationId(call)
        val previous = loadOperation(operationId, "task_purge")
        if (previous?.status == AgentOperationStatus.DONE) {
            return ok(replayed(previous))
        }
        val taskId = call.arguments.requireString("taskId")
        rejectReadOnlyTaskId(taskId)
        val expectedVersion = call.arguments.requireVersion()
        val current = store.getTask(taskId, includeDeleted = true) ?: throw notFound("任务不存在")
        if (!current.deleted) {
            throw invalid("任务不在最近删除中")
        }
        savePending(previous, operationId, "task_purge", taskId, expectedVersion, call.arguments)
        if (current.version != expectedVersion) {
            throw conflict("任务版本已变化，请重新读取后再试")
        }
        val mutation = store.purgeTask(taskId, expectedVersion)
        val result = mapOf(
            "purged" to true,
            "taskId" to taskId,
            "alreadyPurged" to mutation.replayed,
            "revision" to mutation.revision,
        )
        saveDone(previous, operationId, "task_purge", taskId, result, call.arguments)
        return ok(result)
    }

    private suspend fun taskBatchReschedule(call: AgentToolCall): AgentToolResult {
        rejectReadOnlyBatchTargets(call.arguments)
        requireApproval(call, AgentApproval.EXPLICIT_CONFIRMED)
        val operationId = requireOperationId(call)
        val previous = loadOperation(operationId, "task_batch_reschedule")
        if (previous?.status == AgentOperationStatus.DONE) {
            return ok(replayed(previous))
        }
        val targets = batchTargets(call.arguments)
        val dueDate = validDate(call.arguments.requireString("dueDate"), "dueDate")
        val patch = linkedMapOf<String, Any?>("dueDate" to dueDate)
        if (call.arguments.containsKey("dueTime")) patch["dueTime"] = call.arguments.optionalClock("dueTime")
        if (call.arguments.containsKey("endDate")) patch["endDate"] = call.arguments.optionalDate("endDate")
        if (call.arguments.containsKey("endTime")) patch["endTime"] = call.arguments.optionalClock("endTime")
        if (call.arguments.containsKey("timezone")) {
            patch["timezone"] = call.arguments.optionalTimeZone("timezone")
        }
        savePending(previous, operationId, "task_batch_reschedule", "", null, call.arguments)
        val data = applyBatch(targets, patch)
        saveDone(previous, operationId, "task_batch_reschedule", "", data, call.arguments)
        return ok(data)
    }

    private suspend fun taskBatchMove(call: AgentToolCall): AgentToolResult {
        rejectReadOnlyBatchTargets(call.arguments)
        requireApproval(call, AgentApproval.EXPLICIT_CONFIRMED)
        val operationId = requireOperationId(call)
        val previous = loadOperation(operationId, "task_batch_move")
        if (previous?.status == AgentOperationStatus.DONE) {
            return ok(replayed(previous))
        }
        val targets = batchTargets(call.arguments)
        val projectId = call.arguments.requireString("projectId")
        validateProject(store.metadata(), projectId)
        savePending(previous, operationId, "task_batch_move", "", null, call.arguments)
        val data = applyBatch(targets, mapOf("projectId" to projectId))
        saveDone(previous, operationId, "task_batch_move", "", data, call.arguments)
        return ok(data)
    }

    /** Apply one patch to each task. Tasks already matching the patch are reconciled without
     * a write; version conflicts fail only that task and never overwrite newer edits. */
    private suspend fun applyBatch(
        targets: List<Pair<String, Long>>,
        patch: Map<String, Any?>,
    ): Map<String, Any?> {
        val updated = mutableListOf<Map<String, Any?>>()
        val failed = mutableListOf<Map<String, Any?>>()
        for ((taskId, expectedVersion) in targets) {
            try {
                val current = store.getTask(taskId) ?: throw notFound("任务不存在")
                val next = when {
                    patchApplied(current, patch) -> current
                    current.version != expectedVersion -> throw conflict("任务版本已变化，请重新读取后再试")
                    else -> store.updateTask(applyPatch(current, patch, clock()), expectedVersion).task
                }
                updated += next.toMap()
            } catch (failure: AgentToolFailure) {
                failed += mapOf(
                    "taskId" to taskId,
                    "code" to failure.code,
                    "message" to failure.message.orEmpty(),
                )
            }
        }
        return mapOf(
            "updated" to updated,
            "failed" to failed,
            "revision" to store.metadata().revision,
        )
    }

    private fun batchTargets(args: Map<String, Any?>): List<Pair<String, Long>> {
        val raw = args["tasks"]
        if (raw !is List<*> || raw.isEmpty() || raw.size > AGENT_MAX_BATCH_TASKS) {
            throw invalid("tasks 必须包含 1 到 $AGENT_MAX_BATCH_TASKS 项")
        }
        return raw.map { item ->
            val values = item as? Map<*, *> ?: throw invalid("tasks 的每一项必须是对象")
            val taskId = (values["taskId"] as? String)?.trim().orEmpty()
            if (taskId.isEmpty()) throw invalid("taskId 不能为空")
            rejectReadOnlyTaskId(taskId)
            val version = (values["expectedVersion"] as? Number)?.toLong()
                ?: throw invalid("expectedVersion 必须是正整数")
            if (version < 1) throw invalid("expectedVersion 必须是正整数")
            taskId to version
        }
    }

    private suspend fun projectCreate(call: AgentToolCall): AgentToolResult =
        metadataOperation(call, "project_create", AgentApproval.PREVIEW_CONFIRMED) {
            val name = metadataName(call.arguments.requireString("name"), 60)
            rejectProjectIcon(call.arguments.optionalString("icon"))
            val color = metadataColor(call.arguments.optionalString("color"), "#5479D4")
            val id = newMetadataId("project", requireOperationId(call))
            val metadata = store.metadata()
            val saved = metadata.projects.firstOrNull { it.id == id } ?: store.createProject(
                AgentProject(id = id, name = name, color = color),
            )
            mapOf("project" to saved.toMap(), "revision" to store.metadata().revision)
        }

    private suspend fun projectUpdate(call: AgentToolCall): AgentToolResult =
        metadataOperation(call, "project_update", AgentApproval.EXPLICIT_CONFIRMED) {
            val projectId = call.arguments.requireString("projectId")
            if (projectId == "inbox") throw invalid("默认清单不能修改")
            val expectedVersion = call.arguments.requireVersion()
            val patch = call.arguments.mapValue("patch") ?: throw invalid("patch 不能为空")
            val allowed = setOf("name", "color", "icon", "archived")
            val unknown = patch.keys - allowed
            if (unknown.isNotEmpty()) throw invalid("不支持的字段：${unknown.joinToString()}")
            if (patch.isEmpty()) throw invalid("patch 不能为空")
            rejectProjectIcon(patch.optionalString("icon"))
            if (patch.containsKey("archived") && patch["archived"] !is Boolean) {
                throw invalid("archived 必须是布尔值")
            }
            val current = store.metadata().projects.firstOrNull { it.id == projectId }
                ?: throw AgentToolFailure("PROJECT_NOT_FOUND", "清单不存在：$projectId")
            val updated = current.copy(
                name = patch["name"]?.let { metadataName(it as? String ?: throw invalid("name 必须是字符串"), 60) }
                    ?: current.name,
                color = patch["color"]?.let {
                    metadataColor(it as? String ?: throw invalid("color 必须是字符串"), current.color)
                } ?: current.color,
                archived = patch["archived"] as? Boolean ?: current.archived,
            )
            val saved = if (updated == current) {
                current
            } else {
                if (current.version != expectedVersion) {
                    throw conflict("清单已变化，请重新读取后再试")
                }
                store.updateProject(updated, expectedVersion)
            }
            mapOf("project" to saved.toMap(), "revision" to store.metadata().revision)
        }

    private suspend fun categoryCreate(call: AgentToolCall): AgentToolResult =
        metadataOperation(call, "category_create", AgentApproval.PREVIEW_CONFIRMED) {
            val name = metadataName(call.arguments.requireString("name"), 40)
            val color = metadataColor(call.arguments.optionalString("color"), "#27AE60")
            val icon = call.arguments.optionalString("icon")?.trim().orEmpty()
            val id = newMetadataId("category", requireOperationId(call))
            val metadata = store.metadata()
            val saved = metadata.categories.firstOrNull { it.id == id } ?: store.createCategory(
                AgentCategory(id = id, name = name, color = color, icon = icon),
            )
            mapOf("category" to saved.toMap(), "revision" to store.metadata().revision)
        }

    private suspend fun categoryUpdate(call: AgentToolCall): AgentToolResult =
        metadataOperation(call, "category_update", AgentApproval.PREVIEW_CONFIRMED) {
            val categoryId = call.arguments.requireString("categoryId")
            val expectedVersion = call.arguments.requireVersion()
            val patch = call.arguments.mapValue("patch") ?: throw invalid("patch 不能为空")
            val allowed = setOf("name", "color", "icon")
            val unknown = patch.keys - allowed
            if (unknown.isNotEmpty()) throw invalid("不支持的字段：${unknown.joinToString()}")
            if (patch.isEmpty()) throw invalid("patch 不能为空")
            val current = store.metadata().categories.firstOrNull { it.id == categoryId }
                ?: throw AgentToolFailure("CATEGORY_NOT_FOUND", "分类不存在：$categoryId")
            val updated = current.copy(
                name = patch["name"]?.let { metadataName(it as? String ?: throw invalid("name 必须是字符串"), 40) }
                    ?: current.name,
                color = patch["color"]?.let {
                    metadataColor(it as? String ?: throw invalid("color 必须是字符串"), current.color)
                } ?: current.color,
                icon = patch["icon"]?.let { it as? String ?: throw invalid("icon 必须是字符串") }
                    ?: current.icon,
            )
            val saved = if (updated == current) {
                current
            } else {
                if (current.version != expectedVersion) {
                    throw conflict("分类已变化，请重新读取后再试")
                }
                store.updateCategory(updated, expectedVersion)
            }
            mapOf("category" to saved.toMap(), "revision" to store.metadata().revision)
        }

    private suspend fun categoryDelete(call: AgentToolCall): AgentToolResult =
        metadataOperation(call, "category_delete", AgentApproval.EXPLICIT_CONFIRMED) {
            val categoryId = call.arguments.requireString("categoryId")
            val expectedVersion = call.arguments.requireVersion()
            val current = store.metadata().categories.firstOrNull { it.id == categoryId }
                ?: throw AgentToolFailure("CATEGORY_NOT_FOUND", "分类不存在：$categoryId")
            if (current.version != expectedVersion) {
                throw conflict("分类已变化，请重新读取后再试")
            }
            val revision = store.deleteCategory(categoryId, expectedVersion)
            mapOf("deleted" to true, "categoryId" to categoryId, "revision" to revision)
        }

    private suspend fun tagCreate(call: AgentToolCall): AgentToolResult =
        metadataOperation(call, "tag_create", AgentApproval.PREVIEW_CONFIRMED) {
            val projectId = call.arguments.requireString("projectId")
            val name = metadataName(call.arguments.requireString("name"), 40)
            val color = metadataColor(call.arguments.optionalString("color"), "#5479D4")
            validateProject(store.metadata(), projectId)
            val id = newMetadataId("tag", requireOperationId(call))
            val metadata = store.metadata()
            val saved = metadata.tags.firstOrNull { it.id == id } ?: store.createTag(
                AgentTag(id = id, projectId = projectId, name = name, color = color),
            )
            mapOf("tag" to saved.toMap(), "revision" to store.metadata().revision)
        }

    private suspend fun tagUpdate(call: AgentToolCall): AgentToolResult =
        metadataOperation(call, "tag_update", AgentApproval.PREVIEW_CONFIRMED) {
            val tagId = call.arguments.requireString("tagId")
            val expectedVersion = call.arguments.requireVersion()
            val patch = call.arguments.mapValue("patch") ?: throw invalid("patch 不能为空")
            val allowed = setOf("name", "color")
            val unknown = patch.keys - allowed
            if (unknown.isNotEmpty()) throw invalid("不支持的字段：${unknown.joinToString()}")
            if (patch.isEmpty()) throw invalid("patch 不能为空")
            val current = store.metadata().tags.firstOrNull { it.id == tagId }
                ?: throw AgentToolFailure("TAG_NOT_FOUND", "标签不存在：$tagId")
            val updated = current.copy(
                name = patch["name"]?.let { metadataName(it as? String ?: throw invalid("name 必须是字符串"), 40) }
                    ?: current.name,
                color = patch["color"]?.let {
                    metadataColor(it as? String ?: throw invalid("color 必须是字符串"), current.color)
                } ?: current.color,
            )
            val saved = if (updated == current) {
                current
            } else {
                if (current.version != expectedVersion) {
                    throw conflict("标签已变化，请重新读取后再试")
                }
                store.updateTag(updated, expectedVersion)
            }
            mapOf("tag" to saved.toMap(), "revision" to store.metadata().revision)
        }

    private suspend fun tagDelete(call: AgentToolCall): AgentToolResult =
        metadataOperation(call, "tag_delete", AgentApproval.EXPLICIT_CONFIRMED) {
            val tagId = call.arguments.requireString("tagId")
            val expectedVersion = call.arguments.requireVersion()
            val current = store.metadata().tags.firstOrNull { it.id == tagId }
                ?: throw AgentToolFailure("TAG_NOT_FOUND", "标签不存在：$tagId")
            if (current.version != expectedVersion) {
                throw conflict("标签已变化，请重新读取后再试")
            }
            val revision = store.deleteTag(tagId, expectedVersion)
            mapOf("deleted" to true, "tagId" to tagId, "revision" to revision)
        }

    private suspend fun filterCreate(call: AgentToolCall): AgentToolResult =
        metadataOperation(call, "filter_create", AgentApproval.PREVIEW_CONFIRMED) {
            val name = metadataName(call.arguments.requireString("name"), 40)
            val criteria = validateFilterCriteria(call.arguments.mapValue("criteria"))
            val id = newMetadataId("filter", requireOperationId(call))
            val metadata = store.metadata()
            val saved = metadata.filters.firstOrNull { it.id == id } ?: store.createFilter(
                AgentFilter(id = id, name = name, criteria = criteria),
            )
            mapOf("filter" to saved.toMap(), "revision" to store.metadata().revision)
        }

    private suspend fun filterUpdate(call: AgentToolCall): AgentToolResult =
        metadataOperation(call, "filter_update", AgentApproval.PREVIEW_CONFIRMED) {
            val filterId = call.arguments.requireString("filterId")
            val expectedVersion = call.arguments.requireVersion()
            val patch = call.arguments.mapValue("patch") ?: throw invalid("patch 不能为空")
            val allowed = setOf("name", "criteria")
            val unknown = patch.keys - allowed
            if (unknown.isNotEmpty()) throw invalid("不支持的字段：${unknown.joinToString()}")
            if (patch.isEmpty()) throw invalid("patch 不能为空")
            val current = store.metadata().filters.firstOrNull { it.id == filterId }
                ?: throw AgentToolFailure("FILTER_NOT_FOUND", "筛选器不存在：$filterId")
            val updated = current.copy(
                name = patch["name"]?.let { metadataName(it as? String ?: throw invalid("name 必须是字符串"), 40) }
                    ?: current.name,
                criteria = if (patch.containsKey("criteria")) {
                    validateFilterCriteria(patch.mapValue("criteria"))
                } else {
                    current.criteria
                },
            )
            val saved = if (updated == current) {
                current
            } else {
                if (current.version != expectedVersion) {
                    throw conflict("筛选器已变化，请重新读取后再试")
                }
                store.updateFilter(updated, expectedVersion)
            }
            mapOf("filter" to saved.toMap(), "revision" to store.metadata().revision)
        }

    private suspend fun filterDelete(call: AgentToolCall): AgentToolResult =
        metadataOperation(call, "filter_delete", AgentApproval.EXPLICIT_CONFIRMED) {
            val filterId = call.arguments.requireString("filterId")
            val expectedVersion = call.arguments.requireVersion()
            val current = store.metadata().filters.firstOrNull { it.id == filterId }
                ?: throw AgentToolFailure("FILTER_NOT_FOUND", "筛选器不存在：$filterId")
            if (current.version != expectedVersion) {
                throw conflict("筛选器已变化，请重新读取后再试")
            }
            val revision = store.deleteFilter(filterId, expectedVersion)
            mapOf("deleted" to true, "filterId" to filterId, "revision" to revision)
        }

    /** Shared create/update/delete flow: approval, idempotency ledger, then one metadata write. */
    private suspend fun metadataOperation(
        call: AgentToolCall,
        tool: String,
        approval: AgentApproval,
        body: suspend () -> Map<String, Any?>,
    ): AgentToolResult {
        requireApproval(call, approval)
        val operationId = requireOperationId(call)
        val previous = loadOperation(operationId, tool)
        if (previous?.status == AgentOperationStatus.DONE) {
            return ok(replayed(previous))
        }
        savePending(previous, operationId, tool, "", null, call.arguments)
        val data = body()
        saveDone(previous, operationId, tool, "", data, call.arguments)
        return ok(data)
    }

    private fun validateFilterCriteria(raw: Map<String, Any?>?): Map<String, Any?> {
        if (raw == null) throw invalid("criteria 不能为空")
        val allowed = setOf("projectId", "categoryId", "tagId", "priority", "dateScope", "includeCompleted")
        val unknown = raw.keys - allowed
        if (unknown.isNotEmpty()) throw invalid("不支持的筛选条件：${unknown.joinToString()}")
        fun stringValue(key: String, default: String): String {
            val value = raw[key] ?: return default
            return value as? String ?: throw invalid("$key 必须是字符串")
        }
        val dateScope = stringValue("dateScope", "All")
        if (dateScope !in FILTER_DATE_SCOPES) throw invalid("dateScope 不合法")
        val priority = stringValue("priority", "全部")
        if (priority !in setOf("全部", "none", "low", "medium", "high")) {
            throw invalid("priority 不合法")
        }
        raw["includeCompleted"]?.let {
            if (it !is Boolean) throw invalid("includeCompleted 必须是布尔值")
        }
        return mapOf(
            "projectId" to stringValue("projectId", "全部"),
            "categoryId" to stringValue("categoryId", "全部"),
            "tagId" to stringValue("tagId", "全部"),
            "priority" to priority,
            "dateScope" to dateScope,
            "includeCompleted" to (raw["includeCompleted"] as? Boolean ?: false),
        )
    }

    private fun metadataName(raw: String, max: Int): String {
        val name = raw.trim()
        if (name.isEmpty() || name.length > max) {
            throw invalid("名称需为 1 到 $max 个字符")
        }
        return name
    }

    private fun metadataColor(raw: String?, fallback: String): String {
        val color = raw?.trim()?.takeIf { it.isNotEmpty() } ?: fallback
        if (!AGENT_COLOR.matches(color)) {
            throw invalid("颜色必须是 #RRGGBB 或 #AARRGGBB")
        }
        return color
    }

    /** Project icons are not part of the local model or the HTTP project contract. */
    private fun rejectProjectIcon(icon: String?) {
        if (!icon.isNullOrBlank()) {
            throw AgentToolFailure("UNSUPPORTED_FIELD", "清单暂不支持图标")
        }
    }

    private fun validDate(raw: String, key: String): String {
        if (!AGENT_DATE.matches(raw)) throw invalid("$key 必须是 YYYY-MM-DD")
        return raw
    }

    /** Metadata ids are derived from the operationId so a retried create maps to the same row. */
    private fun newMetadataId(prefix: String, operationId: String): String {
        val digest = MessageDigest.getInstance("SHA-256")
            .digest(("qinghui-agent-meta:$prefix:$operationId").toByteArray(Charsets.UTF_8))
        val hex = digest.joinToString("") { "%02x".format(it) }.take(24)
        return "${prefix}_agent_$hex"
    }

    /** An operationId belongs to exactly one tool; reuse across tools is a caller bug. */
    private suspend fun loadOperation(operationId: String, tool: String): AgentOperation? {
        val operation = store.getOperation(operationId)
        if (operation != null && operation.tool != tool) {
            throw invalid("operationId 已用于其他工具")
        }
        return operation
    }

    private suspend fun savePending(
        previous: AgentOperation?,
        operationId: String,
        tool: String,
        taskId: String,
        expectedVersion: Long?,
        arguments: Map<String, Any?>,
    ) {
        if (previous?.status == AgentOperationStatus.DONE) {
            return
        }
        store.putOperation(
            AgentOperation(
                id = operationId,
                tool = tool,
                status = AgentOperationStatus.PENDING,
                taskId = taskId,
                expectedVersion = expectedVersion,
                intent = arguments,
                updatedAt = clock(),
            ),
        )
    }

    /** Stores the result so [replayed] can answer a retry without touching task data. */
    private suspend fun saveDone(
        previous: AgentOperation?,
        operationId: String,
        tool: String,
        taskId: String,
        result: Map<String, Any?>,
        arguments: Map<String, Any?>,
    ) {
        store.putOperation(
            AgentOperation(
                id = operationId,
                tool = tool,
                status = AgentOperationStatus.DONE,
                taskId = taskId,
                expectedVersion = previous?.expectedVersion,
                intent = arguments,
                result = result,
                updatedAt = clock(),
            ),
        )
    }

    /** Replay markers tell the runtime this was a retry, not a fresh mutation or new edit. */
    private fun replayed(operation: AgentOperation): Map<String, Any?> {
        val result = operation.result ?: throw AgentToolFailure("INTERNAL", "操作已完成但缺少结果")
        return when (operation.tool) {
            "task_create" -> result + ("replayed" to true)
            "task_update", "task_complete", "task_move", "task_restore" -> result + ("reconciled" to true)
            "task_purge" -> result + ("alreadyPurged" to true)
            "task_delete" -> result + ("alreadyDeleted" to true)
            else -> result
        }
    }

    private fun mergedResult(task: AgentTask, replayed: Boolean): Map<String, Any?> = mapOf(
        "task" to task.toMap(),
        "replayed" to replayed,
        "warnings" to emptyList<Any>(),
    )

    private fun mutationResult(task: AgentTask, revision: Long, reconciled: Boolean): Map<String, Any?> = mapOf(
        "task" to task.toMap(),
        "revision" to revision,
        "reconciled" to reconciled,
    )

    /** Mirrors the product move rules: keep only tags of the target list and drop its board/order. */
    private fun moveTaskToProject(metadata: AgentMetadataSnapshot, task: AgentTask, projectId: String): AgentTask {
        val allowedTags = metadata.tags.filter { it.projectId == projectId }.mapTo(hashSetOf()) { it.name }
        return task.copy(
            projectId = projectId,
            tagNames = task.tagNames.filter(allowedTags::contains),
            kanbanStatus = "",
            sortOrder = 0L,
        )
    }

    private fun patchApplied(task: AgentTask, patch: Map<String, Any?>): Boolean {
        return patch.all { (key, value) ->
            when (key) {
                "title" -> task.title == value
                "note" -> task.note == (value ?: "")
                "url" -> task.url == value
                "priority" -> task.priority == value
                "pinned" -> task.pinned == value
                "dueDate" -> task.dueDate == value
                "dueTime" -> task.dueTime == value
                "endDate" -> task.endDate == value
                "endTime" -> task.endTime == value
                "deadlineDate" -> task.deadlineDate == value
                "timezone" -> task.timezone == patch.optionalTimeZone("timezone").orEmpty()
                "allDay" -> task.allDay == patch.optionalBoolean("allDay")
                "projectId" -> task.projectId == value
                "categoryId" -> task.categoryId == value
                "parentId" -> task.parentId == patch.normalizedParentId()
                "checklistItems" -> task.checklistItems == patch.checklistItems("checklistItems")
                "kanbanStatus" -> task.kanbanStatus == patch.kanbanStatusValue("kanbanStatus")
                "sortOrder" -> task.sortOrder == patch.optionalSortOrder("sortOrder")
                "tagNames" -> task.tagNames == patch.stringList("tagNames")
                "reminderTimes" -> task.reminderTimes == patch.stringList("reminderTimes")
                "repeat" -> task.repeat == patch.mapValue("repeat")
                else -> false
            }
        }
    }

    private fun applyPatch(task: AgentTask, patch: Map<String, Any?>, now: Long): AgentTask {
        var updated = task.copy(updatedAt = now)
        patch.forEach { (key, value) ->
            updated = when (key) {
                "title" -> updated.copy(title = value as String)
                "note" -> updated.copy(note = value as? String ?: "")
                "url" -> updated.copy(url = value as? String)
                "priority" -> updated.copy(priority = value as String)
                "pinned" -> updated.copy(pinned = value as Boolean)
                "dueDate" -> {
                    val date = value as? String
                    val next = updated.copy(dueDate = date)
                    if (!patch.containsKey("repeat") && !date.isNullOrBlank()) {
                        // Moving the anchor of a repeat keeps its stored rule aligned with the new date.
                        next.copy(repeat = syncRepeatAnchorMap(updated.repeat, date))
                    } else {
                        next
                    }
                }
                "dueTime" -> updated.copy(dueTime = value as? String)
                "endDate" -> updated.copy(endDate = value as? String)
                "endTime" -> updated.copy(endTime = value as? String)
                "deadlineDate" -> updated.copy(deadlineDate = value as? String)
                "timezone" -> updated.copy(timezone = patch.optionalString("timezone")?.trim().orEmpty())
                "allDay" -> updated.copy(allDay = patch.optionalBoolean("allDay") ?: updated.allDay)
                "projectId" -> updated.copy(projectId = value as String)
                "categoryId" -> updated.copy(categoryId = value as? String)
                "parentId" -> updated.copy(parentId = patch.normalizedParentId())
                "checklistItems" -> updated.copy(checklistItems = patch.checklistItems("checklistItems"))
                "kanbanStatus" -> updated.copy(kanbanStatus = patch.kanbanStatusValue("kanbanStatus"))
                "sortOrder" -> updated.copy(sortOrder = patch.optionalSortOrder("sortOrder") ?: 0L)
                "tagNames" -> updated.copy(tagNames = patch.stringList("tagNames"))
                "reminderTimes" -> updated.copy(reminderTimes = patch.stringList("reminderTimes"))
                "repeat" -> updated.copy(repeat = patch.mapValue("repeat"))
                else -> updated
            }
        }
        if ((patch.containsKey("dueTime") || patch.containsKey("endTime")) &&
            !patch.containsKey("allDay")) {
            updated = updated.copy(
                allDay = updated.dueTime.isNullOrBlank() && updated.endTime.isNullOrBlank(),
            )
        }
        return updated
    }

    private fun validatePatch(patch: Map<String, Any?>) {
        val allowed = setOf(
            "title", "note", "url", "priority", "pinned", "dueDate", "dueTime",
            "endDate", "endTime", "deadlineDate", "timezone", "allDay",
            "projectId", "categoryId",
            "parentId", "checklistItems", "kanbanStatus", "sortOrder",
            "tagNames", "reminderTimes", "repeat",
        )
        val unknown = patch.keys - allowed
        if (unknown.isNotEmpty()) {
            throw invalid("不支持的字段：${unknown.joinToString()}")
        }
        if (patch.containsKey("title")) {
            val title = patch["title"] as? String
            if (title.isNullOrBlank()) {
                throw invalid("title 不能为空")
            }
        }
        patch.optionalString("note")
        patch.optionalString("url")
        if (patch.containsKey("priority") && patch["priority"] == null) {
            throw invalid("priority 不能为 null")
        }
        if (patch.containsKey("pinned") && patch["pinned"] == null) {
            throw invalid("pinned 不能为 null")
        }
        if (patch.containsKey("projectId") && patch["projectId"] == null) {
            throw invalid("projectId 不能为 null")
        }
        patch.optionalString("priority")?.let(::validatePriority)
        patch.optionalBoolean("pinned")
        patch.optionalString("projectId")
        if (patch.containsKey("priority")) {
            validatePriority(patch["priority"] as? String ?: "none")
        }
        patch.optionalDate("dueDate")
        patch.optionalClock("dueTime")
        patch.optionalDate("endDate")
        patch.optionalClock("endTime")
        patch.optionalDate("deadlineDate")
        if (patch.containsKey("projectId") && (patch["projectId"] as? String).isNullOrBlank()) {
            throw invalid("projectId 不能为空")
        }
        if (patch.containsKey("parentId")) {
            patch.optionalString("parentId")
        }
        if (patch.containsKey("timezone")) {
            patch.optionalTimeZone("timezone")
        }
        if (patch.containsKey("allDay")) {
            patch.optionalBoolean("allDay")
        }
        if (patch.containsKey("checklistItems")) {
            patch.checklistItems("checklistItems")
        }
        if (patch.containsKey("kanbanStatus")) {
            patch.kanbanStatusValue("kanbanStatus")
        }
        if (patch.containsKey("sortOrder")) {
            patch.optionalSortOrder("sortOrder")
        }
        patch.stringList("tagNames").forEach {
            if (it.isBlank() || it.length > 40) throw invalid("标签名称不合法")
        }
        patch.stringList("reminderTimes").forEach(::validClock)
        patch.mapValue("repeat")
    }

    private fun kanbanStatusIds(metadata: AgentMetadataSnapshot, projectId: String): List<String> {
        val applicable = metadata.kanbanStatuses.filter {
            it.projectId.isBlank() || it.projectId == projectId
        }.mapTo(linkedSetOf()) { it.id }
        if (applicable.isEmpty()) {
            // Lists without configured columns use the product's built-in default board columns.
            return listOf("doing", "short_term", "long_term", "completed", "abandoned")
        }
        return applicable.toList()
    }

    private fun validateKanbanStatus(metadata: AgentMetadataSnapshot, projectId: String, status: String) {
        val normalized = status.trim()
        if (normalized.isEmpty()) return
        val allowed = kanbanStatusIds(metadata, projectId)
        if (normalized !in allowed) {
            throw AgentToolFailure(
                "INVALID_ARGUMENT",
                "清单中不存在看板列：$normalized",
                mapOf("kanbanStatuses" to allowed),
            )
        }
    }

    private fun validateProject(metadata: AgentMetadataSnapshot, projectId: String) {
        val project = metadata.projects.firstOrNull { it.id == projectId }
            ?: throw AgentToolFailure(
                "PROJECT_NOT_FOUND",
                "清单不存在：$projectId",
                mapOf("projects" to metadata.projects.map { mapOf("id" to it.id, "name" to it.name) }),
            )
        if (project.archived) {
            throw invalid("清单已归档：$projectId")
        }
    }

    private fun validateCategory(metadata: AgentMetadataSnapshot, categoryId: String) {
        if (metadata.categories.none { it.id == categoryId }) {
            throw AgentToolFailure(
                "CATEGORY_NOT_FOUND",
                "分类不存在：$categoryId",
                mapOf("categories" to metadata.categories.map { mapOf("id" to it.id, "name" to it.name) }),
            )
        }
    }

    /** A parent must exist, must not be the task itself, and its chain must not loop or exceed 32 hops. */
    private suspend fun validateParent(parentId: String?, taskId: String) {
        if (parentId == null) return
        rejectReadOnlyTaskId(parentId)
        if (parentId == taskId) {
            throw invalid("父任务不能是任务自身")
        }
        val direct = store.getTask(parentId)
        if (direct == null || direct.deleted) {
            throw AgentToolFailure("PARENT_NOT_FOUND", "父任务不存在：$parentId")
        }
        // Walk the ancestor chain with a visited set so corrupt data or a self-parent cannot loop.
        var cursor: String? = parentId
        val visited = mutableSetOf<String>()
        var depth = 0
        while (cursor != null) {
            if (cursor == taskId) {
                throw invalid("父任务不能形成循环")
            }
            if (!visited.add(cursor)) {
                throw invalid("父任务链存在循环")
            }
            depth += 1
            if (depth > AGENT_MAX_PARENT_DEPTH) {
                throw invalid("父任务层级不能超过 32 层")
            }
            val ancestor = store.getTask(cursor)
            if (ancestor == null || ancestor.deleted) break
            cursor = ancestor.parentId
        }
    }

    private fun validatePriority(priority: String) {
        if (priority !in setOf("none", "low", "medium", "high")) {
            throw invalid("priority 只能是 none、low、medium 或 high")
        }
    }

    private fun validClock(value: String): String {
        if (!AGENT_CLOCK.matches(value)) {
            throw invalid("时间格式必须是 HH:mm")
        }
        return value
    }

    /** Ordinal escalation: EXPLICIT_CONFIRMED satisfies PREVIEW_CONFIRMED, never the reverse. */
    private fun requireApproval(call: AgentToolCall, required: AgentApproval) {
        if (call.approval.ordinal < required.ordinal) {
            throw AgentToolFailure("APPROVAL_REQUIRED", "需要用户确认后才能执行")
        }
    }

    /** Every state-changing tool must carry an idempotency key supplied by the runtime per call. */
    private fun requireOperationId(call: AgentToolCall): String {
        return call.operationId?.trim()?.takeIf { it.isNotEmpty() }
            ?: throw invalid("operationId 不能为空")
    }

    /** External calendar entries are read-only projections; never route them into task writes. */
    private fun rejectReadOnlyTaskId(taskId: String) {
        if (taskId.startsWith(EXTERNAL_CALENDAR_ID_PREFIX)) {
            throw AgentToolFailure(
                "READ_ONLY_EXTERNAL_EVENT",
                "外部日程只读，不能修改、完成、删除或移动；可以新建一个任务来记录。",
            )
        }
    }

    private fun rejectReadOnlyBatchTargets(args: Map<String, Any?>) {
        val raw = args["tasks"] as? List<*> ?: return
        raw.forEach { item ->
            val taskId = ((item as? Map<*, *>)?.get("taskId") as? String)?.trim().orEmpty()
            if (taskId.isNotEmpty()) rejectReadOnlyTaskId(taskId)
        }
    }

    /** Same `operationId` always yields the same task id; changing the hash input breaks replay. */
    private fun deterministicTaskId(operationId: String): String {
        val digest = MessageDigest.getInstance("SHA-256")
            .digest(("qinghui-agent:$operationId").toByteArray(Charsets.UTF_8))
        val hex = digest.joinToString("") { "%02x".format(it) }.take(24)
        return "task_$hex"
    }

    private fun ok(data: Map<String, Any?>): AgentToolResult = AgentToolResult(true, data = data)

    private fun invalid(message: String): AgentToolFailure = AgentToolFailure("INVALID_ARGUMENT", message)

    private fun notFound(message: String): AgentToolFailure = AgentToolFailure("NOT_FOUND", message)

    private fun conflict(message: String): AgentToolFailure =
        AgentToolFailure(QhControlPolicy.agentConflictCode, message)

}

private fun Map<String, Any?>.requireString(key: String): String =
    optionalString(key)?.takeIf { it.isNotBlank() }
        ?: throw AgentToolFailure("INVALID_ARGUMENT", "$key 不能为空")

private fun Map<String, Any?>.optionalString(key: String): String? {
    val value = this[key] ?: return null
    if (value !is String) {
        throw AgentToolFailure("INVALID_ARGUMENT", "$key 必须是字符串")
    }
    return value
}

private fun Map<String, Any?>.optionalBoolean(key: String): Boolean? {
    val value = this[key] ?: return null
    if (value !is Boolean) {
        throw AgentToolFailure("INVALID_ARGUMENT", "$key 必须是布尔值")
    }
    return value
}

private fun Map<String, Any?>.requireBoolean(key: String): Boolean =
    optionalBoolean(key) ?: throw AgentToolFailure("INVALID_ARGUMENT", "$key 不能为空")

private fun Map<String, Any?>.optionalInt(key: String): Int? {
    val value = this[key] ?: return null
    if (value !is Number) {
        throw AgentToolFailure("INVALID_ARGUMENT", "$key 必须是整数")
    }
    return value.toInt()
}

private fun Map<String, Any?>.requireVersion(): Long {
    val value = this["expectedVersion"]
    if (value !is Number || value.toLong() < 1) {
        throw AgentToolFailure("INVALID_ARGUMENT", "expectedVersion 必须是正整数")
    }
    return value.toLong()
}

private fun Map<String, Any?>.optionalDate(key: String): String? {
    val value = optionalString(key) ?: return null
    if (!AGENT_DATE.matches(value)) {
        throw AgentToolFailure("INVALID_ARGUMENT", "$key 必须是 YYYY-MM-DD")
    }
    return value
}

private fun Map<String, Any?>.optionalClock(key: String): String? {
    val value = optionalString(key) ?: return null
    if (!AGENT_CLOCK.matches(value)) {
        throw AgentToolFailure("INVALID_ARGUMENT", "$key 必须是 HH:mm")
    }
    return value
}

private fun Map<String, Any?>.stringList(key: String): List<String> {
    val value = this[key] ?: return emptyList()
    if (value !is List<*>) {
        throw AgentToolFailure("INVALID_ARGUMENT", "$key 必须是数组")
    }
    return value.map {
        it as? String ?: throw AgentToolFailure("INVALID_ARGUMENT", "$key 必须只包含字符串")
    }
}

@Suppress("UNCHECKED_CAST")
private fun Map<String, Any?>.mapValue(key: String): Map<String, Any?>? {
    val value = this[key] ?: return null
    if (value !is Map<*, *>) {
        throw AgentToolFailure("INVALID_ARGUMENT", "$key 必须是对象")
    }
    return value.entries.associate { entry ->
        val entryKey = entry.key as? String
            ?: throw AgentToolFailure("INVALID_ARGUMENT", "$key 的键必须是字符串")
        entryKey to entry.value
    }
}

/** Validate and normalize checklist items: at most 100, 500-character titles, no duplicate ids. */
private fun Map<String, Any?>.checklistItems(key: String): List<AgentChecklistItem> {
    if (!containsKey(key)) return emptyList()
    val value = this[key]
        ?: throw AgentToolFailure("INVALID_ARGUMENT", "$key 必须是数组")
    if (value !is List<*>) {
        throw AgentToolFailure("INVALID_ARGUMENT", "$key 必须是数组")
    }
    if (value.size > AGENT_MAX_CHECKLIST_ITEMS) {
        throw AgentToolFailure("INVALID_ARGUMENT", "清单项最多 $AGENT_MAX_CHECKLIST_ITEMS 项")
    }
    val items = value.mapIndexed { index, raw ->
        val item = raw as? Map<*, *>
            ?: throw AgentToolFailure("INVALID_ARGUMENT", "$key 的每一项必须是对象")
        val title = (item["title"] as? String)?.trim()
            ?: throw AgentToolFailure("INVALID_ARGUMENT", "清单项缺少标题")
        if (title.isEmpty()) {
            throw AgentToolFailure("INVALID_ARGUMENT", "清单项标题不能为空")
        }
        if (title.length > AGENT_MAX_CHECKLIST_TITLE) {
            throw AgentToolFailure(
                "INVALID_ARGUMENT",
                "清单项标题不能超过 $AGENT_MAX_CHECKLIST_TITLE 个字符",
            )
        }
        val completed = when (val completedValue = item["completed"]) {
            null -> false
            is Boolean -> completedValue
            else -> throw AgentToolFailure("INVALID_ARGUMENT", "清单项 completed 必须是布尔值")
        }
        val providedId = (item["id"] as? String)?.trim().orEmpty()
        AgentChecklistItem(
            // Missing ids get a deterministic fallback so repeated calls do not churn checklist rows.
            id = providedId.ifEmpty { stableChecklistId(index, title, completed) },
            title = title,
            completed = completed,
        )
    }
    if (items.map { it.id }.toSet().size != items.size) {
        throw AgentToolFailure("INVALID_ARGUMENT", "清单项 id 不能重复")
    }
    return items
}

/** Empty clears the kanban status; the value is stored as-is and never creates a column. */
private fun Map<String, Any?>.kanbanStatusValue(key: String): String {
    val status = optionalString(key)?.trim().orEmpty()
    if (status.length > AGENT_MAX_KANBAN_STATUS) {
        throw AgentToolFailure(
            "INVALID_ARGUMENT",
            "看板状态不能超过 $AGENT_MAX_KANBAN_STATUS 个字符",
        )
    }
    return status
}

private fun Map<String, Any?>.optionalSortOrder(key: String): Long? {
    if (!containsKey(key)) return null
    val value = this[key]
        ?: throw AgentToolFailure("INVALID_ARGUMENT", "$key 必须是非负整数")
    if (value !is Number) {
        throw AgentToolFailure("INVALID_ARGUMENT", "$key 必须是非负整数")
    }
    val result = value.toLong()
    if (result < 0 || value.toDouble() != result.toDouble()) {
        throw AgentToolFailure("INVALID_ARGUMENT", "$key 必须是非负整数")
    }
    return result
}

/** Empty clears the stored zone; otherwise the value must resolve to a known IANA zone. */
private fun Map<String, Any?>.optionalTimeZone(key: String): String? {
    val value = optionalString(key)?.trim().orEmpty()
    if (value.isEmpty()) return null
    return runCatching { java.time.ZoneId.of(value).id }.getOrElse {
        throw AgentToolFailure("INVALID_ARGUMENT", "$key 必须是有效的 IANA 时区")
    }
}

private fun Map<String, Any?>.normalizedParentId(): String? =
    optionalString("parentId")?.trim()?.takeIf { it.isNotEmpty() }

private fun stableChecklistId(index: Int, title: String, completed: Boolean): String {
    var hash = -2128831035
    for (byte in "$index|$title|$completed".toByteArray(Charsets.UTF_8)) {
        hash = hash xor (byte.toInt() and 0xff)
        hash *= 16777619
    }
    return "checklist_" + hash.toUInt().toString(16).padStart(8, '0')
}

private const val AGENT_MAX_CHECKLIST_ITEMS = QhControlPolicy.agentMaxChecklistItems
private const val AGENT_MAX_CHECKLIST_TITLE = QhControlPolicy.agentMaxChecklistTitle
private const val AGENT_MAX_KANBAN_STATUS = QhControlPolicy.agentMaxKanbanStatus
private const val AGENT_MAX_PARENT_DEPTH = QhControlPolicy.agentMaxParentDepth
private const val AGENT_MAX_BATCH_TASKS = QhControlPolicy.agentMaxBatch

private val AGENT_CLOCK = Regex("^([01]\\d|2[0-3]):[0-5]\\d$")
private val AGENT_DATE = Regex("^\\d{4}-\\d{2}-\\d{2}$")
private val AGENT_COLOR = Regex("^#([a-fA-F0-9]{6}|[a-fA-F0-9]{8})$")
private val FILTER_DATE_SCOPES = setOf("All", "Today", "Overdue", "Next7Days", "NoDate")

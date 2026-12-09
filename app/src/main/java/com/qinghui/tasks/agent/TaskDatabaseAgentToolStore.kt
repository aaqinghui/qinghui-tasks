package com.qinghui.tasks.agent

import android.content.Context
import com.qinghui.tasks.TaskFilterStore
import com.qinghui.tasks.data.AgentOperationRecord
import com.qinghui.tasks.data.SavedTaskFilter
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskCategory
import com.qinghui.tasks.data.TaskChecklistItem
import com.qinghui.tasks.data.TaskChecklistItems
import com.qinghui.tasks.data.TaskProject
import com.qinghui.tasks.data.TaskRepository
import com.qinghui.tasks.data.TaskTagIds
import com.qinghui.tasks.data.toFilterJson
import com.qinghui.tasks.sync.TaskCategoryStore
import com.qinghui.tasks.sync.TaskProjectStore
import org.json.JSONArray
import org.json.JSONObject
import java.time.Instant
import java.time.LocalDate
import java.util.UUID
import com.qinghui.tasks.data.Task as DbTask

/**
 * Production Agent tool store backed by the app's existing task database and metadata stores.
 *
 * Local revision tokens are opaque to the model. Android uses [Task.updatedAt] because the
 * domain model has no separate local version field; Harmony uses its native task version. Both
 * reject a stale write and never overwrite a newer task silently.
 */
class TaskDatabaseAgentToolStore(
    context: Context,
    private val tasks: TaskRepository,
) : AgentToolStore {
    private val appContext = context.applicationContext
    private val projectStore = TaskProjectStore(appContext)
    private val categoryStore = TaskCategoryStore(appContext)
    private val filterStore = TaskFilterStore(appContext)

    override suspend fun metadata(): AgentMetadataSnapshot {
        val projects = projectStore.all()
        val categories = categoryStore.active()
        val filters = filterStore.all()
        val tags = projects.flatMap { project ->
            project.tags.map { tag ->
                AgentTag(
                    id = tag.id,
                    projectId = project.id,
                    name = tag.name,
                    color = tag.color,
                )
            }
        }.distinctBy { it.id }
        return AgentMetadataSnapshot(
            revision = metadataRevision(projects, categories, filters),
            projects = projects.map { it.toAgentProject() },
            categories = categories.map { it.toAgentCategory() },
            tags = tags,
            filters = filters.map { it.toAgentFilter() },
        )
    }

    override suspend fun listTasks(query: AgentTaskQuery): AgentTaskPage {
        val metadata = metadata()
        val all = tasks.all(includeDeleted = false)
        val filtered = all.asSequence()
            .filter { task ->
                query.status == "all" ||
                    (query.status == "completed" && task.completed) ||
                    (query.status == "open" && !task.completed)
            }
            .filter { task -> query.projectId == null || task.projectId == query.projectId }
            .filter { task -> query.categoryId == null || task.categoryId == query.categoryId }
            .filter { task -> query.from == null || (task.scheduleDate.isNotBlank() && task.scheduleDate >= query.from) }
            .filter { task -> query.to == null || (task.scheduleDate.isNotBlank() && task.scheduleDate <= query.to) }
            .map { it.toAgentTask(metadata) }
            .filter { it.matchesSearch(query.query.orEmpty(), metadata.projects, metadata.categories) }
            .toList()
        val limited = filtered.take(query.limit)
        return AgentTaskPage(
            tasks = limited,
            revision = maxOf(metadata.revision, filtered.maxOfOrNull { it.updatedAt } ?: 0L),
            truncated = filtered.size > limited.size,
        )
    }

    override suspend fun getTask(id: String, includeDeleted: Boolean): AgentTask? {
        val task = tasks.agentTask(id) ?: return null
        if (task.deleted && !includeDeleted) return null
        return task.toAgentTask(metadata())
    }

    override suspend fun createTask(task: AgentTask): AgentMutation {
        val metadata = metadata()
        val existing = tasks.agentTask(task.id)
        if (existing != null && !existing.deleted) {
            return AgentMutation(existing.toAgentTask(metadata), metadata.revision, replayed = true)
        }
        val saved = tasks.insertAgentTask(task.toDbTask(metadata, existing = null))
        return AgentMutation(saved.toAgentTask(metadata), metadata.revision)
    }

    override suspend fun updateTask(task: AgentTask, expectedVersion: Long): AgentMutation {
        val metadata = metadata()
        val saved = tasks.updateAgentTask(task.id, expectedVersion) { current ->
            task.toDbTask(metadata, existing = current)
        } ?: throw AgentToolFailure("VERSION_CONFLICT", "任务已变化，请重新读取后再试")
        return AgentMutation(saved.toAgentTask(metadata), metadata.revision)
    }

    override suspend fun deleteTask(taskId: String, expectedVersion: Long): AgentMutation? {
        val metadata = metadata()
        val deleted = tasks.deleteAgentTask(taskId, expectedVersion)
            ?: return null
        return AgentMutation(deleted.toAgentTask(metadata), metadata.revision)
    }

    override suspend fun getOperation(operationId: String): AgentOperation? {
        val record = tasks.agentOperation(operationId) ?: return null
        return record.toAgentOperation()
    }

    override suspend fun putOperation(operation: AgentOperation) {
        val createdAt = tasks.agentOperation(operation.id)?.createdAt ?: operation.createdAt
        tasks.putAgentOperation(operation.toRecord(createdAt))
    }

    private fun metadataRevision(
        projects: List<TaskProject>,
        categories: List<TaskCategory>,
        filters: List<SavedTaskFilter>,
    ): Long = maxOf(
        1L,
        projects.maxOfOrNull { it.modifiedAt } ?: 0L,
        categories.maxOfOrNull { it.updatedAt } ?: 0L,
        filters.maxOfOrNull { it.updatedAt } ?: 0L,
    )

    private fun TaskProject.toAgentProject() = AgentProject(
        id = id,
        name = name,
        color = color,
        archived = archived,
        version = modifiedAt.coerceAtLeast(1L),
    )

    private fun TaskCategory.toAgentCategory() = AgentCategory(
        id = id,
        name = name,
        color = color,
        icon = icon,
        version = updatedAt.coerceAtLeast(1L),
    )

    private fun SavedTaskFilter.toAgentFilter() = AgentFilter(
        id = id,
        name = name,
        criteria = jsonToMap(criteria.toFilterJson()),
        version = version.coerceAtLeast(1L),
    )

    private fun Task.toAgentTask(metadata: AgentMetadataSnapshot): AgentTask {
        val projectTags = metadata.projects
            .firstOrNull { it.id == projectId }
            ?.let { project -> metadata.tags.filter { it.projectId == project.id } }
            .orEmpty()
        val tagNames = TaskTagIds.decode(tagIdsJson).mapNotNull { id ->
            projectTags.firstOrNull { it.id == id }?.name
        }
        return AgentTask(
            id = id,
            title = title,
            note = note,
            url = url.takeIf { it.isNotBlank() },
            projectId = projectId,
            categoryId = categoryId.takeIf { it.isNotBlank() },
            priority = priority.wireValue,
            pinned = pinned,
            completed = completed,
            status = when {
                completed -> "completed"
                isAbandoned -> "abandoned"
                else -> "open"
            },
            dueDate = dueDate.takeIf { it.isNotBlank() },
            dueTime = dueTime.takeIf { it.isNotBlank() },
            endDate = endDate.takeIf { it.isNotBlank() },
            endTime = endTime.takeIf { it.isNotBlank() },
            deadlineDate = deadlineDate.takeIf { it.isNotBlank() },
            timezone = timezone,
            allDay = allDay,
            parentId = parentId?.takeIf { it.isNotBlank() },
            checklistItems = checklistItems.map { item ->
                AgentChecklistItem(
                    id = item.id,
                    title = item.title,
                    completed = item.completed,
                )
            },
            kanbanStatus = kanbanStatus,
            sortOrder = sortOrder,
            tagNames = tagNames,
            reminderTimes = decodeStringList(reminderTimesJson),
            repeat = repeatJson.takeIf { it.isNotBlank() }?.let { jsonToMap(JSONObject(it)) },
            version = updatedAt,
            createdAt = parseInstant(createdAt) ?: updatedAt,
            updatedAt = updatedAt,
            completedAt = completedAt,
            deleted = deleted,
            deletedAt = deletedAt,
        )
    }

    private fun AgentTask.toDbTask(metadata: AgentMetadataSnapshot, existing: Task?): DbTask {
        val projectTags = metadata.tags.filter { it.projectId == projectId }
        val tagIds = tagNames.mapNotNull { name ->
            projectTags.firstOrNull { it.name == name }?.id
        }
        val unknown = tagNames.filterNot { name -> projectTags.any { it.name == name } }
        if (unknown.isNotEmpty()) {
            throw AgentToolFailure(
                "TAG_NOT_FOUND",
                "项目中不存在标签：${unknown.joinToString("、")}",
            )
        }
        val base = existing ?: DbTask(
            id = id.ifBlank { UUID.randomUUID().toString() },
            title = title,
            createdAt = Instant.ofEpochMilli(createdAt).toString(),
        )
        return base.copy(
            title = title,
            note = note,
            url = url.orEmpty(),
            projectId = projectId,
            categoryId = categoryId?.takeIf { it.isNotBlank() } ?: "life",
            tagIdsJson = TaskTagIds.encode(tagIds),
            dueDate = dueDate.orEmpty(),
            dueTime = dueTime.orEmpty(),
            endDate = endDate.orEmpty(),
            endTime = endTime.orEmpty(),
            deadlineDate = deadlineDate.orEmpty(),
            timezone = timezone.ifBlank { base.timezone },
            allDay = allDay,
            priority = com.qinghui.tasks.data.TaskPriority.fromWire(priority),
            pinned = pinned,
            completed = completed,
            completedAt = completedAt,
            parentId = parentId?.takeIf { it.isNotBlank() },
            checklistItemsJson = TaskChecklistItems.encode(
                checklistItems.map { item ->
                    TaskChecklistItem(id = item.id, title = item.title, completed = item.completed)
                },
            ),
            kanbanStatus = kanbanStatus,
            sortOrder = sortOrder,
            reminderTimesJson = if (reminderTimes.isEmpty()) "" else JSONArray(reminderTimes).toString(),
            repeatJson = repeat?.let { mapToJson(it).toString() }.orEmpty(),
            updatedAt = maxOf(updatedAt, System.currentTimeMillis()),
            dirty = true,
            deleted = existing?.deleted ?: false,
        )
    }

    private fun AgentOperationRecord.toAgentOperation() = AgentOperation(
        id = id,
        tool = tool,
        status = when (status) {
            AgentOperationRecord.DONE -> AgentOperationStatus.DONE
            else -> AgentOperationStatus.PENDING
        },
        taskId = taskId.takeIf { it.isNotBlank() },
        expectedVersion = expectedVersion,
        intent = intentJson.takeIf { it.isNotBlank() }?.let { jsonToMap(JSONObject(it)) }.orEmpty(),
        result = resultJson.takeIf { it.isNotBlank() }?.let { jsonToMap(JSONObject(it)) },
        error = error.takeIf { it.isNotBlank() },
        updatedAt = updatedAt,
    )

    private fun AgentOperation.toRecord(createdAt: Long) = AgentOperationRecord(
        id = id,
        tool = tool,
        status = when (status) {
            AgentOperationStatus.DONE -> AgentOperationRecord.DONE
            else -> AgentOperationRecord.PENDING
        },
        taskId = taskId.orEmpty(),
        expectedVersion = expectedVersion,
        intentJson = if (intent.isEmpty()) "" else mapToJson(intent).toString(),
        resultJson = result?.let { mapToJson(it).toString() }.orEmpty(),
        error = error.orEmpty(),
        createdAt = createdAt,
        updatedAt = updatedAt,
    )

    private fun parseInstant(raw: String): Long? =
        runCatching { Instant.parse(raw).toEpochMilli() }.getOrNull()

    private fun decodeStringList(raw: String): List<String> = runCatching {
        val array = JSONArray(raw)
        buildList {
            for (index in 0 until array.length()) {
                val value = array.optString(index, "").trim()
                if (value.isNotEmpty()) add(value)
            }
        }
    }.getOrDefault(emptyList())

    private fun jsonToMap(json: JSONObject): Map<String, Any?> = buildMap {
        val keys = json.keys()
        while (keys.hasNext()) {
            val key = keys.next()
            put(key, jsonValue(json.opt(key)))
        }
    }

    private fun jsonValue(value: Any?): Any? = when (value) {
        null, JSONObject.NULL -> null
        is JSONObject -> jsonToMap(value)
        is JSONArray -> buildList {
            for (index in 0 until value.length()) add(jsonValue(value.opt(index)))
        }
        else -> value
    }

    private fun mapToJson(map: Map<String, Any?>): JSONObject = JSONObject().apply {
        map.forEach { (key, value) -> put(key, toJsonValue(value)) }
    }

    private fun toJsonValue(value: Any?): Any = when (value) {
        null -> JSONObject.NULL
        is Map<*, *> -> JSONObject().apply {
            value.forEach { (key, item) -> put(key.toString(), toJsonValue(item)) }
        }
        is List<*> -> JSONArray().apply { value.forEach { put(toJsonValue(it)) } }
        else -> value
    }
}

/**
 * Wire models for the Pi runtime tool contract: requests, the idempotency ledger, metadata, task
 * payloads and the read-only external projection.
 *
 * `toMap()` shapes are consumed verbatim by the runtime and the model; field names and null
 * semantics are part of the contract (docs/agent-tools.schema.json, docs/AGENT_TOOL_AUDIT.md).
 * The current 24-tool catalog lives in tools/agent-runtime/src/tools.mjs, Android
 * [AgentToolCatalog] and Harmony agent/AgentSettingsModels.ets; keep them aligned.
 */
package com.qinghui.tasks.agent

import java.time.Instant

/** Approval escalation sent by the runtime; `ordinal` order is relied on by AgentToolExecutor. */
enum class AgentApproval {
    NONE,
    PREVIEW_CONFIRMED,
    EXPLICIT_CONFIRMED,
}

enum class AgentOperationStatus {
    PENDING,
    DONE,
}

/** Idempotency ledger row: a DONE operation replays [result] instead of mutating again. */
data class AgentOperation(
    val id: String,
    val tool: String,
    val status: AgentOperationStatus,
    val taskId: String? = null,
    val expectedVersion: Long? = null,
    val intent: Map<String, Any?> = emptyMap(),
    val result: Map<String, Any?>? = null,
    val error: String? = null,
    val createdAt: Long = System.currentTimeMillis(),
    val updatedAt: Long = System.currentTimeMillis(),
)

data class AgentProject(
    val id: String,
    val name: String,
    val color: String = "#4772FA",
    val icon: String = "",
    val archived: Boolean = false,
    val version: Long = 1,
)

data class AgentCategory(
    val id: String,
    val name: String,
    val color: String = "#4FAF91",
    val icon: String = "☘️",
    val version: Long = 1,
)

data class AgentTag(
    val id: String,
    val projectId: String,
    val name: String,
    val color: String = "#4772FA",
    val version: Long = 1,
)

data class AgentFilter(
    val id: String,
    val name: String,
    val criteria: Map<String, Any?> = emptyMap(),
    val version: Long = 1,
)

data class AgentKanbanStatus(
    val id: String,
    val name: String,
    val projectId: String = "",
    val color: String = "",
    val sort: Int = 0,
    val version: Long = 1,
)

/**
 * Point-in-time metadata and its opaque local revision. `folders` is always empty because folders
 * are not part of the agent tool surface; the runtime receives a stable empty array.
 */
data class AgentMetadataSnapshot(
    val revision: Long,
    val projects: List<AgentProject>,
    val categories: List<AgentCategory>,
    val tags: List<AgentTag> = emptyList(),
    val filters: List<AgentFilter> = emptyList(),
    val kanbanStatuses: List<AgentKanbanStatus> = emptyList(),
) {
    fun toMap(): Map<String, Any?> = mapOf(
        "revision" to revision,
        "projects" to projects.map { project ->
            mapOf(
                "id" to project.id,
                "name" to project.name,
                "color" to project.color,
                "icon" to project.icon,
                "archived" to project.archived,
                "version" to project.version,
                "tags" to tags.filter { it.projectId == project.id }.map { it.toMap() },
            )
        },
        "categories" to categories.map { category ->
            mapOf(
                "id" to category.id,
                "name" to category.name,
                "color" to category.color,
                "icon" to category.icon,
                "version" to category.version,
            )
        },
        "tags" to tags.map { it.toMap() },
        "filters" to filters.map { filter ->
            mapOf(
                "id" to filter.id,
                "name" to filter.name,
                "criteria" to filter.criteria,
                "version" to filter.version,
            )
        },
        "folders" to emptyList<Any>(),
        "kanbanStatuses" to kanbanStatuses.map { status ->
            mapOf(
                "id" to status.id,
                "name" to status.name,
                "projectId" to status.projectId,
                "color" to status.color,
                "sort" to status.sort,
                "version" to status.version,
            )
        },
    )
}

fun AgentTag.toMap(): Map<String, Any?> = mapOf(
    "id" to id,
    "projectId" to projectId,
    "name" to name,
    "color" to color,
    "version" to version,
)

fun AgentProject.toMap(): Map<String, Any?> = mapOf(
    "id" to id,
    "name" to name,
    "color" to color,
    "icon" to icon,
    "archived" to archived,
    "version" to version,
)

fun AgentCategory.toMap(): Map<String, Any?> = mapOf(
    "id" to id,
    "name" to name,
    "color" to color,
    "icon" to icon,
    "version" to version,
)

fun AgentFilter.toMap(): Map<String, Any?> = mapOf(
    "id" to id,
    "name" to name,
    "criteria" to criteria,
    "version" to version,
)

data class AgentChecklistItem(
    val id: String,
    val title: String,
    val completed: Boolean = false,
) {
    fun toMap(): Map<String, Any?> = mapOf(
        "id" to id,
        "title" to title,
        "completed" to completed,
    )
}

/**
 * Task payload shared with the runtime. `version` is the local revision token (Android updatedAt),
 * [status] distinguishes open/completed/abandoned, and [toMap] adds wire-only fields
 * (`workspaceId`, `updatedBy`, `tagIds`) expected by the runtime tool schemas.
 */
data class AgentTask(
    val id: String,
    val title: String,
    val note: String = "",
    val url: String? = null,
    val projectId: String = "inbox",
    val categoryId: String? = null,
    val priority: String = "none",
    val pinned: Boolean = false,
    val completed: Boolean = false,
    val status: String = "open",
    val dueDate: String? = null,
    val dueTime: String? = null,
    val endDate: String? = null,
    val endTime: String? = null,
    val deadlineDate: String? = null,
    val timezone: String = "",
    val allDay: Boolean = false,
    val parentId: String? = null,
    val checklistItems: List<AgentChecklistItem> = emptyList(),
    val kanbanStatus: String = "",
    val sortOrder: Long = 0L,
    val tagNames: List<String> = emptyList(),
    val reminderTimes: List<String> = emptyList(),
    val repeat: Map<String, Any?>? = null,
    val version: Long = 1,
    val createdAt: Long = System.currentTimeMillis(),
    val updatedAt: Long = System.currentTimeMillis(),
    val completedAt: Long? = null,
    val deleted: Boolean = false,
    val deletedAt: Long? = null,
) {
    fun toMap(): Map<String, Any?> = mapOf(
        "id" to id,
        "workspaceId" to "local",
        "parentId" to parentId,
        "projectId" to projectId,
        "categoryId" to categoryId,
        "kanbanColumnId" to kanbanStatus.takeIf { it.isNotBlank() },
        "kanbanStatus" to kanbanStatus,
        "title" to title,
        "note" to note,
        "url" to url,
        "priority" to priority,
        "pinned" to pinned,
        "completed" to completed,
        "status" to status,
        "deadlineDate" to deadlineDate,
        "dueDate" to dueDate,
        "dueTime" to dueTime,
        "endDate" to endDate,
        "endTime" to endTime,
        "timezone" to timezone,
        "allDay" to allDay,
        "sortOrder" to sortOrder,
        "completedAt" to completedAt?.let { iso(it) },
        "createdAt" to iso(createdAt),
        "updatedAt" to iso(updatedAt),
        "deleted" to deleted,
        "deletedAt" to deletedAt?.let { iso(it) },
        "version" to version,
        "updatedBy" to "agent",
        "checklistItems" to checklistItems.map { it.toMap() },
        "reminderTimes" to reminderTimes,
        "tagIds" to emptyList<Any>(),
        "tagNames" to tagNames,
        "repeat" to repeat,
    )

    private fun iso(value: Long): String = Instant.ofEpochMilli(value).toString()
}

/** Shared keyword matching for task_list: title, note, URL, checklist titles, tags, project,
 * category and the raw kanban status value. Missing kanban column names are not invented. */
fun AgentTask.matchesSearch(
    query: String,
    projects: List<AgentProject> = emptyList(),
    categories: List<AgentCategory> = emptyList(),
): Boolean {
    val needle = query.trim()
    if (needle.isEmpty()) return true
    fun String?.hit(): Boolean = this?.contains(needle, ignoreCase = true) == true
    if (title.hit() || note.hit() || url.hit()) return true
    if (checklistItems.any { it.title.hit() }) return true
    if (tagNames.any { it.hit() }) return true
    if (projects.firstOrNull { it.id == projectId }?.name.hit() == true) return true
    if (categories.firstOrNull { it.id == categoryId }?.name.hit() == true) return true
    return kanbanStatus.hit()
}

data class AgentTaskQuery(
    val from: String? = null,
    val to: String? = null,
    val projectId: String? = null,
    val categoryId: String? = null,
    val status: String = "all",
    val query: String? = null,
    val limit: Int = 100,
)

/** Page of tasks plus the external calendar projection and its coverage metadata. */
data class AgentTaskPage(
    val tasks: List<AgentTask>,
    val revision: Long,
    val truncated: Boolean,
    val externalEvents: List<AgentExternalEvent> = emptyList(),
    val externalTruncated: Boolean = false,
    val externalStatus: String = "not_configured",
    val externalFrom: String = "",
    val externalTo: String = "",
    val externalReason: String = "",
    val externalFetchedAt: String = "",
    val externalCoverageFrom: String = "",
    val externalCoverageTo: String = "",
    val warnings: List<String> = emptyList(),
)

/** Read-only external calendar event; returned beside tasks, never as a writable task. */
data class AgentExternalEvent(
    val id: String,
    val title: String,
    val description: String = "",
    val location: String = "",
    val startDate: String,
    val endDate: String,
    val startTime: String = "",
    val endTime: String = "",
    val allDay: Boolean = false,
    val timezone: String = "",
    val status: String = "confirmed",
    val sourceName: String = "",
    val calendarName: String = "",
    val calendarColor: String = "#5479D4",
    val recurring: Boolean = false,
    val url: String = "",
) {
    fun toMap(): Map<String, Any?> = mapOf(
        "id" to id,
        "title" to title,
        "description" to description,
        "location" to location,
        "startDate" to startDate,
        "endDate" to endDate,
        "startTime" to startTime,
        "endTime" to endTime,
        "allDay" to allDay,
        "timezone" to timezone,
        "status" to status,
        "source" to "external_calendar",
        "sourceName" to sourceName,
        "calendarName" to calendarName,
        "calendarColor" to calendarColor,
        "recurring" to recurring,
        "url" to url,
        "readOnly" to true,
    )
}

/** Keyword matching for external events: title, description, location, source and calendar. */
fun AgentExternalEvent.matchesSearch(query: String): Boolean {
    val needle = query.trim()
    if (needle.isEmpty()) return true
    fun String?.hit(): Boolean = this?.contains(needle, ignoreCase = true) == true
    return title.hit() || description.hit() || location.hit() || sourceName.hit() || calendarName.hit()
}

/** Store write outcome; [replayed] means the row already contained this operation's effect. */
data class AgentMutation(
    val task: AgentTask,
    val revision: Long,
    val replayed: Boolean = false,
)

/** One invocation; [approval] stays NONE until the runtime's approval bridge flips it. */
data class AgentToolCall(
    val name: String,
    val arguments: Map<String, Any?> = emptyMap(),
    val operationId: String? = null,
    val approval: AgentApproval = AgentApproval.NONE,
)

/**
 * Stable tool envelope. [code] is empty only on success; errors carry a stable machine code and a
 * user-facing Chinese [message] the runtime can show without parsing prose.
 */
data class AgentToolResult(
    val ok: Boolean,
    val code: String = "",
    val message: String = "",
    val data: Map<String, Any?> = emptyMap(),
    val details: Map<String, Any?> = emptyMap(),
)

class AgentToolFailure(
    val code: String,
    message: String,
    val details: Map<String, Any?> = emptyMap(),
) : Exception(message)

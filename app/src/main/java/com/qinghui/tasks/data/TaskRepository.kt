package com.qinghui.tasks.data

import android.content.Context
import com.qinghui.tasks.sync.TaskKanbanStatusStore
import com.qinghui.tasks.sync.TaskProjectStore
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONObject

internal data class TaskScreenData(
    val tasks: List<Task>,
    val conflicts: List<Task>,
    val projects: List<TaskProject>,
    val kanbanStatuses: List<TaskKanbanStatus>,
)

class TaskRepository(
    context: Context,
    databaseName: String = "qinghui_tasks.db",
) {
    private val appContext = context.applicationContext
    private val database = TaskDatabase(appContext, databaseName)

    suspend fun all(includeDeleted: Boolean = false): List<Task> = withContext(Dispatchers.IO) { database.all(includeDeleted) }

    internal suspend fun loadScreenData(
        projects: TaskProjectStore,
        statuses: TaskKanbanStatusStore,
    ): TaskScreenData = withContext(Dispatchers.IO) {
        val rows = database.all(includeDeleted = true)
        val organizer = database.organizer()
        TaskScreenData(
            tasks = rows.filterNot { it.deleted },
            conflicts = rows.filter { it.hasAnySyncConflict },
            projects = organizer.projectOverlay(projects.legacy()),
            kanbanStatuses = organizer.boardColumnOverlay(statuses.legacy()),
        )
    }

    suspend fun save(task: Task) = withContext(Dispatchers.IO) {
        database.save(task)
        TaskEvents.notifyChanged(appContext)
    }

    internal suspend fun agentOperation(id: String): AgentOperationRecord? = withContext(Dispatchers.IO) {
        database.agentOperation(id)
    }

    internal suspend fun agentTask(id: String): Task? = withContext(Dispatchers.IO) {
        database.byId(id)
    }

    internal suspend fun putAgentOperation(record: AgentOperationRecord) = withContext(Dispatchers.IO) {
        database.putAgentOperation(record)
    }

    internal suspend fun insertAgentTask(task: Task): Task = withContext(Dispatchers.IO) {
        database.insertAgentTask(task).also { TaskEvents.notifyChanged(appContext) }
    }

    internal suspend fun updateAgentTask(
        id: String,
        expectedVersion: Long,
        mutate: (Task) -> Task,
    ): Task? = withContext(Dispatchers.IO) {
        database.updateAgentTask(id, expectedVersion, mutate).also {
            if (it != null) TaskEvents.notifyChanged(appContext)
        }
    }

    internal suspend fun deleteAgentTask(id: String, expectedVersion: Long): Task? = withContext(Dispatchers.IO) {
        database.deleteAgentTask(id, expectedVersion, System.currentTimeMillis()).also {
            if (it != null) TaskEvents.notifyChanged(appContext)
        }
    }

    suspend fun upsertAll(tasks: List<Task>) = withContext(Dispatchers.IO) {
        database.upsertAll(tasks)
        TaskEvents.notifyChanged(appContext)
    }

    internal suspend fun editTaskRows(
        ids: Set<String>,
        plan: (List<Task>) -> TaskEditBatch,
    ): TaskEditBatch = withContext(Dispatchers.IO) {
        database.editTaskRows(ids, plan).also { if (it.edits.isNotEmpty()) TaskEvents.notifyChanged(appContext) }
    }

    internal suspend fun reorderTasks(request: TaskReorder): TaskEditBatch = withContext(Dispatchers.IO) {
        database.editProjectTasks(request.group.projectId) { planTaskReorder(it, request) }
            .also { if (it.edits.isNotEmpty()) TaskEvents.notifyChanged(appContext) }
    }

    suspend fun insertMissing(tasks: List<Task>): Int = withContext(Dispatchers.IO) {
        database.insertMissing(tasks).also { if (it > 0) TaskEvents.notifyChanged(appContext) }
    }

    suspend fun applySyncResult(
        rows: List<Task>,
        observedLocal: List<Task>,
        deleteIds: Set<String>,
    ) = withContext(Dispatchers.IO) {
        database.applySyncResult(rows, observedLocal, deleteIds)
        if (rows.isNotEmpty() || deleteIds.isNotEmpty()) TaskEvents.notifyChanged(appContext)
    }

    suspend fun delete(task: Task, preserveTombstone: Boolean = false) = withContext(Dispatchers.IO) {
        database.softDelete(task.id, preserveTombstone)
        TaskEvents.notifyChanged(appContext)
    }

    internal suspend fun recentlyDeleted(retentionDays: Int): List<Task> = withContext(Dispatchers.IO) {
        database.purgeExpiredTrash(retentionDays, System.currentTimeMillis())
        database.recentlyDeleted()
    }

    internal suspend fun purgeExpiredTrash(retentionDays: Int): Int = withContext(Dispatchers.IO) {
        database.purgeExpiredTrash(retentionDays, System.currentTimeMillis()).also {
            if (it > 0) TaskEvents.notifyChanged(appContext)
        }
    }

    internal suspend fun purgeFromTrash(ids: List<String>): List<Task> = withContext(Dispatchers.IO) {
        database.purgeFromTrash(ids, System.currentTimeMillis()).also {
            if (it.isNotEmpty()) TaskEvents.notifyChanged(appContext)
        }
    }

    internal suspend fun purgeFromTrash(id: String): Task? = purgeFromTrash(listOf(id)).singleOrNull()

    internal suspend fun clearTrashPurge(ids: List<String>): List<Task> = withContext(Dispatchers.IO) {
        database.clearTrashPurge(ids, System.currentTimeMillis()).also {
            if (it.isNotEmpty()) TaskEvents.notifyChanged(appContext)
        }
    }

    internal suspend fun clearTrashPurge(id: String): Task? = clearTrashPurge(listOf(id)).singleOrNull()

    internal suspend fun restore(id: String, project: TaskProject): Task = withContext(Dispatchers.IO) {
        database.restore(id, project).also { TaskEvents.notifyChanged(appContext) }
    }

    suspend fun resolveConflict(task: Task, useSiyuanVersion: Boolean) = withContext(Dispatchers.IO) {
        if (useSiyuanVersion) {
            if (task.conflictRemoteDeleted) {
                database.save(task.markDeleted(System.currentTimeMillis(), pending = false)
                    .copy(conflictRemoteDeleted = false, conflictRemoteJson = "", baselineJson = ""))
            } else {
                val remote = JSONObject(task.conflictRemoteJson)
                database.save(Task.fromSiYuan(task.id, remote, task))
            }
        } else if (task.conflictRemoteDeleted) {
            database.save(
                task.copy(
                    baselineJson = "",
                    remoteJson = task.remoteJson,
                    dirty = true,
                    conflictRemoteJson = "",
                    conflictRemoteDeleted = false,
                    updatedAt = System.currentTimeMillis(),
                ),
            )
        } else {
            database.save(
                task.copy(
                    remoteJson = task.conflictRemoteJson,
                    baselineJson = task.conflictRemoteJson,
                    dirty = true,
                    conflictRemoteJson = "",
                    conflictRemoteDeleted = false,
                    updatedAt = System.currentTimeMillis(),
                ),
            )
        }
    }

    suspend fun close() = withContext(Dispatchers.IO) { database.close() }
}

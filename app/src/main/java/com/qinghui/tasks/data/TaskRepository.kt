package com.qinghui.tasks.data

import android.content.Context
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONObject

class TaskRepository(
    context: Context,
    databaseName: String = "qinghui_tasks.db",
) {
    private val appContext = context.applicationContext
    private val database = TaskDatabase(appContext, databaseName)

    suspend fun all(includeDeleted: Boolean = false): List<Task> = withContext(Dispatchers.IO) { database.all(includeDeleted) }

    suspend fun save(task: Task) = withContext(Dispatchers.IO) {
        database.save(task)
        TaskEvents.notifyChanged(appContext)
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
        acknowledgedHttpIds: Set<String> = emptySet(),
    ) = withContext(Dispatchers.IO) {
        database.applySyncResult(rows, observedLocal, deleteIds, acknowledgedHttpIds)
        if (rows.isNotEmpty() || deleteIds.isNotEmpty()) TaskEvents.notifyChanged(appContext)
    }

    suspend fun delete(task: Task, preserveTombstone: Boolean = false) = withContext(Dispatchers.IO) {
        database.softDelete(task.id, preserveTombstone)
        TaskEvents.notifyChanged(appContext)
    }

    internal suspend fun recentlyDeleted(): List<Task> = withContext(Dispatchers.IO) { database.recentlyDeleted() }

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

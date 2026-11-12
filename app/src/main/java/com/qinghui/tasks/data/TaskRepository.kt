package com.qinghui.tasks.data

import android.content.Context
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONObject

class TaskRepository(context: Context) {
    private val appContext = context.applicationContext
    private val database = TaskDatabase(context.applicationContext)

    suspend fun all(includeDeleted: Boolean = false): List<Task> = withContext(Dispatchers.IO) { database.all(includeDeleted) }

    suspend fun save(task: Task) = withContext(Dispatchers.IO) {
        database.save(task)
        TaskEvents.notifyChanged(appContext)
    }

    suspend fun saveAll(tasks: List<Task>) = withContext(Dispatchers.IO) {
        database.saveAll(tasks)
        TaskEvents.notifyChanged(appContext)
    }

    suspend fun insertMissing(tasks: List<Task>): Int = withContext(Dispatchers.IO) {
        database.insertMissing(tasks).also { if (it > 0) TaskEvents.notifyChanged(appContext) }
    }

    suspend fun applySyncResult(rows: List<Task>, observedLocal: List<Task>, deleteIds: Set<String>) =
        withContext(Dispatchers.IO) {
            database.applySyncResult(rows, observedLocal, deleteIds)
            if (rows.isNotEmpty() || deleteIds.isNotEmpty()) TaskEvents.notifyChanged(appContext)
        }

    suspend fun delete(task: Task, preserveTombstone: Boolean = false) = withContext(Dispatchers.IO) {
        if (task.baselineJson.isBlank() && !preserveTombstone) database.delete(task.id)
        else database.save(task.copy(deleted = true, dirty = true, updatedAt = System.currentTimeMillis()))
        TaskEvents.notifyChanged(appContext)
    }

    suspend fun resolveConflict(task: Task, useSiyuanVersion: Boolean) = withContext(Dispatchers.IO) {
        if (useSiyuanVersion) {
            if (task.conflictRemoteDeleted) {
                database.delete(task.id)
            } else {
                val remote = JSONObject(task.conflictRemoteJson)
                database.save(Task.fromSiYuan(task.id, remote))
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

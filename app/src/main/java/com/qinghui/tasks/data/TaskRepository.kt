package com.qinghui.tasks.data

import android.content.Context
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

class TaskRepository(context: Context) {
    private val database = TaskDatabase(context.applicationContext)

    suspend fun all(includeDeleted: Boolean = false): List<Task> = withContext(Dispatchers.IO) { database.all(includeDeleted) }

    suspend fun save(task: Task) = withContext(Dispatchers.IO) { database.save(task) }

    suspend fun saveAll(tasks: List<Task>) = withContext(Dispatchers.IO) { database.saveAll(tasks) }

    suspend fun delete(task: Task) = withContext(Dispatchers.IO) {
        if (task.baselineJson.isBlank()) database.delete(task.id)
        else database.save(task.copy(deleted = true, dirty = true, updatedAt = System.currentTimeMillis()))
    }

    suspend fun close() = withContext(Dispatchers.IO) { database.close() }
}

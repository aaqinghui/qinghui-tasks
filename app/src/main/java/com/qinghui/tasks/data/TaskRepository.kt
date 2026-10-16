package com.qinghui.tasks.data

import android.content.Context
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

class TaskRepository(context: Context) {
    private val database = TaskDatabase(context.applicationContext)

    suspend fun all(): List<Task> = withContext(Dispatchers.IO) { database.all() }

    suspend fun save(task: Task) = withContext(Dispatchers.IO) { database.save(task) }

    suspend fun saveAll(tasks: List<Task>) = withContext(Dispatchers.IO) { database.saveAll(tasks) }

    suspend fun delete(id: String) = withContext(Dispatchers.IO) { database.delete(id) }

    suspend fun close() = withContext(Dispatchers.IO) { database.close() }
}

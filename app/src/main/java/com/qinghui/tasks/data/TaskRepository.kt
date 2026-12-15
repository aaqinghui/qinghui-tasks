// Android IO boundary for tasks: every method hops to Dispatchers.IO because SQLite is blocking,
// and successful writes broadcast TaskEvents so the UI and Agent host refresh. loadScreenData
// overlays organizer metadata (project/tag/board-column edits) on the legacy metadata snapshot.
// Harmony counterpart: harmony/entry/src/main/ets/data/TaskRepository.ets.
package com.qinghui.tasks.data

import android.content.Context
import com.qinghui.tasks.sync.TaskKanbanStatusStore
import com.qinghui.tasks.sync.TaskProjectStore
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

internal data class TaskScreenData(
    val tasks: List<Task>,
    val conflicts: List<Task>,
    val categories: List<TaskCategory>,
    val folders: List<ProjectFolder>,
    val filters: List<SavedTaskFilter>,
    val hiddenKeys: Set<String>,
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
        val metadata = database.metadata()
        val organizer = database.organizer()
        // Organizer rows are the newer truth for projects, tags and board columns; the legacy
        // metadata tables still supply rows that predate the organizer store.
        TaskScreenData(
            // Keep all four metadata queries off the UI thread, using the same database.
            categories = metadata.categories().filter { it.deletedAt == null },
            folders = metadata.folders(),
            filters = metadata.savedFilters().filterNot { it.deleted },
            hiddenKeys = metadata.hiddenFilterKeys(),
            tasks = rows.filterNot { it.deleted },
            conflicts = rows.filter { it.hasHttpSyncConflict },
            projects = organizer.projectOverlay(projects.legacy()),
            kanbanStatuses = organizer.boardColumnOverlay(statuses.legacy()),
        )
    }

    suspend fun save(task: Task): Task = withContext(Dispatchers.IO) {
        database.save(task).also { TaskEvents.notifyChanged(appContext) }
    }

    internal suspend fun insertWithDraftTags(task: Task, tags: List<ProjectTag>): Task = withContext(Dispatchers.IO) {
        database.insertWithDraftTags(task, tags).also { TaskEvents.notifyChanged(appContext) }
    }

    suspend fun byId(id: String): Task? = withContext(Dispatchers.IO) { database.byId(id) }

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

    internal suspend fun restoreBackup(payload: TaskBackupPayload): TaskBackupRestoreResult = withContext(Dispatchers.IO) {
        database.restoreBackup(payload).also {
            if (it.importedTasks.isNotEmpty()) runCatching { TaskEvents.notifyChanged(appContext) }
        }
    }

    /** Publish an HTTP pull page only if every observed row still matches, or throw before checkpointing. */
    internal suspend fun applySyncResult(
        rows: List<Task>,
        observedLocal: List<Task>,
        deleteIds: Set<String>,
    ) = withContext(Dispatchers.IO) {
        database.applySyncResult(rows, observedLocal, deleteIds, requireCompletePage = true)
        if (rows.isNotEmpty() || deleteIds.isNotEmpty()) TaskEvents.notifyChanged(appContext)
    }

    suspend fun delete(task: Task, preserveTombstone: Boolean = false) = withContext(Dispatchers.IO) {
        database.softDelete(task.id, preserveTombstone)
        TaskEvents.notifyChanged(appContext)
    }

    internal suspend fun recentlyDeleted(retentionDays: Int): List<Task> = withContext(Dispatchers.IO) {
        // Purge expired tombstones before listing so the trash view and the retention rule never
        // disagree, even if the periodic cleanup did not run.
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

    internal suspend fun clearTrashPurge(receipt: List<Task>): List<Task> = withContext(Dispatchers.IO) {
        database.clearTrashPurge(receipt, System.currentTimeMillis()).also {
            if (it.isNotEmpty()) TaskEvents.notifyChanged(appContext)
        }
    }

    internal suspend fun restore(id: String, project: TaskProject): Task = withContext(Dispatchers.IO) {
        database.restore(id, project).also { TaskEvents.notifyChanged(appContext) }
    }

    suspend fun close() = withContext(Dispatchers.IO) { database.close() }
}

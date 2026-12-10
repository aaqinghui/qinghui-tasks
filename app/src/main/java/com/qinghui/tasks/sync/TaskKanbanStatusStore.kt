package com.qinghui.tasks.sync

import android.content.Context
import com.qinghui.tasks.data.TaskDatabase
import com.qinghui.tasks.data.TaskKanbanStatus
import com.qinghui.tasks.data.boardColumnOverlay

class TaskKanbanStatusStore(context: Context) {
    private val appContext = context.applicationContext

    fun all(): List<TaskKanbanStatus> = TaskDatabase(appContext).use { database ->
        // Configured board columns (organizer rows) replace the legacy metadata snapshot per project.
        database.organizer().boardColumnOverlay(database.metadata().kanbanStatuses())
    }

    /** Raw metadata rows, used by sync merge paths that must not see organizer overlays. */
    internal fun legacy(): List<TaskKanbanStatus> = TaskDatabase(appContext).use { it.metadata().kanbanStatuses() }

    fun hasSaved(): Boolean = TaskDatabase(appContext).use { it.metadata().kanbanStatusesSaved() }

    fun save(statuses: List<TaskKanbanStatus>) {
        TaskDatabase(appContext).use { it.metadata().saveKanbanStatuses(statuses) }
    }
}

package com.qinghui.tasks.sync

import android.content.Context
import com.qinghui.tasks.data.TaskDatabase
import com.qinghui.tasks.data.TaskProject
import com.qinghui.tasks.data.projectOverlay

class TaskProjectStore(context: Context) {
    private val appContext = context.applicationContext

    fun all(): List<TaskProject> = TaskDatabase(appContext).use { database ->
        // Organizer project/tag edits override the legacy metadata snapshot for presentation.
        database.organizer().projectOverlay(database.metadata().projects())
    }

    /** Raw metadata rows, used by sync merge paths that must not see organizer overlays. */
    internal fun legacy(): List<TaskProject> = TaskDatabase(appContext).use { it.metadata().projects() }

    fun hasSaved(): Boolean = TaskDatabase(appContext).use { it.metadata().projectsSaved() }

    fun save(projects: List<TaskProject>) {
        TaskDatabase(appContext).use { it.metadata().saveProjects(projects) }
    }

    internal fun savePresentation(project: TaskProject) {
        val existing = legacy().associateBy { it.id }.toMutableMap()
        existing[project.id] = project.copy(tags = existing[project.id]?.tags.orEmpty())
        save(existing.values.toList())
    }
}

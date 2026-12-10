package com.qinghui.tasks.sync

import android.content.Context
import com.qinghui.tasks.data.ProjectFolder
import com.qinghui.tasks.data.TaskDatabase

class ProjectFolderStore(context: Context) {
    private val appContext = context.applicationContext

    fun all(): List<ProjectFolder> = TaskDatabase(appContext).use { it.metadata().folders() }

    fun hasSaved(): Boolean = TaskDatabase(appContext).use { it.metadata().foldersSaved() }

    fun save(folders: List<ProjectFolder>) {
        // Folders have no organizer overlay; the metadata table is the single local source.
        TaskDatabase(appContext).use { it.metadata().saveFolders(folders) }
    }
}

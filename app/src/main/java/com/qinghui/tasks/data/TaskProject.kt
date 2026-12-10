package com.qinghui.tasks.data

import com.qinghui.tasks.interaction.QhControlPolicy

data class TaskProject(
    val id: String,
    val name: String,
    val color: String,
    val sort: Int = 0,
    val folderId: String = "",
    val tags: List<ProjectTag> = emptyList(),
    val modifiedAt: Long = 0L,
    val archived: Boolean = false,
) {
    companion object {
        // Defaults come from the shared control policy so both platforms start with the same set.
        val defaultProjects = QhControlPolicy.defaultProjects.map {
            TaskProject(it.id, it.name, it.color, it.sort)
        }
    }
}

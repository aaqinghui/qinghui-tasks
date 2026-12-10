package com.qinghui.tasks.data

import com.qinghui.tasks.interaction.QhControlPolicy

data class TaskCategory(
    val id: String,
    val name: String,
    val color: String,
    val icon: String = "",
    val updatedAt: Long = 0L,
    /** Server tombstone timestamp; non-null means the category was deleted but is still synced. */
    val deletedAt: Long? = null,
) {
    companion object {
        // Defaults come from the shared control policy so both platforms start with the same set.
        val defaultCategories = QhControlPolicy.defaultCategories.map {
            TaskCategory(it.id, it.name, it.color, it.icon)
        }
    }
}

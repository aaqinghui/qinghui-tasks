package com.qinghui.tasks.data

import com.qinghui.tasks.interaction.QhControlPolicy

data class TaskCategory(
    val id: String,
    val name: String,
    val color: String,
    val icon: String = "",
    val updatedAt: Long = 0L,
    val deletedAt: Long? = null,
) {
    companion object {
        val defaultCategories = QhControlPolicy.defaultCategories.map {
            TaskCategory(it.id, it.name, it.color, it.icon)
        }
    }
}

package com.qinghui.tasks.data

data class TaskCategory(
    val id: String,
    val name: String,
    val color: String,
    val icon: String = "",
    val updatedAt: Long = 0L,
    val deletedAt: Long? = null,
) {
    companion object {
        val defaultCategories = listOf(
            TaskCategory("work", "工作", "#E74C3C", "🎯"),
            TaskCategory("study", "学习", "#3498DB", "📖"),
            TaskCategory("life", "生活", "#27AE60", "☘️"),
        )
    }
}

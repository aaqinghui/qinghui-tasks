package com.qinghui.tasks.data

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
        val defaultProjects = listOf(TaskProject("inbox", "收件箱", "#5479D4", Int.MIN_VALUE))
    }
}

package com.qinghui.tasks.data

data class ProjectFolder(
    val id: String,
    val name: String,
    val sort: Int = 0,
    val parentId: String = "",
    val icon: String = "📂",
    val collapsed: Boolean = false,
)

package com.qinghui.tasks.data

data class TaskKanbanStatus(
    val id: String,
    val name: String,
    val color: String,
    val icon: String = "",
    val isFixed: Boolean = false,
    val sort: Int = 0,
    val projectId: String = "",
) {
    companion object {
        val defaultStatuses = listOf(
            TaskKanbanStatus("doing", "进行中", "#E74C3C", "⏳", isFixed = true, sort = 0),
            TaskKanbanStatus("short_term", "短期", "#3498DB", "📋", sort = 10),
            TaskKanbanStatus("long_term", "长期", "#9B59B6", "🤔", sort = 20),
            TaskKanbanStatus("completed", "已完成", "#27AE60", "✅", isFixed = true, sort = 100),
            TaskKanbanStatus("abandoned", "放弃", "#7F8C8D", "🚫", isFixed = true, sort = 110),
        )
    }
}

package com.qinghui.tasks

import com.qinghui.tasks.data.TaskKanbanStatus

internal fun statusesForProject(statuses: List<TaskKanbanStatus>, projectId: String): List<TaskKanbanStatus> {
    val applicable = statuses.filter { it.projectId.isBlank() || it.projectId == projectId }
    if (applicable.isEmpty()) return TaskKanbanStatus.defaultStatuses
    val byId = linkedMapOf<String, TaskKanbanStatus>()
    applicable.filter { it.projectId.isBlank() }.forEach { byId[it.id] = it }
    applicable.filter { it.projectId == projectId && it.projectId.isNotBlank() }.forEach { byId[it.id] = it }
    return byId.values.sortedWith(compareBy<TaskKanbanStatus> { it.sort }.thenBy { it.id })
}

internal fun kanbanStatusLabel(status: String, statuses: List<TaskKanbanStatus>, projectId: String): String {
    val applicable = statusesForProject(statuses, projectId)
    if (status.isBlank()) return "默认（${applicable.firstOrNull { it.id == "doing" }?.name ?: "进行中"}）"
    return applicable.firstOrNull { it.id == status }?.name ?: when (status) {
        "doing" -> "进行中"
        "short_term" -> "短期"
        "long_term" -> "长期"
        "completed" -> "看板已完成"
        "abandoned" -> "放弃"
        else -> status
    }
}

internal fun kanbanStatusChoices(current: String, statuses: List<TaskKanbanStatus>, projectId: String): List<Pair<String, String>> {
    val applicable = statusesForProject(statuses, projectId)
    val defaultLabel = "默认（${applicable.firstOrNull { it.id == "doing" }?.name ?: "进行中"}）"
    val choices = listOf("" to defaultLabel) + applicable
        .filter { it.id != "completed" }
        .sortedWith(compareBy<TaskKanbanStatus> { it.sort }.thenBy { it.id })
        .map { it.id to it.name }
    return if (current.isBlank() || choices.any { it.first == current }) choices else choices + (current to kanbanStatusLabel(current, statuses, projectId))
}

package com.qinghui.tasks.agent

/** The tools the assistant may use. The runtime owns the same names and filters per conversation. */
data class AgentToolInfo(
    val name: String,
    val label: String,
    val description: String,
    val write: Boolean,
)

object AgentToolCatalog {
    val tools: List<AgentToolInfo> = listOf(
        AgentToolInfo("metadata_list", "读取清单与分类", "读取清单、分类、标签和筛选器。", false),
        AgentToolInfo("task_list", "查询任务", "按日期、清单或关键词查询任务。", false),
        AgentToolInfo("task_get", "查看任务详情", "按任务 ID 读取完整任务。", false),
        AgentToolInfo("task_create", "创建任务", "创建任务，执行前需要你确认。", true),
        AgentToolInfo("task_update", "修改任务", "修改任务字段，执行前需要你确认。", true),
        AgentToolInfo("task_complete", "完成或恢复任务", "完成或恢复任务，执行前需要你确认。", true),
        AgentToolInfo("task_move", "移动任务", "把任务移到另一个清单，执行前需要你确认。", true),
        AgentToolInfo("task_delete", "删除任务", "把任务移到最近删除，执行前需要二次确认。", true),
    )

    val names: Set<String> = tools.map { it.name }.toSet()

    fun label(name: String): String = tools.firstOrNull { it.name == name }?.label ?: name

    fun isKnown(name: String): Boolean = name in names

    fun isWrite(name: String): Boolean = tools.firstOrNull { it.name == name }?.write == true
}

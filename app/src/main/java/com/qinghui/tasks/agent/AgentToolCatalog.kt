package com.qinghui.tasks.agent

import org.json.JSONArray

/** The tools the assistant may use. The runtime owns the same names and filters per conversation. */
data class AgentToolInfo(
    val name: String,
    val label: String,
    val description: String,
    val write: Boolean,
    /** Catalog revision that introduced the tool; used to default new read tools on upgrade. */
    val sinceVersion: Int = 0,
)

object AgentToolCatalog {
    /** Bump when adding a tool so existing explicit tool selections gain it once. */
    const val VERSION = 1

    val tools: List<AgentToolInfo> = listOf(
        AgentToolInfo(
            "current_time",
            "获取当前时间",
            "读取当前日期、时间、星期和时区。",
            false,
            sinceVersion = VERSION,
        ),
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

    /** Tools introduced after the stored catalog version; old selections keep their choices. */
    fun introducedAfter(version: Int): Set<String> =
        tools.filter { it.sinceVersion > version }.map { it.name }.toSet()

    /**
     * Existing installs saved only the tools known at the time. Add tools introduced since
     * then once; after the store records [VERSION], an explicit off choice stays off.
     * An explicit all-off selection (present but empty) stays empty; only a missing key
     * defaults to all tools.
     */
    fun upgradeEnabled(
        parsed: Set<String>,
        storedVersion: Int,
        addNewTools: Boolean = true,
    ): Set<String> {
        if (!addNewTools || storedVersion >= VERSION) {
            return parsed
        }
        return parsed + introducedAfter(storedVersion)
    }

    /**
     * A missing key keeps every tool enabled; an explicit empty value disables all.
     * The comma fallback reads configurations written before the JSON array format.
     */
    fun parseEnabled(raw: String?, present: Boolean): Set<String> {
        if (!present) {
            return names
        }
        if (raw.isNullOrBlank()) {
            return emptySet()
        }
        return runCatching {
            val array = JSONArray(raw)
            buildSet {
                for (index in 0 until array.length()) {
                    val name = array.optString(index)
                    if (isKnown(name)) add(name)
                }
            }
        }.getOrElse {
            raw.split(',').map { it.trim() }.filter { isKnown(it) }.toSet()
        }
    }
}

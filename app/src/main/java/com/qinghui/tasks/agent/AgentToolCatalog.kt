package com.qinghui.tasks.agent

import org.json.JSONArray
import com.qinghui.tasks.interaction.QhControlPolicy

/** The tools the assistant may use. The runtime owns the same names and filters per conversation. */
data class AgentToolInfo(
    val name: String,
    val label: String,
    val description: String,
    val write: Boolean,
    /** Catalog revision that introduced the tool; used to default new read tools on upgrade. */
    val sinceVersion: Int = 0,
)

/**
 * Android's enabled-tool catalog: visible labels, write flags and the revision that turns tools
 * introduced later on once for existing installs.
 *
 * Names, approval levels and results are shared with tools/agent-runtime/src/tools.mjs and the
 * Harmony agent/AgentSettingsModels.ets catalog; [VERSION] comes from
 * design/parity/control-policy.json via QhControlPolicy. Changing one side requires checking the
 * other and the audit in docs/AGENT_TOOL_AUDIT.md.
 */
object AgentToolCatalog {
    /** Bump when adding a tool so existing explicit tool selections gain it once. */
    const val VERSION = QhControlPolicy.agentToolCatalogVersion
    // Catalog revisions that introduced each tool; stored selections are upgraded past these once.
    private const val CURRENT_TIME_SINCE = 1
    private const val SECOND_WAVE_SINCE = 2

    val tools: List<AgentToolInfo> = listOf(
        AgentToolInfo(
            "current_time",
            "获取当前时间",
            "读取当前日期、时间、星期和时区。",
            false,
            sinceVersion = CURRENT_TIME_SINCE,
        ),
        AgentToolInfo("metadata_list", "读取清单与分类", "读取清单、分类、标签和筛选器。", false),
        AgentToolInfo("task_list", "查询任务与日程", "按日期、清单或关键词查询任务和外部只读日程；externalEvents 条目只读，不能修改。", false),
        AgentToolInfo("task_get", "查看详情", "按任务 ID 或外部日程 ID 读取详情；外部日程返回 externalEvent。", false),
        AgentToolInfo("task_create", "创建任务", "创建任务，执行前需要你确认。", true),
        AgentToolInfo("task_update", "修改任务", "修改任务字段，执行前需要你确认。", true),
        AgentToolInfo("task_complete", "完成或恢复任务", "完成或恢复任务，执行前需要你确认。", true),
        AgentToolInfo("task_move", "移动任务", "把任务移到另一个清单，执行前需要你确认。", true),
        AgentToolInfo("task_delete", "删除任务", "把任务移到最近删除，执行前需要二次确认。", true),
        AgentToolInfo("task_restore", "恢复任务", "从最近删除恢复任务，执行前需要你确认。", true, SECOND_WAVE_SINCE),
        AgentToolInfo("task_purge", "彻底删除任务", "彻底删除最近删除中的任务，不可恢复，执行前需要二次确认。", true, SECOND_WAVE_SINCE),
        AgentToolInfo("task_batch_reschedule", "批量改期", "把多个任务改到同一日期，执行前需要你确认。", true, SECOND_WAVE_SINCE),
        AgentToolInfo("task_batch_move", "批量移动", "把多个任务移到同一清单，执行前需要你确认。", true, SECOND_WAVE_SINCE),
        AgentToolInfo("project_create", "创建清单", "新建清单，执行前需要你确认。", true, SECOND_WAVE_SINCE),
        AgentToolInfo("project_update", "修改清单", "改名、换色或归档清单，执行前需要你确认。", true, SECOND_WAVE_SINCE),
        AgentToolInfo("category_create", "创建分类", "新建分类，执行前需要你确认。", true, SECOND_WAVE_SINCE),
        AgentToolInfo("category_update", "修改分类", "改名、换色或换图标，执行前需要你确认。", true, SECOND_WAVE_SINCE),
        AgentToolInfo("category_delete", "删除分类", "删除未使用的分类，执行前需要二次确认。", true, SECOND_WAVE_SINCE),
        AgentToolInfo("tag_create", "创建标签", "在清单下新建标签，执行前需要你确认。", true, SECOND_WAVE_SINCE),
        AgentToolInfo("tag_update", "修改标签", "改名或换色，执行前需要你确认。", true, SECOND_WAVE_SINCE),
        AgentToolInfo("tag_delete", "删除标签", "删除标签并清理任务引用，执行前需要二次确认。", true, SECOND_WAVE_SINCE),
        AgentToolInfo("filter_create", "创建筛选器", "保存一组筛选条件，执行前需要你确认。", true, SECOND_WAVE_SINCE),
        AgentToolInfo("filter_update", "修改筛选器", "修改名称或条件，执行前需要你确认。", true, SECOND_WAVE_SINCE),
        AgentToolInfo("filter_delete", "删除筛选器", "删除保存的筛选器，执行前需要二次确认。", true, SECOND_WAVE_SINCE),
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

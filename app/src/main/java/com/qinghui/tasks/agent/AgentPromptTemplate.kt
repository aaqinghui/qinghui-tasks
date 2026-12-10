package com.qinghui.tasks.agent

import com.qinghui.tasks.interaction.QhControlPolicy

/*
 * Prompt template validation shared by the editor and the system-prompt page. The hidden runtime
 * performs the same `{{variable}}` substitution (tools/agent-runtime/src/instructions.mjs), so
 * [variables] and [validate] must stay aligned with that renderer and with the Harmony
 * `AgentPromptTemplate` in agent/AgentSettingsModels.ets.
 */
/** Mirrors the shared runtime's template rules so the editor can reject bad input before saving. */
object AgentPromptTemplate {
    const val MAX_LENGTH = QhControlPolicy.agentPromptMaxLength

    val variables: List<Pair<String, String>> = listOf(
        "time" to "当前时间，例如 14:30",
        "date" to "今天日期，例如 2026-12-08",
        "datetime" to "日期和时间",
        "timezone" to "IANA 时区，例如 Asia/Shanghai",
        "weekday" to "星期，例如 星期二",
    )

    private val known = variables.map { it.first }.toSet()

    fun unknownVariables(template: String): List<String> {
        val result = linkedSetOf<String>()
        var index = template.indexOf("{{")
        while (index >= 0) {
            val close = template.indexOf("}}", index + 2)
            if (close < 0) break
            val name = template.substring(index + 2, close).trim()
            if (name !in known) result += name
            index = template.indexOf("{{", close + 2)
        }
        return result.toList()
    }

    /** Returns a user-facing error, or null when the template is valid. */
    fun validate(template: String): String? {
        if (template.length > MAX_LENGTH) {
            return "提示词不能超过 $MAX_LENGTH 个字符"
        }
        var index = template.indexOf("{{")
        while (index >= 0) {
            val close = template.indexOf("}}", index + 2)
            if (close < 0) {
                return "变量缺少结束的 }}"
            }
            val name = template.substring(index + 2, close).trim()
            if (name !in known) {
                return "未知变量：{{$name}}"
            }
            index = template.indexOf("{{", close + 2)
        }
        return null
    }
}

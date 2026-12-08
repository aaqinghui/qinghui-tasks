package com.qinghui.tasks.agent

/** Mirrors the shared runtime's template rules so the editor can reject bad input before saving. */
object AgentPromptTemplate {
    const val MAX_LENGTH = 2000

    val variables: List<Pair<String, String>> = listOf(
        "time" to "当前时间，例如 14:30",
        "date" to "今天日期，例如 2026-12-08",
        "datetime" to "日期和时间",
        "timezone" to "IANA 时区，例如 Asia/Shanghai",
        "weekday" to "星期，例如 星期二",
    )

    private val macro = Regex("""\{\{\s*([a-zA-Z][a-zA-Z0-9_]*)\s*\}\}""")
    private val known = variables.map { it.first }.toSet()

    fun unknownVariables(template: String): List<String> {
        val result = linkedSetOf<String>()
        macro.findAll(template).forEach { match ->
            if (match.groupValues[1] !in known) result += match.groupValues[1]
        }
        return result.toList()
    }

    /** Returns a user-facing error, or null when the template is valid. */
    fun validate(template: String): String? {
        if (template.length > MAX_LENGTH) {
            return "提示词不能超过 $MAX_LENGTH 个字符"
        }
        val unknown = unknownVariables(template)
        if (unknown.isNotEmpty()) {
            return "未知变量：" + unknown.joinToString("、") { "{{$it}}" }
        }
        val open = template.lastIndexOf("{{")
        if (open >= 0 && template.indexOf("}}", open + 2) < 0) {
            return "变量缺少结束的 }}"
        }
        return null
    }
}

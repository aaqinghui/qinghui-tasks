package com.qinghui.tasks.agent

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject
import java.util.UUID

/** One locally stored prompt shown in the assistant empty state. */
data class AgentPrompt(
    val id: String,
    val label: String,
    val content: String,
    val createdAt: Long,
    val updatedAt: Long,
)

/**
 * Local prompt library backed by SharedPreferences("agent_prompts") as a JSON array plus a
 * seed marker. It never enters the task database, the server or the sync outbox.
 *
 * The first read seeds three defaults; after that an intentionally emptied library stays empty.
 */
class AgentPromptStore internal constructor(
    private val preferences: AgentStringPreferences,
    private val clock: () -> Long = System::currentTimeMillis,
) {
    constructor(context: Context) : this(
        SharedPreferencesStringStore(
            context.applicationContext.getSharedPreferences(STORE_NAME, Context.MODE_PRIVATE),
        ),
    )

    fun list(): List<AgentPrompt> {
        ensureSeeded()
        return decode(preferences.getString(KEY_PROMPTS))
    }

    /** Returns the new prompt, or null when the label/content fail validation. */
    fun add(label: String, content: String): AgentPrompt? {
        ensureSeeded()
        if (validate(label, content) != null) return null
        val prompts = decode(preferences.getString(KEY_PROMPTS)).toMutableList()
        val timestamp = clock()
        val prompt = AgentPrompt(
            id = UUID.randomUUID().toString(),
            label = label.trim(),
            content = content.trim(),
            createdAt = timestamp,
            updatedAt = timestamp,
        )
        prompts += prompt
        write(prompts)
        return prompt
    }

    /** Returns false when validation fails or the id no longer exists. */
    fun update(id: String, label: String, content: String): Boolean {
        ensureSeeded()
        if (validate(label, content) != null) return false
        val prompts = decode(preferences.getString(KEY_PROMPTS)).toMutableList()
        val index = prompts.indexOfFirst { it.id == id }
        if (index < 0) return false
        val previous = prompts[index]
        prompts[index] = previous.copy(
            label = label.trim(),
            content = content.trim(),
            updatedAt = clock().coerceAtLeast(previous.updatedAt),
        )
        write(prompts)
        return true
    }

    fun delete(id: String): Boolean {
        ensureSeeded()
        val prompts = decode(preferences.getString(KEY_PROMPTS))
        val remaining = prompts.filterNot { it.id == id }
        if (remaining.size == prompts.size) return false
        write(remaining)
        return true
    }

    /** Returns a user-facing error, or null when the label and content are valid. */
    fun validate(label: String, content: String): String? {
        val trimmedLabel = label.trim()
        val trimmedContent = content.trim()
        return when {
            trimmedLabel.isEmpty() -> "标签不能为空"
            trimmedLabel.length > LABEL_MAX_LENGTH -> "标签不能超过 $LABEL_MAX_LENGTH 个字符"
            trimmedContent.isEmpty() -> "内容不能为空"
            trimmedContent.length > CONTENT_MAX_LENGTH -> "内容不能超过 $CONTENT_MAX_LENGTH 个字符"
            else -> null
        }
    }

    private fun ensureSeeded() {
        if (preferences.getString(KEY_SEEDED) == SEEDED_VALUE) return
        val existing = decode(preferences.getString(KEY_PROMPTS))
        write(existing.ifEmpty { defaultPrompts(clock()) })
    }

    private fun write(prompts: List<AgentPrompt>) {
        val array = JSONArray()
        prompts.forEach { prompt ->
            array.put(
                JSONObject()
                    .put("id", prompt.id)
                    .put("label", prompt.label)
                    .put("content", prompt.content)
                    .put("createdAt", prompt.createdAt)
                    .put("updatedAt", prompt.updatedAt),
            )
        }
        preferences.putString(KEY_PROMPTS, array.toString())
        preferences.putString(KEY_SEEDED, SEEDED_VALUE)
    }

    private fun decode(raw: String?): List<AgentPrompt> {
        if (raw.isNullOrBlank()) return emptyList()
        val array = runCatching { JSONArray(raw) }.getOrNull() ?: return emptyList()
        val prompts = ArrayList<AgentPrompt>(array.length())
        val seen = HashSet<String>()
        for (index in 0 until array.length()) {
            val item = array.optJSONObject(index) ?: continue
            val id = item.optString("id").trim()
            val label = item.optString("label").trim()
            val content = item.optString("content").trim()
            if (id.isEmpty() || label.isEmpty() || content.isEmpty()) continue
            if (!seen.add(id)) continue
            val createdAt = item.optLong("createdAt", 0L)
            val updatedAt = item.optLong("updatedAt", createdAt)
            prompts += AgentPrompt(id, label, content, createdAt, updatedAt)
        }
        return prompts
    }

    private fun defaultPrompts(now: Long): List<AgentPrompt> =
        DEFAULT_PROMPTS.map { seed ->
            AgentPrompt(seed.id, seed.label, seed.content, now, now)
        }

    private data class PromptSeed(val id: String, val label: String, val content: String)

    companion object {
        const val LABEL_MAX_LENGTH = 20
        const val CONTENT_MAX_LENGTH = 2000

        private const val STORE_NAME = "agent_prompts"
        private const val KEY_PROMPTS = "prompts"
        private const val KEY_SEEDED = "seeded"
        private const val SEEDED_VALUE = "1"

        private val DEFAULT_PROMPTS = listOf(
            PromptSeed("seed-weekly-report", "交周报", "明天下午三点提醒我交周报"),
            PromptSeed("seed-week-incomplete", "本周未完成", "这周还有哪些没完成的任务"),
            PromptSeed("seed-move-task", "移动任务", "把「整理书桌」移到生活清单"),
        )
    }
}

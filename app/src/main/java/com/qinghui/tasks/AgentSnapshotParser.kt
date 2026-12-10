package com.qinghui.tasks

import com.qinghui.tasks.agent.AgentToolCatalog
import org.json.JSONArray
import org.json.JSONObject

/**
 * Parses runtime conversation snapshots and approval payloads into UI models.
 *
 * Snapshots arrive while a run is still mutating, so missing or malformed fields are skipped
 * instead of throwing; a partial snapshot must never take down the page. Counterpart:
 * harmony/entry/src/main/ets/components/AgentPage.ets (`parseSnapshot`) and
 * agent/AgentMessageContent.ets.
 */
internal fun parseSnapshotMessages(raw: JSONArray?): List<AgentChatMessage> {
    if (raw == null) return emptyList()
    val result = mutableListOf<AgentChatMessage>()
    for (index in 0 until raw.length()) {
        val item = raw.optJSONObject(index) ?: continue
        val role = item.optString("role")
        val id = item.optString("id", index.toString())
        val text = item.optString("text", "")
        if (role == "user") {
            if (text.isNotBlank()) result += AgentChatMessage(id = id, user = true, text = text)
            continue
        }
        val thinking = item.optString("thinking", "")
        val toolCalls = parseToolCalls(item.optJSONArray("toolCalls"))
        // An assistant turn with no text, thinking or calls is an empty placeholder, not a message.
        if (text.isBlank() && thinking.isBlank() && toolCalls.isEmpty()) continue
        result += AgentChatMessage(
            id = id,
            user = false,
            text = text,
            thinking = thinking,
            thinkingSeconds = thinkingSeconds(item),
            toolCalls = toolCalls,
        )
    }
    return result
}

internal fun parseStreaming(root: JSONObject): AgentChatMessage? {
    val objectValue = root.optJSONObject("streaming")
    if (objectValue != null) {
        val text = objectValue.optString("text", "")
        val thinking = objectValue.optString("thinking", "")
        val toolCalls = parseToolCalls(objectValue.optJSONArray("toolCalls"))
        if (text.isBlank() && thinking.isBlank() && toolCalls.isEmpty()) return null
        return AgentChatMessage(
            id = "streaming",
            user = false,
            text = text,
            thinking = thinking,
            thinkingSeconds = thinkingSeconds(objectValue),
            toolCalls = toolCalls,
        )
    }
    val text = root.optString("streamingText", "")
    val thinking = root.optString("streamingThinking", "")
    if (text.isBlank() && thinking.isBlank()) return null
    return AgentChatMessage(
        id = "streaming",
        user = false,
        text = text,
        thinking = thinking,
    )
}

internal fun thinkingSeconds(item: JSONObject): Int? {
    // Prefer the millisecond field; older snapshots only carry whole seconds.
    val millis = item.optLong("thinkingMs", 0L)
    if (millis > 0L) return (millis / 1000L).toInt().coerceAtLeast(1)
    val seconds = item.optInt("thinkingSeconds", -1)
    return seconds.takeIf { it > 0 }
}

internal fun parseToolCalls(raw: JSONArray?): List<AgentToolCallView> {
    if (raw == null) return emptyList()
    val result = mutableListOf<AgentToolCallView>()
    for (index in 0 until raw.length()) {
        val item = raw.optJSONObject(index) ?: continue
        val callId = item.optString("callId")
        val name = item.optString("name")
        if (callId.isBlank() || name.isBlank()) continue
        result += AgentToolCallView(
            callId = callId,
            name = name,
            arguments = item.optJSONObject("arguments"),
            status = item.optString("status", "unknown"),
            inputSummary = item.optString("inputSummary", ""),
            resultSummary = item.optString("resultSummary", ""),
            result = parseToolResult(item.optJSONObject("result")),
            error = item.optString("error", ""),
        )
    }
    return result
}

internal fun parseToolResult(raw: JSONObject?): AgentToolResultView? {
    if (raw == null) return null
    val task = raw.optJSONObject("task")
    return AgentToolResultView(
        taskId = task?.optString("id").orEmpty(),
        title = task?.optString("title").orEmpty(),
        dueDate = task?.optString("dueDate").orEmpty(),
        dueTime = task?.optString("dueTime").orEmpty(),
        projectId = task?.optString("projectId").orEmpty(),
        readOnly = task?.optBoolean("readOnly") == true,
        deleted = raw.optBoolean("deleted"),
        failed = raw.optBoolean("isError"),
    )
}

internal fun parseApproval(raw: JSONObject): AgentApprovalView {
    val name = raw.optString("name")
    val fields = mutableListOf<AgentApprovalField>()
    val rawFields = raw.optJSONArray("fields") ?: JSONArray()
    for (index in 0 until rawFields.length()) {
        val item = rawFields.optJSONObject(index) ?: continue
        val label = item.optString("label")
        val value = item.optString("value")
        if (label.isNotBlank() || value.isNotBlank()) fields += AgentApprovalField(label, value)
    }
    val details = raw.optJSONObject("details")?.let { detailsObject ->
        detailsObject.optJSONObject("arguments")?.toString(2) ?: detailsObject.toString(2)
    } ?: raw.optJSONObject("arguments")?.toString(2).orEmpty()
    return AgentApprovalView(
        operationId = raw.optString("operationId"),
        name = name,
        label = raw.optString("label").ifBlank { AgentToolCatalog.label(name) },
        title = raw.optString("title").ifBlank { AgentToolCatalog.label(name) },
        summary = raw.optString("summary"),
        fields = fields,
        warning = raw.optString("warning"),
        details = details,
    )
}

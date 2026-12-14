// Map tool snapshots to visible states. Terminal results outrank stale consent.
// See docs/AGENT_PAGE_UX.md and HarmonyOS components/AgentMessageContent.ets.
// Approval matching follows the shared QhInteractionRules contract.
package com.qinghui.tasks

import com.qinghui.tasks.agent.AgentToolCatalog
import com.qinghui.tasks.interaction.QhInteractionRules
import org.json.JSONObject

internal data class AgentToolResultView(
    val taskId: String = "",
    val title: String = "",
    val dueDate: String = "",
    val dueTime: String = "",
    val projectId: String = "",
    val readOnly: Boolean = false,
    val deleted: Boolean = false,
    val failed: Boolean = false,
)

/** View model over the runtime's tool-call JSON; [status] strings mirror the runtime state machine. */
internal data class AgentToolCallView(
    val callId: String,
    val name: String,
    val arguments: JSONObject? = null,
    val status: String,
    val inputSummary: String = "",
    val resultSummary: String = "",
    val result: AgentToolResultView? = null,
    val error: String = "",
) {
    val isWrite: Boolean get() = AgentToolCatalog.isWrite(name)

    val label: String
        get() = when (name) {
            "task_complete" -> if (arguments?.optBoolean("completed", true) == false) "恢复任务" else "完成任务"
            else -> AgentToolCatalog.label(name)
        }

    val completed: Boolean get() = status == "done" && result?.failed != true

    fun awaitsApproval(pendingId: String): Boolean = QhInteractionRules.agentAwaitsApproval(
        status, isWrite, pendingId.isNotEmpty() && pendingId == callId && result == null,
    )

    fun statusLabel(): String = when {
        status == "pending" -> "执行中"
        status == "cancelled" || status == "canceled" -> "已取消"
        status == "running" || status == "sleeping" || status == "waiting" -> "执行中"
        status == "done" && result?.failed == true -> "失败"
        status == "done" -> "已完成"
        status == "failed" -> "失败"
        status == "rejected" -> "已拒绝"
        status == "unknown" -> "未完成"
        else -> status
    }

    fun accessibleLabel(): String = buildString {
        append(label)
        if (inputSummary.isNotBlank()) append("，").append(inputSummary)
        append("，").append(statusLabel())
        if (resultSummary.isNotBlank() && completed) append("，").append(resultSummary)
    }
}

internal data class AgentChatMessage(
    val id: String,
    val user: Boolean,
    val text: String,
    val thinking: String = "",
    val thinkingSeconds: Int? = null,
    val toolCalls: List<AgentToolCallView> = emptyList(),
) {
    val hasThinking: Boolean get() = thinking.isNotBlank()
    val hasBody: Boolean get() = text.isNotBlank() || hasThinking || toolCalls.isNotEmpty()
}

internal data class AgentApprovalField(val label: String, val value: String)

/** Approval sheet payload; [details] is the raw JSON shown before the user consents. */
internal data class AgentApprovalView(
    val operationId: String,
    val name: String,
    val label: String,
    val title: String,
    val summary: String,
    val fields: List<AgentApprovalField>,
    val warning: String,
    val details: String,
)

internal fun JSONObject.optStringOrBlank(name: String): String = optString(name, "")

internal fun JSONObject.pretty(): String = toString(2)

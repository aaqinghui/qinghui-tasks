package com.qinghui.tasks.agent

import kotlinx.coroutines.runBlocking
import org.json.JSONObject

/**
 * JavaScript-to-Kotlin bridge for one tool call. The runtime only calls a write tool after the
 * user approved its operationId, so [approved] maps to EXPLICIT_CONFIRMED (which also satisfies
 * preview-only tools). Unapproved calls still reach the executor so it can answer with the stable
 * APPROVAL_REQUIRED envelope instead of throwing across the JS boundary.
 *
 * Counterpart: harmony/entry/src/main/ets/agent/AgentToolBridge.ets.
 */
object AgentToolBridge {
    fun call(
        executor: AgentToolExecutor,
        name: String,
        argsJson: String,
        operationId: String,
        approved: Boolean,
    ): String {
        return runCatching {
            val args = agentJsonToMap(JSONObject(argsJson))
            val approval = if (approved) {
                AgentApproval.EXPLICIT_CONFIRMED
            } else {
                AgentApproval.NONE
            }
            val result = runBlocking {
                executor.execute(AgentToolCall(name, args, operationId, approval))
            }
            agentResultToJson(result).toString()
        }.getOrElse { error ->
            agentErrorJson("INTERNAL", error.message ?: "tool bridge failed").toString()
        }
    }
}

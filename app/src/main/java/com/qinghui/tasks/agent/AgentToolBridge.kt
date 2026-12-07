package com.qinghui.tasks.agent

import kotlinx.coroutines.runBlocking
import org.json.JSONObject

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

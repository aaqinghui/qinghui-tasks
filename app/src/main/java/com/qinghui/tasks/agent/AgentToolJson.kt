package com.qinghui.tasks.agent

import org.json.JSONArray
import org.json.JSONObject

fun agentJsonToMap(json: JSONObject): Map<String, Any?> {
    val result = linkedMapOf<String, Any?>()
    val keys = json.keys()
    while (keys.hasNext()) {
        val key = keys.next()
        result[key] = when (val value = json.opt(key)) {
            is JSONObject -> agentJsonToMap(value)
            is JSONArray -> (0 until value.length()).map { index ->
                when (val item = value.opt(index)) {
                    is JSONObject -> agentJsonToMap(item)
                    is JSONArray -> emptyList<Any?>()
                    JSONObject.NULL -> null
                    else -> item
                }
            }
            JSONObject.NULL -> null
            else -> value
        }
    }
    return result
}

fun agentResultToJson(result: AgentToolResult): JSONObject = JSONObject().apply {
    put("ok", result.ok)
    if (result.code.isNotEmpty()) {
        put("code", result.code)
    }
    if (result.message.isNotEmpty()) {
        put("message", result.message)
    }
    put("data", JSONObject(result.data))
    put("details", JSONObject(result.details))
}

fun agentErrorJson(code: String, message: String): JSONObject = JSONObject().apply {
    put("ok", false)
    put("code", code)
    put("message", message)
}

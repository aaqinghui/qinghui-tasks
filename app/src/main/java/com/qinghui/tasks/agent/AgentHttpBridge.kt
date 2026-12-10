package com.qinghui.tasks.agent

import com.qinghui.tasks.interaction.QhControlPolicy
import android.util.Base64
import org.json.JSONObject
import java.io.InputStream
import java.net.HttpURLConnection
import java.net.URL
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.Executors

/**
 * Streaming HTTP bridge for the hidden runtime. WebView fetch would hit CORS and cannot expose
 * SSE reliably, so the runtime's fetch implementation forwards requests here and receives
 * base64 chunks through [dispatch].
 *
 * Harmony counterpart: harmony/entry/src/main/ets/agent/AgentHttpBridge.ets.
 */
class AgentHttpBridge(
    private val post: (String) -> Unit,
) {
    private val executor = Executors.newCachedThreadPool()
    private val connections = ConcurrentHashMap<String, HttpURLConnection>()

    fun start(requestId: String, method: String, url: String, headersJson: String, body: String?) {
        executor.execute {
            runCatching { execute(requestId, method, url, headersJson, body) }
                .onFailure { emitError(requestId, it.message ?: "网络请求失败") }
        }
    }

    fun cancel(requestId: String) {
        connections.remove(requestId)?.disconnect()
    }

    private fun execute(requestId: String, method: String, url: String, headersJson: String, body: String?) {
        // The bridge enforces HTTPS. The settings page and docs still accept http model URLs, so
        // cleartext is blocked only here; keep both surfaces in sync before changing this check.
        require(url.startsWith("https://")) { "只允许 HTTPS 模型接口" }
        // Caps mirror the runtime request limits; larger bodies are rejected before memory grows.
        require(body == null || body.length <= 2 * 1024 * 1024) { "请求体过大" }
        val connection = (URL(url).openConnection() as HttpURLConnection).apply {
            requestMethod = method.ifBlank { "POST" }
            connectTimeout = QhControlPolicy.agentConnectTimeoutSeconds * 1000
            readTimeout = QhControlPolicy.agentReadTimeoutSeconds * 1000
            setRequestProperty("Accept", "text/event-stream, application/json")
            val headers = JSONObject(headersJson)
            headers.keys().forEach { key ->
                val value = headers.optString(key, "")
                if (key.isNotBlank() && value.isNotBlank()) setRequestProperty(key, value)
            }
            if (body != null) {
                doOutput = true
                outputStream.use { it.write(body.toByteArray(Charsets.UTF_8)) }
            }
        }
        connections[requestId] = connection
        // Registered before reading so cancel() can disconnect a stream blocked on read.
        try {
            val status = connection.responseCode
            val responseHeaders = JSONObject()
            connection.headerFields.forEach { (key, values) ->
                if (key != null && values != null && values.isNotEmpty()) {
                    responseHeaders.put(key, values.joinToString(","))
                }
            }
            emit(
                JSONObject()
                    .put("type", "headers")
                    .put("requestId", requestId)
                    .put("status", status)
                    .put("headers", responseHeaders),
            )
            val stream: InputStream? = if (status >= 400) connection.errorStream else connection.inputStream
            if (stream != null) {
                stream.use {
                    val buffer = ByteArray(8192)
                    var total = 0
                    while (true) {
                        val count = it.read(buffer)
                        if (count < 0) break
                        total += count
                        if (total > 16 * 1024 * 1024) error("模型响应过大")
                        // Base64 keeps arbitrary SSE bytes safe inside evaluateJavascript quoting.
                        emit(
                            JSONObject()
                                .put("type", "chunk")
                                .put("requestId", requestId)
                                .put("data", Base64.encodeToString(buffer, 0, count, Base64.NO_WRAP)),
                        )
                    }
                }
            }
            emit(JSONObject().put("type", "end").put("requestId", requestId))
        } finally {
            connections.remove(requestId)
            connection.disconnect()
        }
    }

    private fun emitError(requestId: String, message: String) {
        emit(JSONObject().put("type", "error").put("requestId", requestId).put("message", message))
    }

    private fun emit(event: JSONObject) {
        post(event.toString())
    }
}

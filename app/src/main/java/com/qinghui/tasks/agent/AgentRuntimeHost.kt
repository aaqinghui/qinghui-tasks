package com.qinghui.tasks.agent

import android.annotation.SuppressLint
import android.content.Context
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.view.ViewGroup
import android.webkit.JavascriptInterface
import android.webkit.RenderProcessGoneDetail
import android.webkit.WebResourceRequest
import android.webkit.WebResourceResponse
import android.webkit.WebView
import android.widget.FrameLayout
import androidx.webkit.WebViewAssetLoader
import androidx.webkit.WebViewClientCompat
import com.qinghui.tasks.data.TaskRepository
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharedFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asSharedFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import org.json.JSONArray
import org.json.JSONObject
import java.util.concurrent.ConcurrentHashMap

data class AgentHostState(
    val ready: Boolean = false,
    val agentReady: Boolean = false,
    val awaitingReply: Boolean = false,
    val origin: String = "",
    val indexedDb: Boolean = false,
    val webViewGeneration: Int = 0,
    val rendererRestarts: Int = 0,
    val error: String = "",
)

/**
 * Process-scoped owner of the hidden Pi runtime.
 *
 * The page only observes [state] and [events]; switching tabs, rebuilding the page or recreating
 * the Activity never destroys this WebView. A renderer crash is the only event that rebuilds it.
 * Counterpart: harmony/entry/src/main/ets/agent/AgentRuntimeHost.ets; tool contract:
 * docs/AGENT_TOOL_AUDIT.md.
 */
class AgentRuntimeHost private constructor(context: Context) {
    private val app = context.applicationContext
    private val repository = TaskRepository(app)
    private val toolStore = TaskDatabaseAgentToolStore(app, repository)
    private val toolExecutor = AgentToolExecutor(toolStore)
    private val configStore = AgentModelConfigStore(app)
    private val approvedOperations = ConcurrentHashMap.newKeySet<String>()
    @Volatile
    private var lastSnapshotJson: String? = null
    @Volatile
    private var lastModelsJson: String? = null
    @Volatile
    private var lastApprovalJson: String? = null
    @Volatile
    private var currentConversationId: String = ""
    private val markdownMessages = ConcurrentHashMap<String, JSONObject>()
    @Volatile
    private var markdownStreaming: JSONObject? = null
    @Volatile
    private var markdownConversationId: String = ""

    private val httpBridge = AgentHttpBridge { event ->
        evaluate("window.QhHostHttp && window.QhHostHttp.dispatch(${JSONObject.quote(event)})")
    }

    private val _state = MutableStateFlow(AgentHostState())
    val state: StateFlow<AgentHostState> = _state.asStateFlow()

    private val _events = MutableSharedFlow<JSONObject>(extraBufferCapacity = 64)
    val events: SharedFlow<JSONObject> = _events.asSharedFlow()

    private var webView: WebView? = null
    private var container: FrameLayout? = null

    private val assetLoader = WebViewAssetLoader.Builder()
        .addPathHandler("/assets/", WebViewAssetLoader.AssetsPathHandler(app))
        .build()

    /** Reparents the single hidden container; the Activity only needs a 1dp host view. */
    fun attach(root: ViewGroup) {
        ensureWebView()
        val box = container ?: FrameLayout(app).also { container = it }
        (box.parent as? ViewGroup)?.removeView(box)
        root.addView(box, ViewGroup.LayoutParams(1, 1))
    }

    fun detach() {
        (container?.parent as? ViewGroup)?.removeView(container)
    }

    /** One-shot approval consumed by the next write call with this operationId; reads need none. */
    fun approveOperation(operationId: String) {
        if (operationId.isNotBlank()) approvedOperations.add(operationId)
    }

    /** Called when the user dismisses the sheet, so a later call with the same id must ask again. */
    fun clearApproval(operationId: String) {
        approvedOperations.remove(operationId)
    }

    fun hasConfig(): Boolean = configStore.load() != null

    fun isAgentReady(): Boolean = _state.value.agentReady

    fun lastSnapshot(): String? = lastSnapshotJson

    fun lastModels(): String? = lastModelsJson

    fun lastApproval(): String? = lastApprovalJson

    fun requestModels() {
        evaluate("window.QhAgent && window.QhAgent.models()")
    }

    /** Full markdown replay for a newly composed page; `reset` replaces prior blocks. */
    fun lastMarkdown(): JSONObject? {
        if (markdownMessages.isEmpty() && markdownStreaming == null) {
            return null
        }
        return JSONObject()
            .put("type", "agentMarkdown")
            .put("conversationId", markdownConversationId)
            .put("reset", true)
            .put("messages", JSONArray(markdownMessages.values.toList()))
            .put("streaming", markdownStreaming ?: JSONObject.NULL)
    }

    /** No-op until the runtime reports ready, so queued taps cannot start a half-initialized agent. */
    fun send(text: String, conversationId: String, requestId: String): Boolean {
        if (text.isBlank() || conversationId.isBlank() || currentConversationId != conversationId) return false
        if (!_state.value.ready || !_state.value.agentReady || _state.value.awaitingReply || webView == null) return false
        _state.update { it.copy(awaitingReply = true) }
        evaluate("window.QhAgent && window.QhAgent.send(${JSONObject.quote(text)}, ${JSONObject.quote(requestId)})")
        return true
    }

    fun stopGeneration() {
        _state.update { it.copy(awaitingReply = false) }
        evaluate("window.QhAgent && window.QhAgent.stop()")
    }

    fun newConversation() {
        _state.update { it.copy(awaitingReply = false) }
        currentConversationId = ""
        evaluate("window.QhAgent && window.QhAgent.newConversation()")
    }

    fun requestHistory() {
        evaluate("window.QhAgent && window.QhAgent.history()")
    }

    fun openConversation(id: String): Boolean {
        // The runtime aborts a running turn on a genuine switch; reselecting it is not a switch.
        if (id.isBlank() || id == currentConversationId || !_state.value.agentReady) return false
        _state.update { it.copy(awaitingReply = false) }
        currentConversationId = id
        evaluate("window.QhAgent && window.QhAgent.openConversation(${JSONObject.quote(id)})")
        return true
    }

    fun renameConversation(id: String, title: String) {
        if (id.isBlank() || title.isBlank()) return
        evaluate(
            "window.QhAgent && window.QhAgent.renameConversation(" +
                "${JSONObject.quote(id)}, ${JSONObject.quote(title)})",
        )
    }

    fun deleteConversation(id: String) {
        if (id.isBlank()) return
        evaluate("window.QhAgent && window.QhAgent.deleteConversation(${JSONObject.quote(id)})")
    }

    fun approveInRuntime(operationId: String, allow: Boolean) {
        evaluate("window.QhAgent && window.QhAgent.approve(${JSONObject.quote(operationId)}, $allow)")
    }

    private fun evaluate(script: String) {
        webView?.post { webView?.evaluateJavascript(script, null) }
    }

    /** Provider/API/base-URL changes need a fresh runtime; cached snapshots and approvals die here. */
    fun recreateWebView() {
        container?.removeAllViews()
        webView?.destroy()
        webView = null
        currentConversationId = ""
        lastSnapshotJson = null
        lastModelsJson = null
        lastApprovalJson = null
        markdownMessages.clear()
        markdownStreaming = null
        markdownConversationId = ""
        approvedOperations.clear()
        _state.update { it.copy(ready = false, agentReady = false, awaitingReply = false, error = "") }
        ensureWebView()
    }

    @SuppressLint("SetJavaScriptEnabled")
    private fun ensureWebView() {
        if (webView != null) return
        val view = WebView(app).apply {
            settings.javaScriptEnabled = true
            settings.domStorageEnabled = true
            settings.databaseEnabled = true
            settings.allowFileAccess = false
            settings.allowContentAccess = false
            addJavascriptInterface(HostBridge(), "QhHost")
            webViewClient = object : WebViewClientCompat() {
                override fun shouldInterceptRequest(
                    view: WebView,
                    request: WebResourceRequest,
                ): WebResourceResponse? = assetLoader.shouldInterceptRequest(request.url)

                override fun onPageFinished(view: WebView, url: String) {
                    _state.update {
                        it.copy(
                            ready = true,
                            webViewGeneration = it.webViewGeneration + 1,
                        )
                    }
                    evaluate("window.QhAgent && window.QhAgent.start()")
                }

                override fun onRenderProcessGone(
                    view: WebView,
                    detail: RenderProcessGoneDetail,
                ): Boolean {
                    _state.update {
                        it.copy(
                            ready = false,
                            rendererRestarts = it.rendererRestarts + 1,
                            error = "运行时已重启",
                        )
                    }
                    recreateWebView()
                    return true
                }
            }
            loadUrl(RUNTIME_URL)
        }
        webView = view
        val box = container ?: FrameLayout(app).also { container = it }
        box.removeAllViews()
        box.addView(
            view,
            FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.MATCH_PARENT,
            ),
        )
    }

    inner class HostBridge {
        @JavascriptInterface
        fun callTool(name: String, argsJson: String, operationId: String): String {
            if (name !in configStore.loadDraft().enabledTools) {
                return JSONObject()
                    .put("ok", false)
                    .put("code", "TOOL_DISABLED")
                    .put("message", "该工具已在助手设置中关闭")
                    .put("data", JSONObject.NULL)
                    .toString()
            }
            val write = AgentToolCatalog.isWrite(name)
            // Reads run immediately. Writes need a token consumed once, so a replay without a fresh
            // approval falls back to the executor's APPROVAL_REQUIRED rejection.
            val approved = !write || approvedOperations.remove(operationId)
            return AgentToolBridge.call(toolExecutor, name, argsJson, operationId, approved)
        }

        @JavascriptInterface
        fun approveOperation(operationId: String) {
            this@AgentRuntimeHost.approveOperation(operationId)
        }

        @JavascriptInterface
        fun getConfig(): String = configStore.toJson()

        @JavascriptInterface
        fun getOnline(): String {
            val manager = app.getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager
                ?: return "1"
            val network = manager.activeNetwork ?: return "0"
            val capabilities = manager.getNetworkCapabilities(network) ?: return "0"
            return if (capabilities.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)) {
                "1"
            } else {
                "0"
            }
        }

        @JavascriptInterface
        fun startHttp(requestId: String, method: String, url: String, headersJson: String, body: String?) {
            httpBridge.start(requestId, method, url, headersJson, body)
        }

        @JavascriptInterface
        fun cancelHttp(requestId: String) {
            httpBridge.cancel(requestId)
        }

        @JavascriptInterface
        fun postMessage(json: String) {
            runCatching {
                val event = JSONObject(json)
                val type = event.optString("type")
                val eventConversationId = event.optString("conversationId")
                if (type == "agentRun" && eventConversationId.isNotBlank() &&
                    currentConversationId.isNotBlank() &&
                    eventConversationId != currentConversationId
                ) {
                    // After switching conversations, a late settled event from the previous run must
                    // not clear the current conversation's awaiting state.
                    return@runCatching
                }
                when (type) {
                    "ready" -> _state.update {
                        it.copy(
                            ready = true,
                            origin = event.optString("origin"),
                            indexedDb = event.optBoolean("indexedDb"),
                        )
                    }

                    "agentSnapshot" -> {
                        if (eventConversationId.isNotBlank()) {
                            currentConversationId = eventConversationId
                        }
                        lastSnapshotJson = json
                        val streaming = event.optString("streamingText")
                        val status = event.optString("status")
                        if (status == "idle") lastApprovalJson = null
                        // Streaming text is rendered from the snapshot; only a tool/streaming phase
                        // without text keeps the typing indicator alive.
                        _state.update {
                            it.copy(
                                agentReady = true,
                                awaitingReply = when {
                                    streaming.isNotBlank() -> false
                                    status == "streaming" || status == "tool" -> true
                                    else -> it.awaitingReply
                                },
                            )
                        }
                    }

                    "agentRun" -> {
                        val phase = event.optString("phase")
                        if (phase == "settled" || phase == "stopped" || phase == "failed") {
                            lastApprovalJson = null
                        }
                        _state.update {
                            it.copy(
                                awaitingReply = when (phase) {
                                    "submitted" -> true
                                    "settled", "stopped", "failed" -> false
                                    else -> it.awaitingReply
                                },
                            )
                        }
                    }

                    "agentModels" -> lastModelsJson = json

                    "agentApproval" -> lastApprovalJson = json

                    "agentApprovalResolved" -> lastApprovalJson = null

                    "agentError" -> {
                        val code = event.optString("code")
                        if (code in setOf("NEW_CONVERSATION_FAILED", "CONVERSATION_OPEN_FAILED", "CONVERSATION_NOT_FOUND")) {
                            // A failed switch leaves the last reported conversation on screen.
                            currentConversationId = lastSnapshotJson?.let {
                                JSONObject(it).optString("conversationId")
                            }.orEmpty()
                        }
                        if (code != "MODELS_FAILED") {
                            _state.update { it.copy(awaitingReply = false) }
                        }
                    }

                    "agentReady" -> {
                        if (eventConversationId.isNotBlank()) {
                            currentConversationId = eventConversationId
                        }
                        _state.update { it.copy(agentReady = true, awaitingReply = false) }
                    }

                    "agentConfigMissing" -> _state.update {
                        it.copy(agentReady = false, awaitingReply = false)
                    }

                    "agentMarkdown" -> {
                        val conversationId = event.optString("conversationId")
                        if (event.optBoolean("reset") || conversationId != markdownConversationId) {
                            markdownMessages.clear()
                            markdownStreaming = null
                            markdownConversationId = conversationId
                        }
                        val messages = event.optJSONArray("messages") ?: JSONArray()
                        for (index in 0 until messages.length()) {
                            val item = messages.optJSONObject(index) ?: continue
                            val id = item.optString("id")
                            if (id.isNotBlank()) {
                                markdownMessages[id] = item
                            }
                        }
                        markdownStreaming = event.optJSONObject("streaming")
                        _state.update { it.copy(agentReady = true) }
                    }

                    "error" -> _state.update {
                        it.copy(error = event.optString("error"), ready = false, agentReady = false)
                    }
                }
                _events.tryEmit(event)
            }.onFailure { error ->
                _state.update { it.copy(error = error.message.orEmpty()) }
            }
        }
    }

    companion object {
        private const val RUNTIME_URL = "https://appassets.androidplatform.net/assets/agent/index.html"
        @Volatile
        private var instance: AgentRuntimeHost? = null

        fun shared(context: Context): AgentRuntimeHost =
            instance ?: synchronized(this) {
                instance ?: AgentRuntimeHost(context).also { instance = it }
            }
    }
}

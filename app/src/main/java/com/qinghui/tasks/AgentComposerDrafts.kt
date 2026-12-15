package com.qinghui.tasks

import androidx.compose.runtime.mutableStateMapOf
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import kotlinx.coroutines.CoroutineStart
import kotlinx.coroutines.Job
import kotlinx.coroutines.flow.SharedFlow
import kotlinx.coroutines.launch
import org.json.JSONObject

/** Keep input through Activity recreation, never persist chat text or reuse it across accounts. */
internal class AgentDraftsModel : ViewModel() {
    private var generation: Long? = null
    private var drafts = AgentComposerDrafts()

    private var subscription: Job? = null

    fun forWorkspace(workspace: Long, events: SharedFlow<JSONObject>): AgentComposerDrafts {
        if (generation != workspace) {
            generation = workspace
            subscription?.cancel()
            val current = AgentComposerDrafts()
            drafts = current
            // SharedFlow has no replay. Keep consuming terminal events across the gap
            // between Activity instances, without keeping any page callbacks alive.
            subscription = viewModelScope.launch(start = CoroutineStart.UNDISPATCHED) {
                events.collect { event -> current.accept(event) }
            }
        }
        return drafts
    }
}

/** Workspace-scoped and memory-only: switching conversations never transfers input. */
internal class AgentComposerDrafts {
    private data class Turn(val id: String, val text: String)
    private val drafts = mutableStateMapOf<String, String>()
    private val recoverable = mutableStateMapOf<String, Turn>()
    private var awaitingSubmit: String? = null
    private val submitted = mutableMapOf<String, Turn>()

    fun draft(conversationId: String) = drafts[conversationId].orEmpty()

    fun edit(conversationId: String, text: String) {
        if (conversationId.isBlank()) return
        if (text.isEmpty()) drafts.remove(conversationId) else drafts[conversationId] = text
    }

    fun recordSend(conversationId: String, requestId: String, text: String) {
        awaitingSubmit = conversationId
        submitted[conversationId] = Turn(requestId, text)
        recoverable.remove(conversationId)
        edit(conversationId, "")
    }

    fun accept(event: JSONObject) {
        val id = event.optString("conversationId")
        when (event.optString("type")) {
            "agentRun" -> {
                val request = event.optString("requestId")
                if (submitted[id]?.id != request) return
                if (awaitingSubmit == id) awaitingSubmit = null
                when (event.optString("phase")) {
                    "failed" -> finish(id, request, true)
                    "settled", "stopped" -> finish(id, request, false)
                }
            }
            // The host permits one send at a time. Pre-submit errors can lack both IDs.
            "agentError" -> if (event.optString("code") in setOf("OFFLINE", "NOT_CONFIGURED")) {
                val pending = awaitingSubmit ?: return
                val request = event.optString("requestId")
                if ((id.isBlank() || id == pending) && (request.isBlank() || submitted[pending]?.id == request)) {
                    rejectBeforeSubmit(pending)
                }
            }
        }
    }

    // The UI can receive the failure before or after this collector moves the turn.
    fun matchesRequest(conversationId: String, requestId: String) =
        submitted[conversationId]?.id == requestId || recoverable[conversationId]?.id == requestId

    fun finish(conversationId: String, requestId: String, failed: Boolean): Boolean {
        val turn = submitted[conversationId]?.takeIf { it.id == requestId } ?: return false
        submitted.remove(conversationId)
        if (awaitingSubmit == conversationId) awaitingSubmit = null
        if (failed) recoverable[conversationId] = turn
        return true
    }

    fun rejectBeforeSubmit(conversationId: String) {
        val turn = submitted.remove(conversationId) ?: return
        if (awaitingSubmit == conversationId) awaitingSubmit = null
        recoverable[conversationId] = turn
    }

    fun canRestore(conversationId: String) =
        draft(conversationId).isBlank() && recoverable[conversationId] != null

    fun restore(conversationId: String): Boolean {
        if (!canRestore(conversationId)) return false
        val text = recoverable.remove(conversationId)?.text ?: return false
        edit(conversationId, text)
        return true
    }
}

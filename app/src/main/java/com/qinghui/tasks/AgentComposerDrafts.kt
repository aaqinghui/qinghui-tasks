package com.qinghui.tasks

import androidx.compose.runtime.mutableStateMapOf
import androidx.lifecycle.ViewModel

/** Keep input through Activity recreation, never persist chat text or reuse it across accounts. */
internal class AgentDraftsModel : ViewModel() {
    private var generation: Long? = null
    private var drafts = AgentComposerDrafts()

    fun forWorkspace(workspace: Long): AgentComposerDrafts {
        if (generation != workspace) {
            generation = workspace
            drafts = AgentComposerDrafts()
        }
        return drafts
    }
}

/** Workspace-scoped and memory-only: switching conversations never transfers input. */
internal class AgentComposerDrafts {
    private data class Turn(val id: String, val text: String)
    private val drafts = mutableStateMapOf<String, String>()
    private val recoverable = mutableStateMapOf<String, String>()
    private val submitted = mutableMapOf<String, Turn>()

    fun draft(conversationId: String) = drafts[conversationId].orEmpty()

    fun edit(conversationId: String, text: String) {
        if (conversationId.isBlank()) return
        if (text.isEmpty()) drafts.remove(conversationId) else drafts[conversationId] = text
    }

    fun recordSend(conversationId: String, requestId: String, text: String) {
        submitted[conversationId] = Turn(requestId, text)
        recoverable.remove(conversationId)
        edit(conversationId, "")
    }

    fun finish(conversationId: String, requestId: String, failed: Boolean): Boolean {
        val turn = submitted[conversationId]?.takeIf { it.id == requestId } ?: return false
        submitted.remove(conversationId)
        if (failed) recoverable[conversationId] = turn.text
        return true
    }

    fun rejectBeforeSubmit(conversationId: String) {
        val turn = submitted.remove(conversationId) ?: return
        recoverable[conversationId] = turn.text
    }

    fun canRestore(conversationId: String) =
        draft(conversationId).isBlank() && recoverable[conversationId] != null

    fun restore(conversationId: String): Boolean {
        if (!canRestore(conversationId)) return false
        val text = recoverable.remove(conversationId) ?: return false
        edit(conversationId, text)
        return true
    }
}

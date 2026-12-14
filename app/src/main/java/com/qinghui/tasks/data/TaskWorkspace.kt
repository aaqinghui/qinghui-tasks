package com.qinghui.tasks.data

import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock

internal class WorkspaceChangedException : IllegalStateException("工作区已切换，请重新选择任务")

/**
 * Serializes workspace edits and guards them with a generation token. A caller captures
 * [generation] before starting work; [clear] (account logout/switch) increments it in `finally`,
 * so edits queued for the previous workspace fail instead of landing in the next account.
 */
internal object TaskWorkspace {
    private val mutex = Mutex()
    private val currentGeneration = MutableStateFlow(0L)
    val generation = currentGeneration.asStateFlow()

    suspend fun <T> edit(expectedGeneration: Long, block: suspend () -> T): T = mutex.withLock {
        if (currentGeneration.value != expectedGeneration) throw WorkspaceChangedException()
        block()
    }

    suspend fun clear(block: suspend () -> Unit) = mutex.withLock {
        try {
            block()
        } finally {
            currentGeneration.value += 1
        }
    }
}

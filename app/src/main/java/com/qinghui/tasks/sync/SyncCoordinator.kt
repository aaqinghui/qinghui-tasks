package com.qinghui.tasks.sync

import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock

/**
 * Process-wide lock shared by the foreground controller and the background worker. It serializes
 * whole sync runs and account switches; backup merge is serialized separately by TaskWorkspace.
 * Never hold it around UI work.
 */
object SyncCoordinator {
    private val mutex = Mutex()

    suspend fun <T> withLock(block: suspend () -> T): T = mutex.withLock { block() }
}

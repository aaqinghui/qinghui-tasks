package com.qinghui.tasks.sync

import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock

object SyncCoordinator {
    private val mutex = Mutex()

    suspend fun <T> withLock(block: suspend () -> T): T = mutex.withLock { block() }
}

// Main-thread coordinator for local task reads. See docs/USER_SYSTEM.md §3 and
// HarmonyOS TaskScreenRefresh.ets. A local edit or another refresh during IO
// invalidates the result without cancelling the caller's subsequent sync or undo.
package com.qinghui.tasks

import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock

internal class TaskScreenRefresh(private val generation: Long) {
    private val mutex = Mutex()
    private var requested = 0L
    private var published = 0L

    fun invalidate() { requested++ }

    suspend fun <T> refresh(current: () -> Long, read: suspend () -> T, publish: (T) -> Unit): Boolean {
        val ticket = ++requested
        return mutex.withLock {
            while (generation == current() && published < ticket) {
                val revision = requested
                val result = read()
                if (generation != current()) break
                if (revision != requested) continue
                publish(result)
                published = revision
                return@withLock true
            }
            false
        }
    }
}

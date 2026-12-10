package com.qinghui.tasks

import android.content.Context
import com.qinghui.tasks.data.ExternalCalendarStore
import com.qinghui.tasks.data.ExternalCalendarSubscription
import com.qinghui.tasks.data.ExternalEventOccurrence
import com.qinghui.tasks.data.eventForTaskId
import com.qinghui.tasks.sync.ExternalCalendarSyncClient
import com.qinghui.tasks.sync.ExternalCalendarSyncResult
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharedFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asSharedFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.time.LocalDate

internal data class ExternalCalendarUiState(
    val subscriptions: List<ExternalCalendarSubscription> = emptyList(),
    val events: List<ExternalEventOccurrence> = emptyList(),
    val selectedEvent: ExternalEventOccurrence? = null,
    val syncing: Boolean = false,
)

internal sealed interface ExternalCalendarUiEvent {
    data class Message(val text: String, val long: Boolean = false) : ExternalCalendarUiEvent
}

/**
 * Owns external calendar UI state: subscriptions, cached occurrences, the selected read-only
 * event and one in-flight sync. Writes go through the server client and the cache is re-read after
 * each change; a single busy flag is enough because operations never overlap.
 *
 * Harmony counterpart: harmony/entry/src/main/ets/components/QhExternalCalendar.ets and
 * data/ExternalCalendarHttp.ets.
 */
internal class ExternalCalendarController(context: Context) {
    private val appContext = context.applicationContext
    private val store = ExternalCalendarStore(appContext)
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private val mutableState = MutableStateFlow(ExternalCalendarUiState())
    private val mutableEvents = MutableSharedFlow<ExternalCalendarUiEvent>(extraBufferCapacity = 8)

    val state: StateFlow<ExternalCalendarUiState> = mutableState.asStateFlow()
    val events: SharedFlow<ExternalCalendarUiEvent> = mutableEvents.asSharedFlow()

    suspend fun refresh() {
        val today = LocalDate.now()
        val subscriptions = withContext(Dispatchers.IO) { store.subscriptions() }
        // Paging can reach far outside today; cache a wide window and let month sync refine it.
        val events = withContext(Dispatchers.IO) {
            store.events(
                today.minusYears(2).toString(),
                today.plusYears(5).toString(),
            )
        }
        mutableState.update {
            it.copy(subscriptions = subscriptions, events = events)
        }
    }

    suspend fun syncWindow(from: LocalDate, to: LocalDate) {
        val result = withContext(Dispatchers.IO) {
            ExternalCalendarSyncClient(appContext).syncWindow(from, to)
        }
        reportTruncation(result)
        refresh()
    }

    private suspend fun reportTruncation(result: ExternalCalendarSyncResult) {
        if (result.eventsTruncated) {
            mutableEvents.emit(
                ExternalCalendarUiEvent.Message(
                    "当前窗口外部日程较多，已显示前 ${com.qinghui.tasks.interaction.QhControlPolicy.externalCalendarMaxEvents} 项；请缩小日历范围查看",
                    long = true,
                ),
            )
        }
    }

    fun selectEventForTask(taskId: String) {
        mutableState.update { current ->
            // External tasks carry the cached event id; resolve through the cache so selection does
            // not depend on the calendar projection.
            current.copy(
                selectedEvent = current.events.eventForTaskId(taskId),
            )
        }
    }

    fun dismissSelectedEvent() {
        mutableState.update { it.copy(selectedEvent = null) }
    }

    fun add(draft: ExternalCalendarDraft) {
        if (mutableState.value.syncing) return
        mutableState.update { it.copy(syncing = true) }
        scope.launch {
            try {
                val result = withContext(Dispatchers.IO) {
                    val client = ExternalCalendarSyncClient(appContext)
                    client.createSubscription(
                        kind = draft.kind,
                        name = draft.name,
                        url = draft.url,
                        username = draft.username,
                        password = draft.password,
                    )
                    client.syncAll()
                }
                reportTruncation(result)
                refresh()
                mutableEvents.emit(ExternalCalendarUiEvent.Message("外部日历已添加"))
            } catch (error: Exception) {
                mutableEvents.emit(
                    ExternalCalendarUiEvent.Message(
                        "添加失败：${error.message ?: "请检查地址和凭据"}",
                        long = true,
                    ),
                )
            } finally {
                mutableState.update { it.copy(syncing = false) }
            }
        }
    }

    fun delete(subscription: ExternalCalendarSubscription) {
        if (mutableState.value.syncing) return
        mutableState.update { it.copy(syncing = true) }
        scope.launch {
            try {
                withContext(Dispatchers.IO) {
                    val client = ExternalCalendarSyncClient(appContext)
                    client.deleteSubscription(subscription.id)
                    client.syncAll()
                }
                refresh()
                mutableEvents.emit(ExternalCalendarUiEvent.Message("已删除外部日历订阅"))
            } catch (error: Exception) {
                mutableEvents.emit(
                    ExternalCalendarUiEvent.Message(
                        "删除失败：${error.message ?: "请稍后重试"}",
                        long = true,
                    ),
                )
            } finally {
                mutableState.update { it.copy(syncing = false) }
            }
        }
    }

    fun refreshSubscription(subscription: ExternalCalendarSubscription) {
        if (mutableState.value.syncing) return
        mutableState.update { it.copy(syncing = true) }
        scope.launch {
            var refreshError: Exception? = null
            // Refresh the subscription, then rebuild the cache even when the first step failed;
            // report the first error after showing whatever data did refresh.
            try {
                withContext(Dispatchers.IO) {
                    val client = ExternalCalendarSyncClient(appContext)
                    try {
                        client.refreshSubscription(subscription.id)
                    } catch (error: Exception) {
                        refreshError = error
                    }
                    try {
                        client.syncAll()
                    } catch (error: Exception) {
                        if (refreshError == null) refreshError = error
                    }
                }
                refresh()
                refreshError?.let { throw it }
                mutableEvents.emit(ExternalCalendarUiEvent.Message("外部日历已刷新"))
            } catch (error: Exception) {
                runCatching { refresh() }
                mutableEvents.emit(
                    ExternalCalendarUiEvent.Message(
                        externalCalendarRefreshFailureMessage(error),
                        long = true,
                    ),
                )
            } finally {
                mutableState.update { it.copy(syncing = false) }
            }
        }
    }

    fun updateColor(subscription: ExternalCalendarSubscription, color: String) {
        if (mutableState.value.syncing) return
        mutableState.update { it.copy(syncing = true) }
        scope.launch {
            var refreshError: Exception? = null
            try {
                withContext(Dispatchers.IO) {
                    val client = ExternalCalendarSyncClient(appContext)
                    val saved = client.updateSubscriptionColor(subscription.id, color)
                    // Recolor cached rows immediately; a later sync may fail but colors stay consistent.
                    store.recolorSubscriptionEvents(saved)
                    try {
                        client.syncAll()
                    } catch (error: Exception) {
                        refreshError = error
                    }
                }
                refresh()
                mutableEvents.emit(
                    ExternalCalendarUiEvent.Message(
                        if (refreshError == null) "外部日历颜色已更新"
                        else "外部日历颜色已更新，日程将在网络恢复后刷新",
                        long = refreshError != null,
                    ),
                )
            } catch (error: Exception) {
                mutableEvents.emit(
                    ExternalCalendarUiEvent.Message(
                        "颜色更新失败：${error.message ?: "请稍后重试"}",
                        long = true,
                    ),
                )
            } finally {
                mutableState.update { it.copy(syncing = false) }
            }
        }
    }

    fun close() {
        scope.cancel()
        runCatching { store.close() }
    }
}

/** Distinguishes an expired session from a generic fetch failure so the user knows to re-login. */
internal fun externalCalendarRefreshFailureMessage(error: Exception): String =
    if (error.message == "登录已失效，请重新登录") {
        "刷新失败：登录已失效，请重新登录后重试"
    } else {
        "刷新失败：无法读取订阅地址，已保留上次缓存。请检查地址、网络或凭据后重试。"
    }

/** Prefer a server message that is already user-facing Chinese; otherwise show the stable fallback. */
internal fun externalCalendarSubscriptionErrorText(lastError: String): String {
    val detail = lastError.trim()
    return if (detail.any { it in '\u4e00'..'\u9fff' }) {
        detail
    } else {
        "同步失败，已保留上次缓存。请检查订阅地址、网络或凭据后重试。"
    }
}

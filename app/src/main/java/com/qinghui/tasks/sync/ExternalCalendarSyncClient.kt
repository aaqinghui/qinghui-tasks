// Reads external calendar subscriptions and occurrences from the Qinghui server and mirrors them
// into ExternalCalendarStore. External calendars stay a separate read-only domain: nothing here
// writes tasks, matrix/today stats or the task outbox, and credentials never leave the server.
// Windows come from the shared control policy so Android and Harmony fetch the same range.
// Harmony counterparts: data/ExternalCalendarHttp.ets and data/ExternalCalendarCache.ets.
package com.qinghui.tasks.sync

import android.content.Context
import com.qinghui.tasks.interaction.QhControlPolicy
import com.qinghui.tasks.data.ExternalCalendarInfo
import com.qinghui.tasks.data.ExternalCalendarStore
import com.qinghui.tasks.data.ExternalCalendarSubscription
import com.qinghui.tasks.data.ExternalEventOccurrence
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URI
import java.net.URLEncoder
import java.time.LocalDate
import java.time.temporal.ChronoUnit

data class ExternalCalendarSyncResult(
    val subscriptions: Int,
    val events: Int,
    val eventsTruncated: Boolean = false,
    val subscriptionsTruncated: Boolean = false,
)

private data class SubscriptionFetch(
    val items: List<ExternalCalendarSubscription>,
    val truncated: Boolean,
)

private data class EventFetch(
    val items: List<ExternalEventOccurrence>,
    val truncated: Boolean,
)

class ExternalCalendarSyncClient(context: Context) {
    private val appContext = context.applicationContext
    private val settings = HttpSettingsStore(appContext)
    private val store = ExternalCalendarStore(appContext)

    suspend fun syncAll(): ExternalCalendarSyncResult = withContext(Dispatchers.IO) {
        val config = settings.config() ?: return@withContext ExternalCalendarSyncResult(0, 0)
        try {
            val subscriptions = fetchSubscriptions(config)
            store.replaceSubscriptions(subscriptions.items)
            subscriptions.items.forEach(store::recolorSubscriptionEvents)
            // Disabled or removed subscriptions must disappear from the calendar cache
            // immediately, even before the next event window is fetched.
            store.pruneEventsExcept(subscriptions.items.filter { it.enabled }.mapTo(hashSetOf()) { it.id })
            val today = LocalDate.now()
            val from = today.minusYears(QhControlPolicy.externalCalendarSyncWindowYears.toLong())
            val to = today.plusYears(QhControlPolicy.externalCalendarSyncWindowYears.toLong())
            val events = fetchEvents(config, from, to)
            store.replaceEventsInRange(events.items, from.toString(), to.toString())
            ExternalCalendarSyncResult(
                subscriptions.items.size,
                events.items.size,
                eventsTruncated = events.truncated,
                subscriptionsTruncated = subscriptions.truncated,
            )
        } finally {
            store.close()
        }
    }

    suspend fun syncWindow(from: LocalDate, to: LocalDate): ExternalCalendarSyncResult = withContext(Dispatchers.IO) {
        require(!to.isBefore(from)) { "外部日历窗口无效" }
        require(ChronoUnit.DAYS.between(from, to) <= QhControlPolicy.externalCalendarMaxWindowDays.toLong()) {
            "外部日历窗口过大"
        }
        val config = settings.config() ?: return@withContext ExternalCalendarSyncResult(0, 0)
        try {
            val events = fetchEvents(config, from, to)
            // The bounded window replaces exactly its own range and records coverage for it.
            store.replaceEventsInRange(events.items, from.toString(), to.toString())
            ExternalCalendarSyncResult(
                subscriptions = store.subscriptions().size,
                events = events.items.size,
                eventsTruncated = events.truncated,
            )
        } finally {
            store.close()
        }
    }

    suspend fun createSubscription(
        kind: String,
        name: String,
        url: String,
        username: String,
        password: String,
    ): ExternalCalendarSubscription = withContext(Dispatchers.IO) {
        val config = settings.config() ?: error("请先配置清辉服务器")
        try {
            val response = request(
                config,
                "POST",
                "/v1/external-calendars",
                JSONObject()
                    .put("kind", kind)
                    .put("name", name.trim())
                    .put("url", url.trim())
                    .put("username", username.trim())
                    .put("password", password)
                    .put("color", "#5479D4")
                    .put("enabled", true),
            )
            parseSubscription(response.optJSONObject("subscription") ?: JSONObject())
        } finally {
            store.close()
        }
    }

    suspend fun deleteSubscription(id: String) = withContext(Dispatchers.IO) {
        val config = settings.config() ?: error("请先配置清辉服务器")
        try {
            request(config, "DELETE", "/v1/external-calendars/$id")
        } finally {
            store.close()
        }
    }

    suspend fun updateSubscriptionColor(
        id: String,
        color: String,
    ): ExternalCalendarSubscription = withContext(Dispatchers.IO) {
        val config = settings.config() ?: error("请先配置清辉服务器")
        try {
            val response = request(
                config,
                "PATCH",
                "/v1/external-calendars/$id",
                JSONObject().put("color", color),
            )
            parseSubscription(response.optJSONObject("subscription") ?: JSONObject())
        } finally {
            store.close()
        }
    }

    suspend fun refreshSubscription(id: String) = withContext(Dispatchers.IO) {
        val config = settings.config() ?: error("请先配置清辉服务器")
        try {
            request(config, "POST", "/v1/external-calendars/$id/refresh")
        } finally {
            store.close()
        }
    }

    private fun fetchSubscriptions(config: HttpConnectionConfig): SubscriptionFetch {
        val root = request(config, "GET", "/v1/external-calendars")
        val array = root.optJSONArray("subscriptions") ?: JSONArray()
        val limit = QhControlPolicy.externalCalendarMaxCalendars
        return SubscriptionFetch(
            items = buildList {
                for (index in 0 until minOf(array.length(), limit)) {
                    array.optJSONObject(index)?.let { add(parseSubscription(it)) }
                }
            },
            truncated = array.length() > limit,
        )
    }

    private fun fetchEvents(
        config: HttpConnectionConfig,
        from: LocalDate,
        to: LocalDate,
    ): EventFetch {
        val query = "?from=${encode(from.toString())}&to=${encode(to.toString())}"
        val root = request(config, "GET", "/v1/external-events$query")
        val array = root.optJSONArray("events") ?: JSONArray()
        val limit = QhControlPolicy.externalCalendarMaxEvents
        return EventFetch(
            items = buildList {
                for (index in 0 until minOf(array.length(), limit)) {
                    val item = array.optJSONObject(index) ?: continue
                    val id = item.optString("id")
                    val startDate = item.optString("startDate")
                    if (id.isBlank() || startDate.isBlank()) continue
                    add(
                        ExternalEventOccurrence(
                            id = id,
                            subscriptionId = item.optString("subscriptionId"),
                            calendarId = item.optString("calendarId"),
                            calendarName = item.optString("calendarName"),
                            calendarColor = item.optString("calendarColor", "#5479D4"),
                            uid = item.optString("uid"),
                            recurrenceId = item.optString("recurrenceId"),
                            title = item.optString("title", "未命名日程"),
                            description = item.optString("description"),
                            location = item.optString("location"),
                            startDate = startDate,
                            endDate = item.optString("endDate", startDate),
                            startTime = item.optString("startTime"),
                            endTime = item.optString("endTime"),
                            allDay = item.optBoolean("allDay", false),
                            timezone = item.optString("timezone", "Asia/Shanghai"),
                            status = item.optString("status", "confirmed"),
                            url = item.optString("url"),
                            sourceName = item.optString("sourceName"),
                            recurring = item.optBoolean("recurring", false),
                        ),
                    )
                }
            },
            truncated = array.length() > limit,
        )
    }

    private fun parseSubscription(item: JSONObject): ExternalCalendarSubscription {
        val calendars = buildList {
            val array = item.optJSONArray("calendars") ?: JSONArray()
            for (index in 0 until minOf(array.length(), QhControlPolicy.externalCalendarMaxCalendars)) {
                val raw = array.optJSONObject(index) ?: continue
                add(
                    ExternalCalendarInfo(
                        id = raw.optString("id"),
                        name = raw.optString("name", "未命名日历"),
                        description = raw.optString("description"),
                        color = raw.optString("color", "#5479D4"),
                        enabled = raw.optBoolean("enabled", true),
                        readOnly = raw.optBoolean("readOnly", true),
                    ),
                )
            }
        }
        return ExternalCalendarSubscription(
            id = item.optString("id"),
            kind = item.optString("kind"),
            name = item.optString("name", "外部日历"),
            url = item.optString("url"),
            username = item.optString("username"),
            color = item.optString("color", "#5479D4"),
            enabled = item.optBoolean("enabled", true),
            status = item.optString("status", "pending"),
            lastError = item.optString("lastError"),
            lastSyncedAt = item.optString("lastSyncedAt"),
            calendars = calendars,
        )
    }

    private fun request(
        config: HttpConnectionConfig,
        method: String,
        path: String,
        body: JSONObject? = null,
    ): JSONObject {
        val connection = URI(config.baseUrl + path).toURL().openConnection() as HttpURLConnection
        return try {
            connection.requestMethod = method
            connection.connectTimeout = QhControlPolicy.externalCalendarConnectTimeoutSeconds * 1000
            connection.readTimeout = QhControlPolicy.externalCalendarReadTimeoutSeconds * 1000
            connection.setRequestProperty("Accept", "application/json")
            connection.setRequestProperty("Authorization", "Bearer ${config.token}")
            connection.setRequestProperty("X-Device-Id", config.deviceId)
            if (body != null) {
                connection.doOutput = true
                connection.setRequestProperty("Content-Type", "application/json; charset=utf-8")
                connection.outputStream.use { it.write(body.toString().toByteArray(Charsets.UTF_8)) }
            }
            val status = connection.responseCode
            val stream = if (status in 200..299) connection.inputStream else connection.errorStream
            val text = stream?.bufferedReader()?.use { it.readText() }.orEmpty()
            if (status !in 200..299) {
                if (status == 401) {
                    // Same session rule as task sync: stop using a revoked token and let the UI
                    // request a fresh login.
                    settings.clearSession()
                    throw IOException("登录已失效，请重新登录")
                }
                val message = runCatching {
                    JSONObject(text).optJSONObject("error")?.optString("message")
                }.getOrNull().orEmpty()
                throw IOException(message.ifBlank { "服务器返回 HTTP $status" })
            }
            if (text.isBlank()) JSONObject() else JSONObject(text)
        } finally {
            connection.disconnect()
        }
    }

    private fun encode(value: String): String = URLEncoder.encode(value, Charsets.UTF_8.name())
}

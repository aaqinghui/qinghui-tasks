// Read-only cache of external calendar subscriptions and event occurrences, stored in a separate
// database file so calendar data can be cleared on account switch without touching task tables.
// The server owns subscriptions and credentials; this store only mirrors normalized events.
// external_sync_coverage records which date ranges were fully fetched, so month projections know
// when a window still needs a network sync. Events never enter tasks, matrix stats or the outbox.
// Harmony counterparts: harmony/entry/src/main/ets/data/ExternalCalendarCache.ets and
// ExternalCalendarModels.ets (same fields and windows).
package com.qinghui.tasks.data

import android.content.ContentValues
import android.content.Context
import android.database.Cursor
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteOpenHelper
import org.json.JSONArray
import org.json.JSONObject

class ExternalCalendarStore(
    context: Context,
    databaseName: String = DATABASE_NAME,
) {
    private val helper = ExternalCalendarDatabase(context.applicationContext, databaseName)

    companion object {
        const val DATABASE_NAME = "qinghui_external_calendars.db"
    }

    fun subscriptions(): List<ExternalCalendarSubscription> {
        val rows = mutableListOf<ExternalCalendarSubscription>()
        helper.readableDatabase.rawQuery(
            "SELECT id, kind, name, url, username, color, enabled, status, last_error, last_synced_at, calendars_json FROM external_subscriptions ORDER BY created_at, name",
            null,
        ).use { cursor ->
            while (cursor.moveToNext()) {
                rows += cursor.toSubscription()
            }
        }
        return rows
    }

    fun replaceSubscriptions(subscriptions: List<ExternalCalendarSubscription>) {
        // The server list is authoritative: delete and reinsert in one transaction so a failed
        // insert cannot leave a partially updated subscription set.
        helper.writableDatabase.beginTransaction()
        try {
            helper.writableDatabase.delete("external_subscriptions", null, null)
            subscriptions.forEach { subscription ->
                helper.writableDatabase.insertWithOnConflict(
                    "external_subscriptions",
                    null,
                    ContentValues().apply {
                        put("id", subscription.id)
                        put("kind", subscription.kind)
                        put("name", subscription.name)
                        put("url", subscription.url)
                        put("username", subscription.username)
                        put("color", subscription.color)
                        put("enabled", if (subscription.enabled) 1 else 0)
                        put("status", subscription.status)
                        put("last_error", subscription.lastError)
                        put("last_synced_at", subscription.lastSyncedAt)
                        put(
                            "calendars_json",
                            JSONArray().apply {
                                subscription.calendars.forEach { calendar ->
                                    put(
                                        JSONObject()
                                            .put("id", calendar.id)
                                            .put("name", calendar.name)
                                            .put("description", calendar.description)
                                            .put("color", calendar.color)
                                            .put("enabled", calendar.enabled)
                                            .put("readOnly", calendar.readOnly),
                                    )
                                }
                            }.toString(),
                        )
                    },
                    SQLiteDatabase.CONFLICT_REPLACE,
                )
            }
            helper.writableDatabase.setTransactionSuccessful()
        } finally {
            helper.writableDatabase.endTransaction()
        }
    }

    fun events(from: String, to: String): List<ExternalEventOccurrence> {
        // Overlap, not containment: a multi-day event starting before `from` still intersects.
        val rows = mutableListOf<ExternalEventOccurrence>()
        helper.readableDatabase.rawQuery(
            """SELECT id, subscription_id, calendar_id, calendar_name, calendar_color, uid,
                      recurrence_id, title, description, location, start_date, end_date,
                      start_time, end_time, all_day, timezone, status, url, source_name, recurring
               FROM external_events
               WHERE start_date <= ? AND end_date >= ?
               ORDER BY start_date, start_time, title""",
            arrayOf(to, from),
        ).use { cursor ->
            while (cursor.moveToNext()) {
                rows += cursor.toEvent()
            }
        }
        return rows
    }

    fun event(id: String): ExternalEventOccurrence? {
        if (id.isBlank()) return null
        helper.readableDatabase.rawQuery(
            """SELECT id, subscription_id, calendar_id, calendar_name, calendar_color, uid,
                      recurrence_id, title, description, location, start_date, end_date,
                      start_time, end_time, all_day, timezone, status, url, source_name, recurring
               FROM external_events
               WHERE id = ?
               LIMIT 1""",
            arrayOf(id),
        ).use { cursor ->
            return if (cursor.moveToNext()) cursor.toEvent() else null
        }
    }

    fun replaceEvents(events: List<ExternalEventOccurrence>) {
        helper.writableDatabase.beginTransaction()
        try {
            helper.writableDatabase.delete("external_events", null, null)
            events.forEach { event ->
                helper.writableDatabase.insertWithOnConflict(
                    "external_events", null, event.toValues(), SQLiteDatabase.CONFLICT_REPLACE,
                )
            }
            helper.writableDatabase.setTransactionSuccessful()
        } finally {
            helper.writableDatabase.endTransaction()
        }
    }

    fun replaceEventsInRange(events: List<ExternalEventOccurrence>, from: String, to: String) {
        // Replace only the requested window and record coverage afterwards, in the same
        // transaction: a crash must not advertise a window that was never fully written.
        val db = helper.writableDatabase
        db.beginTransaction()
        try {
            db.delete(
                "external_events",
                "start_date <= ? AND end_date >= ?",
                arrayOf(to, from),
            )
            events.forEach { event ->
                db.insertWithOnConflict(
                    "external_events", null, event.toValues(), SQLiteDatabase.CONFLICT_REPLACE,
                )
            }
            recordCoverage(db, from, to)
            db.setTransactionSuccessful()
        } finally {
            db.endTransaction()
        }
    }

    /** Cached ranges are recorded only after a range replacement succeeds. */
    fun coverage(): List<ExternalCalendarCoverage> {
        val rows = mutableListOf<ExternalCalendarCoverage>()
        helper.readableDatabase.rawQuery(
            "SELECT from_date, to_date FROM external_sync_coverage",
            null,
        ).use { cursor ->
            while (cursor.moveToNext()) {
                rows += ExternalCalendarCoverage(
                    from = cursor.getString(0).orEmpty(),
                    to = cursor.getString(1).orEmpty(),
                )
            }
        }
        return mergeExternalCalendarCoverage(rows)
    }

    private fun recordCoverage(db: SQLiteDatabase, from: String, to: String) {
        val existing = mutableListOf<ExternalCalendarCoverage>()
        db.rawQuery("SELECT from_date, to_date FROM external_sync_coverage", null).use { cursor ->
            while (cursor.moveToNext()) {
                existing += ExternalCalendarCoverage(
                    from = cursor.getString(0).orEmpty(),
                    to = cursor.getString(1).orEmpty(),
                )
            }
        }
        existing += ExternalCalendarCoverage(from, to)
        db.delete("external_sync_coverage", null, null)
        mergeExternalCalendarCoverage(existing).forEach { interval ->
            db.insertWithOnConflict(
                "external_sync_coverage",
                null,
                ContentValues().apply {
                    put("from_date", interval.from)
                    put("to_date", interval.to)
                },
                SQLiteDatabase.CONFLICT_REPLACE,
            )
        }
    }

    fun pruneEventsExcept(subscriptionIds: Set<String>) {
        // Called after the subscription list is replaced. An empty set means no enabled
        // subscription remains, so every cached event is stale.
        if (subscriptionIds.isEmpty()) {
            helper.writableDatabase.delete("external_events", null, null)
            return
        }
        val staleIds = buildSet {
            helper.readableDatabase.rawQuery(
                "SELECT DISTINCT subscription_id FROM external_events",
                null,
            ).use { cursor ->
                while (cursor.moveToNext()) {
                    cursor.getString(0)?.takeIf(String::isNotBlank)?.let(::add)
                }
            }
        }.filterNot { it in subscriptionIds }
        if (staleIds.isEmpty()) return
        if (staleIds.size == 1) {
            helper.writableDatabase.delete("external_events", "subscription_id = ?", arrayOf(staleIds.first()))
        } else {
            helper.writableDatabase.delete(
                "external_events",
                "subscription_id NOT IN (${subscriptionIds.joinToString(",") { "?" }})",
                subscriptionIds.toTypedArray(),
            )
        }
    }

    fun recolorSubscriptionEvents(subscription: ExternalCalendarSubscription) {
        // A color change must be visible immediately, without refetching every event.
        val db = helper.writableDatabase
        db.beginTransaction()
        try {
            db.execSQL(
                "UPDATE external_events SET calendar_color = ? WHERE subscription_id = ?",
                arrayOf(subscription.color, subscription.id),
            )
            db.setTransactionSuccessful()
        } finally {
            db.endTransaction()
        }
    }

    fun clearAll() {
        // Account switch/logout must not leak one workspace's calendar cache into another.
        helper.writableDatabase.beginTransaction()
        try {
            helper.writableDatabase.delete("external_events", null, null)
            helper.writableDatabase.delete("external_sync_coverage", null, null)
            helper.writableDatabase.delete("external_subscriptions", null, null)
            helper.writableDatabase.setTransactionSuccessful()
        } finally {
            helper.writableDatabase.endTransaction()
        }
    }

    fun close() {
        helper.close()
    }
}

private fun Cursor.toSubscription(): ExternalCalendarSubscription {
    val calendars = buildList {
        val raw = getString(10).orEmpty()
        if (raw.isNotBlank()) {
            val array = runCatching { JSONArray(raw) }.getOrDefault(JSONArray())
            for (index in 0 until array.length()) {
                val item = array.optJSONObject(index) ?: continue
                add(
                    ExternalCalendarInfo(
                        id = item.optString("id"),
                        name = item.optString("name"),
                        description = item.optString("description"),
                        color = item.optString("color", "#5479D4"),
                        enabled = item.optBoolean("enabled", true),
                        readOnly = item.optBoolean("readOnly", true),
                    ),
                )
            }
        }
    }
    return ExternalCalendarSubscription(
        id = getString(0),
        kind = getString(1),
        name = getString(2),
        url = getString(3),
        username = getString(4).orEmpty(),
        color = getString(5),
        enabled = getInt(6) != 0,
        status = getString(7),
        lastError = getString(8).orEmpty(),
        lastSyncedAt = getString(9).orEmpty(),
        calendars = calendars,
    )
}

private fun Cursor.toEvent(): ExternalEventOccurrence = ExternalEventOccurrence(
    id = getString(0),
    subscriptionId = getString(1),
    calendarId = getString(2),
    calendarName = getString(3),
    calendarColor = getString(4),
    uid = getString(5),
    recurrenceId = getString(6).orEmpty(),
    title = getString(7),
    description = getString(8).orEmpty(),
    location = getString(9).orEmpty(),
    startDate = getString(10),
    endDate = getString(11),
    startTime = getString(12).orEmpty(),
    endTime = getString(13).orEmpty(),
    allDay = getInt(14) != 0,
    timezone = getString(15),
    status = getString(16),
    url = getString(17).orEmpty(),
    sourceName = getString(18).orEmpty(),
    recurring = getInt(19) != 0,
)

private fun ExternalEventOccurrence.toValues(): ContentValues = ContentValues().apply {
    put("id", id)
    put("subscription_id", subscriptionId)
    put("calendar_id", calendarId)
    put("calendar_name", calendarName)
    put("calendar_color", calendarColor)
    put("uid", uid)
    put("recurrence_id", recurrenceId)
    put("title", title)
    put("description", description)
    put("location", location)
    put("start_date", startDate)
    put("end_date", endDate)
    put("start_time", startTime)
    put("end_time", endTime)
    put("all_day", if (allDay) 1 else 0)
    put("timezone", timezone)
    put("status", status)
    put("url", url)
    put("source_name", sourceName)
    put("recurring", if (recurring) 1 else 0)
}

private class ExternalCalendarDatabase(context: Context, databaseName: String) :
    SQLiteOpenHelper(context, databaseName, null, DATABASE_VERSION) {
    override fun onCreate(db: SQLiteDatabase) {
        db.execSQL(
            """CREATE TABLE external_subscriptions (
                id TEXT PRIMARY KEY NOT NULL,
                kind TEXT NOT NULL,
                name TEXT NOT NULL,
                url TEXT NOT NULL,
                username TEXT NOT NULL DEFAULT '',
                color TEXT NOT NULL,
                enabled INTEGER NOT NULL DEFAULT 1,
                status TEXT NOT NULL DEFAULT 'pending',
                last_error TEXT NOT NULL DEFAULT '',
                last_synced_at TEXT NOT NULL DEFAULT '',
                calendars_json TEXT NOT NULL DEFAULT '[]',
                created_at INTEGER NOT NULL DEFAULT 0
            )""".trimIndent(),
        )
        db.execSQL(
            """CREATE TABLE external_events (
                id TEXT PRIMARY KEY NOT NULL,
                subscription_id TEXT NOT NULL,
                calendar_id TEXT NOT NULL,
                calendar_name TEXT NOT NULL,
                calendar_color TEXT NOT NULL,
                uid TEXT NOT NULL,
                recurrence_id TEXT NOT NULL DEFAULT '',
                title TEXT NOT NULL,
                description TEXT NOT NULL DEFAULT '',
                location TEXT NOT NULL DEFAULT '',
                start_date TEXT NOT NULL,
                end_date TEXT NOT NULL,
                start_time TEXT NOT NULL DEFAULT '',
                end_time TEXT NOT NULL DEFAULT '',
                all_day INTEGER NOT NULL DEFAULT 0,
                timezone TEXT NOT NULL,
                status TEXT NOT NULL DEFAULT 'confirmed',
                url TEXT NOT NULL DEFAULT '',
                source_name TEXT NOT NULL DEFAULT '',
                recurring INTEGER NOT NULL DEFAULT 0
            )""".trimIndent(),
        )
        db.execSQL("CREATE INDEX external_events_range_idx ON external_events(start_date, end_date)")
        createCoverageTable(db)
    }

    override fun onUpgrade(db: SQLiteDatabase, oldVersion: Int, newVersion: Int) {
        if (oldVersion < 2) {
            // The coverage table starts empty after upgrade, forcing one refetch instead of
            // trusting a cache whose completeness was never recorded.
            createCoverageTable(db)
        }
    }

    private fun createCoverageTable(db: SQLiteDatabase) {
        db.execSQL(
            """CREATE TABLE IF NOT EXISTS external_sync_coverage (
                from_date TEXT PRIMARY KEY NOT NULL,
                to_date TEXT NOT NULL
            )""".trimIndent(),
        )
    }
}

private const val DATABASE_VERSION = 2

// Read selected CalendarContract instances only. The provider expands series.
// Access checks run before and after every native read; no events are logged.
// The Activity retains only the pending permission result.
package com.qinghui.tasks.flutter

import android.Manifest
import android.app.Activity
import android.content.ContentUris
import android.content.pm.PackageManager
import android.provider.CalendarContract
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import kotlin.concurrent.thread

class DeviceCalendars(private val activity: Activity, messenger: BinaryMessenger) {
    private var pending: MethodChannel.Result? = null
    private val channel = MethodChannel(messenger, "qinghui/device_calendars")
    private fun allowed() = activity.checkSelfPermission(Manifest.permission.READ_CALENDAR) == PackageManager.PERMISSION_GRANTED

    init {
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "allowed" -> result.success(allowed())
                "request" -> {
                    if (allowed()) result.success(true)
                    else if (pending != null) result.error("busy", "正在请求日历权限", null)
                    else {
                        pending = result
                        activity.requestPermissions(arrayOf(Manifest.permission.READ_CALENDAR), 7302)
                    }
                }
                "list", "events" -> {
                    val ids = call.argument<List<String>>("ids").orEmpty().mapNotNull { it.toLongOrNull()?.toString() }
                    val from = call.argument<Number>("from")?.toLong() ?: 0L
                    val to = call.argument<Number>("to")?.toLong() ?: 0L
                    thread {
                        val rows = runCatching {
                            check(allowed())
                            if (call.method == "list") calendars() else events(ids, from, to)
                        }
                        activity.runOnUiThread {
                            if (!allowed()) result.error("denied", "未授权读取日历", null)
                            else rows.onSuccess { result.success(it) }.onFailure { result.error("calendar", "无法读取完整日历，请缩小范围", null) }
                        }
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    fun permissionResult() {
        val result = pending
        pending = null
        result?.success(allowed())
    }

    private fun calendars(): List<Map<String, String>> {
        val rows = mutableListOf<Map<String, String>>()
        val fields = arrayOf("_id", "calendar_displayName", "account_name")
        activity.contentResolver.query(CalendarContract.Calendars.CONTENT_URI, fields, null, null, null)?.use { cursor ->
            while (cursor.moveToNext()) rows.add(mapOf("id" to cursor.getString(0),
                "name" to (cursor.getString(1) ?: "日历"), "account" to cursor.getString(2).orEmpty()))
        }
        return rows
    }

    private fun events(ids: List<String>, from: Long, to: Long): List<Map<String, Any>> {
        if (ids.isEmpty()) return emptyList()
        require(ids.size <= 200 && from < to)
        val uri = CalendarContract.Instances.CONTENT_URI.buildUpon()
        ContentUris.appendId(uri, from)
        ContentUris.appendId(uri, to)
        val rows = mutableListOf<Map<String, Any>>()
        val fields = arrayOf("calendar_id", "event_id", "title", "begin", "end", "allDay", "eventLocation", "description", "eventStatus")
        val clause = "calendar_id IN (${ids.joinToString(",") { "?" }})"
        activity.contentResolver.query(uri.build(), fields, clause, ids.toTypedArray(), "begin ASC")?.use { c ->
            while (c.moveToNext()) {
                if (c.getInt(8) == CalendarContract.Events.STATUS_CANCELED) continue
                require(rows.size < 5000)
                rows.add(mapOf("calendar" to c.getString(0), "id" to c.getString(1), "title" to c.getString(2).orEmpty(),
                    "start" to c.getLong(3), "end" to c.getLong(4), "allDay" to (c.getInt(5) == 1),
                    "location" to c.getString(6).orEmpty(), "note" to c.getString(7).orEmpty()))
            }
        }
        return rows
    }
}

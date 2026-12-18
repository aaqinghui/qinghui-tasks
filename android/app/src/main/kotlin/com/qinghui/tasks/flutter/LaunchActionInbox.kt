package com.qinghui.tasks.flutter

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.util.Locale
import java.util.UUID

internal object LaunchActionInbox {
    private const val DIRECTORY = "qinghui_launch_actions"
    private const val FALLBACK_DIRECTORY = "qinghui_launch_actions_fallback"
    private val memoryFallback = ArrayDeque<String>()

    @Synchronized
    fun append(context: Context, action: JSONObject): String? {
        val preferences = context.getSharedPreferences(DIRECTORY, Context.MODE_PRIVATE)
        val next = preferences.getLong("sequence", 0L) + 1L
        preferences.edit().putLong("sequence", next).commit()
        val launchId = String.format(
            Locale.US,
            "%020d-%s",
            next,
            UUID.randomUUID().toString(),
        )
        val payload = JSONObject(action.toString()).put("launchId", launchId)
        val persisted = runCatching {
            val directory = directory(context)
            val temporary = File(directory, "$launchId.tmp")
            val target = File(directory, "$launchId.json")
            temporary.writeText(payload.toString(), Charsets.UTF_8)
            check(temporary.renameTo(target)) { "launch_rename_failed" }
            launchId
        }.getOrNull()
        if (persisted != null) return persisted
        val fallbackPersisted = runCatching {
            val directory = fallbackDirectory(context)
            val target = File(directory, "$launchId.json")
            target.writeText(payload.toString(), Charsets.UTF_8)
            launchId
        }.getOrNull()
        if (fallbackPersisted != null) return fallbackPersisted
        memoryFallback.addLast(JSONObject(payload.toString()).put("volatile", true).toString())
        return launchId
    }

    @Synchronized
    fun peek(context: Context): String? {
        val files = (
            directory(context)
                .listFiles { file -> file.isFile && file.name.endsWith(".json") }
                .orEmpty()
                .toList() +
                fallbackDirectory(context)
                    .listFiles { file -> file.isFile && file.name.endsWith(".json") }
                    .orEmpty()
                    .toList()
            )
            .sortedBy { it.name }
        for (file in files) {
            val text = runCatching { file.readText(Charsets.UTF_8) }.getOrNull()
            if (text != null && runCatching { JSONObject(text) }.isSuccess) {
                return text
            }
            file.delete()
        }
        return memoryFallback.firstOrNull()
    }

    @Synchronized
    fun ack(context: Context, launchId: String) {
        if (!launchId.matches(Regex("[A-Za-z0-9-]{8,80}"))) return
        memoryFallback.removeAll { entry ->
            runCatching { JSONObject(entry).optString("launchId") == launchId }
                .getOrDefault(false)
        }
        File(directory(context), "$launchId.json").delete()
        File(fallbackDirectory(context), "$launchId.json").delete()
    }

    @Synchronized
    fun snapshotPending(): String? {
        if (memoryFallback.isEmpty()) return null
        return JSONArray(memoryFallback).toString()
    }

    @Synchronized
    fun restorePending(raw: String) {
        val values = runCatching { JSONArray(raw) }.getOrNull() ?: return
        val existingIds = memoryFallback.mapNotNull { entry ->
            runCatching { JSONObject(entry).optString("launchId") }.getOrNull()
        }.toSet()
        for (index in 0 until values.length()) {
            val entry = values.optString(index)
            val launchId = runCatching {
                JSONObject(entry).optString("launchId")
            }.getOrNull()
            if (
                entry.isNotEmpty() &&
                !launchId.isNullOrEmpty() &&
                launchId !in existingIds
            ) {
                memoryFallback.addLast(entry)
            }
        }
    }

    private fun directory(context: Context): File {
        return File(context.noBackupFilesDir, DIRECTORY).also { directory ->
            if (!directory.exists()) directory.mkdirs()
        }
    }

    private fun fallbackDirectory(context: Context): File {
        return File(context.noBackupFilesDir, FALLBACK_DIRECTORY).also { directory ->
            if (!directory.exists()) directory.mkdirs()
        }
    }
}

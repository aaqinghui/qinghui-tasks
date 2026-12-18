package com.qinghui.tasks.flutter

import android.content.Context
import org.json.JSONObject
import java.io.File
import java.util.Locale
import java.util.UUID

internal object LaunchActionInbox {
    private const val DIRECTORY = "qinghui_launch_actions"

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
        return runCatching {
            val directory = directory(context)
            val temporary = File(directory, "$launchId.tmp")
            val target = File(directory, "$launchId.json")
            temporary.writeText(payload.toString(), Charsets.UTF_8)
            check(temporary.renameTo(target)) { "launch_rename_failed" }
            launchId
        }.getOrNull()
    }

    @Synchronized
    fun peek(context: Context): String? {
        val files = directory(context)
            .listFiles { file -> file.isFile && file.name.endsWith(".json") }
            .orEmpty()
            .sortedBy { it.name }
        for (file in files) {
            val text = runCatching { file.readText(Charsets.UTF_8) }.getOrNull()
            if (text != null && runCatching { JSONObject(text) }.isSuccess) {
                return text
            }
            file.delete()
        }
        return null
    }

    @Synchronized
    fun ack(context: Context, launchId: String) {
        if (!launchId.matches(Regex("[A-Za-z0-9-]{8,80}"))) return
        File(directory(context), "$launchId.json").delete()
    }

    private fun directory(context: Context): File {
        return File(context.noBackupFilesDir, DIRECTORY).also { directory ->
            if (!directory.exists()) directory.mkdirs()
        }
    }
}

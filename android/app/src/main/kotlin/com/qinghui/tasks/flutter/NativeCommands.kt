package com.qinghui.tasks.flutter

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.util.UUID

/**
 * Durable commands from system surfaces. Each command is an immutable file; Dart acknowledges it
 * only after the task transaction and receipt commit.
 */
object NativeCommandInbox {
    private const val DIRECTORY = "qinghui_native_commands"

    @Synchronized
    fun append(
        context: Context,
        type: String,
        taskId: String,
        expectedVersion: Int?,
        issuedAtMs: Long,
        dataSpaceId: String,
        writerGeneration: Int,
        occurrenceDate: String? = null,
        definitionKey: String? = null,
    ): String? {
        val commandId = UUID.randomUUID().toString()
        val command = JSONObject()
            .put("commandId", commandId)
            .put("type", type)
            .put("taskId", taskId)
            .put("issuedAtMs", issuedAtMs)
            .put("dataSpaceId", dataSpaceId)
            .put("writerGeneration", writerGeneration)
        if (expectedVersion != null) command.put("expectedVersion", expectedVersion)
        if (occurrenceDate != null) command.put("occurrenceDate", occurrenceDate)
        if (!definitionKey.isNullOrEmpty()) command.put("definitionKey", definitionKey)
        return runCatching {
            val directory = directory(context)
            val temporary = File(directory, "$commandId.tmp")
            val target = File(directory, "$commandId.json")
            temporary.writeText(command.toString())
            if (!temporary.renameTo(target)) {
                temporary.delete()
                return@runCatching null
            }
            commandId
        }.getOrNull()
    }

    @Synchronized
    fun read(context: Context): String {
        val commands = JSONArray()
        directory(context)
            .listFiles { file -> file.isFile && file.name.endsWith(".json") }
            .orEmpty()
            .sortedBy { it.name }
            .forEach { file ->
                runCatching { JSONObject(file.readText()) }
                    .getOrNull()
                    ?.let(commands::put)
            }
        return commands.toString()
    }

    @Synchronized
    fun ack(context: Context, commandId: String) {
        if (!commandId.matches(Regex("[A-Za-z0-9-]{8,80}"))) return
        File(directory(context), "$commandId.json").delete()
    }

    private fun directory(context: Context): File {
        return File(context.noBackupFilesDir, DIRECTORY).also { directory ->
            if (!directory.exists()) directory.mkdirs()
        }
    }
}

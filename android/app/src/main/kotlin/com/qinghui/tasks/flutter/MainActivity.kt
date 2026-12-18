package com.qinghui.tasks.flutter

import android.Manifest
import android.app.Activity
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.android.FlutterActivity
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject
import java.io.ByteArrayOutputStream

class MainActivity : FlutterActivity() {
    private var pendingExport: Pair<MethodChannel.Result, String>? = null
    private var pendingImport: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "syncReminders" -> {
                        val plan = call.argument<String>("plan") ?: "[]"
                        if (call.argument<Boolean>("requestPermission") == true) {
                            requestNotificationPermissionIfNeeded()
                        }
                        val syncResult = JSONObject(ReminderNative.sync(this, plan))
                            .put("notificationsAllowed", notificationsAllowed())
                            .toString()
                        result.success(syncResult)
                    }
                    "consumeTaskCommands" -> result.success(NativeCommandInbox.read(this))
                    "ackTaskCommand" -> {
                        val commandId = call.argument<String>("commandId")
                        if (commandId.isNullOrBlank()) {
                            result.error("bad_command", "Missing commandId", null)
                        } else {
                            NativeCommandInbox.ack(this, commandId)
                            result.success(null)
                        }
                    }
                    "syncWidgetSnapshot" -> {
                        val snapshot = call.argument<String>("snapshot") ?: "{}"
                        WidgetSnapshotStore.save(this, snapshot)
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, DOCUMENT_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "exportText" -> {
                        if (pendingExport != null || pendingImport != null) {
                            result.error("busy", "Another file operation is active", null)
                            return@setMethodCallHandler
                        }
                        val name = call.argument<String>("suggestedName") ?: "qinghui-tasks.json"
                        val content = call.argument<String>("content") ?: "{}"
                        val mimeType = call.argument<String>("mimeType") ?: "application/json"
                        pendingExport = result to content
                        val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                            addCategory(Intent.CATEGORY_OPENABLE)
                            type = mimeType
                            putExtra(Intent.EXTRA_TITLE, name)
                        }
                        runCatching { startActivityForResult(intent, EXPORT_REQUEST) }
                            .onFailure {
                                pendingExport = null
                                result.error("unavailable", it.message, null)
                            }
                    }
                    "pickText" -> {
                        if (pendingExport != null || pendingImport != null) {
                            result.error("busy", "Another file operation is active", null)
                            return@setMethodCallHandler
                        }
                        pendingImport = result
                        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                            addCategory(Intent.CATEGORY_OPENABLE)
                            type = "application/json"
                            putExtra(Intent.EXTRA_MIME_TYPES, arrayOf("application/json", "text/plain", "*/*"))
                        }
                        runCatching { startActivityForResult(intent, IMPORT_REQUEST) }
                            .onFailure {
                                pendingImport = null
                                result.error("unavailable", it.message, null)
                            }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        when (requestCode) {
            EXPORT_REQUEST -> {
                val pending = pendingExport ?: return
                pendingExport = null
                if (resultCode != Activity.RESULT_OK || data?.data == null) {
                    pending.first.success(null)
                    return
                }
                val uri = data.data!!
                runCatching {
                    contentResolver.openOutputStream(uri, "w")?.use { stream ->
                        stream.write(pending.second.toByteArray(Charsets.UTF_8))
                    } ?: error("无法打开目标文件")
                }.onSuccess {
                    pending.first.success(uri.toString())
                }.onFailure {
                    pending.first.error("write_failed", it.message, null)
                }
            }
            IMPORT_REQUEST -> {
                val result = pendingImport ?: return
                pendingImport = null
                if (resultCode != Activity.RESULT_OK || data?.data == null) {
                    result.success(null)
                    return
                }
                val uri: Uri = data.data!!
                runCatching {
                    val output = ByteArrayOutputStream()
                    contentResolver.openInputStream(uri)?.use { stream ->
                        val buffer = ByteArray(DEFAULT_BUFFER_SIZE)
                        var total = 0
                        while (true) {
                            val count = stream.read(buffer)
                            if (count < 0) break
                            total += count
                            require(total <= MAX_BACKUP_BYTES) { "备份文件超过 25 MB" }
                            output.write(buffer, 0, count)
                        }
                    } ?: error("无法打开所选文件")
                    output.toByteArray().toString(Charsets.UTF_8)
                }.onSuccess(result::success)
                    .onFailure { result.error("read_failed", it.message, null) }
            }
        }
    }

    private fun requestNotificationPermissionIfNeeded() {
        if (
            Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) {
            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 7301)
        }
    }

    private fun notificationsAllowed(): Boolean {
        return Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU ||
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) ==
            PackageManager.PERMISSION_GRANTED
    }

    private companion object {
        const val CHANNEL = "qinghui/native_surfaces"
        const val DOCUMENT_CHANNEL = "qinghui/documents"
        const val EXPORT_REQUEST = 7302
        const val IMPORT_REQUEST = 7303
        const val MAX_BACKUP_BYTES = 25 * 1024 * 1024
    }
}

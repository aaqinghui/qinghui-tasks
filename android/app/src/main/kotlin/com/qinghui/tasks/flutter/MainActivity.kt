package com.qinghui.tasks.flutter

import android.Manifest
import android.content.pm.PackageManager
import android.os.Build
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.android.FlutterActivity
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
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
                        result.success(ReminderNative.sync(this, plan))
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
                    else -> result.notImplemented()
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

    private companion object {
        const val CHANNEL = "qinghui/native_surfaces"
    }
}

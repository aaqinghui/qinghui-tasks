package com.qinghui.tasks.flutter

import android.Manifest
import android.app.Activity
import android.content.Intent
import android.content.pm.PackageManager
import android.content.res.Configuration
import android.net.Uri
import android.os.Build
import android.os.Bundle
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.android.FlutterActivity
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject
import java.io.ByteArrayOutputStream
import java.time.LocalDate
import java.util.Locale

class MainActivity : FlutterActivity() {
    private var deviceCalendars: DeviceCalendars? = null
    private var pendingExport: Pair<MethodChannel.Result, String>? = null
    private var pendingImport: MethodChannel.Result? = null
    private var surfaceChannel: MethodChannel? = null
    private var credentialChannel: AgentCredentialChannel? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        savedInstanceState?.getString(STATE_PENDING_LAUNCH)?.let {
            LaunchActionInbox.restorePending(it)
        }
        if (savedInstanceState == null) captureLaunchAction(intent)
    }

    override fun onSaveInstanceState(outState: Bundle) {
        super.onSaveInstanceState(outState)
        LaunchActionInbox.snapshotPending()?.let {
            outState.putString(STATE_PENDING_LAUNCH, it)
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        if (captureLaunchAction(intent)) {
            surfaceChannel?.invokeMethod("launchActionAvailable", null)
        }
    }

    override fun onConfigurationChanged(newConfig: Configuration) {
        super.onConfigurationChanged(newConfig)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            surfaceChannel?.invokeMethod("systemDynamicSchemeChanged", null)
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        deviceCalendars = DeviceCalendars(this, flutterEngine.dartExecutor.binaryMessenger)
        credentialChannel = AgentCredentialChannel(
            this,
            flutterEngine.dartExecutor.binaryMessenger,
        )
        surfaceChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
        DesktopBackground.attach(surfaceChannel!!)
        surfaceChannel!!.setMethodCallHandler { call, result ->
            when (call.method) {
                // Only return sandbox locations. Native surfaces must not
                // open either database or decide whether to merge accounts.
                "nativeUpgradePaths" -> result.success(
                    listOf(
                        noBackupFilesDir.resolve("native-upgrade").absolutePath,
                        getDatabasePath("qinghui_tasks.db").absolutePath,
                    ),
                )
                "supportsHabitReminders" -> result.success(true)
                "syncReminders" -> {
                    val plan = call.argument<String>("plan") ?: "[]"
                    val taskStates = call.argument<String>("taskStates") ?: "[]"
                    val requestPermission = call.argument<Boolean>("requestPermission") == true
                    val allowedBeforeRequest = notificationsAllowed()
                    if (requestPermission && !allowedBeforeRequest) {
                        requestNotificationPermissionIfNeeded()
                    }
                    if (!notificationsAllowed()) {
                        ReminderNative.invalidateForRecompute(this)
                        val pending = JSONObject()
                            .put("scheduled", 0)
                            .put("notificationsAllowed", false)
                            .put("permissionRequested", requestPermission)
                            .toString()
                        result.success(pending)
                        return@setMethodCallHandler
                    }
                    val syncResult = JSONObject(
                        ReminderNative.sync(this, plan, taskStates),
                    )
                        .put("notificationsAllowed", notificationsAllowed())
                        .toString()
                    result.success(syncResult)
                }
                "consumeTaskCommands" -> result.success(NativeCommandInbox.read(this))
                "systemTimezone" -> result.success(java.util.TimeZone.getDefault().id)
                "ackTaskCommand" -> {
                    val commandId = call.argument<String>("commandId")
                    if (commandId.isNullOrBlank()) {
                        result.error("bad_command", "Missing commandId", null)
                    } else {
                        NativeCommandInbox.ack(this, commandId)
                        // Legacy receipts can still drain after upgrading to per-card snapshots.
                        result.success(null)
                    }
                }
                "syncWidgetSnapshot" -> result.success(false)
                "desktopWidgets" -> {
                    val response = runCatching { DesktopHosts.call(this,call.argument<String>("payload") ?: "{}") }
                    response.onSuccess { result.success(it) }.onFailure { result.error("desktop_failed","桌面操作失败",null) }
                }
                "consumeLaunchAction" -> {
                    result.success(LaunchActionInbox.peek(this))
                }
                "ackLaunchAction" -> {
                    val launchId = call.argument<String>("launchId")
                    if (launchId.isNullOrBlank()) {
                        result.error("bad_launch_action", "Missing launchId", null)
                    } else {
                        LaunchActionInbox.ack(this, launchId)
                        result.success(null)
                    }
                }
                "openUrl" -> {
                    val raw = call.argument<String>("url").orEmpty().trim()
                    val uri = runCatching { Uri.parse(raw) }.getOrNull()
                    val scheme = uri?.scheme?.lowercase(Locale.ROOT)
                    val validWeb =
                        (scheme == "http" || scheme == "https") && !uri?.host.isNullOrBlank()
                    val validMail = scheme == "mailto" &&
                        !uri?.schemeSpecificPart.isNullOrBlank() &&
                        uri?.schemeSpecificPart?.contains("@") == true
                    if (uri == null || (!validWeb && !validMail)) {
                        result.success(false)
                        return@setMethodCallHandler
                    }
                    result.success(
                        runCatching {
                            startActivity(Intent(Intent.ACTION_VIEW, uri))
                            true
                        }.getOrDefault(false),
                    )
                }
                "systemAccentColor" -> {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                        result.success(getColor(android.R.color.system_accent1_500))
                    } else {
                        result.success(null)
                    }
                }
                "systemDynamicScheme" -> {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                        fun color(id: Int) = getColor(id)
                        result.success(
                            mapOf(
                                "lightPrimary" to color(android.R.color.system_primary_light),
                                "lightOnPrimary" to color(android.R.color.system_on_primary_light),
                                "lightPrimaryContainer" to color(android.R.color.system_primary_container_light),
                                "lightOnPrimaryContainer" to color(android.R.color.system_on_primary_container_light),
                                "lightSecondary" to color(android.R.color.system_secondary_light),
                                "lightOnSecondary" to color(android.R.color.system_on_secondary_light),
                                "lightSecondaryContainer" to color(android.R.color.system_secondary_container_light),
                                "lightOnSecondaryContainer" to color(android.R.color.system_on_secondary_container_light),
                                "lightTertiary" to color(android.R.color.system_tertiary_light),
                                "lightOnTertiary" to color(android.R.color.system_on_tertiary_light),
                                "lightTertiaryContainer" to color(android.R.color.system_tertiary_container_light),
                                "lightOnTertiaryContainer" to color(android.R.color.system_on_tertiary_container_light),
                                "lightError" to color(android.R.color.system_error_light),
                                "lightOnError" to color(android.R.color.system_on_error_light),
                                "lightErrorContainer" to color(android.R.color.system_error_container_light),
                                "lightOnErrorContainer" to color(android.R.color.system_on_error_container_light),
                                "lightBackground" to color(android.R.color.system_background_light),
                                "lightOnBackground" to color(android.R.color.system_on_background_light),
                                "lightSurface" to color(android.R.color.system_surface_light),
                                "lightOnSurface" to color(android.R.color.system_on_surface_light),
                                "lightSurfaceVariant" to color(android.R.color.system_surface_variant_light),
                                "lightOnSurfaceVariant" to color(android.R.color.system_on_surface_variant_light),
                                "lightOutline" to color(android.R.color.system_outline_light),
                                "lightOutlineVariant" to color(android.R.color.system_outline_variant_light),
                                "darkPrimary" to color(android.R.color.system_primary_dark),
                                "darkOnPrimary" to color(android.R.color.system_on_primary_dark),
                                "darkPrimaryContainer" to color(android.R.color.system_primary_container_dark),
                                "darkOnPrimaryContainer" to color(android.R.color.system_on_primary_container_dark),
                                "darkSecondary" to color(android.R.color.system_secondary_dark),
                                "darkOnSecondary" to color(android.R.color.system_on_secondary_dark),
                                "darkSecondaryContainer" to color(android.R.color.system_secondary_container_dark),
                                "darkOnSecondaryContainer" to color(android.R.color.system_on_secondary_container_dark),
                                "darkTertiary" to color(android.R.color.system_tertiary_dark),
                                "darkOnTertiary" to color(android.R.color.system_on_tertiary_dark),
                                "darkTertiaryContainer" to color(android.R.color.system_tertiary_container_dark),
                                "darkOnTertiaryContainer" to color(android.R.color.system_on_tertiary_container_dark),
                                "darkError" to color(android.R.color.system_error_dark),
                                "darkOnError" to color(android.R.color.system_on_error_dark),
                                "darkErrorContainer" to color(android.R.color.system_error_container_dark),
                                "darkOnErrorContainer" to color(android.R.color.system_on_error_container_dark),
                                "darkBackground" to color(android.R.color.system_background_dark),
                                "darkOnBackground" to color(android.R.color.system_on_background_dark),
                                "darkSurface" to color(android.R.color.system_surface_dark),
                                "darkOnSurface" to color(android.R.color.system_on_surface_dark),
                                "darkSurfaceVariant" to color(android.R.color.system_surface_variant_dark),
                                "darkOnSurfaceVariant" to color(android.R.color.system_on_surface_variant_dark),
                                "darkOutline" to color(android.R.color.system_outline_dark),
                                "darkOutlineVariant" to color(android.R.color.system_outline_variant_dark),
                            )
                        )
                    } else {
                        result.success(null)
                    }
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
                            type = "*/*"
                            putExtra(Intent.EXTRA_MIME_TYPES, arrayOf("application/json", "text/plain", "text/calendar", "text/csv", "application/octet-stream"))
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

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        DesktopBackground.detach(surfaceChannel)
        super.cleanUpFlutterEngine(flutterEngine)
    }

    private fun captureLaunchAction(intent: Intent?): Boolean {
        if (intent == null) return false
        val fromView = intent.action == Intent.ACTION_VIEW
        val payload = if (intent.action == DesktopHosts.OPEN) {
            runCatching { DesktopHosts.capture(this,intent) }.getOrNull() ?: return false
        } else if (fromView) {
            parseLaunchUri(intent.data) ?: return false
        } else {
            val value = JSONObject()
            val action = when (intent.action) {
                Intent.ACTION_SEND -> {
                    value.put(
                        "text",
                        boundedLaunchText(intent.getCharSequenceExtra(Intent.EXTRA_TEXT)),
                    )
                    LAUNCH_QUICK_ADD
                }
                Intent.ACTION_PROCESS_TEXT -> {
                    value.put(
                        "text",
                        boundedLaunchText(intent.getCharSequenceExtra(Intent.EXTRA_PROCESS_TEXT)),
                    )
                    LAUNCH_QUICK_ADD
                }
                else -> intent.getStringExtra(EXTRA_LAUNCH_ACTION)
            } ?: return false
            value.put("action", action)
            if (action == "habit") {
                val id = intent.getStringExtra(ReminderNative.EXTRA_HABIT_ID)?.takeIf(::isValidTaskId) ?: return false
                value.put("habitId", id)
                value.put("definitionKey", intent.getStringExtra(ReminderNative.EXTRA_DEFINITION_KEY))
            }
            intent.getStringExtra(EXTRA_TASK_ID)?.takeIf(::isValidTaskId)?.let {
                value.put("taskId", it)
            }
            intent.getStringExtra(EXTRA_OCCURRENCE_DATE)?.takeIf(::isIsoDate)?.let {
                value.put("occurrenceDate", it)
            }
            intent.getStringExtra(EXTRA_LAUNCH_DATE)?.takeIf(::isIsoDate)?.let {
                value.put("date", it)
            }
            intent.getStringExtra(EXTRA_LAUNCH_TEXT)?.let {
                value.put("text", boundedLaunchText(it))
            }
            intent.getStringExtra("data_space_id")?.takeIf {
                it.isNotEmpty() && it.length <= 200
            }?.let {
                value.put("dataSpaceId", it)
                value.put("writerGeneration", intent.getIntExtra("writer_generation", 0))
            }
            intent.getStringExtra("qinghui_launch_view")?.lowercase(Locale.ROOT)?.takeIf {
                it in ALLOWED_CALENDAR_VIEWS
            }?.let { value.put("view", it) }
            value
        }
        val action = payload.optString("action")
        if (action == LAUNCH_TASK && payload.optString("taskId").isEmpty()) return false
        val launchId = LaunchActionInbox.append(this, payload) ?: return false
        intent.putExtra("qinghui_launch_id_consumed", launchId)
        intent.removeExtra(EXTRA_LAUNCH_ACTION)
        intent.action = Intent.ACTION_MAIN
        if (fromView) intent.data = null
        return true
    }

    private fun parseLaunchUri(data: Uri?): JSONObject? {
        if (data == null || !data.scheme.equals("qinghui", ignoreCase = true)) return null
        val payload = JSONObject()
        when (data.host?.lowercase(Locale.ROOT)) {
            "today" -> payload.put("action", LAUNCH_TODAY)
            "quick-add", "quick_add" -> {
                payload.put("action", LAUNCH_QUICK_ADD)
                data.getQueryParameter("text")?.takeIf { it.length <= 2000 }?.let {
                    payload.put("text", it)
                }
                data.getQueryParameter("view")?.lowercase(Locale.ROOT)?.takeIf {
                    it in ALLOWED_CALENDAR_VIEWS
                }?.let { payload.put("view", it) }
            }
            "calendar" -> {
                payload.put("action", LAUNCH_CALENDAR)
                data.getQueryParameter("date")?.takeIf(::isIsoDate)?.let {
                    payload.put("date", it)
                }
                data.getQueryParameter("view")?.lowercase(Locale.ROOT)?.takeIf {
                    it in ALLOWED_CALENDAR_VIEWS
                }?.let { payload.put("view", it) }
            }
            "task" -> {
                val taskId = data.path?.trim('/').orEmpty()
                if (!isValidTaskId(taskId)) return null
                payload.put("action", LAUNCH_TASK)
                payload.put("taskId", taskId)
                data.getQueryParameter("occurrence")?.takeIf(::isIsoDate)?.let {
                    payload.put("occurrenceDate", it)
                }
                data.getQueryParameter("space")?.takeIf {
                    it.isNotEmpty() && it.length <= 200
                }?.let { payload.put("dataSpaceId", it) }
                data.getQueryParameter("generation")?.toIntOrNull()?.takeIf {
                    it >= 0
                }?.let { payload.put("writerGeneration", it) }
            }
            else -> return null
        }
        return payload
    }

    private fun isValidTaskId(value: String): Boolean {
        return value.isNotEmpty() &&
            value.length <= 200 &&
            value.none { it.isWhitespace() || it == '/' || it == '\\' }
    }

    private fun boundedLaunchText(value: CharSequence?): String {
        val text = value?.toString().orEmpty()
        return if (text.length <= MAX_LAUNCH_TEXT_CHARS) {
            text
        } else {
            text.substring(0, MAX_LAUNCH_TEXT_CHARS)
        }
    }

    private fun isIsoDate(value: String): Boolean {
        return runCatching { LocalDate.parse(value) }.isSuccess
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
                    Charsets.UTF_8.newDecoder().decode(java.nio.ByteBuffer.wrap(output.toByteArray())).toString()
                }.onSuccess(result::success)
                    .onFailure { result.error("read_failed", it.message, null) }
            }
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == 7302) deviceCalendars?.permissionResult()
        if (requestCode == 7301) {
            surfaceChannel?.invokeMethod("surfaceSyncRequested", null)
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
        const val MAX_LAUNCH_TEXT_CHARS = 4000
        const val STATE_PENDING_LAUNCH = "qinghui_pending_launch_actions"
        val ALLOWED_CALENDAR_VIEWS = setOf(
            "month",
            "week",
            "three_day",
            "day",
            "year",
            "agenda",
        )
    }
}

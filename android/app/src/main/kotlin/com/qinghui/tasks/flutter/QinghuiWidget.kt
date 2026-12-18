package com.qinghui.tasks.flutter

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.view.View
import android.widget.RemoteViews
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.io.FileOutputStream
import java.nio.charset.StandardCharsets
import java.util.UUID
import java.util.TimeZone

internal const val ACTION_WIDGET_COMPLETE =
    "com.qinghui.tasks.flutter.action.WIDGET_COMPLETE"
internal const val EXTRA_TASK_ID = "open_task_id"
internal const val EXTRA_OCCURRENCE_DATE = "open_occurrence_date"
internal const val EXTRA_TASK_VERSION = "task_version"
internal const val EXTRA_LAUNCH_ACTION = "qinghui_launch_action"
internal const val EXTRA_LAUNCH_DATE = "qinghui_launch_date"
internal const val EXTRA_LAUNCH_TEXT = "qinghui_launch_text"
internal const val LAUNCH_TODAY = "today"
internal const val LAUNCH_QUICK_ADD = "quick_add"
internal const val LAUNCH_TASK = "task"
internal const val LAUNCH_CALENDAR = "calendar"

object WidgetSnapshotStore {
    private const val PREFS = "qinghui_widget_snapshot"
    private const val ACTIVE_GENERATED_KEY = "active_generated_at"
    private const val ACTIVE_FILE_KEY = "active_file"
    private const val PENDING_KEY = "pending_commands"
    private const val SNAPSHOT_VERSION = 2
    private const val DIRECTORY = "qinghui_widget_snapshots"

    @Synchronized
    fun save(context: Context, snapshot: String): Boolean {
        val parsed = runCatching { JSONObject(snapshot) }.getOrNull() ?: return false
        if (parsed.optInt("version", 0) != SNAPSHOT_VERSION) return false
        val generatedAt = parsed.optLong("generatedAt", 0L)
        val expiresAt = parsed.optLong("expiresAt", 0L)
        if (generatedAt <= 0L || expiresAt <= generatedAt) return false
        val preferences = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val directory = File(context.noBackupFilesDir, DIRECTORY).also { it.mkdirs() }
        val target = File(directory, "snapshot-$generatedAt-${UUID.randomUUID()}.json")
        val temporary = File(directory, "${target.name}.tmp")
        return runCatching {
            FileOutputStream(temporary).use { output ->
                output.write(snapshot.toByteArray(StandardCharsets.UTF_8))
                output.fd.sync()
            }
            check(temporary.renameTo(target)) { "snapshot_rename_failed" }
            val committed = preferences.edit()
                .putLong(ACTIVE_GENERATED_KEY, generatedAt)
                .putString(ACTIVE_FILE_KEY, target.name)
                .commit()
            check(committed) { "snapshot_pointer_commit_failed" }
            directory.listFiles()
                ?.filter { it.isFile && it.name != target.name && it.name != "${target.name}.tmp" }
                ?.forEach { it.delete() }
            TodayTasksWidgetProvider.updateAll(context)
            WeekCalendarWidgetProvider.updateAll(context)
            true
        }.getOrElse {
            temporary.delete()
            target.delete()
            false
        }
    }

    @Synchronized
    fun read(context: Context): JSONObject? {
        val preferences = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val activeGeneratedAt = preferences.getLong(ACTIVE_GENERATED_KEY, 0L)
        val fileName = preferences.getString(ACTIVE_FILE_KEY, null) ?: return null
        if (activeGeneratedAt <= 0L) return null
        val file = File(File(context.noBackupFilesDir, DIRECTORY), fileName)
        val parsed = runCatching { JSONObject(file.readText(Charsets.UTF_8)) }
            .getOrNull() ?: return null
        if (parsed.optInt("version", 0) != SNAPSHOT_VERSION) return null
        if (parsed.optLong("generatedAt", 0L) != activeGeneratedAt) return null
        val expiresAt = parsed.optLong("expiresAt", 0L)
        if (expiresAt > 0L && System.currentTimeMillis() >= expiresAt) return null
        val currentOffsetMinutes =
            TimeZone.getDefault().getOffset(System.currentTimeMillis()) / 60_000
        if (parsed.optInt("utcOffsetMinutes", Int.MIN_VALUE) != currentOffsetMinutes) {
            return null
        }
        return parsed
    }

    @Synchronized
    fun markPending(
        context: Context,
        commandId: String,
        taskId: String,
        occurrenceDate: String?,
    ) {
        val preferences = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val pending = loadPending(preferences)
        pending.put(commandId, pendingKey(taskId, occurrenceDate))
        preferences.edit().putString(PENDING_KEY, pending.toString()).commit()
        TodayTasksWidgetProvider.updateAll(context)
        WeekCalendarWidgetProvider.updateAll(context)
    }

    @Synchronized
    fun clearPending(context: Context, commandId: String): Boolean {
        val preferences = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val pending = loadPending(preferences)
        if (pending.remove(commandId) == null) return false
        preferences.edit().putString(PENDING_KEY, pending.toString()).commit()
        TodayTasksWidgetProvider.updateAll(context)
        WeekCalendarWidgetProvider.updateAll(context)
        return true
    }

    fun pendingTaskKeys(context: Context): Set<String> {
        val preferences = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val pending = loadPending(preferences)
        return pending.keys().asSequence().mapNotNull { key -> pending.optString(key).takeIf { it.isNotEmpty() } }.toSet()
    }

    fun pendingKey(taskId: String, occurrenceDate: String?): String =
        "$taskId|${occurrenceDate.orEmpty()}"

    private fun loadPending(preferences: android.content.SharedPreferences): JSONObject {
        return runCatching { JSONObject(preferences.getString(PENDING_KEY, "{}").orEmpty()) }
            .getOrElse { JSONObject() }
    }
}

class TodayTasksWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
    ) {
        appWidgetIds.forEach { appWidgetId ->
            updateWidget(context, appWidgetManager, appWidgetId)
        }
    }

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        if (intent.action == Intent.ACTION_DATE_CHANGED ||
            intent.action == Intent.ACTION_TIME_CHANGED ||
            intent.action == Intent.ACTION_TIMEZONE_CHANGED
        ) {
            updateAll(context)
        }
    }

    companion object {
        private val ROW_IDS = intArrayOf(
            R.id.widget_row_1,
            R.id.widget_row_2,
            R.id.widget_row_3,
            R.id.widget_row_4,
        )
        private val CHECK_IDS = intArrayOf(
            R.id.widget_check_1,
            R.id.widget_check_2,
            R.id.widget_check_3,
            R.id.widget_check_4,
        )
        private val TITLE_IDS = intArrayOf(
            R.id.widget_title_1,
            R.id.widget_title_2,
            R.id.widget_title_3,
            R.id.widget_title_4,
        )
        private val TIME_IDS = intArrayOf(
            R.id.widget_time_1,
            R.id.widget_time_2,
            R.id.widget_time_3,
            R.id.widget_time_4,
        )

        fun updateAll(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            val component = ComponentName(context, TodayTasksWidgetProvider::class.java)
            manager.getAppWidgetIds(component).forEach { id ->
                updateWidget(context, manager, id)
            }
        }

        private fun updateWidget(
            context: Context,
            manager: AppWidgetManager,
            appWidgetId: Int,
        ) {
            val views = RemoteViews(context.packageName, R.layout.qinghui_today_widget)
            val snapshot = WidgetSnapshotStore.read(context)
            val tasks = snapshot?.optJSONArray("tasks") ?: JSONArray()
            val pending = WidgetSnapshotStore.pendingTaskKeys(context)
            views.setTextViewText(
                R.id.widget_date,
                snapshot?.optString("dateLabel")?.takeIf { it.isNotEmpty() } ?: "清辉今日",
            )
            views.setTextViewText(
                R.id.widget_summary,
                snapshot?.optString("summaryLabel")?.takeIf { it.isNotEmpty() }.orEmpty(),
            )
            val emptyLabel = if (snapshot == null) "打开应用更新今日待办" else "今天没有待办"
            views.setTextViewText(R.id.widget_empty, emptyLabel)
            views.setViewVisibility(
                R.id.widget_empty,
                if (tasks.length() == 0) View.VISIBLE else View.GONE,
            )
            val openToday = widgetActivityIntent(context, appWidgetId, 9001, LAUNCH_TODAY)
            val openQuickAdd = widgetActivityIntent(context, appWidgetId, 9002, LAUNCH_QUICK_ADD)
            views.setOnClickPendingIntent(R.id.widget_root, openToday)
            views.setOnClickPendingIntent(R.id.widget_add, openQuickAdd)

            for (index in 0 until 4) {
                if (index >= tasks.length()) {
                    views.setViewVisibility(ROW_IDS[index], View.GONE)
                    continue
                }
                val task = tasks.optJSONObject(index) ?: continue
                val taskId = task.optString("taskId")
                val title = task.optString("title")
                val occurrenceDate = task.optString("occurrenceDate").takeIf { it.isNotEmpty() }
                val completed = task.optBoolean("completed", false)
                val pendingTask =
                    !completed &&
                        WidgetSnapshotStore.pendingKey(taskId, occurrenceDate) in pending
                views.setViewVisibility(ROW_IDS[index], View.VISIBLE)
                views.setTextViewText(TITLE_IDS[index], title)
                views.setTextViewText(
                    TIME_IDS[index],
                    when {
                        completed -> "已完成"
                        pendingTask -> "处理中"
                        else -> task.optString("timeLabel")
                    },
                )
                val openTask = taskActivityIntent(
                    context,
                    appWidgetId,
                    9100 + index,
                    taskId,
                    occurrenceDate,
                    snapshot?.optString("dataSpaceId").orEmpty(),
                    snapshot?.optInt("writerGeneration", 0) ?: 0,
                )
                views.setOnClickPendingIntent(ROW_IDS[index], openTask)
                val checkTarget = if (completed || pendingTask) {
                    openTask
                } else {
                    val intent = Intent(context, WidgetActionReceiver::class.java).apply {
                        action = ACTION_WIDGET_COMPLETE
                        data = Uri.parse(
                            "qinghui://widget/complete/${Uri.encode(taskId)}/${Uri.encode(occurrenceDate.orEmpty())}",
                        )
                        putExtra(EXTRA_TASK_ID, taskId)
                        putExtra(EXTRA_OCCURRENCE_DATE, occurrenceDate)
                        putExtra(EXTRA_TASK_VERSION, task.optInt("version", 0))
                        putExtra("data_space_id", snapshot?.optString("dataSpaceId").orEmpty())
                        putExtra("writer_generation", snapshot?.optInt("writerGeneration", 0) ?: 0)
                        putExtra("definition_key", task.optString("definitionKey"))
                    }
                    PendingIntent.getBroadcast(
                        context,
                        taskId.hashCode() * 31 + occurrenceDate.hashCode(),
                        intent,
                        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
                    )
                }
                views.setOnClickPendingIntent(CHECK_IDS[index], checkTarget)
            }
            manager.updateAppWidget(appWidgetId, views)
        }
    }
}

internal fun widgetActivityIntent(
    context: Context,
    appWidgetId: Int,
    slot: Int,
    action: String,
    taskId: String? = null,
    occurrenceDate: String? = null,
    date: String? = null,
    dataSpaceId: String? = null,
    writerGeneration: Int? = null,
    view: String? = null,
): PendingIntent {
    val intent = Intent(context, MainActivity::class.java).apply {
        flags = Intent.FLAG_ACTIVITY_NEW_TASK or
            Intent.FLAG_ACTIVITY_CLEAR_TOP or
            Intent.FLAG_ACTIVITY_SINGLE_TOP
        putExtra(EXTRA_LAUNCH_ACTION, action)
        taskId?.let { putExtra(EXTRA_TASK_ID, it) }
        occurrenceDate?.let { putExtra(EXTRA_OCCURRENCE_DATE, it) }
        date?.let { putExtra(EXTRA_LAUNCH_DATE, it) }
        dataSpaceId?.takeIf { it.isNotEmpty() }?.let { putExtra("data_space_id", it) }
        writerGeneration?.let { putExtra("writer_generation", it) }
        view?.let { putExtra("qinghui_launch_view", it) }
    }
    return PendingIntent.getActivity(
        context,
        appWidgetId * 1000 + slot,
        intent,
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )
}

internal fun taskActivityIntent(
    context: Context,
    appWidgetId: Int,
    slot: Int,
    taskId: String,
    occurrenceDate: String?,
    dataSpaceId: String,
    writerGeneration: Int,
): PendingIntent = widgetActivityIntent(
    context,
    appWidgetId,
    slot,
    LAUNCH_TASK,
    taskId = taskId,
    occurrenceDate = occurrenceDate,
    dataSpaceId = dataSpaceId,
    writerGeneration = writerGeneration,
)

class WidgetActionReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != ACTION_WIDGET_COMPLETE) return
        val taskId = intent.getStringExtra(EXTRA_TASK_ID) ?: return
        val taskVersion = intent.getIntExtra(EXTRA_TASK_VERSION, 0)
        val occurrenceDate = intent.getStringExtra(EXTRA_OCCURRENCE_DATE)
        val definitionKey = intent.getStringExtra("definition_key").orEmpty()
        val commandId = NativeCommandInbox.append(
            context,
            "complete",
            taskId,
            taskVersion,
            System.currentTimeMillis(),
            intent.getStringExtra("data_space_id").orEmpty(),
            intent.getIntExtra("writer_generation", 0),
            occurrenceDate,
            definitionKey,
        )
        if (commandId != null) {
            WidgetSnapshotStore.markPending(context, commandId, taskId, occurrenceDate)
        } else {
            context.startActivity(
                Intent(context, MainActivity::class.java).apply {
                    flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
                    putExtra(EXTRA_LAUNCH_ACTION, LAUNCH_TASK)
                    putExtra(EXTRA_TASK_ID, taskId)
                    occurrenceDate?.let { putExtra(EXTRA_OCCURRENCE_DATE, it) }
                },
            )
        }
    }
}

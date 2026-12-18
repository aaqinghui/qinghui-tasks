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

private const val ACTION_WIDGET_COMPLETE =
    "com.qinghui.tasks.flutter.action.WIDGET_COMPLETE"
private const val EXTRA_TASK_ID = "task_id"
private const val EXTRA_TASK_VERSION = "task_version"
private const val EXTRA_WIDGET_DATA_SPACE = "data_space_id"
private const val EXTRA_WIDGET_GENERATION = "writer_generation"

object WidgetSnapshotStore {
    private const val PREFS = "qinghui_widget_snapshot"
    private const val KEY = "snapshot"
    private const val ACTIVE_KEY = "active_generated_at"

    @Synchronized
    fun save(context: Context, snapshot: String) {
        val parsed = runCatching { JSONObject(snapshot) }.getOrNull() ?: return
        val generatedAt = parsed.optLong("generatedAt", 0L)
        if (generatedAt <= 0L) return
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .edit()
            .putString(KEY, snapshot)
            .putLong(ACTIVE_KEY, generatedAt)
            .commit()
        TodayTasksWidgetProvider.updateAll(context)
    }

    @Synchronized
    fun read(context: Context): JSONObject? {
        val raw = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .getString(KEY, null)
            ?: return null
        val parsed = runCatching { JSONObject(raw) }.getOrNull() ?: return null
        val active = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .getLong(ACTIVE_KEY, 0L)
        if (active <= 0L || parsed.optLong("generatedAt", 0L) != active) return null
        if (parsed.optLong("expiresAt", 0L) in 1 until System.currentTimeMillis()) {
            return null
        }
        return parsed
    }

    @Synchronized
    fun markPending(context: Context, taskId: String) {
        val snapshot = read(context) ?: return
        val tasks = snapshot.optJSONArray("tasks") ?: return
        for (index in 0 until tasks.length()) {
            val task = tasks.optJSONObject(index) ?: continue
            if (task.optString("taskId") == taskId) {
                task.put("pending", true).put("timeLabel", "处理中")
            }
        }
        snapshot.put("tasks", tasks)
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .edit()
            .putString(KEY, snapshot.toString())
            .commit()
        TodayTasksWidgetProvider.updateAll(context)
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
            val ids = manager.getAppWidgetIds(component)
            ids.forEach { id -> updateWidget(context, manager, id) }
        }

        private fun updateWidget(
            context: Context,
            manager: AppWidgetManager,
            appWidgetId: Int,
        ) {
            val packageName = context.packageName
            val views = RemoteViews(packageName, R.layout.qinghui_today_widget)
            val snapshot = WidgetSnapshotStore.read(context)
            val tasks = snapshot?.optJSONArray("tasks") ?: JSONArray()
            views.setTextViewText(
                R.id.widget_date,
                snapshot?.optString("dateLabel").orEmpty(),
            )
            views.setTextViewText(
                R.id.widget_empty,
                if (snapshot == null) "打开应用更新今日待办" else "今天没有待办",
            )
            views.setViewVisibility(
                R.id.widget_empty,
                if (tasks.length() == 0) View.VISIBLE else View.GONE,
            )
            val openIntent = Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
            }
            val open = PendingIntent.getActivity(
                context,
                9001,
                openIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            views.setOnClickPendingIntent(R.id.widget_root, open)

            for (index in 0 until 4) {
                if (index >= tasks.length()) {
                    views.setViewVisibility(ROW_IDS[index], View.GONE)
                    continue
                }
                val task = tasks.optJSONObject(index) ?: continue
                val taskId = task.optString("taskId")
                val title = task.optString("title")
                val completed = task.optBoolean("completed", false)
                val pending = task.optBoolean("pending", false)
                views.setViewVisibility(ROW_IDS[index], View.VISIBLE)
                views.setTextViewText(
                    TITLE_IDS[index],
                    when {
                        completed -> "✓ $title"
                        pending -> "… $title"
                        else -> title
                    },
                )
                views.setTextViewText(
                    TIME_IDS[index],
                    if (completed) "已完成" else task.optString("timeLabel"),
                )
                views.setOnClickPendingIntent(ROW_IDS[index], open)
                val checkTarget = if (completed || pending) {
                    open
                } else {
                    val intent = Intent(context, WidgetActionReceiver::class.java).apply {
                        action = ACTION_WIDGET_COMPLETE
                        data = Uri.parse("qinghui://widget/complete/${Uri.encode(taskId)}")
                        putExtra(EXTRA_TASK_ID, taskId)
                        putExtra(EXTRA_TASK_VERSION, task.optInt("version", 0))
                        putExtra(
                            EXTRA_WIDGET_DATA_SPACE,
                            snapshot?.optString("dataSpaceId").orEmpty(),
                        )
                        putExtra(
                            EXTRA_WIDGET_GENERATION,
                            snapshot?.optInt("writerGeneration", 0) ?: 0,
                        )
                    }
                    PendingIntent.getBroadcast(
                        context,
                        taskId.hashCode(),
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

class WidgetActionReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != ACTION_WIDGET_COMPLETE) return
        val taskId = intent.getStringExtra(EXTRA_TASK_ID) ?: return
        val taskVersion = intent.getIntExtra(EXTRA_TASK_VERSION, 0)
        val commandId = NativeCommandInbox.append(
            context,
            "complete",
            taskId,
            taskVersion,
            System.currentTimeMillis(),
            intent.getStringExtra(EXTRA_WIDGET_DATA_SPACE).orEmpty(),
            intent.getIntExtra(EXTRA_WIDGET_GENERATION, 0),
        )
        if (commandId != null) {
            WidgetSnapshotStore.markPending(context, taskId)
        } else {
            context.startActivity(
                Intent(context, MainActivity::class.java).apply {
                    flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
                },
            )
        }
    }
}

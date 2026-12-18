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

object WidgetSnapshotStore {
    private const val PREFS = "qinghui_widget_snapshot"
    private const val KEY = "snapshot"

    @Synchronized
    fun save(context: Context, snapshot: String) {
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .edit()
            .putString(KEY, snapshot)
            .commit()
        TodayTasksWidgetProvider.updateAll(context)
    }

    @Synchronized
    fun read(context: Context): JSONObject? {
        val raw = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .getString(KEY, null)
            ?: return null
        return runCatching { JSONObject(raw) }.getOrNull()
    }

    @Synchronized
    fun markCompleted(context: Context, taskId: String) {
        val snapshot = read(context) ?: return
        val tasks = snapshot.optJSONArray("tasks") ?: return
        for (index in 0 until tasks.length()) {
            val task = tasks.optJSONObject(index) ?: continue
            if (task.optString("taskId") == taskId) {
                task.put("completed", true).put("timeLabel", "已完成")
            }
        }
        snapshot.put("tasks", tasks)
        save(context, snapshot.toString())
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
                views.setViewVisibility(ROW_IDS[index], View.VISIBLE)
                views.setTextViewText(
                    TITLE_IDS[index],
                    if (completed) "✓ $title" else title,
                )
                views.setTextViewText(
                    TIME_IDS[index],
                    if (completed) "已完成" else task.optString("timeLabel"),
                )
                views.setOnClickPendingIntent(ROW_IDS[index], open)
                val checkTarget = if (completed) {
                    open
                } else {
                    val intent = Intent(context, WidgetActionReceiver::class.java).apply {
                        action = ACTION_WIDGET_COMPLETE
                        data = Uri.parse("qinghui://widget/complete/${Uri.encode(taskId)}")
                        putExtra(EXTRA_TASK_ID, taskId)
                        putExtra(EXTRA_TASK_VERSION, task.optInt("version", 0))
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
        NativeCommandInbox.append(
            context,
            "complete",
            taskId,
            taskVersion,
            System.currentTimeMillis(),
        )
        WidgetSnapshotStore.markCompleted(context, taskId)
    }
}

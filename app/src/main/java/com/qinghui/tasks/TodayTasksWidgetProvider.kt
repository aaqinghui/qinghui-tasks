package com.qinghui.tasks

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.widget.RemoteViews
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskDatabase
import com.qinghui.tasks.data.TaskEvents
import com.qinghui.tasks.notifications.NotificationScheduler
import com.qinghui.tasks.sync.SyncWorkScheduler
import java.time.LocalDate

class TodayTasksWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray) {
        refreshAsync(context)
    }

    override fun onAppWidgetOptionsChanged(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetId: Int,
        newOptions: android.os.Bundle,
    ) {
        refreshAsync(context)
    }

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        when (intent.action) {
            ACTION_TOGGLE_TASK -> toggleTask(context, intent.getStringExtra(EXTRA_TASK_ID).orEmpty())
            TaskEvents.ACTION_TASKS_CHANGED, ACTION_REFRESH -> refreshAsync(context)
        }
    }

    private fun toggleTask(context: Context, taskId: String) {
        if (taskId.isBlank()) return
        val pending = goAsync()
        Thread {
            try {
                TaskDatabase(context).use { database ->
                    val task = database.byId(taskId) ?: return@use
                    if (task.completed) return@use
                    val updated = task.withCompletion(true)
                    database.save(updated)
                    NotificationScheduler.cancel(context, task.id)
                }
                TaskEvents.notifyChanged(context)
                SyncWorkScheduler.requestImmediateSync(context)
            } finally {
                pending.finish()
            }
        }.start()
    }

    private fun refreshAsync(context: Context) {
        val pending = goAsync()
        Thread {
            try {
                val manager = AppWidgetManager.getInstance(context)
                val ids = manager.getAppWidgetIds(ComponentName(context, TodayTasksWidgetProvider::class.java))
                if (ids.isEmpty()) return@Thread
                val tasks = TaskDatabase(context).use { it.all() }
                ids.forEach { appWidgetId -> updateWidget(context, manager, appWidgetId, tasks) }
            } finally {
                pending.finish()
            }
        }.start()
    }

    private fun updateWidget(
        context: Context,
        manager: AppWidgetManager,
        appWidgetId: Int,
        allTasks: List<Task>,
    ) {
        val today = LocalDate.now()
        val snapshot = widgetTaskSnapshot(allTasks, today)
        val views = RemoteViews(context.packageName, R.layout.widget_today_tasks_scroll)
        val openToday = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP
        }
        val openQuickAdd = Intent(context, WidgetQuickAddActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP
        }
        val openTodayPending = PendingIntent.getActivity(
            context,
            appWidgetId * 100 + 1,
            openToday,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val openQuickAddPending = PendingIntent.getActivity(
            context,
            appWidgetId * 100 + 2,
            openQuickAdd,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val dateLabel = todayDisplay(today.toString())
        views.setTextViewText(R.id.today_widget_title, if (snapshot.isUpcoming) "接下来" else dateLabel)
        views.setTextViewText(
            R.id.today_widget_count,
            when {
                snapshot.isUpcoming -> "${snapshot.tasks.size} 项安排"
                snapshot.tasks.isEmpty() -> "今天没有待办"
                else -> "${snapshot.tasks.size} 项待办"
            },
        )
        views.setOnClickPendingIntent(R.id.today_widget_root, openTodayPending)
        views.setOnClickPendingIntent(R.id.today_widget_add, openQuickAddPending)
        views.setOnClickPendingIntent(R.id.today_widget_footer, openTodayPending)
        views.setEmptyView(R.id.today_widget_list, R.id.today_widget_empty)
        val adapterIntent = Intent(context, TodayTasksWidgetService::class.java).apply {
            putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, appWidgetId)
            data = Uri.parse(toUri(Intent.URI_INTENT_SCHEME))
        }
        views.setRemoteAdapter(R.id.today_widget_list, adapterIntent)
        views.setTextViewText(R.id.today_widget_footer, "打开清辉清单")
        manager.updateAppWidget(appWidgetId, views)
        manager.notifyAppWidgetViewDataChanged(appWidgetId, R.id.today_widget_list)
    }

    companion object {
        const val ACTION_TOGGLE_TASK = "com.qinghui.tasks.action.WIDGET_TOGGLE_TASK"
        const val ACTION_REFRESH = "com.qinghui.tasks.action.WIDGET_REFRESH"
        const val EXTRA_TASK_ID = "widget_task_id"

    }
}

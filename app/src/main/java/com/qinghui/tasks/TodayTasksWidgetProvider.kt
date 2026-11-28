package com.qinghui.tasks

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.widget.RemoteViews
import android.view.View
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskDatabase
import com.qinghui.tasks.data.TaskEvents
import com.qinghui.tasks.data.supportsRepeatExpansion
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
            ACTION_WIDGET_ITEM -> {
                val taskId = intent.getStringExtra(EXTRA_TASK_ID).orEmpty()
                when (intent.getStringExtra(EXTRA_ITEM_ACTION)) {
                    ITEM_ACTION_TOGGLE -> toggleTask(
                        context,
                        taskId,
                        intent.getStringExtra(EXTRA_OCCURRENCE_DATE).orEmpty(),
                    )
                    else -> openTask(
                        context,
                        taskId,
                        intent.getStringExtra(EXTRA_OCCURRENCE_DATE).orEmpty(),
                    )
                }
            }
            ACTION_TOGGLE_TASK -> toggleTask(
                context,
                intent.getStringExtra(EXTRA_TASK_ID).orEmpty(),
                intent.getStringExtra(EXTRA_OCCURRENCE_DATE).orEmpty(),
            )
            TaskEvents.ACTION_TASKS_CHANGED, ACTION_REFRESH -> refreshAsync(context)
        }
    }

    private fun openTask(context: Context, taskId: String, occurrenceDate: String) {
        if (taskId.isBlank()) return
        val intent = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP
            putExtra(MainActivity.EXTRA_OPEN_TASK_ID, taskId)
            putExtra(MainActivity.EXTRA_OPEN_INSTANCE_DATE, occurrenceDate)
        }
        context.startActivity(intent)
    }

    private fun toggleTask(context: Context, taskId: String, occurrenceDate: String) {
        if (taskId.isBlank()) return
        val pending = goAsync()
        Thread {
            try {
                TaskDatabase(context).use { database ->
                    val task = database.byId(taskId) ?: return@use
                    if (task.completed) return@use
                    val updated = if (occurrenceDate.isNotBlank() && task.supportsRepeatExpansion()) {
                        task.withRepeatInstanceCompletion(occurrenceDate, true)
                    } else {
                        task.withCompletion(true)
                    }
                    database.save(updated)
                    NotificationScheduler.cancel(context, task.id)
                    if (updated.supportsRepeatExpansion()) {
                        NotificationScheduler.schedule(context, updated)
                    }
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
                val appearance = WidgetAppearance.load(context)
                ids.forEach { appWidgetId -> updateWidget(context, manager, appWidgetId, tasks, appearance) }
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
        appearance: WidgetAppearance,
    ) {
        val today = LocalDate.now()
        val snapshot = widgetTaskSnapshot(allTasks, today)
        val views = RemoteViews(context.packageName, R.layout.widget_today_tasks_scroll)
        appearance.body(views, R.id.today_widget_root)
        appearance.text(views, R.id.today_widget_title, 17f)
        appearance.text(views, R.id.today_widget_count, 11f, secondary = true)
        appearance.text(views, R.id.today_widget_empty, 13f, secondary = true)
        appearance.text(views, R.id.today_widget_footer, 11f, action = true)
        val quick = if (appearance.quickFirst) R.id.today_widget_add else R.id.today_widget_add_bottom
        val hidden = if (appearance.quickFirst) R.id.today_widget_add_bottom else R.id.today_widget_add
        views.setViewVisibility(quick, View.VISIBLE)
        views.setViewVisibility(hidden, View.GONE)
        appearance.action(views, quick)
        val openToday = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP
        }
        val openQuickAdd = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP
            putExtra(MainActivity.EXTRA_OPEN_QUICK_ADD, true)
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
        views.setOnClickPendingIntent(quick, openQuickAddPending)
        views.setOnClickPendingIntent(R.id.today_widget_footer, openTodayPending)
        views.setEmptyView(R.id.today_widget_list, R.id.today_widget_empty)
        val itemTemplate = PendingIntent.getBroadcast(
            context,
            appWidgetId * 100 + 7,
            Intent(context, TodayTasksWidgetProvider::class.java).setAction(ACTION_WIDGET_ITEM),
            PendingIntent.FLAG_UPDATE_CURRENT or
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) PendingIntent.FLAG_MUTABLE else 0,
        )
        views.setPendingIntentTemplate(R.id.today_widget_list, itemTemplate)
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
        const val ACTION_WIDGET_ITEM = "com.qinghui.tasks.action.WIDGET_ITEM"
        const val EXTRA_TASK_ID = "widget_task_id"
        const val EXTRA_OCCURRENCE_DATE = "widget_occurrence_date"
        const val EXTRA_ITEM_ACTION = "widget_item_action"
        const val ITEM_ACTION_OPEN = "open"
        const val ITEM_ACTION_TOGGLE = "toggle"
    }
}

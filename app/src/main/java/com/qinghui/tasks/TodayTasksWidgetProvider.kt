package com.qinghui.tasks

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.view.View
import android.widget.RemoteViews
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskDatabase
import com.qinghui.tasks.data.TaskEvents
import com.qinghui.tasks.notifications.NotificationScheduler
import com.qinghui.tasks.sync.SyncWorkScheduler
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.util.Locale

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
        val active = allTasks.filter {
            !it.completed && !it.deleted && !it.isAbandoned && it.scheduleDate.isNotBlank()
        }
        val todayTasks = active.filter {
            runCatching { LocalDate.parse(it.scheduleDate) <= today }.getOrDefault(false)
        }.sortedWith(
            compareBy<Task> { it.scheduleDate }.thenBy { it.scheduleTime }.thenBy { it.title },
        )
        val upcoming = active.filter {
            runCatching { LocalDate.parse(it.scheduleDate) > today }.getOrDefault(false)
        }.sortedWith(
            compareBy<Task> { it.scheduleDate }.thenBy { it.scheduleTime }.thenBy { it.title },
        )
        val visible = (todayTasks.ifEmpty { upcoming }).take(ROWS.size)
        val isUpcoming = todayTasks.isEmpty() && upcoming.isNotEmpty()
        val views = RemoteViews(context.packageName, R.layout.widget_today_tasks)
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
        val dateLabel = today.format(DateTimeFormatter.ofPattern("M月d日 EEEE", Locale.CHINA))
        views.setTextViewText(R.id.today_widget_title, if (isUpcoming) "接下来" else dateLabel)
        views.setTextViewText(
            R.id.today_widget_count,
            when {
                isUpcoming -> "${upcoming.size} 项安排"
                todayTasks.isEmpty() -> "今天没有待办"
                else -> "${todayTasks.size} 项待办"
            },
        )
        views.setOnClickPendingIntent(R.id.today_widget_root, openTodayPending)
        views.setOnClickPendingIntent(R.id.today_widget_add, openQuickAddPending)
        views.setOnClickPendingIntent(R.id.today_widget_footer, openTodayPending)
        views.setViewVisibility(R.id.today_widget_empty, if (visible.isEmpty()) View.VISIBLE else View.GONE)

        ROWS.forEachIndexed { index, row ->
            val task = visible.getOrNull(index)
            if (task == null) {
                views.setViewVisibility(row.rowId, View.GONE)
                return@forEachIndexed
            }
            views.setViewVisibility(row.rowId, View.VISIBLE)
            views.setTextViewText(row.titleId, task.title)
            views.setTextViewText(row.metaId, taskMeta(task, today))
            views.setTextViewText(row.checkId, "○")
            val openTask = Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP
                putExtra(MainActivity.EXTRA_OPEN_TASK_ID, task.id)
            }
            views.setOnClickPendingIntent(
                row.rowId,
                PendingIntent.getActivity(
                    context,
                    appWidgetId * 1000 + index * 10 + 3,
                    openTask,
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
                ),
            )
            val toggle = Intent(context, TodayTasksWidgetProvider::class.java).apply {
                action = ACTION_TOGGLE_TASK
                putExtra(EXTRA_TASK_ID, task.id)
            }
            views.setOnClickPendingIntent(
                row.checkId,
                PendingIntent.getBroadcast(
                    context,
                    appWidgetId * 1000 + index * 10 + 4,
                    toggle,
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
                ),
            )
        }
        val remaining = (if (isUpcoming) upcoming.size else todayTasks.size) - visible.size
        views.setTextViewText(
            R.id.today_widget_footer,
            if (remaining > 0) "查看全部 · 还有 $remaining 项" else "打开清辉清单",
        )
        manager.updateAppWidget(appWidgetId, views)
    }

    private fun taskMeta(task: Task, today: LocalDate): String {
        val time = task.scheduleTime.takeIf(String::isNotBlank)?.let { " $it" }.orEmpty()
        val date = runCatching { LocalDate.parse(task.scheduleDate) }.getOrNull() ?: return time
        return when {
            date < today -> "逾期 · ${date.format(DateTimeFormatter.ofPattern("M月d日", Locale.CHINA))}$time"
            date == today -> "今天$time"
            else -> "${date.format(DateTimeFormatter.ofPattern("M月d日", Locale.CHINA))}$time"
        }
    }

    private data class WidgetRow(
        val rowId: Int,
        val checkId: Int,
        val titleId: Int,
        val metaId: Int,
    )

    companion object {
        const val ACTION_TOGGLE_TASK = "com.qinghui.tasks.action.WIDGET_TOGGLE_TASK"
        const val ACTION_REFRESH = "com.qinghui.tasks.action.WIDGET_REFRESH"
        const val EXTRA_TASK_ID = "widget_task_id"

        private val ROWS = listOf(
            WidgetRow(
                R.id.today_widget_row_1,
                R.id.today_widget_check_1,
                R.id.today_widget_task_title_1,
                R.id.today_widget_task_meta_1,
            ),
            WidgetRow(
                R.id.today_widget_row_2,
                R.id.today_widget_check_2,
                R.id.today_widget_task_title_2,
                R.id.today_widget_task_meta_2,
            ),
            WidgetRow(
                R.id.today_widget_row_3,
                R.id.today_widget_check_3,
                R.id.today_widget_task_title_3,
                R.id.today_widget_task_meta_3,
            ),
            WidgetRow(
                R.id.today_widget_row_4,
                R.id.today_widget_check_4,
                R.id.today_widget_task_title_4,
                R.id.today_widget_task_meta_4,
            ),
        )
    }
}

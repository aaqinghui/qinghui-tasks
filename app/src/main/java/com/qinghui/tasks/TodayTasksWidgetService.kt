package com.qinghui.tasks

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.Intent
import android.widget.RemoteViews
import android.widget.RemoteViewsService
import com.qinghui.tasks.data.TaskDatabase
import java.time.LocalDate

class TodayTasksWidgetService : RemoteViewsService() {
    override fun onGetViewFactory(intent: Intent): RemoteViewsFactory {
        val appWidgetId = intent.getIntExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, 0)
        return Factory(applicationContext, appWidgetId)
    }

    private class Factory(
        private val context: Context,
        private val appWidgetId: Int,
    ) : RemoteViewsFactory {
        private var today = LocalDate.now()
        private var snapshot = WidgetTaskSnapshot(emptyList(), false)

        override fun onCreate() = Unit

        override fun onDataSetChanged() {
            today = LocalDate.now()
            val allTasks = TaskDatabase(context).use { it.all() }
            snapshot = widgetTaskSnapshot(allTasks, today)
        }

        override fun onDestroy() = Unit

        override fun getCount(): Int = snapshot.tasks.size

        override fun getViewAt(position: Int): RemoteViews {
            val task = snapshot.tasks.getOrNull(position) ?: return RemoteViews(
                context.packageName,
                R.layout.widget_today_task_item,
            )
            return RemoteViews(context.packageName, R.layout.widget_today_task_item).apply {
                setTextViewText(R.id.today_widget_item_title, task.title)
                setTextViewText(R.id.today_widget_item_meta, widgetTaskMeta(task, today))
                setTextViewText(R.id.today_widget_item_check, "○")
                setOnClickPendingIntent(R.id.today_widget_item_root, openTaskPending(task))
                setOnClickPendingIntent(R.id.today_widget_item_check, toggleTaskPending(task))
            }
        }

        override fun getLoadingView(): RemoteViews? = null

        override fun getViewTypeCount(): Int = 1

        override fun getItemId(position: Int): Long =
            snapshot.tasks.getOrNull(position)?.id?.hashCode()?.toLong() ?: position.toLong()

        override fun hasStableIds(): Boolean = true

        private fun openTaskPending(task: com.qinghui.tasks.data.Task): PendingIntent {
            val intent = Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP
                putExtra(MainActivity.EXTRA_OPEN_TASK_ID, task.id)
            }
            return PendingIntent.getActivity(
                context,
                appWidgetId * 100_000 + (task.id.hashCode() and 0xffff) * 4,
                intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
        }

        private fun toggleTaskPending(task: com.qinghui.tasks.data.Task): PendingIntent {
            val intent = Intent(context, TodayTasksWidgetProvider::class.java).apply {
                action = TodayTasksWidgetProvider.ACTION_TOGGLE_TASK
                putExtra(TodayTasksWidgetProvider.EXTRA_TASK_ID, task.id)
            }
            return PendingIntent.getBroadcast(
                context,
                appWidgetId * 100_000 + (task.id.hashCode() and 0xffff) * 4 + 1,
                intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
        }
    }
}

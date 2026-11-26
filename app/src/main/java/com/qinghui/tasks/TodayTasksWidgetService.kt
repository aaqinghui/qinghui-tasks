package com.qinghui.tasks

import android.content.Context
import android.content.Intent
import android.widget.RemoteViews
import android.widget.RemoteViewsService
import com.qinghui.tasks.data.TaskDatabase
import java.time.LocalDate

class TodayTasksWidgetService : RemoteViewsService() {
    override fun onGetViewFactory(intent: Intent): RemoteViewsFactory {
        return Factory(applicationContext)
    }

    private class Factory(private val context: Context) : RemoteViewsFactory {
        private var appearance: WidgetAppearance? = null
        private var today = LocalDate.now()
        private var snapshot = WidgetTaskSnapshot(emptyList(), false)

        override fun onCreate() = Unit

        override fun onDataSetChanged() {
            appearance = WidgetAppearance.load(context)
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
            val seriesId = task.repeatSeriesId ?: task.id
            return RemoteViews(context.packageName, R.layout.widget_today_task_item).apply {
                appearance?.row(this)
                setTextViewText(R.id.today_widget_item_title, task.title)
                setTextViewText(R.id.today_widget_item_meta, widgetTaskMeta(task, today))
                setTextViewText(R.id.today_widget_item_check, "○")
                setOnClickFillInIntent(
                    R.id.today_widget_item_root,
                    Intent().putExtra(
                        TodayTasksWidgetProvider.EXTRA_ITEM_ACTION,
                        TodayTasksWidgetProvider.ITEM_ACTION_OPEN,
                    ).putExtra(TodayTasksWidgetProvider.EXTRA_TASK_ID, seriesId)
                        .putExtra(TodayTasksWidgetProvider.EXTRA_OCCURRENCE_DATE, task.repeatInstanceDate.orEmpty()),
                )
                setOnClickFillInIntent(
                    R.id.today_widget_item_check,
                    Intent().putExtra(
                        TodayTasksWidgetProvider.EXTRA_ITEM_ACTION,
                        TodayTasksWidgetProvider.ITEM_ACTION_TOGGLE,
                    ).putExtra(TodayTasksWidgetProvider.EXTRA_TASK_ID, seriesId)
                        .putExtra(TodayTasksWidgetProvider.EXTRA_OCCURRENCE_DATE, task.repeatInstanceDate.orEmpty()),
                )
            }
        }

        override fun getLoadingView(): RemoteViews? = null

        override fun getViewTypeCount(): Int = 1

        override fun getItemId(position: Int): Long =
            snapshot.tasks.getOrNull(position)?.id?.hashCode()?.toLong() ?: position.toLong()

        override fun hasStableIds(): Boolean = true

    }
}

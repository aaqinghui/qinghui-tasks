package com.qinghui.tasks.flutter

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.view.View
import android.widget.RemoteViews
import org.json.JSONArray

class WeekCalendarWidgetProvider : AppWidgetProvider() {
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
        private val HEADER_IDS = intArrayOf(
            R.id.week_day_header_0,
            R.id.week_day_header_1,
            R.id.week_day_header_2,
            R.id.week_day_header_3,
            R.id.week_day_header_4,
        )
        private val LABEL_IDS = intArrayOf(
            R.id.week_day_label_0,
            R.id.week_day_label_1,
            R.id.week_day_label_2,
            R.id.week_day_label_3,
            R.id.week_day_label_4,
        )
        private val DATE_IDS = intArrayOf(
            R.id.week_day_date_0,
            R.id.week_day_date_1,
            R.id.week_day_date_2,
            R.id.week_day_date_3,
            R.id.week_day_date_4,
        )
        private val TASK_CONTAINER_IDS = intArrayOf(
            R.id.week_day_tasks_0,
            R.id.week_day_tasks_1,
            R.id.week_day_tasks_2,
            R.id.week_day_tasks_3,
            R.id.week_day_tasks_4,
        )
        private val MORE_IDS = intArrayOf(
            R.id.week_day_more_0,
            R.id.week_day_more_1,
            R.id.week_day_more_2,
            R.id.week_day_more_3,
            R.id.week_day_more_4,
        )

        fun updateAll(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            val component = ComponentName(context, WeekCalendarWidgetProvider::class.java)
            manager.getAppWidgetIds(component).forEach { id ->
                updateWidget(context, manager, id)
            }
        }

        private fun updateWidget(
            context: Context,
            manager: AppWidgetManager,
            appWidgetId: Int,
        ) {
            val views = RemoteViews(context.packageName, R.layout.qinghui_week_calendar)
            val snapshot = WidgetSnapshotStore.read(context)
            val days = snapshot?.optJSONArray("weekDays") ?: JSONArray()
            views.setOnClickPendingIntent(
                R.id.week_widget_root,
                widgetActivityIntent(
                    context,
                    appWidgetId,
                    1,
                    LAUNCH_CALENDAR,
                    view = "week",
                ),
            )
            views.setOnClickPendingIntent(
                R.id.week_widget_add,
                widgetActivityIntent(
                    context,
                    appWidgetId,
                    2,
                    LAUNCH_QUICK_ADD,
                    view = "week",
                ),
            )
            val pending = WidgetSnapshotStore.pendingTaskKeys(context)
            for (index in 0 until 5) {
                val day = days.optJSONObject(index)
                val date = day?.optString("isoDate").orEmpty()
                val label = day?.optString("dayLabel")?.takeIf { it.isNotEmpty() } ?: "--"
                val dateLabel = day?.optString("dateLabel")?.takeIf { it.isNotEmpty() } ?: ""
                views.setTextViewText(LABEL_IDS[index], label)
                views.setTextViewText(DATE_IDS[index], dateLabel)
                if (index == 0) {
                    views.setTextColor(LABEL_IDS[index], context.getColor(R.color.widget_primary))
                }
                val headerIntent = widgetActivityIntent(
                    context,
                    appWidgetId,
                    100 + index,
                    LAUNCH_CALENDAR,
                    date = date.takeIf { it.isNotEmpty() },
                    view = "day",
                )
                views.setOnClickPendingIntent(HEADER_IDS[index], headerIntent)
                views.removeAllViews(TASK_CONTAINER_IDS[index])
                val tasks = day?.optJSONArray("tasks") ?: JSONArray()
                val visible = minOf(tasks.length(), 4)
                for (taskIndex in 0 until visible) {
                    val task = tasks.optJSONObject(taskIndex) ?: continue
                    val taskId = task.optString("taskId")
                    val occurrenceDate = task.optString("occurrenceDate").takeIf { it.isNotEmpty() }
                    val title = task.optString("title")
                    val pendingTask =
                        WidgetSnapshotStore.pendingKey(taskId, occurrenceDate) in pending
                    val timeLabel = if (pendingTask) "处理中" else task.optString("timeLabel")
                    val card = RemoteViews(context.packageName, R.layout.qinghui_week_task)
                    card.setTextViewText(R.id.week_task_title, "$title\n$timeLabel")
                    if (task.optBoolean("overlapping", false)) {
                        card.setTextColor(
                            R.id.week_task_title,
                            context.getColor(R.color.widget_primary),
                        )
                    }
                    card.setContentDescription(
                        R.id.week_task_title,
                        "$title，$timeLabel" + if (task.optBoolean("overlapping", false)) "，时间重叠" else "",
                    )
                    card.setOnClickPendingIntent(
                        R.id.week_task_title,
                        taskActivityIntent(
                            context,
                            appWidgetId,
                            300 + index * 10 + taskIndex,
                            taskId,
                            occurrenceDate,
                            snapshot?.optString("dataSpaceId").orEmpty(),
                            snapshot?.optInt("writerGeneration", 0) ?: 0,
                        ),
                    )
                    views.addView(TASK_CONTAINER_IDS[index], card)
                }
                val total = day?.optInt("totalCount", tasks.length()) ?: 0
                val hidden = maxOf(0, total - visible)
                if (hidden > 0) {
                    views.setViewVisibility(MORE_IDS[index], View.VISIBLE)
                    views.setTextViewText(MORE_IDS[index], "+$hidden")
                    views.setOnClickPendingIntent(MORE_IDS[index], headerIntent)
                } else {
                    views.setViewVisibility(MORE_IDS[index], View.GONE)
                }
            }
            manager.updateAppWidget(appWidgetId, views)
        }
    }
}

package com.qinghui.tasks

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.text.SpannableString
import android.text.Spanned
import android.text.style.ForegroundColorSpan
import android.text.style.RelativeSizeSpan
import android.view.View
import android.widget.RemoteViews
import androidx.compose.ui.graphics.toArgb
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskDatabase
import com.qinghui.tasks.data.TaskEvents
import com.qinghui.tasks.interaction.QhControlPolicy
import java.time.LocalDate
import kotlin.math.roundToInt

class WeekCalendarWidgetProvider : AppWidgetProvider() {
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
        if (intent.action == TaskEvents.ACTION_TASKS_CHANGED ||
            intent.action == ACTION_REFRESH ||
            intent.action == Intent.ACTION_DATE_CHANGED ||
            intent.action == Intent.ACTION_TIME_CHANGED ||
            intent.action == Intent.ACTION_TIMEZONE_CHANGED
        ) {
            refreshAsync(context)
        }
    }

    private fun refreshAsync(context: Context) {
        val pending = goAsync()
        WidgetRefreshExecutor.execute {
            try {
                val manager = AppWidgetManager.getInstance(context)
                val ids = manager.getAppWidgetIds(ComponentName(context, WeekCalendarWidgetProvider::class.java))
                if (ids.isEmpty()) return@execute
                val tasks = TaskDatabase(context).use { it.all() }
                val appearance = WidgetAppearance.load(context)
                val snapshot = weekWidgetSnapshot(tasks, LocalDate.now())
                ids.forEach { appWidgetId ->
                    updateWidget(context, manager, appWidgetId, snapshot, appearance)
                }
            } finally {
                pending.finish()
            }
        }
    }

    private fun updateWidget(
        context: Context,
        manager: AppWidgetManager,
        appWidgetId: Int,
        snapshot: WeekWidgetSnapshot,
        appearance: WidgetAppearance,
    ) {
        val views = RemoteViews(context.packageName, R.layout.widget_week_calendar)
        appearance.surface(
            views,
            R.id.week_widget_root,
            R.drawable.widget_surface_background,
        )
        val openWeek = calendarIntent(context, null)
        views.setOnClickPendingIntent(R.id.week_widget_root, activityPending(context, appWidgetId, 1, openWeek))
        val openQuickAdd = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP
            putExtra(MainActivity.EXTRA_OPEN_QUICK_ADD, true)
            putExtra(MainActivity.EXTRA_OPEN_QUICK_ADD_TODAY, true)
            putExtra(MainActivity.EXTRA_OPEN_QUICK_ADD_SOURCE, "week")
        }
        views.setOnClickPendingIntent(
            R.id.week_widget_add_hit,
            activityPending(context, appWidgetId, 2, openQuickAdd),
        )
        appearance.actionMark(views, R.id.week_widget_add)

        snapshot.days.forEachIndexed { dayIndex, day ->
            val density = context.resources.displayMetrics.density
            val isToday = day.date == snapshot.today
            appearance.text(
                views,
                DAY_LABELS[dayIndex],
                11f,
                secondary = !isToday,
            )
            if (isToday) {
                appearance.todayText(views, DAY_LABELS[dayIndex], 11f)
                appearance.todayText(views, DAY_DATES[dayIndex], 18f)
            } else {
                appearance.text(views, DAY_DATES[dayIndex], 18f)
            }
            views.setTextViewText(DAY_LABELS[dayIndex], weekWidgetDayLabel(day.date, snapshot.today))
            views.setTextViewText(DAY_DATES[dayIndex], weekWidgetDateLabel(day.date, snapshot.today))
            views.setOnClickPendingIntent(
                DAY_HEADERS[dayIndex],
                activityPending(
                    context,
                    appWidgetId,
                    100 + dayIndex,
                    calendarIntent(context, day.date),
                ),
            )

            val visibleSlots = weekWidgetVisibleSlots(day.tasks.size)
            for (slot in 0 until MAX_VISIBLE_TASKS) {
                val cardId = TASK_CARDS[dayIndex][slot]
                if (slot >= visibleSlots) {
                    views.setViewVisibility(cardId, View.GONE)
                    continue
                }
                val task = day.tasks.getOrNull(slot)
                if (task == null) {
                    views.setViewVisibility(cardId, View.INVISIBLE)
                    continue
                }
                views.setViewVisibility(cardId, View.VISIBLE)
                appearance.event(views, cardId)
                val compact = visibleSlots >= 3
                val titleSize = when (visibleSlots) {
                    2 -> 11f
                    3 -> 10f
                    else -> 9f
                }
                val paddingPx = ((if (compact) 1 else 4) * density).roundToInt()
                views.setViewPadding(cardId, paddingPx, paddingPx, paddingPx, paddingPx)
                appearance.text(views, cardId, titleSize)
                views.setInt(cardId, "setMaxLines", if (compact) 2 else 3)
                val overlap = weekWidgetOverlaps(task, day.tasks)
                val title = when (visibleSlots) {
                    2 -> task.title
                    3 -> weekWidgetCompactTitle(task.title, 6)
                    else -> weekWidgetCompactTitle(task.title, 5)
                }
                val time = weekWidgetTimeLabel(task, day.date, overlapping = overlap)
                val text = SpannableString("$title\n$time")
                val timeStart = title.length + 1
                val timeEnd = text.length
                text.setSpan(
                    RelativeSizeSpan(if (compact) 0.78f else 0.82f),
                    timeStart,
                    timeEnd,
                    Spanned.SPAN_EXCLUSIVE_EXCLUSIVE,
                )
                text.setSpan(
                    ForegroundColorSpan(appearance.metaColor(overlap).toArgb()),
                    timeStart,
                    timeEnd,
                    Spanned.SPAN_EXCLUSIVE_EXCLUSIVE,
                )
                views.setTextViewText(cardId, text)
                views.setContentDescription(
                    cardId,
                    "${task.title}，${weekWidgetTimeLabel(task, day.date)}" +
                        if (overlap) "，时间重叠" else "",
                )
                val seriesId = task.repeatSeriesId ?: task.id
                views.setOnClickPendingIntent(
                    cardId,
                    activityPending(
                        context,
                        appWidgetId,
                        300 + dayIndex * 10 + slot,
                        taskIntent(context, seriesId, task.repeatInstanceDate.orEmpty(), day.date),
                    ),
                )
            }

            val hiddenCount = (day.tasks.size - MAX_VISIBLE_TASKS).coerceAtLeast(0)
            if (hiddenCount > 0) {
                views.setViewVisibility(MORE_LABELS[dayIndex], View.VISIBLE)
                views.setTextViewText(MORE_LABELS[dayIndex], weekWidgetMoreLabel(hiddenCount))
                appearance.text(views, MORE_LABELS[dayIndex], 10f, secondary = true)
                views.setOnClickPendingIntent(
                    MORE_LABELS[dayIndex],
                    activityPending(
                        context,
                        appWidgetId,
                        500 + dayIndex,
                        calendarIntent(context, day.date),
                    ),
                )
            } else {
                views.setViewVisibility(MORE_LABELS[dayIndex], View.GONE)
            }
        }
        manager.updateAppWidget(appWidgetId, views)
    }

    private fun taskIntent(
        context: Context,
        taskId: String,
        occurrenceDate: String,
        date: LocalDate,
    ): Intent =
        Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP
            putExtra(MainActivity.EXTRA_OPEN_TASK_ID, taskId)
            putExtra(MainActivity.EXTRA_OPEN_INSTANCE_DATE, occurrenceDate)
            putExtra(MainActivity.EXTRA_OPEN_TASK_SOURCE, "week")
            putExtra(MainActivity.EXTRA_OPEN_TASK_DATE, date.toString())
        }

    private fun calendarIntent(context: Context, date: LocalDate?): Intent =
        Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP
            putExtra(MainActivity.EXTRA_OPEN_CALENDAR, true)
            date?.let { putExtra(MainActivity.EXTRA_OPEN_CALENDAR_DATE, it.toString()) }
        }

    private fun activityPending(
        context: Context,
        appWidgetId: Int,
        slot: Int,
        intent: Intent,
    ): PendingIntent = PendingIntent.getActivity(
        context,
        appWidgetId * 1_000 + slot,
        intent,
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )

    companion object {
        const val ACTION_REFRESH = "com.qinghui.tasks.action.WEEK_WIDGET_REFRESH"
        private const val MAX_VISIBLE_TASKS = QhControlPolicy.widgetWeekVisibleTasks

        private val DAY_HEADERS = intArrayOf(
            R.id.week_day_header_0,
            R.id.week_day_header_1,
            R.id.week_day_header_2,
            R.id.week_day_header_3,
            R.id.week_day_header_4,
        )
        private val DAY_LABELS = intArrayOf(
            R.id.week_day_label_0,
            R.id.week_day_label_1,
            R.id.week_day_label_2,
            R.id.week_day_label_3,
            R.id.week_day_label_4,
        )
        private val DAY_DATES = intArrayOf(
            R.id.week_day_date_0,
            R.id.week_day_date_1,
            R.id.week_day_date_2,
            R.id.week_day_date_3,
            R.id.week_day_date_4,
        )
        private val MORE_LABELS = intArrayOf(
            R.id.week_day_more_0,
            R.id.week_day_more_1,
            R.id.week_day_more_2,
            R.id.week_day_more_3,
            R.id.week_day_more_4,
        )
        private val TASK_CARDS = arrayOf(
            intArrayOf(
                R.id.week_task_card_0_0,
                R.id.week_task_card_0_1,
                R.id.week_task_card_0_2,
                R.id.week_task_card_0_3,
            ),
            intArrayOf(
                R.id.week_task_card_1_0,
                R.id.week_task_card_1_1,
                R.id.week_task_card_1_2,
                R.id.week_task_card_1_3,
            ),
            intArrayOf(
                R.id.week_task_card_2_0,
                R.id.week_task_card_2_1,
                R.id.week_task_card_2_2,
                R.id.week_task_card_2_3,
            ),
            intArrayOf(
                R.id.week_task_card_3_0,
                R.id.week_task_card_3_1,
                R.id.week_task_card_3_2,
                R.id.week_task_card_3_3,
            ),
            intArrayOf(
                R.id.week_task_card_4_0,
                R.id.week_task_card_4_1,
                R.id.week_task_card_4_2,
                R.id.week_task_card_4_3,
            ),
        )
    }
}

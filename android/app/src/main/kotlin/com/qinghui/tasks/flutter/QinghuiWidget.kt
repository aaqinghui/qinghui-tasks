// Keeps original component names so installed cards survive an upgrade.
// All providers share the per-placement store; an unbound host has no task data.
// Widget events select safe windows and ask Dart to replenish them when needed.
package com.qinghui.tasks.flutter

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.content.Intent
import android.os.Bundle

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

abstract class DeskProvider(private val kind: String) : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        ids.forEach { DesktopHosts.draw(context, it, kind) }
        DesktopBackground.request(context, this)
    }

    override fun onAppWidgetOptionsChanged(context: Context, manager: AppWidgetManager, id: Int, options: Bundle) {
        DesktopHosts.draw(context, id, kind)
        DesktopBackground.request(context, this)
    }

    override fun onDeleted(context: Context, ids: IntArray) {
        ids.forEach { DesktopHosts.forget(context, it) }
    }

    override fun onRestored(context: Context, previous: IntArray, current: IntArray) {
        previous.zip(current).forEach { (from, to) -> DesktopHosts.restore(context, from, to, kind) }
    }

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        when (intent.action) {
            Intent.ACTION_DATE_CHANGED, Intent.ACTION_TIME_CHANGED,
            Intent.ACTION_TIMEZONE_CHANGED, Intent.ACTION_BOOT_COMPLETED,
            Intent.ACTION_MY_PACKAGE_REPLACED -> {
                val ids = DesktopHosts.ids(context, kind)
                ids.forEach { DesktopHosts.draw(context, it, kind) }
                if (ids.isNotEmpty()) DesktopBackground.request(context, this)
            }
        }
    }
}

class TodayTasksWidgetProvider : DeskProvider("today")
class ListWidgetProvider : DeskProvider("list")
class NextTaskWidgetProvider : DeskProvider("nextTask")
class MonthWidgetProvider : DeskProvider("monthAgenda")
class ProgressWidgetProvider : DeskProvider("dayProgress")
class AssistantWidgetProvider : DeskProvider("assistant")

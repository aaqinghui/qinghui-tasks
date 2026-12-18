package com.qinghui.tasks.flutter

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context

class QuickAddWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
    ) {
        appWidgetIds.forEach { appWidgetId ->
            val views = android.widget.RemoteViews(
                context.packageName,
                R.layout.qinghui_quick_add_widget,
            )
            views.setOnClickPendingIntent(
                R.id.quick_add_widget_root,
                widgetActivityIntent(context, appWidgetId, 1, LAUNCH_QUICK_ADD),
            )
            appWidgetManager.updateAppWidget(appWidgetId, views)
        }
    }
}

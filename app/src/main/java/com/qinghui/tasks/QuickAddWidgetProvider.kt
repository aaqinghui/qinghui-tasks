package com.qinghui.tasks

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.widget.RemoteViews

class QuickAddWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, appWidgetIds: IntArray) {
        val ids = if (appWidgetIds.isNotEmpty()) {
            appWidgetIds
        } else {
            manager.getAppWidgetIds(ComponentName(context, QuickAddWidgetProvider::class.java))
        }
        if (ids.isEmpty()) return
        val pending = goAsync()
        WidgetRefreshExecutor.execute {
            try {
                val style = WidgetAppearance.load(context)
                ids.forEach { appWidgetId ->
                    val openQuickAdd = Intent(context, MainActivity::class.java).apply {
                        flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP
                        putExtra(MainActivity.EXTRA_OPEN_QUICK_ADD, true)
                        putExtra(MainActivity.EXTRA_OPEN_QUICK_ADD_TODAY, true)
                    }
                    val pendingIntent = PendingIntent.getActivity(
                        context,
                        appWidgetId,
                        openQuickAdd,
                        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
                    )
                    val views = RemoteViews(context.packageName, R.layout.widget_quick_add).apply {
                        style.surface(
                            this,
                            R.id.quick_add_widget_root,
                            R.drawable.widget_surface_background,
                        )
                        style.action(this, R.id.quick_add_widget_icon)
                        style.text(this, R.id.quick_add_widget_title, 14f)
                        style.text(this, R.id.quick_add_widget_subtitle, 12f, secondary = true)
                        setOnClickPendingIntent(R.id.quick_add_widget_root, pendingIntent)
                    }
                    manager.updateAppWidget(appWidgetId, views)
                }
            } finally {
                pending.finish()
            }
        }
    }
}

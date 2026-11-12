package com.qinghui.tasks

import android.app.Activity
import android.appwidget.AppWidgetManager.ACTION_APPWIDGET_BIND
import android.appwidget.AppWidgetManager.EXTRA_APPWIDGET_ID
import android.appwidget.AppWidgetManager.EXTRA_APPWIDGET_PROVIDER
import android.appwidget.AppWidgetHost
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Intent
import android.graphics.Color
import android.os.Bundle
import android.view.Gravity
import android.widget.FrameLayout
import android.widget.TextView

class WidgetPreviewActivity : Activity() {
    private val hostId = 20261113
    private lateinit var host: AppWidgetHost
    private var appWidgetId = AppWidgetManager.INVALID_APPWIDGET_ID

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        host = AppWidgetHost(this, hostId)
        host.startListening()
        val manager = AppWidgetManager.getInstance(this)
        val provider = ComponentName(this, TodayTasksWidgetProvider::class.java)
        appWidgetId = host.allocateAppWidgetId()
        val bound = manager.bindAppWidgetIdIfAllowed(appWidgetId, provider)
        if (!bound) {
            startActivityForResult(
                Intent(ACTION_APPWIDGET_BIND).apply {
                    putExtra(EXTRA_APPWIDGET_ID, appWidgetId)
                    putExtra(EXTRA_APPWIDGET_PROVIDER, provider)
                },
                REQUEST_BIND,
            )
            return
        }
        showWidget(appWidgetId)
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == REQUEST_BIND && resultCode == RESULT_OK) {
            showWidget(appWidgetId)
        } else {
            val message = TextView(this).apply {
                text = "调试预览需要允许绑定应用小组件"
                setTextColor(Color.WHITE)
                gravity = Gravity.CENTER
            }
            setContentView(message)
        }
    }

    private fun showWidget(appWidgetId: Int) {
        val manager = AppWidgetManager.getInstance(this)
        val info = manager.getAppWidgetInfo(appWidgetId)
        val hostView = host.createView(this, appWidgetId, info)
        val root = FrameLayout(this).apply {
            setBackgroundColor(Color.rgb(32, 38, 52))
            setPadding(48, 80, 48, 48)
        }
        root.addView(
            hostView,
            FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT,
                760,
                Gravity.TOP,
            ),
        )
        setContentView(root)
        sendBroadcast(
            Intent(this, TodayTasksWidgetProvider::class.java).setAction(TodayTasksWidgetProvider.ACTION_REFRESH),
        )
    }

    override fun onDestroy() {
        host.stopListening()
        super.onDestroy()
    }

    private companion object {
        const val REQUEST_BIND = 41
    }
}

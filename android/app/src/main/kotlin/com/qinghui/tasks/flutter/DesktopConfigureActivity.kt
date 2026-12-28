// Bridge the launcher configuration request into the existing in-app editor.
// The activity never accepts a target, task or configuration from another app.
// The launcher's result confirms placement only. Saving remains explicit in Dart.
package com.qinghui.tasks.flutter

import android.app.Activity
import android.appwidget.AppWidgetManager
import android.content.Intent
import android.os.Bundle

class DesktopConfigureActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setResult(RESULT_CANCELED)
        try {
            if (intent.action != AppWidgetManager.ACTION_APPWIDGET_CONFIGURE) return
            val id = intent.getIntExtra(
                AppWidgetManager.EXTRA_APPWIDGET_ID, AppWidgetManager.INVALID_APPWIDGET_ID
            )
            val editor = DesktopHosts.configurationIntent(this, id) ?: return
            startActivity(editor)
            setResult(RESULT_OK, Intent().putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, id))
        } catch (_: Exception) {
            // A host may be removed between verification and handoff.
            setResult(RESULT_CANCELED)
        } finally {
            finish()
        }
    }
}

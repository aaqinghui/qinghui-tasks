package com.qinghui.tasks

import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.res.Configuration
import android.os.Build
import android.util.TypedValue
import android.widget.RemoteViews
import androidx.compose.material3.dynamicDarkColorScheme
import androidx.compose.material3.dynamicLightColorScheme
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.toArgb
import com.qinghui.tasks.appearance.AppearanceCatalog
import com.qinghui.tasks.appearance.AppearanceRhythm
import com.qinghui.tasks.appearance.QhRole
import com.qinghui.tasks.appearance.appearanceAccent
import com.qinghui.tasks.design.qhReadableColor
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.runBlocking
import kotlin.math.roundToInt

internal class WidgetAppearance private constructor(
    private val colors: QinghuiColors,
    private val bodyColor: Color,
    private val actionColor: Color,
    private val onAction: Color,
    private val actionText: Color,
    private val checkColor: Color,
    private val radius: Int,
    private val padding: Int,
    private val rowPadding: Int,
    private val appFontScale: Float,
    val quickFirst: Boolean,
) {
    fun body(views: RemoteViews, id: Int) {
        views.setInt(id, "setBackgroundColor", bodyColor.toArgb())
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            views.setViewOutlinePreferredRadius(id, radius.toFloat(), TypedValue.COMPLEX_UNIT_DIP)
        }
        views.setViewPadding(id, padding, padding, padding, padding)
    }

    fun text(views: RemoteViews, id: Int, size: Float, secondary: Boolean = false, action: Boolean = false) {
        val color = when {
            action -> actionText
            secondary -> colors.mutedStrong
            else -> colors.ink
        }
        views.setTextColor(id, color.toArgb())
        views.setTextViewTextSize(id, TypedValue.COMPLEX_UNIT_SP, size * appFontScale)
    }

    fun action(views: RemoteViews, id: Int) {
        views.setInt(id, "setBackgroundColor", actionColor.toArgb())
        views.setTextColor(id, onAction.toArgb())
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            views.setViewOutlinePreferredRadius(id, radius.toFloat(), TypedValue.COMPLEX_UNIT_DIP)
        }
    }

    fun row(views: RemoteViews) {
        views.setViewPadding(R.id.today_widget_item_root, rowPadding, 0, rowPadding, 0)
        views.setTextColor(R.id.today_widget_item_check, checkColor.toArgb())
        text(views, R.id.today_widget_item_title, 13f)
        text(views, R.id.today_widget_item_meta, 11f, secondary = true)
    }

    companion object {
        // Used on the widget provider's worker and by the RemoteViews factory binder thread.
        fun load(context: Context): WidgetAppearance = runBlocking {
            val settings = AppPreferences(context).settings.first()
            val catalog = AppearanceCatalog.get(context)
            val config = settings.appearance
            val dark = when (settings.themeMode) {
                ThemeMode.Light -> false
                ThemeMode.Dark -> true
                ThemeMode.System ->
                    context.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK == Configuration.UI_MODE_NIGHT_YES
            }
            val semantic = semanticColors(settings.themePalette, dark)
            val colors = if (settings.dynamicColor && Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                semantic.withMaterialAccents(if (dark) dynamicDarkColorScheme(context) else dynamicLightColorScheme(context))
            } else semantic
            val style = config.style("widget", QhRole.Widget.id)
            val row = config.style("widget", QhRole.Row.id)
            val checkbox = config.style("widget", QhRole.Check.id)
            val accent = style.accent?.let { appearanceAccent(it, colors) }
            val fill = accent?.fill ?: colors.blue
            val body = accent?.soft ?: colors.surface
            val density = context.resources.displayMetrics.density
            val baseGap = catalog.tokens.rhythmGap.getValue(AppearanceRhythm.Regular.id)
            val padding = (14 + catalog.tokens.gap(config.preset, style.rhythm) - baseGap) * density
            val rowPadding = catalog.tokens.gap(config.preset, row.rhythm) * density
            WidgetAppearance(
                colors = colors,
                bodyColor = body,
                actionColor = fill,
                onAction = accent?.onFill ?: qhReadableColor(Color.White, fill, Color.Black),
                actionText = qhReadableColor(accent?.emphasis ?: colors.blue, body, colors.ink),
                checkColor = checkbox.accent?.let { appearanceAccent(it, colors).emphasis } ?: colors.blue,
                radius = catalog.tokens.radius(QhRole.Widget.id, config.preset, style.radius),
                padding = padding.roundToInt(),
                rowPadding = rowPadding.roundToInt(),
                appFontScale = settings.textSize.scale,
                quickFirst = config.order(catalog, "widget").first() == "quick",
            )
        }
    }
}

internal fun refreshAppearanceWidgets(context: Context) {
    val manager = AppWidgetManager.getInstance(context)
    val quick = ComponentName(context, QuickAddWidgetProvider::class.java)
    val ids = manager.getAppWidgetIds(quick)
    if (ids.isNotEmpty()) context.sendBroadcast(
        Intent(AppWidgetManager.ACTION_APPWIDGET_UPDATE).setComponent(quick)
            .putExtra(AppWidgetManager.EXTRA_APPWIDGET_IDS, ids),
    )
    context.sendBroadcast(
        Intent(context, TodayTasksWidgetProvider::class.java).setAction(TodayTasksWidgetProvider.ACTION_REFRESH),
    )
}

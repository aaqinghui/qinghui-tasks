package com.qinghui.tasks

import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.res.Configuration
import android.content.res.ColorStateList
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.RectF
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
    private val eventColor: Color,
    private val radius: Int,
    private val padding: Int,
    private val rowPadding: Int,
    private val appFontScale: Float,
    private val density: Float,
) {
    fun surface(views: RemoteViews, id: Int, background: Int) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            views.setInt(id, "setBackgroundResource", background)
            views.setColorStateList(id, "setBackgroundTintList", ColorStateList.valueOf(bodyColor.toArgb()))
            views.setViewOutlinePreferredRadius(id, radius.toFloat(), TypedValue.COMPLEX_UNIT_DIP)
        } else {
            views.setInt(id, "setBackgroundColor", bodyColor.toArgb())
        }
        views.setViewPadding(id, padding, padding, padding, padding)
    }

    fun text(views: RemoteViews, id: Int, size: Float, secondary: Boolean = false, action: Boolean = false) {
        val color = when {
            action -> actionText
            secondary -> colors.mutedStrong
            else -> colors.ink
        }
        text(views, id, size, color)
    }

    fun text(views: RemoteViews, id: Int, size: Float, color: Color) {
        views.setTextColor(id, color.toArgb())
        views.setTextViewTextSize(id, TypedValue.COMPLEX_UNIT_SP, size * appFontScale)
    }

    fun action(views: RemoteViews, id: Int) {
        views.setInt(id, "setBackgroundResource", R.drawable.widget_quick_add_circle)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            views.setColorStateList(id, "setBackgroundTintList", ColorStateList.valueOf(actionColor.toArgb()))
        }
        views.setTextColor(id, onAction.toArgb())
    }

    fun actionIcon(views: RemoteViews, id: Int, size: Float) {
        text(views, id, size, actionColor)
    }

    fun actionMark(views: RemoteViews, id: Int) {
        val sizePx = (40f * density).roundToInt().coerceAtLeast(1)
        val bitmap = Bitmap.createBitmap(sizePx, sizePx, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        val scale = sizePx / 40f
        val accent = actionColor.toArgb()
        val ringPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = accent
            alpha = 170
            style = Paint.Style.STROKE
            strokeWidth = 2.4f * scale
            strokeCap = Paint.Cap.ROUND
        }
        canvas.drawArc(
            RectF(5f * scale, 5f * scale, 31f * scale, 31f * scale),
            -55f,
            300f,
            false,
            ringPaint,
        )
        val bars = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = accent
            style = Paint.Style.STROKE
            strokeWidth = 1.8f * scale
            strokeCap = Paint.Cap.ROUND
        }
        listOf(
            12.5f to 8f,
            16.5f to 12f,
            20.5f to 14f,
            24.5f to 9f,
        ).forEach { (x, height) ->
            canvas.drawLine(
                x * scale,
                24f * scale,
                x * scale,
                (24f - height) * scale,
                bars,
            )
        }
        val badge = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = accent
            style = Paint.Style.FILL
        }
        canvas.drawCircle(31f * scale, 31f * scale, 5.8f * scale, badge)
        val plus = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = onAction.toArgb()
            style = Paint.Style.STROKE
            strokeWidth = 1.8f * scale
            strokeCap = Paint.Cap.ROUND
        }
        canvas.drawLine(28.2f * scale, 31f * scale, 33.8f * scale, 31f * scale, plus)
        canvas.drawLine(31f * scale, 28.2f * scale, 31f * scale, 33.8f * scale, plus)
        views.setImageViewBitmap(id, bitmap)
    }

    fun todayText(views: RemoteViews, id: Int, size: Float) {
        text(views, id, size, colors.highRed)
    }

    fun metaColor(overlapping: Boolean): Color =
        if (overlapping) colors.highRed else colors.mutedStrong

    fun event(views: RemoteViews, id: Int) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            views.setInt(id, "setBackgroundResource", R.drawable.widget_week_task_background)
            views.setColorStateList(
                id,
                "setBackgroundTintList",
                ColorStateList.valueOf(eventColor.toArgb()),
            )
        } else {
            views.setInt(id, "setBackgroundColor", eventColor.toArgb())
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
                onAction = accent?.onFill ?: Color.White,
                actionText = qhReadableColor(accent?.emphasis ?: colors.blue, colors.surface, colors.ink),
                checkColor = checkbox.accent?.let { appearanceAccent(it, colors).emphasis } ?: colors.blue,
                eventColor = if (dark) Color(0xFF24384D) else Color(0xFFCEE3FF),
                radius = catalog.tokens.radius(QhRole.Widget.id, config.preset, style.radius),
                padding = padding.roundToInt(),
                rowPadding = rowPadding.roundToInt(),
                appFontScale = settings.textSize.scale,
                density = density,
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
    val week = ComponentName(context, WeekCalendarWidgetProvider::class.java)
    val weekIds = manager.getAppWidgetIds(week)
    if (weekIds.isNotEmpty()) context.sendBroadcast(
        Intent(AppWidgetManager.ACTION_APPWIDGET_UPDATE).setComponent(week)
            .putExtra(AppWidgetManager.EXTRA_APPWIDGET_IDS, weekIds),
    )
    context.sendBroadcast(
        Intent(context, TodayTasksWidgetProvider::class.java).setAction(TodayTasksWidgetProvider.ACTION_REFRESH),
    )
}

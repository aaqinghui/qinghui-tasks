package com.qinghui.tasks

import android.app.Activity
import android.accessibilityservice.AccessibilityServiceInfo
import android.content.ContentValues
import android.content.Intent
import android.database.sqlite.SQLiteDatabase
import android.graphics.PointF
import android.graphics.Rect
import android.os.Handler
import android.os.HandlerThread
import android.os.SystemClock
import android.util.Log
import android.view.FrameMetrics
import android.view.KeyEvent
import android.view.MotionEvent
import android.view.Window
import android.view.accessibility.AccessibilityNodeInfo
import android.view.accessibility.AccessibilityWindowInfo
import androidx.test.core.app.ActivityScenario
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith
import java.util.concurrent.atomic.AtomicReference

/** Black-box regression runs against the minified, non-debuggable release APK too. */
@RunWith(AndroidJUnit4::class)
class DevicePerformanceTest {
    private data class FrameSample(
        val inputMs: Double,
        val animationMs: Double,
        val layoutMs: Double,
        val drawMs: Double,
        val syncMs: Double,
        val submissionMs: Double,
        val gpuMs: Double,
        val totalMs: Double,
    )

    private val instrumentation = InstrumentationRegistry.getInstrumentation()
    private val automation get() = instrumentation.uiAutomation

    private fun nodes(): List<AccessibilityNodeInfo> = buildList {
        fun visit(node: AccessibilityNodeInfo?) {
            if (node == null) return
            add(node)
            repeat(node.childCount) { visit(node.getChild(it)) }
        }
        visit(automation.rootInActiveWindow)
    }

    private fun awaitNode(predicate: (AccessibilityNodeInfo) -> Boolean): AccessibilityNodeInfo {
        val deadline = SystemClock.uptimeMillis() + 5_000
        do {
            nodes().lastOrNull(predicate)?.let { return it }
            SystemClock.sleep(10)
        } while (SystemClock.uptimeMillis() < deadline)
        error("Expected UI element was not visible")
    }

    private fun bounds(node: AccessibilityNodeInfo) = Rect().also(node::getBoundsInScreen)
    private fun tab(label: String) = bounds(awaitNode {
        it.text?.toString() == label && bounds(it).top > 1800 && it.isVisibleToUser
    }).let { PointF(it.exactCenterX(), it.exactCenterY()) }

    private fun tap(point: PointF) {
        val now = SystemClock.uptimeMillis()
        listOf(MotionEvent.ACTION_DOWN, MotionEvent.ACTION_UP).forEachIndexed { index, action ->
            MotionEvent.obtain(now, now + index, action, point.x, point.y, 0).also {
                automation.injectInputEvent(it, true)
                it.recycle()
            }
        }
    }

    private fun logFrameStats(name: String, samples: List<FrameSample>) {
        if (samples.isEmpty()) return
        val ordered = samples.map(FrameSample::totalMs).sorted()
        Log.i(
            "QinghuiDevicePerformance",
            "$name frames=${ordered.size} p50Ms=${ordered[ordered.size / 2]} " +
                "p95Ms=${ordered[(ordered.size * .95).toInt().coerceAtMost(ordered.lastIndex)]} " +
                "maxMs=${ordered.last()} over25ms=${ordered.count { it > 25.0 }}",
        )
        listOf(
            "input" to FrameSample::inputMs,
            "animation" to FrameSample::animationMs,
            "layout" to FrameSample::layoutMs,
            "draw" to FrameSample::drawMs,
            "sync" to FrameSample::syncMs,
            "submission" to FrameSample::submissionMs,
            "gpu" to FrameSample::gpuMs,
        ).forEach { (stage, selector) ->
            val stageSamples = samples.map(selector).sorted()
            Log.i(
                "QinghuiDevicePerformance",
                "$name stage=$stage p50Ms=${stageSamples[stageSamples.size / 2]} " +
                    "p95Ms=${stageSamples[(stageSamples.size * .95).toInt().coerceAtMost(stageSamples.lastIndex)]} " +
                    "maxMs=${stageSamples.last()}",
            )
        }
    }

    @Test
    fun quickAddStaysAttachedWhenFocusMovesBetweenFields() {
        automation.serviceInfo = automation.serviceInfo.apply {
            flags = flags or AccessibilityServiceInfo.FLAG_RETRIEVE_INTERACTIVE_WINDOWS
        }
        val scenario = ActivityScenario.launch<Activity>(Intent().setClassName(
            "com.qinghui.tasks", "com.qinghui.tasks.MainActivity",
        ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        try {
            val add = bounds(awaitNode { it.contentDescription?.toString() == "添加任务" })
            tap(PointF(add.exactCenterX(), add.exactCenterY()))
            awaitNode { it.isEditable }
            val fields = nodes().filter { it.isEditable }.sortedBy { bounds(it).top }
            assertEquals(2, fields.size)
            for ((index, fieldIndex) in listOf(0, 1, 0).withIndex()) {
                val field = nodes().filter { it.isEditable }.sortedBy { bounds(it).top }[fieldIndex]
                val fieldBounds = bounds(field)
                tap(PointF(fieldBounds.exactCenterX(), fieldBounds.exactCenterY()))
                val deadline = SystemClock.uptimeMillis() + 5_000
                var matched = 0
                var gap = Int.MAX_VALUE
                do {
                    val ime = automation.windows.firstOrNull { it.type == AccessibilityWindowInfo.TYPE_INPUT_METHOD }
                    val keyboard = ime?.let { Rect().also(it::getBoundsInScreen) }
                    val currentField = nodes().filter { it.isEditable }.sortedBy { bounds(it).top }.getOrNull(fieldIndex)
                    var ancestor = currentField?.parent
                    while (ancestor != null && keyboard != null) {
                        val box = bounds(ancestor)
                        if (ancestor.isClickable && box.width() >= keyboard.width() - 4 && box.height() > 150 && box.bottom <= keyboard.top + 4) {
                            gap = keyboard.top - box.bottom
                            break
                        }
                        ancestor = ancestor.parent
                    }
                    matched = if (kotlin.math.abs(gap) <= 3 && currentField?.isFocused == true) matched + 1 else 0
                    if (matched >= 3) break
                    SystemClock.sleep(30)
                } while (SystemClock.uptimeMillis() < deadline)
                Log.i("QinghuiDevicePerformance", "quickAdd field=$index keyboardGapPx=$gap")
                assertTrue("Quick add must touch the IME for both focused fields", matched >= 3)
            }
        } finally { scenario.close() }
    }

    @Test
    fun releaseNavigationExpansionAndFastPagingWith500Tasks() {
        val context = instrumentation.targetContext
        val scenario = ActivityScenario.launch<Activity>(Intent().setClassName(
            "com.qinghui.tasks", "com.qinghui.tasks.MainActivity",
        ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        lateinit var activity: Activity
        scenario.onActivity { activity = it }
        val thread = HandlerThread("qinghui-release-frames").apply { start() }
        val phase = AtomicReference("warmup")
        val frames = mutableMapOf<String, MutableList<FrameSample>>()
        var listenerAdded = false
        val listener = Window.OnFrameMetricsAvailableListener { _, metrics, _ ->
            synchronized(frames) {
                frames.getOrPut(phase.get()) { mutableListOf() }.add(
                    FrameSample(
                        inputMs = metrics.getMetric(FrameMetrics.INPUT_HANDLING_DURATION) / 1_000_000.0,
                        animationMs = metrics.getMetric(FrameMetrics.ANIMATION_DURATION) / 1_000_000.0,
                        layoutMs = metrics.getMetric(FrameMetrics.LAYOUT_MEASURE_DURATION) / 1_000_000.0,
                        drawMs = metrics.getMetric(FrameMetrics.DRAW_DURATION) / 1_000_000.0,
                        syncMs = metrics.getMetric(FrameMetrics.SYNC_DURATION) / 1_000_000.0,
                        submissionMs = metrics.getMetric(FrameMetrics.COMMAND_ISSUE_DURATION) / 1_000_000.0,
                        gpuMs = metrics.getMetric(FrameMetrics.GPU_DURATION) / 1_000_000.0,
                        totalMs = metrics.getMetric(FrameMetrics.TOTAL_DURATION) / 1_000_000.0,
                    ),
                )
            }
        }
        try {
            tap(tab("日历"))
            val selectedDay = awaitNode {
                (it.isSelected || it.isChecked || it.parent?.isChecked == true) &&
                    it.contentDescription?.toString()?.matches(Regex("\\d{4}-\\d{2}-\\d{2}.*")) == true
            }.contentDescription.toString().take(10)
            SQLiteDatabase.openDatabase(context.getDatabasePath("qinghui_tasks.db").path, null, SQLiteDatabase.OPEN_READWRITE).use { db ->
                db.beginTransaction()
                try {
                    repeat(500) { index ->
                        db.insertWithOnConflict("tasks", null, ContentValues().apply {
                            put("id", "device-performance-$index")
                            put("title", "性能验证任务 $index")
                            put("due_date", selectedDay)
                            put("priority", if (index % 2 == 0) "high" else "low")
                            put("created_at", "2026-11-14T00:00:00Z")
                            put("updated_at", 0)
                            put("dirty", 0)
                        }, SQLiteDatabase.CONFLICT_REPLACE)
                    }
                    db.setTransactionSuccessful()
                } finally { db.endTransaction() }
            }
            context.sendBroadcast(Intent("com.qinghui.tasks.action.TASKS_CHANGED").setPackage(context.packageName))
            scenario.recreate()
            scenario.onActivity { activity = it }
            try {
                awaitNode {
                    val description = it.contentDescription?.toString().orEmpty()
                    description.startsWith(selectedDay) &&
                        (Regex("，(\\d+)项").find(description)?.groupValues?.get(1)?.toIntOrNull() ?: 0) >= 500
                }
            } catch (error: Exception) {
                val descriptions = nodes().mapNotNull { it.contentDescription?.toString()?.takeIf { value -> value.startsWith(selectedDay) }?.substringBefore("日程") }
                Log.i("QinghuiDevicePerformance", "seedRefresh package=${context.packageName} selected=$selectedDay visible=$descriptions")
                throw error
            }
            scenario.onActivity { it.window.addOnFrameMetricsAvailableListener(listener, Handler(thread.looper)) }
            listenerAdded = true
            val tabs = listOf(
                "tasks" to tab("任务"),
                "matrix" to tab("矩阵"),
                "calendar" to tab("日历"),
            )
            val latencies = mutableListOf<Double>()
            repeat(5) {
                tabs.forEach { (phaseName, point) ->
                    phase.set("tab-$phaseName")
                    val start = SystemClock.elapsedRealtimeNanos()
                    tap(point)
                    awaitNode { node ->
                        val text = node.text?.toString().orEmpty()
                        bounds(node).top < 350 && when (phaseName) {
                            "matrix" -> text == "矩阵"
                            "calendar" -> text.matches(Regex("\\d{4}年\\d{1,2}月"))
                            else -> text in setOf("今天", "日程", "收集箱", "清单")
                        }
                    }
                    latencies += (SystemClock.elapsedRealtimeNanos() - start) / 1_000_000.0
                }
            }
            phase.set("expand")
            val calendarPoint = tab("日历")
            repeat(3) {
                val day = bounds(awaitNode {
                    val description = it.contentDescription?.toString().orEmpty()
                    description.matches(Regex("\\d{4}-\\d{2}-\\d{2}.*")) &&
                        it.isVisibleToUser && bounds(it).top in 450..1_900
                })
                tap(PointF(day.exactCenterX(), day.top + 35f))
                SystemClock.sleep(450)
                automation.injectInputEvent(KeyEvent(KeyEvent.ACTION_DOWN, KeyEvent.KEYCODE_BACK), true)
                automation.injectInputEvent(KeyEvent(KeyEvent.ACTION_UP, KeyEvent.KEYCODE_BACK), true)
                SystemClock.sleep(250)
                tap(calendarPoint)
                SystemClock.sleep(250)
            }
            val sorted = latencies.sorted()
            Log.i("QinghuiDevicePerformance", "extraTasks=500 taps=${sorted.size} tapToAccessibleContentMs median=${sorted[sorted.size / 2]} max=${sorted.last()}")
            synchronized(frames) {
                frames.forEach { (name, samples) -> logFrameStats(name, samples) }
                logFrameStats("tabs", frames.filterKeys { it.startsWith("tab-") }.values.flatten())
            }
            assertTrue("Navigation must not stall for half a second", sorted.last() < 300)
        } finally {
            if (listenerAdded) scenario.onActivity { it.window.removeOnFrameMetricsAvailableListener(listener) }
            thread.quitSafely()
            SQLiteDatabase.openDatabase(context.getDatabasePath("qinghui_tasks.db").path, null, SQLiteDatabase.OPEN_READWRITE).use {
                it.delete("tasks", "id LIKE ?", arrayOf("device-performance-%"))
            }
            context.sendBroadcast(Intent("com.qinghui.tasks.action.TASKS_CHANGED").setPackage(context.packageName))
            scenario.close()
        }
    }
}

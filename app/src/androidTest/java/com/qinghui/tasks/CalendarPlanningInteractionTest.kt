package com.qinghui.tasks

import android.os.SystemClock
import android.view.InputDevice
import android.view.MotionEvent
import android.view.ViewConfiguration
import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SnackbarHostState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.test.ComposeTimeoutException
import androidx.compose.ui.test.SemanticsNodeInteraction
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.isDisplayed
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performSemanticsAction
import androidx.test.platform.app.InstrumentationRegistry
import androidx.test.ext.junit.runners.AndroidJUnit4
import com.qinghui.tasks.commands.TaskCommandCoordinator
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskDatabase
import com.qinghui.tasks.data.TaskRepository
import com.qinghui.tasks.data.TaskWorkspace
import com.qinghui.tasks.design.QhCalendarAgenda
import com.qinghui.tasks.design.QhSnackbarHost
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import java.time.LocalDate
import java.util.UUID

@RunWith(AndroidJUnit4::class)
class CalendarPlanningInteractionTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @Test
    fun weekDragSnapsPreservesDurationAndUndoPreservesOtherEdits() {
        val monday = reviewWeekStart(LocalDate.now()).minusWeeks(2)
        val task = Task(id = "drag", title = "周视图排期验收", dueDate = monday.toString(),
            endDate = monday.plusDays(1).toString(), deadlineDate = monday.toString())
        val dbName = "calendar-planning-${UUID.randomUUID()}.db"
        val context = compose.activity.applicationContext
        val repository = TaskRepository(context, dbName)
        val commands = TaskCommandCoordinator(context, repository)
        val generation = TaskWorkspace.generation.value
        val snackbar = SnackbarHostState()
        try {
            runBlocking { repository.save(task) }
            TaskDatabase(context, dbName).use { db ->
                compose.setContent {
                    TestTheme {
                        var current by remember { mutableStateOf(listOf(task)) }
                        val scheduling = rememberCalendarScheduling(commands, generation, snackbar, current, emptyList()) {
                            current = repository.all()
                        }
                        Scaffold(snackbarHost = { QhSnackbarHost(snackbar) }) { padding ->
                            QhCalendarAgenda(
                                selectedDate = monday.toString(), mode = CalendarViewMode.Week,
                                tasks = current, onSelectDate = {}, onSwipeRange = {},
                                onTaskClick = {}, onAddSlot = { _, _ -> },
                                modifier = Modifier.fillMaxSize().padding(padding), scheduling = scheduling,
                                unscheduled = current.filter { it.scheduleTime.isBlank() },
                            )
                            CalendarSchedulingDialogs(scheduling)
                        }
                    }
                }
                compose.onNodeWithText("待安排").performClick()
                val card = compose.onNodeWithTag("waiting-task-${task.id}")
                val slot = compose.onNodeWithTag("agenda-slot-${monday.plusDays(1)}-09")
                revealSlot(slot)
                val screenOffset = compose.runOnUiThread {
                    val decor = compose.activity.window.decorView
                    val screen = IntArray(2).also(decor::getLocationOnScreen)
                    val window = IntArray(2).also(decor::getLocationInWindow)
                    Offset((screen[0] - window[0]).toFloat(), (screen[1] - window[1]).toFloat())
                }
                val source = card.fetchSemanticsNode().boundsInWindow.center + screenOffset
                val target = slot.fetchSemanticsNode().boundsInWindow
                val destination = Offset(target.center.x, target.top + target.height * 0.28f) + screenOffset
                dragThroughAndroid(source, destination)
                compose.waitUntil(8_000) { db.byId(task.id)?.dueTime?.isNotBlank() == true }
                val scheduled = requireNotNull(db.byId(task.id))
                assertEquals("09:15", scheduled.dueTime)
                assertEquals(monday.plusDays(1).toString(), scheduled.dueDate)
                assertEquals(monday.plusDays(2).toString(), scheduled.endDate)
                assertEquals("09:45", scheduled.endTime)
                assertEquals(task.deadlineDate, scheduled.deadlineDate)
                val undo = compose.onNode(hasText("撤销") and hasClickAction())
                val expectedMessage = "已安排「${task.title}」"
                var lastSnackbar: String? = null
                try {
                    compose.waitUntil(8_000) {
                        val visual = snackbar.currentSnackbarData?.visuals ?: return@waitUntil false
                        lastSnackbar = "${visual.message} [${visual.actionLabel}]"
                        visual.message == expectedMessage && visual.actionLabel == "撤销" && undo.isDisplayed()
                    }
                } catch (timeout: ComposeTimeoutException) {
                    throw AssertionError("排期已写入，但未见可撤销反馈。最后一次提示：$lastSnackbar", timeout)
                }
                db.save(scheduled.copy(note = "排期后新增备注"))
                undo.performClick()
                compose.waitUntil(8_000) { db.byId(task.id)?.dueTime == "" }
                assertEquals(task.dueDate, db.byId(task.id)?.dueDate)
                assertEquals("排期后新增备注", db.byId(task.id)?.note)
            }
        } finally {
            runBlocking { repository.close() }
            context.deleteDatabase(dbName)
        }
    }

    private fun revealSlot(slot: SemanticsNodeInteraction) {
        // The week timeline nests the date columns in a horizontal scroller, so
        // performScrollTo() only reaches that inner scroller. Drive the vertical one by semantics.
        val timeline = compose.onNodeWithTag("agenda-timeline")
        val viewport = timeline.fetchSemanticsNode()
        val slotNode = slot.fetchSemanticsNode()
        val slotCenter = slotNode.positionInRoot.y + slotNode.size.height / 2f
        val viewportCenter = viewport.positionInRoot.y + viewport.size.height / 2f
        timeline.performSemanticsAction(SemanticsActions.ScrollBy) { it(0f, slotCenter - viewportCenter) }
        compose.waitForIdle()
        check(slot.fetchSemanticsNode().boundsInWindow.height > 0f) {
            "无法把 09:00 时段滚动到可见区域"
        }
    }

    private fun dragThroughAndroid(start: Offset, end: Offset) {
        val instrumentation = InstrumentationRegistry.getInstrumentation()
        val down = SystemClock.uptimeMillis()
        fun send(action: Int, point: Offset) {
            val event = MotionEvent.obtain(down, SystemClock.uptimeMillis(), action, point.x, point.y, 0)
            event.source = InputDevice.SOURCE_TOUCHSCREEN
            try {
                instrumentation.sendPointerSync(event)
            } finally {
                event.recycle()
            }
        }
        send(MotionEvent.ACTION_DOWN, start)
        val longPress = ViewConfiguration.getLongPressTimeout().toLong() + 200
        compose.mainClock.advanceTimeBy(longPress)
        SystemClock.sleep(longPress)
        for (step in 1..8) {
            send(MotionEvent.ACTION_MOVE, start + (end - start) * (step / 8f))
            SystemClock.sleep(24)
        }
        send(MotionEvent.ACTION_UP, end)
    }
}

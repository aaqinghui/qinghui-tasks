package com.qinghui.tasks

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
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTouchInput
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
        try {
            runBlocking { repository.save(task) }
            TaskDatabase(context, dbName).use { db ->
                compose.setContent {
                    TestTheme {
                        var current by remember { mutableStateOf(listOf(task)) }
                        val snackbar = remember { SnackbarHostState() }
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
                val source = card.fetchSemanticsNode().boundsInRoot.topLeft
                val slot = compose.onNodeWithTag("agenda-slot-${monday.plusDays(1)}-09")
                slot.performScrollTo()
                val target = slot.fetchSemanticsNode().boundsInRoot
                card.performTouchInput { down(center); advanceEventTime(750) }
                Thread.sleep(650)
                card.performTouchInput {
                    moveTo(Offset(target.center.x - source.x, target.top + target.height * 0.28f - source.y), 80)
                    up()
                }
                compose.waitUntil(8_000) { db.byId(task.id)?.dueTime == "09:15" }
                val scheduled = requireNotNull(db.byId(task.id))
                assertEquals(monday.plusDays(1).toString(), scheduled.dueDate)
                assertEquals(monday.plusDays(2).toString(), scheduled.endDate)
                assertEquals("09:45", scheduled.endTime)
                assertEquals(task.deadlineDate, scheduled.deadlineDate)
                db.save(scheduled.copy(note = "排期后新增备注"))
                compose.onNodeWithText("撤销").performClick()
                compose.waitUntil(8_000) { db.byId(task.id)?.dueTime == "" }
                assertEquals(task.dueDate, db.byId(task.id)?.dueDate)
                assertEquals("排期后新增备注", db.byId(task.id)?.note)
            }
        } finally {
            runBlocking { repository.close() }
            context.deleteDatabase(dbName)
        }
    }
}

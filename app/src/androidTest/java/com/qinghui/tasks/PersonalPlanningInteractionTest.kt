package com.qinghui.tasks

import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.test.ext.junit.runners.AndroidJUnit4
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskDatabase
import com.qinghui.tasks.data.TaskEvents
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import java.time.LocalDate
import java.util.UUID

@RunWith(AndroidJUnit4::class)
class PersonalPlanningInteractionTest {
    @get:Rule val compose = createAndroidComposeRule<MainActivity>()

    @Test
    fun todayArrangesAndDeduplicatesTasksAndDeadlineIsIndependent() {
        val context = compose.activity.applicationContext
        val first = Task(id = UUID.randomUUID().toString(), title = "安排验收甲")
        val second = Task(id = UUID.randomUUID().toString(), title = "安排验收乙", dueDate = Task.today())
        TaskDatabase(context).use { database ->
            try {
                database.upsertAll(listOf(first, second))
                TaskEvents.notifyChanged(context)
                compose.onNodeWithTag("nav-Tasks").performClick()
                compose.onNodeWithContentDescription("打开清单导航").performClick()
                compose.onAllNodesWithText("今天", substring = true).fetchSemanticsNodes()
                compose.onNodeWithText("今天", useUnmergedTree = true).performClick()
                compose.onNodeWithText("安排今天").performClick()
                compose.onNodeWithTag("day-plan-pick-${first.id}").performClick()
                compose.onNodeWithTag("day-plan-pick-${second.id}").performClick()
                compose.onNodeWithTag("day-plan-save").performClick()
                compose.waitUntil(8_000) { compose.onAllNodesWithText(first.title).fetchSemanticsNodes().size == 1 }
                compose.onAllNodesWithText(second.title).assertCountEquals(1)
                compose.onNodeWithText(first.title).performClick()
                compose.onNodeWithText("截止日").performClick()
                compose.onNodeWithText("选择截止日").assertIsDisplayed()
                compose.onNodeWithText("完成").performClick()
                compose.onNodeWithTag("editor-save-task").performClick()
                compose.waitUntil(8_000) { database.byId(first.id)?.deadlineDate == LocalDate.now().toString() }
                assertEquals("", database.byId(first.id)?.dueDate)
            } finally {
                database.delete(first.id)
                database.delete(second.id)
                TaskEvents.notifyChanged(context)
            }
        }
    }
}

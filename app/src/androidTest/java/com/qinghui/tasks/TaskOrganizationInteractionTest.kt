package com.qinghui.tasks

import android.view.KeyEvent
import androidx.activity.ComponentActivity
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SnackbarHostState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.input.key.Key
import androidx.compose.foundation.layout.padding
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.assert
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.longClick
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performKeyInput
import androidx.compose.ui.test.pressKey
import androidx.compose.ui.test.performTouchInput
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.qinghui.tasks.commands.TaskCommandCoordinator
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskDatabase
import com.qinghui.tasks.data.TaskProject
import com.qinghui.tasks.data.TaskRepository
import com.qinghui.tasks.data.TaskWorkspace
import com.qinghui.tasks.design.QhSnackbarHost
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import java.time.LocalDate
import java.util.UUID

@RunWith(AndroidJUnit4::class)
class TaskOrganizationInteractionTest {
    @get:Rule
    val compose = createAndroidComposeRule<ComponentActivity>()

    @Test
    fun taskMenuSelectsStableRowsReschedulesMovesAndUndoes() {
        val day = LocalDate.now().minusDays(2)
        val source = TaskProject("source", "来源清单", "#5479D4")
        val first = Task(
            id = "task-first", title = "整理甲", projectId = source.id,
            dueDate = day.toString(), endDate = day.plusDays(1).toString(), dirty = false, serverVersion = 4,
        )
        val second = Task(id = "task-second", title = "整理乙", projectId = source.id)
        val name = "organization-${UUID.randomUUID()}.db"
        val context = compose.activity.applicationContext
        val repository = TaskRepository(context, name)
        val reader = TaskDatabase(context, name)
        val projects = TaskProject.defaultProjects + source
        var quickActions = 0
        try {
            runBlocking { repository.upsertAll(listOf(first, second)) }
            val commands = TaskCommandCoordinator(context, repository)
            val workspace = TaskWorkspace.generation.value
            compose.setContent {
                TestTheme {
                    var tasks by remember { mutableStateOf(listOf(first, second)) }
                    var sort by remember { mutableStateOf(TaskSortMode.Manual) }
                    var showSort by remember { mutableStateOf(false) }
                    val snackbar = remember { SnackbarHostState() }
                    val state = rememberTaskOrganizationState(commands, snackbar, workspace) { tasks = repository.all() }
                    BackHandler(state.selecting, onBack = state::exit)
                    Scaffold(
                        bottomBar = { if (state.selecting) TaskOrganizationActions(state) },
                        snackbarHost = { QhSnackbarHost(snackbar) },
                    ) { padding ->
                        Column(Modifier.fillMaxSize().padding(padding)) {
                            if (state.selecting) {
                                TaskOrganizationHeader(state.selected.size, state::exit)
                            } else {
                                TaskPageHeader(
                                    currentTab = TaskTab.Lists, title = "来源清单", pendingCount = tasks.size,
                                    filterSummary = "", filterActive = false, query = "", searchOpen = false,
                                    sortMode = sort,
                                    onOpenDrawer = {}, onOpenFilter = {}, onToggleSearch = {},
                                    onQueryChange = {}, onShowSort = { showSort = true }, onStartSelection = state::start,
                                )
                            }
                            TaskPageContent(
                                currentTab = TaskTab.Lists, currentTasks = tasks,
                                overdueTasks = emptyList(), selectedDate = Task.today(),
                                categories = emptyList(), projects = projects, kanbanStatuses = emptyList(),
                                query = "", completedMode = CompletedTasksMode.Show,
                                onTaskToggle = { error("多选不应切换完成状态") },
                                onTaskEdit = { error("多选不应打开任务") },
                                onTaskQuickActions = { quickActions++ },
                                onSkipOccurrence = {}, onMoveOverdue = { _, _ -> },
                                organization = state, modifier = Modifier.weight(1f),
                            )
                        }
                    }
                    if (showSort) {
                        TaskSortDialog(
                            selected = sort,
                            allowManual = true,
                            onSelect = { sort = it },
                            onDismiss = { showSort = false },
                        )
                    }
                    TaskOrganizationDialogs(state, tasks, projects)
                }
            }

            compose.onNodeWithText(first.title).performTouchInput { longClick() }
            compose.runOnIdle { assertEquals(1, quickActions) }
            InstrumentationRegistry.getInstrumentation().sendKeyDownUpSync(KeyEvent.KEYCODE_TAB)
            compose.onNodeWithContentDescription("更多操作").performClick()
            compose.onNodeWithText("筛选").assertIsFocused().performKeyInput { pressKey(Key.DirectionDown) }
            compose.onNodeWithText("多选任务").assertIsFocused().performKeyInput { pressKey(Key.DirectionDown) }
            compose.onNodeWithText("排序方式").assertIsFocused().assert(hasText("手动")).performClick()
            compose.onNodeWithText("手动排序").assertIsFocused()
            compose.onNodeWithText("优先级").performClick()
            compose.onNodeWithContentDescription("更多操作").performClick()
            compose.onNodeWithText("排序方式").assert(hasText("优先级"))
            compose.onNodeWithText("多选任务").performClick()
            compose.onNodeWithContentDescription("退出多选").assertIsFocused()
            compose.onNodeWithText("已选 0 项").assertIsDisplayed()
            compose.onNodeWithText("改期").assertIsNotEnabled()
            compose.onNodeWithText(first.title).performClick()
            compose.onNodeWithContentDescription("选择：${second.title}").performClick()
            compose.onNodeWithText("已选 2 项").assertIsDisplayed()
            compose.onNodeWithText("改期").performClick()
            compose.onNodeWithText("批量改期").assertIsDisplayed()
            compose.onNodeWithText("完成").performClick()
            compose.waitUntil(8_000) { reader.byId(first.id)?.dueDate == Task.today() }
            compose.onNodeWithText("已改期 2 项任务").assertIsDisplayed()
            assertEquals(LocalDate.now().plusDays(1).toString(), reader.byId(first.id)?.endDate)
            assertEquals(4L, reader.byId(first.id)?.serverVersion)
            compose.onNodeWithText("撤销").performClick()
            compose.waitUntil(8_000) { reader.byId(first.id)?.dueDate == day.toString() }
            assertEquals("", reader.byId(second.id)?.dueDate)

            startSelection()
            compose.onNodeWithText(first.title).performClick()
            compose.onNodeWithText("移动清单").performClick()
            compose.onNodeWithText("移动到清单").assertIsDisplayed()
            compose.onNodeWithText("收集箱").performClick()
            compose.waitUntil(8_000) { reader.byId(first.id)?.projectId == "inbox" }
            compose.onNodeWithText("已移动 1 项任务").assertIsDisplayed()
            assertEquals(source.id, reader.byId(second.id)?.projectId)

            startSelection()
            compose.onNodeWithText(second.title).performClick()
            compose.runOnUiThread { compose.activity.onBackPressedDispatcher.onBackPressed() }
            compose.onNodeWithText("已选 1 项").assertDoesNotExist()
            compose.onNodeWithContentDescription("更多操作").assertIsDisplayed()
        } finally {
            reader.close()
            runBlocking { repository.close() }
            context.deleteDatabase(name)
        }
    }

    private fun startSelection() {
        compose.onNodeWithContentDescription("更多操作").performClick()
        compose.onNodeWithText("多选任务").performClick()
    }
}

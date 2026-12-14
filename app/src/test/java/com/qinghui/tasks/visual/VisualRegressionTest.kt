package com.qinghui.tasks.visual

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.runtime.Composable
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.printToString
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import androidx.compose.runtime.CompositionLocalProvider
import androidx.test.ext.junit.runners.AndroidJUnit4
import com.github.takahirom.roborazzi.captureRoboImage
import com.qinghui.tasks.AppTextSize
import com.qinghui.tasks.CalendarDisplaySettings
import com.qinghui.tasks.CompletedTasksMode
import com.qinghui.tasks.MatrixBoard
import com.qinghui.tasks.QinghuiTheme
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.TaskPageContent
import com.qinghui.tasks.TaskTab
import com.qinghui.tasks.ThemeMode
import com.qinghui.tasks.ThemePalette
import com.qinghui.tasks.data.TaskCategory
import com.qinghui.tasks.data.TaskKanbanStatus
import com.qinghui.tasks.data.TaskPriority
import com.qinghui.tasks.data.TaskProject
import com.qinghui.tasks.design.QhCalendarMonthGrid
import com.qinghui.tasks.design.QhScrim
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.io.File
import java.time.LocalDate
import java.time.YearMonth

@RunWith(AndroidJUnit4::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "w390dp-h844dp-xxhdpi")
class VisualRegressionTest {
    @get:Rule
    val compose = createComposeRule()

    // Task rows and matrix cards label dates relative to the device clock.
    // The golden asserts "today", while the separate month grid uses a fixed date.
    private val today = Task.today()
    private val tasks = listOf(
        Task(
            id = "visual-a",
            title = "整理本周项目计划",
            note = "把项目拆成三步",
            dueDate = today,
            priority = TaskPriority.HIGH,
            projectId = "inbox",
            updatedAt = 30L,
        ),
        Task(
            id = "visual-b",
            title = "回复设计评审",
            projectId = "inbox",
            completed = true,
            completedAt = 20L,
            updatedAt = 20L,
        ),
        Task(
            id = "visual-c",
            title = "买咖啡豆",
            projectId = "inbox",
            pinned = true,
            updatedAt = 10L,
        ),
    )

    @Test
    fun taskPageLight() {
        compose.setContent {
            VisualTheme(dark = false) {
                TaskPageContent(
                    currentTab = TaskTab.Inbox,
                    currentTasks = tasks,
                    overdueTasks = emptyList(),
                    selectedDate = today,
                    categories = TaskCategory.defaultCategories,
                    projects = TaskProject.defaultProjects,
                    kanbanStatuses = TaskKanbanStatus.defaultStatuses,
                    query = "",
                    completedMode = CompletedTasksMode.Show,
                    onTaskToggle = {},
                    onTaskEdit = {},
                    onTaskQuickActions = {},
                    onSkipOccurrence = {},
                    onMoveOverdue = { _, _ -> },
                    modifier = Modifier.fillMaxSize(),
                    onManualReorder = {},
                )
            }
        }
        capture("task-page-inbox-light")
        semantics("task-page-inbox-light")
    }

    @Test
    fun taskPageDark() {
        compose.setContent {
            VisualTheme(dark = true) {
                TaskPageContent(
                    currentTab = TaskTab.Inbox,
                    currentTasks = tasks,
                    overdueTasks = emptyList(),
                    selectedDate = today,
                    categories = TaskCategory.defaultCategories,
                    projects = TaskProject.defaultProjects,
                    kanbanStatuses = TaskKanbanStatus.defaultStatuses,
                    query = "",
                    completedMode = CompletedTasksMode.Show,
                    onTaskToggle = {},
                    onTaskEdit = {},
                    onTaskQuickActions = {},
                    onSkipOccurrence = {},
                    onMoveOverdue = { _, _ -> },
                    modifier = Modifier.fillMaxSize(),
                    onManualReorder = {},
                )
            }
        }
        capture("task-page-inbox-dark")
    }

    @Test
    fun matrixLight() {
        compose.setContent {
            VisualTheme(dark = false) {
                MatrixBoard(tasks, "visual", {}, Modifier.fillMaxSize())
            }
        }
        capture("matrix-light")
        semantics("matrix-light")
    }

    @Test
    fun matrixDark() {
        compose.setContent {
            VisualTheme(dark = true) {
                MatrixBoard(tasks, "visual", {}, Modifier.fillMaxSize())
            }
        }
        capture("matrix-dark")
    }

    @Test
    fun taskPageFont200() {
        compose.setContent {
            VisualTheme(dark = false, fontScale = 2f) {
                TaskPageContent(
                    currentTab = TaskTab.Inbox,
                    currentTasks = tasks,
                    overdueTasks = emptyList(),
                    selectedDate = today,
                    categories = TaskCategory.defaultCategories,
                    projects = TaskProject.defaultProjects,
                    kanbanStatuses = TaskKanbanStatus.defaultStatuses,
                    query = "",
                    completedMode = CompletedTasksMode.Show,
                    onTaskToggle = {},
                    onTaskEdit = {},
                    onTaskQuickActions = {},
                    onSkipOccurrence = {},
                    onMoveOverdue = { _, _ -> },
                    modifier = Modifier.fillMaxSize(),
                    onManualReorder = {},
                )
            }
        }
        capture("task-page-font200")
        semantics("task-page-font200")
    }

    @Test
    fun taskPageLongText() {
        val longTasks = listOf(
            Task(
                id = "visual-long",
                title = "把本周所有项目的设计评审、开发排期和发布检查整理成一份可以逐项勾选的清单",
                note = "这是一段很长的描述，用来检查窄屏下标题和描述是否会挤压标签、复选框和拖动区域",
                dueDate = today,
                priority = TaskPriority.HIGH,
                projectId = "inbox",
                updatedAt = 30L,
            ),
            tasks[1],
        )
        compose.setContent {
            VisualTheme(dark = false) {
                TaskPageContent(
                    currentTab = TaskTab.Inbox,
                    currentTasks = longTasks,
                    overdueTasks = emptyList(),
                    selectedDate = today,
                    categories = TaskCategory.defaultCategories,
                    projects = TaskProject.defaultProjects,
                    kanbanStatuses = TaskKanbanStatus.defaultStatuses,
                    query = "",
                    completedMode = CompletedTasksMode.Show,
                    onTaskToggle = {},
                    onTaskEdit = {},
                    onTaskQuickActions = {},
                    onSkipOccurrence = {},
                    onMoveOverdue = { _, _ -> },
                    modifier = Modifier.fillMaxSize(),
                    onManualReorder = {},
                )
            }
        }
        capture("task-page-long-text")
    }

    @Test
    fun calendarMonthLight() {
        val month = YearMonth.of(2026, 12)
        val tasksByDate = mapOf(
            LocalDate.of(2026, 12, 11) to tasks.take(2),
            LocalDate.of(2026, 12, 18) to tasks.drop(2),
        )
        compose.setContent {
            VisualTheme(dark = false) {
                QhCalendarMonthGrid(
                    month = month,
                    selectedDate = "2026-12-11",
                    tasksByDate = tasksByDate,
                    categories = TaskCategory.defaultCategories,
                    schedule = true,
                    display = CalendarDisplaySettings(),
                    expansion = remember { mutableFloatStateOf(1f) },
                    headingHeight = 44.dp,
                    rowHeight = 96.dp,
                    onDateSelect = {},
                    modifier = Modifier.fillMaxSize(),
                )
            }
        }
        capture("calendar-month-light")
    }

    @Test
    fun scrimLight() {
        compose.setContent {
            VisualTheme(dark = false) {
                Box(Modifier.fillMaxSize().background(Color.White)) {
                    QhScrim(alpha = 0.32f, modifier = Modifier.fillMaxSize())
                }
            }
        }
        compose.mainClock.advanceTimeBy(500)
        capture("scrim-light")
    }

    private fun semantics(scene: String) {
        VisualSignature.checkSemantics(scene, compose.onRoot(useUnmergedTree = true).printToString())
    }

    private fun capture(scene: String) {
        System.setProperty("roborazzi.test.record", "true")
        val output = File("build/visual/actual/$scene.png").apply { parentFile?.mkdirs() }
        compose.onRoot().captureRoboImage(output.path)
        VisualSignature.check(scene, output)
    }
}

@Composable
private fun VisualTheme(dark: Boolean, fontScale: Float = 1f, content: @Composable () -> Unit) {
    QinghuiTheme(
        themeMode = if (dark) ThemeMode.Dark else ThemeMode.Light,
        palette = ThemePalette.Qinghui,
        textSize = AppTextSize.Standard,
        dynamicColor = false,
        preview = true,
    ) {
        CompositionLocalProvider(LocalDensity provides Density(LocalDensity.current.density, fontScale)) {
            Surface(Modifier.fillMaxSize(), color = MaterialTheme.colorScheme.background, content = content)
        }
    }
}

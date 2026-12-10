package com.qinghui.tasks

import android.accessibilityservice.AccessibilityServiceInfo
import android.graphics.Rect
import android.os.SystemClock
import android.view.InputDevice
import android.view.KeyEvent
import android.view.MotionEvent
import android.view.accessibility.AccessibilityWindowInfo
import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.ScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.layout.layout
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.test.isDisplayed
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskBackupPayload
import com.qinghui.tasks.data.TaskCategory
import com.qinghui.tasks.data.TaskChecklistItems
import com.qinghui.tasks.data.TaskPriority
import com.qinghui.tasks.data.TaskProject
import com.qinghui.tasks.data.TaskTagIds
import com.qinghui.tasks.design.QhBottomBar
import com.qinghui.tasks.design.QhBottomBarItem
import com.qinghui.tasks.design.QhBackupMergeDialog
import com.qinghui.tasks.design.QhButton
import com.qinghui.tasks.design.QhCalendarAgenda
import com.qinghui.tasks.design.QhCalendarMonthPage
import com.qinghui.tasks.design.QhCalendarMonthPager
import com.qinghui.tasks.design.QhCalendarPageHeader
import com.qinghui.tasks.design.QhCalendarSelectedDayTasks
import com.qinghui.tasks.design.QhCalendarYearView
import com.qinghui.tasks.design.QhChip
import com.qinghui.tasks.design.QhConfirmDialog
import com.qinghui.tasks.design.QhDatePickerDialog
import com.qinghui.tasks.design.QhDateShortcut
import com.qinghui.tasks.design.QhEditCategoryDialog
import com.qinghui.tasks.design.QhIcon
import com.qinghui.tasks.design.QhIconButton
import com.qinghui.tasks.design.QhIcons
import com.qinghui.tasks.design.QhMatrixQuadrant
import com.qinghui.tasks.design.QhMatrixSection
import com.qinghui.tasks.design.QhMenu
import com.qinghui.tasks.design.QhMenuOption
import com.qinghui.tasks.design.QhMenuSection
import com.qinghui.tasks.design.QhNewProjectDialog
import com.qinghui.tasks.design.QhIcons as Icons
import com.qinghui.tasks.design.QhOutlinedTextField
import com.qinghui.tasks.design.QhRadioButton
import com.qinghui.tasks.design.QhS3Settings
import com.qinghui.tasks.design.QhSwitch
import com.qinghui.tasks.design.QhSpacing
import com.qinghui.tasks.design.QhSyncConflictDialog
import com.qinghui.tasks.design.QhSyncServerSettings
import com.qinghui.tasks.design.QhSyncSettings
import com.qinghui.tasks.design.QhTagNameDialog
import com.qinghui.tasks.design.QhTaskCheckbox
import com.qinghui.tasks.design.QhTaskRow
import com.qinghui.tasks.design.QhTimePickerDialog
import com.qinghui.tasks.design.QhWheelPicker
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import kotlin.math.abs
import java.io.File
import java.time.YearMonth
import java.time.LocalDate
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.Density
import androidx.compose.ui.graphics.Color
import androidx.compose.foundation.layout.width

@RunWith(AndroidJUnit4::class)
class InteractionRegressionTest {
    @get:Rule
    val compose = createAndroidComposeRule<ComponentActivity>()

    @Test
    fun matrixHasNoToggleAndEveryPartOfTaskOpensDetails() {
        val task = Task(id = "matrix-test", title = "测试任务", dueDate = Task.today(), priority = TaskPriority.LOW)
        var opened = 0
        compose.setContent {
            TestTheme {
                MatrixBoard(listOf(task), "test", { opened++ }, Modifier.fillMaxSize())
            }
        }
        compose.onAllNodes(isToggleable()).assertCountEquals(0)
        val card = compose.onNodeWithTag("matrix-task-matrix-test")
        card.performTouchInput { click(Offset(8f, height / 2f)) }
        compose.runOnIdle { assertEquals(1, opened); assertFalse(task.completed) }
        card.performClick()
        compose.runOnIdle { assertEquals(2, opened) }
        val title = compose.onNodeWithText("测试任务", useUnmergedTree = true).fetchSemanticsNode().boundsInRoot
        val bounds = card.fetchSemanticsNode().boundsInRoot
        assertTrue("Task text must start in the left half of its card", title.left < bounds.center.x)
    }

    @Test
    fun quickAddIsAttachedToKeyboardForTitleAndDescription() {
        val automation = InstrumentationRegistry.getInstrumentation().uiAutomation
        automation.serviceInfo = automation.serviceInfo.apply {
            flags = flags or AccessibilityServiceInfo.FLAG_RETRIEVE_INTERACTIVE_WINDOWS
        }
        compose.setContent {
            TestTheme {
                var title by remember { mutableStateOf("") }
                QuickAddDialog(
                    title = title,
                    saving = false,
                    defaultDate = Task.today(),
                    projects = TaskProject.defaultProjects,
                    categories = emptyList<TaskCategory>(),
                    defaultProjectId = "inbox",
                    defaultCategoryId = "life",
                    defaultTagIdsJson = "",
                    onTitleChange = { title = it },
                    onDismiss = {},
                    onProjectTagsChanged = { _, _ -> },
                    onQuickAdd = {},
                    onMore = {},
                )
            }
        }
        fun keyboardTop(): Int? = automation.windows
            .firstOrNull { it.type == AccessibilityWindowInfo.TYPE_INPUT_METHOD }
            ?.let { Rect().apply(it::getBoundsInScreen).top }

        fun assertAttached(tag: String) {
            compose.onNodeWithTag(tag).performClick()
            compose.waitUntil(8_000) { keyboardTop() != null }
            // IME settles outside Compose's test clock.
            compose.waitUntil(8_000) {
                val top = keyboardTop() ?: return@waitUntil false
                abs(compose.onNodeWithTag("quick-add-sheet").fetchSemanticsNode().boundsInRoot.bottom - top) <= 3
            }
        }
        assertAttached("quick-add-title")
        assertAttached("quick-add-description")
        compose.onNodeWithTag("quick-add-description").performTextInput("多行描述\n第二行\n第三行")
        assertAttached("quick-add-description")
        assertAttached("quick-add-title")
    }

    @Test
    fun quickAddTimeRangeTabWritesStartAndEndFields() {
        var title by mutableStateOf("范围任务")
        var draft: QuickAddDraft? = null
        compose.setContent {
            TestTheme {
                QuickAddDialog(
                    title = title,
                    saving = false,
                    defaultDate = "",
                    projects = TaskProject.defaultProjects,
                    categories = emptyList<TaskCategory>(),
                    defaultProjectId = "inbox",
                    defaultCategoryId = "life",
                    defaultTagIdsJson = "",
                    onTitleChange = { title = it },
                    onDismiss = {},
                    onProjectTagsChanged = { _, _ -> },
                    onQuickAdd = { draft = it },
                    onMore = {},
                )
            }
        }

        compose.onNodeWithTag("quick-add-schedule").performClick()
        compose.onNodeWithTag("quick-date-time-sheet").assertIsDisplayed()
        compose.onNodeWithTag("quick-time-range-tab").performClick()
        compose.onNodeWithContentDescription("完成日期时间设置").performClick()
        compose.onNodeWithText("今天, 09:00-10:00").assertIsDisplayed()
        compose.onNodeWithText("添加任务").performClick()
        compose.runOnIdle {
            val saved = draft
            assertNotNull(saved)
            assertEquals(Task.today(), saved!!.dueDate)
            assertEquals("09:00", saved.dueTime)
            assertEquals(saved.dueDate, saved.endDate)
            assertEquals("10:00", saved.endTime)
        }
    }

    @Test
    fun quickAddChecklistIsSavedWithTheTask() {
        var title by mutableStateOf("待办任务")
        var draft: QuickAddDraft? = null
        compose.setContent {
            TestTheme {
                QuickAddDialog(
                    title = title,
                    saving = false,
                    defaultDate = "",
                    projects = TaskProject.defaultProjects,
                    categories = emptyList<TaskCategory>(),
                    defaultProjectId = "inbox",
                    defaultCategoryId = "life",
                    defaultTagIdsJson = "",
                    onTitleChange = { title = it },
                    onDismiss = {},
                    onProjectTagsChanged = { _, _ -> },
                    onQuickAdd = { draft = it },
                    onMore = {},
                )
            }
        }

        compose.onNodeWithTag("quick-add-tags").performClick()
        compose.onNodeWithText("＋ 新建标签").performClick()
        compose.onNodeWithText("新建标签").assertIsDisplayed()
        compose.onNodeWithText("取消").performClick()
        compose.onNodeWithTag("quick-add-checklist").performClick()
        compose.onNodeWithTag("quick-checklist-sheet").assertIsDisplayed()
        compose.onNodeWithTag("quick-checklist-add").performClick()
        compose.onNode(hasSetTextAction() and hasAnyAncestor(hasTestTag("quick-checklist-sheet")))
            .performTextInput("准备材料")
        compose.onNodeWithContentDescription("完成待办编辑").performClick()
        compose.onNodeWithTag("quick-checklist-sheet").assertDoesNotExist()
        compose.onNodeWithText("添加任务").assertIsEnabled().performClick()
        compose.runOnIdle {
            val saved = draft
            assertNotNull(saved)
            val items = TaskChecklistItems.decode(saved!!.checklistItemsJson)
            assertEquals(listOf("准备材料"), items.map { it.title })
        }
    }

    @Test
    fun taskEditorAddsChecklistInlineBelowDescription() {
        compose.setContent {
            TestTheme {
                QhTaskEditor(
                    initialTask = Task(id = "editor-test", title = "编辑测试", note = "描述"),
                    saving = false,
                    initialTitle = "",
                    initialNote = "",
                    categories = emptyList(),
                    kanbanStatuses = emptyList(),
                    projects = TaskProject.defaultProjects,
                    taskOptions = emptyList(),
                    defaultProjectId = "inbox",
                    defaultCategoryId = "life",
                    defaultTagIdsJson = "",
                    defaultPriority = TaskPriority.NONE,
                    defaultDueDate = "",
                    defaultDueTime = "",
                    defaultReminderTimesJson = "",
                    onDismiss = {},
                    onProjectTagsChanged = { _, _ -> },
                    onSave = {},
                    onDelete = {},
                )
            }
        }
        val project = compose.onNodeWithTag("editor-list-anchor")
        val priority = compose.onNodeWithTag("editor-priority-anchor")
        val menu = compose.onNodeWithTag("editor-header-menu")
        project.performClick()
        menu.assertIsDisplayed()
        priority.performClick()
        compose.onNodeWithText("高").assertIsDisplayed()
        priority.performClick()
        menu.assertDoesNotExist()
        project.performClick()
        project.performClick()
        menu.assertDoesNotExist()
        compose.onNodeWithTag("editor-add-checklist").assertHasClickAction().performClick()
        compose.onNodeWithTag("quick-checklist-sheet").assertIsDisplayed()
        compose.onNodeWithTag("quick-checklist-add").performClick()
        compose.onNodeWithText("待办事项").assertIsDisplayed()
    }

    @Test
    fun taskRowLongPressOpensQuickActionsWithoutEditing() {
        val task = Task(id = "quick-action-test", title = "长按任务", dueDate = Task.today())
        var quickActions = 0
        var edits = 0
        compose.setContent {
            TestTheme {
                QhTaskRow(
                    task = task,
                    categories = emptyList(),
                    projects = TaskProject.defaultProjects,
                    kanbanStatuses = emptyList(),
                    referenceDate = Task.today(),
                    onToggle = {},
                    onEdit = { edits++ },
                    onSkipInstance = null,
                    onQuickActions = { quickActions++ },
                )
            }
        }
        compose.onNodeWithText("长按任务").performTouchInput { longClick() }
        compose.runOnIdle {
            assertEquals(1, quickActions)
            assertEquals(0, edits)
        }
        compose.onNodeWithText("长按任务").performTouchInput { longClick() }
        compose.runOnIdle {
            assertEquals(2, quickActions)
            assertEquals(0, edits)
        }
        compose.onNodeWithText("长按任务").performClick()
        compose.runOnIdle { assertEquals(1, edits) }
    }

    @Test
    fun qhTaskRowKeepsCompletionAndRepeatSkipActions() {
        val task = Task(
            id = "repeat-row-test",
            title = "重复任务行",
            dueDate = Task.today(),
            repeatInstanceDate = Task.today(),
        )
        var toggles = 0
        var skips = 0
        compose.setContent {
            TestTheme {
                QhTaskRow(
                    task = task,
                    categories = emptyList(),
                    projects = TaskProject.defaultProjects,
                    kanbanStatuses = emptyList(),
                    referenceDate = Task.today(),
                    onToggle = { toggles++ },
                    onEdit = {},
                    onSkipInstance = { skips++ },
                )
            }
        }
        compose.onNodeWithContentDescription("完成：重复任务行").performClick()
        compose.runOnIdle { assertEquals(1, toggles) }
        compose.onNodeWithContentDescription("重复任务操作").performClick()
        compose.onNodeWithText("跳过本次").performClick()
        compose.runOnIdle { assertEquals(1, skips) }
    }

    @Test
    fun qhTaskRowKeepsExternalCalendarReadOnlyPresentation() {
        val task = Task(
            id = "external::gallery-event",
            title = "外部日程",
            dueDate = Task.today(),
            categoryId = "external",
            projectId = "external",
        )
        compose.setContent {
            TestTheme {
                QhTaskRow(
                    task = task,
                    categories = emptyList(),
                    projects = TaskProject.defaultProjects,
                    kanbanStatuses = emptyList(),
                    referenceDate = Task.today(),
                    onToggle = {},
                    onEdit = {},
                    onSkipInstance = null,
                )
            }
        }
        compose.onNodeWithContentDescription("外部日程").assertIsDisplayed()
        compose.onAllNodes(isToggleable()).assertCountEquals(0)
    }

    @Test
    fun qhIconButtonKeeps48DpTouchTarget() {
        compose.setContent {
            TestTheme {
                QhIconButton(onClick = {}) {
                    QhIcon(QhIcons.Filled.Menu, contentDescription = "菜单")
                }
            }
        }

        compose.onNodeWithContentDescription("菜单")
            .assertWidthIsAtLeast(48.dp)
            .assertHeightIsAtLeast(48.dp)
    }

    @Test
    fun qhButtonLoadingKeepsContentWidth() {
        compose.setContent {
            TestTheme {
                androidx.compose.foundation.layout.Column {
                    QhButton(onClick = {}, modifier = Modifier.testTag("button-normal")) {
                        Text("保存任务")
                    }
                    QhButton(
                        onClick = {},
                        modifier = Modifier.testTag("button-loading"),
                        loading = true,
                    ) {
                        Text("保存任务")
                    }
                }
            }
        }

        val normal = compose.onNodeWithTag("button-normal").fetchSemanticsNode().size.width
        val loading = compose.onNodeWithTag("button-loading").fetchSemanticsNode().size.width
        assertEquals(normal, loading)
    }

    @Test
    fun parityFixtureMapsSharedTasksAndRelativeDates() {
        val fixture = QhParityFixture.load(
            InstrumentationRegistry.getInstrumentation().targetContext,
            LocalDate.of(2026, 11, 17),
        )

        assertEquals(1, fixture.version)
        assertEquals(10, fixture.tasks.size)
        assertEquals(4, fixture.tasksForScreen("today").size)
        assertEquals(2, fixture.tasksForScreen("inbox").size)
        assertEquals(1, fixture.tasksForScreen("editor").size)
        assertEquals(5, fixture.tasksForScreen("calendar").size)
        assertEquals(4, fixture.tasksForScreen("matrix").size)

        val overdue = fixture.tasks.first { it.id == "golden_overdue" }
        assertEquals("2026-11-16", overdue.dueDate)
        assertEquals("finance", overdue.categoryId)
        assertEquals(TaskPriority.HIGH, overdue.priority)
        assertEquals(listOf("tag_week"), TaskTagIds.decode(overdue.tagIdsJson))

        val today = fixture.tasks.first { it.id == "golden_today" }
        assertEquals("18:00", today.dueTime)
        assertEquals("project_release", today.projectId)
        assertEquals("work", today.categoryId)
        assertEquals(2, TaskTagIds.decode(today.tagIdsJson).size)
        assertEquals(3, TaskChecklistItems.decode(today.checklistItemsJson).size)
        assertEquals("https://example.com/qh", today.url)

        val repeat = fixture.tasks.first { it.id == "golden_repeat" }
        assertTrue(repeat.repeatJson.contains("\"type\":\"weekly\""))
        val undated = fixture.tasks.first { it.id == "golden_matrix_normal" }
        assertEquals("", undated.dueDate)
    }

    @Test
    fun matrixQuadrantsKeepIndependentScrollPositions() {
        val leftTasks = (0 until 14).map {
            Task(id = "left-$it", title = "左任务 $it", dueDate = Task.today())
        }
        val rightTasks = (0 until 14).map {
            Task(id = "right-$it", title = "右任务 $it", dueDate = Task.today())
        }
        compose.setContent {
            TestTheme {
                Row(Modifier.fillMaxSize().height(520.dp)) {
                    QhMatrixQuadrant(
                        section = QhMatrixSection("左象限", Color.Red, Color(0xFFFFF1F0)),
                        tasks = leftTasks,
                        contentKey = "left",
                        onTaskClick = {},
                        modifier = Modifier.weight(1f),
                    )
                    QhMatrixQuadrant(
                        section = QhMatrixSection("右象限", Color.Blue, Color(0xFFEDF1FF)),
                        tasks = rightTasks,
                        contentKey = "right",
                        onTaskClick = {},
                        modifier = Modifier.weight(1f),
                    )
                }
            }
        }

        compose.onNodeWithTag("matrix-quadrant-左象限").performScrollToIndex(10)
        compose.onNodeWithText("左任务 10").assertIsDisplayed()
        compose.onNodeWithText("右任务 0").assertIsDisplayed()
    }

    @Test
    fun repeatSettingsAreReachableFromPrimaryEditor() {
        compose.setContent {
            TestTheme {
                QhTaskEditor(
                    initialTask = Task(id = "repeat-editor-test", title = "重复编辑", dueDate = "2026-11-14"),
                    saving = false,
                    initialTitle = "",
                    initialNote = "",
                    categories = emptyList(),
                    kanbanStatuses = emptyList(),
                    projects = TaskProject.defaultProjects,
                    taskOptions = emptyList(),
                    defaultProjectId = "inbox",
                    defaultCategoryId = "life",
                    defaultTagIdsJson = "",
                    defaultPriority = TaskPriority.NONE,
                    defaultDueDate = "",
                    defaultDueTime = "",
                    defaultReminderTimesJson = "",
                    onDismiss = {},
                    onProjectTagsChanged = { _, _ -> },
                    onSave = {},
                    onDelete = {},
                )
            }
        }
        compose.onNodeWithTag("editor-schedule").performClick()
        compose.onNodeWithTag("quick-date-repeat-row").performClick()
        compose.onNodeWithContentDescription("重复任务说明").performClick()
        compose.onNodeWithText("按日期动态生成，不会提前创建未来任务").assertIsDisplayed()
        compose.onNodeWithText("知道了").performClick()
        compose.onNodeWithText("每周").performClick()
        compose.onNodeWithText("重复间隔").assertIsDisplayed()
        compose.onNodeWithText("星期").assertIsDisplayed()
    }

    @Test
    fun taskEditorWarnsBeforeDiscardingUnsavedChanges() {
        var dismissed = 0
        compose.setContent {
            TestTheme {
                QhTaskEditor(
                    initialTask = Task(id = "discard-test", title = "原任务", dueDate = "2026-11-16"),
                    saving = false,
                    initialTitle = "",
                    initialNote = "",
                    categories = emptyList(),
                    kanbanStatuses = emptyList(),
                    projects = TaskProject.defaultProjects,
                    taskOptions = emptyList(),
                    defaultProjectId = "inbox",
                    defaultCategoryId = "life",
                    defaultTagIdsJson = "",
                    defaultPriority = TaskPriority.NONE,
                    defaultDueDate = "",
                    defaultDueTime = "",
                    defaultReminderTimesJson = "",
                    onDismiss = { dismissed++ },
                    onProjectTagsChanged = { _, _ -> },
                    onSave = {},
                    onDelete = {},
                )
            }
        }
        compose.onNodeWithTag("editor-title").performClick()
        compose.onNodeWithTag("editor-title").performTextReplacement("修改后的任务")
        compose.onNodeWithContentDescription("返回编辑").performClick()
        compose.onNodeWithText("放弃未保存的修改？").assertIsDisplayed()
        compose.onNodeWithText("继续编辑").performClick()
        compose.runOnIdle { assertEquals(0, dismissed) }
    }

    @Test
    fun handedOffQuickAddDraftSurvivesBackAndCannotBeDismissedWhileSaving() {
        var saving by mutableStateOf(true)
        var dismissed = 0
        compose.setContent {
            TestTheme {
                QhTaskEditor(
                    initialTask = null,
                    saving = saving,
                    initialTitle = "转入详情的任务",
                    initialNote = "未保存说明",
                    categories = emptyList(),
                    kanbanStatuses = emptyList(),
                    projects = TaskProject.defaultProjects,
                    taskOptions = emptyList(),
                    defaultProjectId = "inbox",
                    defaultCategoryId = "life",
                    defaultTagIdsJson = "",
                    defaultPriority = TaskPriority.NONE,
                    defaultDueDate = "",
                    defaultDueTime = "",
                    defaultReminderTimesJson = "",
                    hasUnsavedDraft = true,
                    onDismiss = { dismissed++ },
                    onProjectTagsChanged = { _, _ -> },
                    onSave = {},
                    onDelete = {},
                )
            }
        }
        val close = compose.onNodeWithContentDescription("返回编辑")
        close.performClick()
        compose.onNodeWithText("放弃未保存的修改？").assertDoesNotExist()
        compose.runOnIdle {
            assertEquals(0, dismissed)
            saving = false
        }
        close.performClick()
        compose.onNodeWithText("继续编辑").performClick()
        compose.onNodeWithTag("editor-title").assertTextContains("转入详情的任务")
        close.performClick()
        compose.onNodeWithText("放弃修改").performClick()
        compose.runOnIdle { assertEquals(1, dismissed) }
    }

    @Test
    fun qhCalendarAgendaOpensTasksAndCreatesFromEmptySlot() {
        val date = LocalDate.now().toString()
        val task = Task(
            id = "agenda-task",
            title = "时间轴任务",
            dueDate = date,
            dueTime = "09:00",
        )
        var openedTask: Task? = null
        var addedDate: String? = null
        var addedTime: String? = null
        compose.setContent {
            TestTheme {
                QhCalendarAgenda(
                    selectedDate = date,
                    mode = CalendarViewMode.ThreeDay,
                    tasks = listOf(task),
                    onSelectDate = {},
                    onSwipeRange = {},
                    onTaskClick = { openedTask = it },
                    onAddSlot = { slotDate, slotTime ->
                        addedDate = slotDate
                        addedTime = slotTime
                    },
                    modifier = Modifier.fillMaxSize(),
                )
            }
        }

        compose.onNodeWithText("时间轴任务").performScrollTo().assertIsDisplayed().performClick()
        compose.runOnIdle { assertEquals(task, openedTask) }
        compose.onNodeWithTag("agenda-slot-$date-10").performScrollTo().performClick()
        compose.runOnIdle {
            assertEquals(date, addedDate)
            assertEquals("10:00", addedTime)
        }
    }

    @Test
    fun qhCalendarAgendaDateStripRequestsOneSwipeRangePerGesture() {
        var direction = 0
        compose.setContent {
            TestTheme {
                QhCalendarAgenda(
                    selectedDate = LocalDate.now().toString(),
                    mode = CalendarViewMode.ThreeDay,
                    tasks = emptyList(),
                    onSelectDate = {},
                    onSwipeRange = { direction += it },
                    onTaskClick = {},
                    onAddSlot = { _, _ -> },
                    modifier = Modifier.fillMaxSize(),
                )
            }
        }

        compose.onNodeWithTag("agenda-date-strip").performTouchInput {
            swipeLeft(durationMillis = 180)
        }
        compose.runOnIdle { assertEquals(1, direction) }
    }

    @Test
    fun qhTaskEditorSavesStableDraftAndShowsRepeatedOccurrenceScope() {
        val date = LocalDate.now().toString()
        val task = Task(
            id = "editor-save",
            title = "编辑器任务",
            note = "固定描述",
            dueDate = date,
            repeatSeriesId = "series-editor-save",
            repeatInstanceDate = date,
        )
        var saved: QhTaskEditorResult? = null
        compose.setContent {
            TestTheme {
                QhTaskEditor(
                    initialTask = task,
                    saving = false,
                    initialTitle = "",
                    initialNote = "",
                    categories = listOf(TaskCategory("work", "工作", "#E26966")),
                    kanbanStatuses = emptyList(),
                    projects = TaskProject.defaultProjects,
                    taskOptions = emptyList(),
                    defaultProjectId = "inbox",
                    defaultCategoryId = "work",
                    defaultTagIdsJson = "",
                    defaultPriority = TaskPriority.NONE,
                    defaultDueDate = date,
                    defaultDueTime = "09:00",
                    defaultReminderTimesJson = "",
                    onDismiss = {},
                    onProjectTagsChanged = { _, _ -> },
                    onSave = { saved = it },
                    onDelete = {},
                )
            }
        }

        compose.onNodeWithTag("editor-save-task").assertDoesNotExist()
        compose.onNodeWithTag("editor-title").performClick()
        // The save bar enters with the operating system's IME inset animation.
        compose.waitUntil(5_000) {
            compose.onNodeWithTag("editor-save-task").isDisplayed()
        }
        compose.onNodeWithTag("editor-save-task").assertIsDisplayed()
        compose.onNodeWithTag("editor-save-task").performClick()
        compose.runOnIdle {
            assertEquals("编辑器任务", saved?.title)
            assertEquals("固定描述", saved?.note)
            assertEquals(date, saved?.date)
        }

        compose.onNodeWithContentDescription("更多设置").performClick()
        compose.onNodeWithText("更多属性").performClick()
        compose.onNodeWithText("本次任务属性").assertIsDisplayed()
        compose.onNodeWithTag("editor-save-task").assertIsDisplayed()
        compose.onNodeWithText("跳过本次").performClick()
        compose.onNodeWithText("这只会跳过当前日期的一次重复任务，其他日期不受影响。").assertIsDisplayed()
    }

    @Test
    fun editingAnOvernightTaskPreservesItsEndRemindersAndExistingLinks() {
        val start = LocalDate.now()
        val end = start.plusDays(1)
        val task = Task(
            title = "夜间值班", dueDate = start.toString(), dueTime = "23:15",
            endDate = end.toString(), endTime = "06:30", deadlineDate = end.plusDays(2).toString(),
            parentId = "parent", kanbanStatus = "doing", url = "https://example.test/note",
            reminderTimesJson = """[{"time":"22:45","source":"legacy"},"23:00"]""",
        )
        var result: QhTaskEditorResult? = null
        compose.setContent {
            TestTheme {
                QhTaskEditor(
                    initialTask = task, saving = false, initialTitle = "", initialNote = "",
                    categories = emptyList(), kanbanStatuses = emptyList(), projects = TaskProject.defaultProjects,
                    taskOptions = listOf(Task(id = "parent", title = "主任务")), defaultProjectId = "inbox",
                    defaultCategoryId = "life", defaultTagIdsJson = "", defaultPriority = TaskPriority.NONE,
                    defaultDueDate = "", defaultDueTime = "", defaultReminderTimesJson = "",
                    onDismiss = {}, onProjectTagsChanged = { _, _ -> }, onSave = { result = it }, onDelete = {},
                )
            }
        }
        compose.onNodeWithTag("editor-schedule").performClick()
        compose.onNodeWithText("持续 7小时15分钟").assertIsDisplayed()
        compose.onNodeWithText(end.toString()).assertIsDisplayed()
        compose.onNodeWithContentDescription("完成日期时间设置").performClick()
        compose.onNodeWithContentDescription("更多设置").performClick()
        compose.onNodeWithText("更多属性").performClick()
        listOf("上级任务", "看板列", "网页链接").forEach { compose.onNodeWithText(it).performScrollTo().assertIsDisplayed() }
        compose.onNodeWithTag("editor-save-task").performClick()
        compose.runOnIdle {
            val saved = requireNotNull(result)
            assertEquals(task.dueTime, saved.time)
            assertEquals(task.endDate, saved.endDate)
            assertEquals(task.endTime, saved.endTime)
            assertEquals(task.deadlineDate, saved.deadlineDate)
            assertEquals(task.reminderTimesJson, saved.reminderTimesJson)
            assertEquals(task.parentId, saved.parentId)
            assertEquals(task.url, saved.url)
            assertEquals(task.kanbanStatus, saved.kanbanStatus)
        }
    }

    @Test
    fun detailSheetTracksTheHeldPointerAndReversesBeforeRelease() {
        var full by mutableStateOf(false)
        compose.setContent {
            TestTheme {
                QhTaskDetailSheet(
                    canExpand = true, expanded = full, closing = false,
                    color = MaterialTheme.colorScheme.surface, corner = 24.dp,
                    onExpand = { full = true }, onBack = {}, onClosed = {}, overlay = {},
                ) { _, _ -> Text("短任务") }
            }
        }
        val sheet = compose.onNodeWithTag("editor-sheet")
        fun top() = sheet.getUnclippedBoundsInRoot().top.value
        val initial = top()
        sheet.performTouchInput {
            down(center)
            moveBy(Offset(0f, -24.dp.toPx()))
        }
        val first = top()
        assertTrue("顶缘应在松手前随指上移", initial - first > 4f)
        sheet.performTouchInput { moveBy(Offset(0f, -72.dp.toPx())) }
        val held = top()
        assertEquals("越过触摸识别距离后应等距移动", 72f, first - held, 1f)
        compose.mainClock.advanceTimeBy(400)
        assertEquals("按住时位置稳定", held, top(), 1f)
        sheet.performTouchInput { moveBy(Offset(0f, 30.dp.toPx())) }
        assertEquals("回拖立即反向", 30f, top() - held, 1f)
        assertFalse(full)
        sheet.performTouchInput { cancel() }
        assertEquals("取消后回到原先的面板高度", initial, top(), 1f)
        assertFalse(full)

        sheet.performTouchInput {
            down(center)
            moveBy(Offset(0f, -20.dp.toPx()))
            advanceEventTime(250)
            up()
        }
        assertEquals("短拉松手收回", initial, top(), 1f)
        assertFalse(full)
    }

    @Test
    fun detailCaretStaysOnTheTappedLineWhenTheKeyboardShrinksTheDocument() {
        val note = (1..60).joinToString("\n") { "第 $it 行，记录果树。" }
        var draft by mutableStateOf(note)
        var editing by mutableStateOf(false)
        var tapped: Int? = null
        var request by mutableStateOf<Int?>(null)
        var keyboardMoving by mutableStateOf(false)
        var height by mutableStateOf(360.dp)
        val scroll = ScrollState(0)
        compose.setContent {
            TestTheme {
                QhCaretDocument(Modifier.height(height), scrollable = true, revealCaret = keyboardMoving, scroll = scroll) { viewport ->
                    QhTaskDetailText(
                        TaskTextPart.Note, draft, editing, request,
                        viewport = viewport,
                        style = MaterialTheme.typography.bodyLarge, cursorColor = Color.Blue,
                        onChange = { draft = it },
                        onOpen = {
                            tapped = it
                            request = it
                            editing = true
                        },
                        onFocusHandled = { request = null },
                    )
                }
            }
        }
        val field = compose.onNodeWithTag("editor-note")
        fun layout(): TextLayoutResult {
            val results = mutableListOf<TextLayoutResult>()
            field.performSemanticsAction(SemanticsActions.GetTextLayoutResult) { it(results) }
            return results.single()
        }
        val pad = with(compose.density) { QhSpacing.xs.toPx() }
        val intended = note.indexOf("第 10 行") + 2
        val before = layout().getCursorRect(intended)
        field.performTouchInput { click(Offset(before.left + 1f, before.center.y + pad)) }
        field.assertIsFocused()
        compose.runOnIdle {
            assertEquals(intended, tapped)
            assertEquals("键盘开始移动前正文保持原位", 0, scroll.value)
            keyboardMoving = true
            height = 152.dp
        }
        fun assertCaretVisible(offset: Int) {
            compose.waitForIdle()
            assertEquals(offset, field.fetchSemanticsNode().config[SemanticsProperties.TextSelectionRange].end)
            val rect = layout().getCursorRect(offset)
            val visibleHeight = with(compose.density) { height.toPx() }
            assertTrue("光标随当前键盘高度露出", rect.top + pad >= scroll.value - 1 &&
                rect.bottom + pad <= scroll.value + visibleHeight + 1)
        }
        assertCaretVisible(intended)
        compose.mainClock.autoAdvance = false
        for (step in listOf(140, 128, 116, 104)) {
            compose.runOnIdle { height = step.dp }
            compose.mainClock.advanceTimeByFrame()
            assertCaretVisible(intended)
        }
        val settledOffset = scroll.value
        compose.mainClock.advanceTimeBy(600)
        compose.runOnIdle { assertEquals("键盘静止后正文位置稳定", settledOffset, scroll.value) }
        compose.mainClock.autoAdvance = true
        field.performTextInput("芽")
        assertCaretVisible(intended + 1)
        compose.runOnIdle { assertEquals(note.substring(0, intended) + "芽" + note.substring(intended), draft) }
    }

    @Test
    fun longDescriptionOpensForReadingAndSavesTheEntireEditedDocument() {
        val note = (1..80).joinToString("\n") { "第 $it 段果园观察，记录成熟度与下一次到访日期。" }
        val task = Task(id = "detail-reader", title = "果园观察", note = note)
        var saved: QhTaskEditorResult? = null
        compose.setContent {
            TestTheme {
                QhTaskEditor(
                    initialTask = task, saving = false, initialTitle = "", initialNote = "",
                    categories = emptyList(), kanbanStatuses = emptyList(), projects = TaskProject.defaultProjects,
                    taskOptions = emptyList(), defaultProjectId = "inbox", defaultCategoryId = "life",
                    defaultTagIdsJson = "", defaultPriority = TaskPriority.NONE, defaultDueDate = "",
                    defaultDueTime = "", defaultReminderTimesJson = "", onDismiss = {},
                    onProjectTagsChanged = { _, _ -> }, onSave = { saved = it }, onDelete = {},
                )
            }
        }
        compose.onAllNodes(hasSetTextAction()).assertCountEquals(0)
        compose.onNodeWithTag("editor-save-task").assertDoesNotExist()
        val sheet = compose.onNodeWithTag("editor-sheet")
        val peek = sheet.getUnclippedBoundsInRoot().let { it.bottom - it.top }
        sheet.performTouchInput { swipeUp(startY = height * 0.7f, endY = height * 0.3f) }
        compose.onNodeWithContentDescription("全屏查看").assertDoesNotExist()
        assertTrue(sheet.getUnclippedBoundsInRoot().let { it.bottom - it.top } > peek)
        compose.onAllNodes(hasSetTextAction()).assertCountEquals(0)
        compose.onNodeWithTag("editor-note").performClick()
        val edited = note + "\n已复核末段。"
        val editor = compose.onNodeWithTag("editor-note")
        editor.assertIsFocused().performTextReplacement(edited)
        editor.assertTextEquals(edited)
        val save = compose.onNodeWithTag("editor-save-task")
        // Compose can be idle while the native IME is still revealing the save action.
        compose.waitUntil("保存任务按钮完整露出", 5_000) {
            if (!save.isDisplayed()) return@waitUntil false
            val fullHeight = save.getUnclippedBoundsInRoot().let { it.bottom - it.top }
            val visibleHeight = save.getBoundsInRoot().let { it.bottom - it.top }
            fullHeight > 0.dp && visibleHeight >= fullHeight - 1.dp
        }
        save.assertIsEnabled().performClick()
        compose.runOnIdle { assertEquals(edited, saved?.note) }
    }

    @Test
    fun qhTaskEditorDeleteRequiresConfirmation() {
        val task = Task(id = "editor-delete", title = "待删除任务", dueDate = Task.today())
        var deleted: Task? = null
        compose.setContent {
            TestTheme {
                QhTaskEditor(
                    initialTask = task,
                    saving = false,
                    initialTitle = "",
                    initialNote = "",
                    categories = emptyList(),
                    kanbanStatuses = emptyList(),
                    projects = TaskProject.defaultProjects,
                    taskOptions = emptyList(),
                    defaultProjectId = "inbox",
                    defaultCategoryId = "life",
                    defaultTagIdsJson = "",
                    defaultPriority = TaskPriority.NONE,
                    defaultDueDate = "",
                    defaultDueTime = "",
                    defaultReminderTimesJson = "",
                    onDismiss = {},
                    onProjectTagsChanged = { _, _ -> },
                    onSave = {},
                    onDelete = { deleted = it },
                )
            }
        }

        compose.onNodeWithContentDescription("更多设置").performClick()
        compose.onNodeWithText("删除任务").performClick()
        compose.onNodeWithText("删除任务？").assertIsDisplayed()
        compose.onNodeWithText("删除").performClick()
        compose.runOnIdle { assertEquals(task, deleted) }
    }

    @Test
    fun databaseUpsertDoesNotDeleteUnrelatedTasks() {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val databaseName = "qinghui-upsert-test.db"
        context.deleteDatabase(databaseName)
        val database = com.qinghui.tasks.data.TaskDatabase(context, databaseName)
        try {
            val first = Task(id = "upsert-a", title = "保留任务", createdAt = "2026-11-16T00:00:00Z")
            val second = Task(id = "upsert-b", title = "修改任务", createdAt = "2026-11-16T00:00:00Z")
            database.save(first)
            database.save(second)
            database.upsertAll(listOf(second.copy(title = "已修改")))
            val rows = database.all()
            assertEquals(setOf("upsert-a", "upsert-b"), rows.map { it.id }.toSet())
            assertEquals("已修改", rows.first { it.id == "upsert-b" }.title)
        } finally {
            database.close()
            context.deleteDatabase(databaseName)
        }
    }

    @Test
    fun externalCalendarCacheKeepsSubscriptionAndOccurrence() {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val databaseName = "qinghui-external-calendar-test.db"
        context.deleteDatabase(databaseName)
        val store = com.qinghui.tasks.data.ExternalCalendarStore(context, databaseName)
        try {
            val subscription = com.qinghui.tasks.data.ExternalCalendarSubscription(
                id = "sub-test",
                kind = "ics",
                name = "订阅测试",
                url = "https://example.com/calendar.ics",
                username = "",
                color = "#336699",
                enabled = true,
                status = "ok",
                lastError = "",
                lastSyncedAt = "2026-11-16T00:00:00Z",
                calendars = emptyList(),
            )
            val event = com.qinghui.tasks.data.ExternalEventOccurrence(
                id = "occurrence-test",
                subscriptionId = subscription.id,
                calendarId = "calendar-test",
                calendarName = "订阅测试",
                calendarColor = subscription.color,
                uid = "uid-test",
                recurrenceId = "",
                title = "外部日程",
                description = "",
                location = "",
                startDate = "2026-11-16",
                endDate = "2026-11-16",
                startTime = "09:00",
                endTime = "10:00",
                allDay = false,
                timezone = "Asia/Shanghai",
                status = "confirmed",
                url = "",
                sourceName = subscription.name,
                recurring = false,
            )
            store.replaceSubscriptions(listOf(subscription))
            store.replaceEvents(listOf(event))

            assertEquals(listOf(subscription.id), store.subscriptions().map { it.id })
            assertEquals(
                listOf(event.id),
                store.events("2026-11-01", "2026-11-30").map { it.id },
            )
            store.pruneEventsExcept(emptySet())
            assertTrue(store.events("2026-11-01", "2026-11-30").isEmpty())
        } finally {
            store.close()
            context.deleteDatabase(databaseName)
        }
    }

    @Test
    fun externalCalendarScreenShowsReadOnlyCalendarsAndOpensAddDialog() {
        var backs = 0
        var deletes = 0
        var refreshes = 0
        val subscription = com.qinghui.tasks.data.ExternalCalendarSubscription(
            id = "sub-ui",
            kind = "caldav",
            name = "项目日历",
            url = "https://dav.example.com",
            username = "owner",
            color = "#5479D4",
            enabled = true,
            status = "ok",
            lastError = "",
            lastSyncedAt = "2026-11-16T00:00:00Z",
            calendars = listOf(
                com.qinghui.tasks.data.ExternalCalendarInfo(
                    id = "calendar-ui",
                    name = "团队日程",
                    description = "",
                    color = "#5479D4",
                    enabled = true,
                    readOnly = true,
                ),
            ),
        )
        compose.setContent {
            TestTheme {
                ExternalCalendarScreen(
                    subscriptions = listOf(subscription),
                    serverConfigured = true,
                    syncing = false,
                    onBack = { backs++ },
                    onAdd = {},
                    onDelete = { deletes++ },
                    onRefresh = { refreshes++ },
                    onUpdateColor = { _, _ -> },
                )
            }
        }
        compose.onNodeWithText("项目日历").assertIsDisplayed()
        compose.onNodeWithText("团队日程").assertIsDisplayed()
        compose.onNodeWithText("只读").assertIsDisplayed()
        compose.onNodeWithContentDescription("添加订阅").performClick()
        compose.onNodeWithText("添加外部日历").assertIsDisplayed()
        compose.onNodeWithText("ICS / WebCal").assertIsDisplayed()
        compose.onAllNodesWithText("CalDAV").onFirst().assertIsDisplayed()
        compose.onNodeWithText("取消").performClick()
        compose.onNodeWithContentDescription("立即刷新").performClick()
        compose.runOnIdle { assertEquals(1, refreshes) }
        compose.onNodeWithContentDescription("删除订阅").performClick()
        compose.onNodeWithText("删除").performClick()
        compose.runOnIdle { assertEquals(1, deletes) }
        compose.onNodeWithContentDescription("返回").performClick()
        compose.runOnIdle { assertEquals(1, backs) }
    }

    @Test
    fun externalCalendarScreenShowsServerRequirementAndSubscriptionError() {
        val subscription = com.qinghui.tasks.data.ExternalCalendarSubscription(
            id = "sub-error",
            kind = "ics",
            name = "故障日历",
            url = "https://example.com/calendar.ics",
            username = "",
            color = "#E74C3C",
            enabled = true,
            status = "error",
            lastError = "远端返回 401",
            lastSyncedAt = "",
            calendars = emptyList(),
        )
        compose.setContent {
            TestTheme {
                ExternalCalendarScreen(
                    subscriptions = listOf(subscription),
                    serverConfigured = false,
                    syncing = false,
                    onBack = {},
                    onAdd = {},
                    onDelete = {},
                    onRefresh = {},
                    onUpdateColor = { _, _ -> },
                )
            }
        }
        compose.onNodeWithText(
            "请先在“同步与备份”中配置清辉服务器。外部日历凭据和拉取任务都由服务器统一处理。",
        ).assertIsDisplayed()
        compose.onNodeWithText("故障日历").assertIsDisplayed()
        compose.onNodeWithText("远端返回 401").assertIsDisplayed()
    }

    @Test
    fun categoryIconPickerProvidesBuiltInIconsAndClearsSelection() {
        var selected by mutableStateOf("🏷️")
        compose.setContent {
            TestTheme {
                CategoryIconPicker(
                    selectedIcon = selected,
                    onSelect = { selected = it },
                )
            }
        }
        compose.onNodeWithContentDescription("选择图标 书籍").performScrollTo().performClick()
        compose.runOnIdle { assertEquals("书籍", CategoryIconCatalog.nameFor(selected)) }
        compose.onNodeWithContentDescription("选择图标 目标").performScrollTo().performClick()
        compose.runOnIdle { assertEquals("目标", CategoryIconCatalog.nameFor(selected)) }
        compose.onNodeWithContentDescription("不使用分类图标").performScrollTo().performClick()
        compose.runOnIdle { assertEquals("", selected) }
    }

    @Test
    fun managementCategoryUsesSelectedIconInsteadOfTagFallback() {
        compose.setContent {
            TestTheme {
                ManagementCategorySection(
                    categories = listOf(
                        TaskCategory(id = "work", name = "工作", color = "#E74C3C", icon = "🎯"),
                        TaskCategory(id = "study", name = "学习", color = "#3498DB", icon = "📖"),
                    ),
                    onEdit = {},
                    onDelete = {},
                )
            }
        }
        compose.onNodeWithText("工作").assertIsDisplayed()
        compose.onNodeWithText("🎯").assertIsDisplayed()
        compose.onNodeWithText("📖").assertIsDisplayed()
        compose.onNodeWithText("跨清单的领域标记").assertDoesNotExist()
    }

    @Test
    fun httpSettingsShowsAccountLoginAndRegistrationFields() {
        compose.setContent {
            TestTheme {
                QhSyncServerSettings(
                    initialUrl = "https://tasks.example.com",
                    accountEmail = "",
                    accountDisplayName = "",
                    workspaceName = "",
                    loggedIn = false,
                    initialAutoSync = true,
                    syncStatus = "",
                    syncing = false,
                    syncingMessage = "",
                    firstLoginMergePrompt = null,
                    onResolveFirstLoginMerge = {},
                    onCancelFirstLoginMerge = {},
                    onDismiss = {},
                    onAuthenticate = { _, _, _, _, _, _ -> },
                    onLogout = {},
                )
            }
        }
        compose.onNodeWithText("清辉服务器").assertIsDisplayed()
        compose.onNodeWithText("登录").performClick()
        compose.onNodeWithText("邮箱").assertIsDisplayed()
        compose.onNodeWithText("密码").assertIsDisplayed()
        compose.onNodeWithText("注册").performClick()
        compose.onNodeWithText("显示名称").assertIsDisplayed()
        compose.onNodeWithText("注册并同步").assertIsDisplayed()
    }

    @Test
    fun qhSyncServerSettingsValidatesFormAndSubmitsCredentials() {
        var submitted: List<Any> = emptyList()
        compose.setContent {
            TestTheme {
                QhSyncServerSettings(
                    initialUrl = "tasks.example.com",
                    accountEmail = "",
                    accountDisplayName = "",
                    workspaceName = "",
                    loggedIn = false,
                    initialAutoSync = true,
                    syncStatus = "",
                    syncing = false,
                    syncingMessage = "",
                    firstLoginMergePrompt = null,
                    onResolveFirstLoginMerge = {},
                    onCancelFirstLoginMerge = {},
                    onDismiss = {},
                    onAuthenticate = { url, register, displayName, email, password, autoSync ->
                        submitted = listOf(url, register, displayName, email, password, autoSync)
                    },
                    onLogout = {},
                )
            }
        }
        compose.onNodeWithText("登录并同步").assertIsNotEnabled()
        compose.onNodeWithTag("qh-sync-url").performTextReplacement("https://tasks.example.com")
        compose.onNodeWithTag("qh-sync-email").performTextReplacement("me@example.com")
        compose.onNodeWithTag("qh-sync-password").performTextReplacement("short")
        compose.onNodeWithText("登录并同步").assertIsNotEnabled()
        compose.onNodeWithTag("qh-sync-password").performTextReplacement("password123")
        compose.onNodeWithText("登录并同步").assertIsEnabled().performClick()
        compose.runOnIdle {
            assertEquals("https://tasks.example.com", submitted[0])
            assertEquals(false, submitted[1])
            assertEquals("me@example.com", submitted[3])
            assertEquals("password123", submitted[4])
            assertEquals(true, submitted[5])
        }
    }

    @Test
    fun qhSyncSettingsShowsSectionsAndOpensServerSettings() {
        var dismissed = 0
        var openedServer = 0
        compose.setContent {
            TestTheme {
                QhSyncSettings(
                    httpConfigured = false,
                    httpAutoSync = false,
                    s3Configured = false,
                    lastSyncAt = 0L,
                    syncStatus = "",
                    syncing = false,
                    syncingMessage = "",
                    conflictCount = 0,
                    onDismiss = { dismissed++ },
                    onOpenHttp = { openedServer++ },
                    onOpenS3 = {},
                    onOpenConflicts = {},
                    onHttpAutoSyncChanged = {},
                    onSync = {},
                    onExportBackup = {},
                    onImportBackup = {},
                )
            }
        }
        compose.onNodeWithText("清辉服务器").assertIsDisplayed()
        compose.onNodeWithContentDescription("同步方式说明").performClick()
        compose.onNodeWithText("通过服务器同步", substring = true).assertIsDisplayed()
        compose.onNodeWithText("知道了").performClick()
        compose.onAllNodesWithText("配置").onFirst().performClick()
        compose.runOnIdle { assertEquals(1, openedServer) }
        compose.onNodeWithText("S3 兼容存储（可选）").performScrollTo().assertIsDisplayed()
        compose.onNodeWithText("本地 JSON 备份").performScrollTo().assertIsDisplayed()
        compose.onNodeWithText("关闭").performClick()
        compose.runOnIdle { assertEquals(1, dismissed) }
    }

    @Test
    fun qhS3SettingsSavesAndConfirmsClear() {
        var cleared = 0
        var saved = 0
        compose.setContent {
            TestTheme {
                QhS3Settings(
                    initialEndpoint = "https://s3.example.com",
                    initialBucket = "qinghui",
                    initialObjectKey = "qinghui/tasks.json",
                    initialRegion = "us-east-1",
                    initialAccessKeyId = "AKIAEXAMPLE",
                    secretAlreadySaved = true,
                    initialAutoSync = true,
                    syncing = false,
                    syncingMessage = "",
                    syncStatus = "",
                    onDismiss = {},
                    onSave = { _, _, _, _, _, _ ->
                        saved++
                        true
                    },
                    onTestConnection = {},
                    onAutoSyncChanged = {},
                    onSync = {},
                    onClear = { cleared++ },
                )
            }
        }
        compose.onNodeWithText("Endpoint").assertIsDisplayed()
        compose.onNodeWithText("Bucket").assertIsDisplayed()
        compose.onNodeWithText("对象路径").assertIsDisplayed()
        compose.onNodeWithText("Region").assertIsDisplayed()
        compose.onNodeWithText("Access Key ID").assertIsDisplayed()
        compose.onNodeWithText("Secret Access Key（留空保留已保存值）").assertIsDisplayed()
        compose.onNodeWithText("清除配置").performScrollTo().assertIsDisplayed().performClick()
        compose.onNodeWithText("清除 S3 配置？").assertIsDisplayed()
        compose.onNodeWithText("清除").performClick()
        compose.runOnIdle { assertEquals(1, cleared) }
        compose.onNodeWithText("保存并同步").performClick()
        compose.runOnIdle { assertEquals(1, saved) }
    }

    @Test
    fun qhBackupMergeDialogShowsCountsAndConfirmsMerge() {
        var confirmed = 0
        var dismissed = 0
        compose.setContent {
            TestTheme {
                QhBackupMergeDialog(
                    backup = TaskBackupPayload(
                        exportedAt = "2026-11-17T10:00:00Z",
                        tasks = listOf(Task(id = "backup-task", title = "备份任务")),
                        categories = emptyList(),
                        projects = emptyList(),
                        kanbanStatuses = emptyList(),
                        projectFolders = emptyList(),
                        taskFilters = emptyList(),
                    ),
                    onDismiss = { dismissed++ },
                    onConfirm = { confirmed++ },
                )
            }
        }
        compose.onNodeWithText("合并本地备份").assertIsDisplayed()
        compose.onNodeWithText("文件导出时间：2026-11-17T10:00:00Z").assertIsDisplayed()
        compose.onNodeWithText("包含任务 1 条、分类 0 个、清单 0 个、看板状态 0 个、筛选器 0 个。")
            .assertIsDisplayed()
        compose.onNodeWithText("合并恢复").performClick()
        compose.runOnIdle { assertEquals(1, confirmed) }
        assertEquals(0, dismissed)
    }

    @Test
    fun qhSyncConflictDialogResolvesPhoneAndRemoteChoices() {
        val phoneTask = Task(
            id = "sync-conflict-phone",
            title = "手机上的任务",
            httpConflictRemoteJson = """{"title":"服务器版本"}""",
        )
        val remoteDeletedTask = Task(
            id = "sync-conflict-deleted",
            title = "服务器已删除",
            httpConflictRemoteDeleted = true,
        )
        val resolutions = mutableListOf<Pair<String, Boolean>>()
        compose.setContent {
            TestTheme {
                QhSyncConflictDialog(
                    tasks = listOf(phoneTask, remoteDeletedTask),
                    projects = emptyList(),
                    categories = emptyList(),
                    kanbanStatuses = emptyList(),
                    onDismiss = {},
                    onResolve = { task, useRemote -> resolutions += task.id to useRemote },
                )
            }
        }
        compose.onAllNodesWithText("保留手机版")[0].performClick()
        compose.onNodeWithText("采用远端删除").performClick()
        compose.runOnIdle {
            assertEquals(
                listOf("sync-conflict-phone" to false, "sync-conflict-deleted" to true),
                resolutions,
            )
        }
    }

    @Test
    fun qhNewProjectDialogValidatesAndCreatesTrimmedName() {
        var createdName = ""
        compose.setContent {
            TestTheme {
                QhNewProjectDialog(
                    onDismiss = {},
                    onCreate = { createdName = it },
                )
            }
        }
        compose.onNodeWithText("创建").assertIsNotEnabled()
        compose.onNodeWithTag("qh-new-project-name").performTextInput("  工作  ")
        compose.onNodeWithText("创建").assertIsEnabled().performClick()
        compose.runOnIdle { assertEquals("工作", createdName) }
    }

    @Test
    fun qhEditCategoryDialogSavesNameColorAndIcon() {
        var saved: Triple<String, String, String>? = null
        val category = TaskCategory(id = "work", name = "工作", color = "#E26D68", icon = "🎯")
        compose.setContent {
            TestTheme {
                QhEditCategoryDialog(
                    category = category,
                    onDismiss = {},
                    onSave = { name, color, icon -> saved = Triple(name, color, icon) },
                )
            }
        }
        compose.onNodeWithTag("qh-edit-category-name").performTextReplacement("项目")
        compose.onNodeWithText("保存").performClick()
        compose.runOnIdle {
            assertEquals("项目", saved?.first)
            assertEquals("#E26D68", saved?.second)
            assertEquals("🎯", saved?.third)
        }
    }

    @Test
    fun qhTagNameDialogCreatesTagForSelectedProject() {
        var confirmed: Pair<String, String>? = null
        compose.setContent {
            TestTheme {
                QhTagNameDialog(
                    title = "新建标签",
                    projects = listOf(
                        TaskProject(id = "inbox", name = "收集箱", color = "#5479D4"),
                        TaskProject(id = "work", name = "工作", color = "#61B69E"),
                    ),
                    initialProjectId = "work",
                    onDismiss = {},
                    onConfirm = { projectId, name -> confirmed = projectId to name },
                )
            }
        }
        compose.onNodeWithText("新建标签").assertIsDisplayed()
        compose.onNodeWithTag("qh-tag-name").performTextInput("紧急")
        compose.onNodeWithText("保存").performClick()
        compose.runOnIdle { assertEquals("work" to "紧急", confirmed) }
    }

    @Test
    fun qhConfirmDialogRunsConfirmAndDismissActions() {
        var visible by mutableStateOf(true)
        var confirmed = 0
        var dismissed = 0
        compose.setContent {
            TestTheme {
                if (visible) {
                    QhConfirmDialog(
                        title = "删除筛选器？",
                        message = "将删除当前筛选器，任务不会被删除。",
                        confirmLabel = "删除",
                        destructive = true,
                        onConfirm = {
                            confirmed++
                            visible = false
                        },
                        onDismiss = {
                            dismissed++
                            visible = false
                        },
                    )
                }
            }
        }
        compose.onNodeWithText("删除筛选器？").assertIsDisplayed()
        compose.onNodeWithText("删除").performClick()
        compose.runOnIdle {
            assertEquals(1, confirmed)
            visible = true
        }
        compose.onNodeWithText("取消").performClick()
        compose.runOnIdle {
            assertEquals(1, dismissed)
            assertEquals(1, confirmed)
        }
    }

    @Test
    fun tabsKeepTheirCompositionsAndOnlyCurrentPageHandlesBack() {
        val pages = listOf("tasks", "matrix", "calendar")
        val mounts = mutableMapOf<String, Int>()
        var disposed = 0
        var current by mutableStateOf("tasks")
        var returnedFrom = ""
        compose.setContent {
            TestTheme {
                RetainedPageHost(current, pages, { it }, Modifier.fillMaxSize()) { page ->
                    DisposableEffect(page) {
                        mounts[page] = (mounts[page] ?: 0) + 1
                        onDispose { disposed++ }
                    }
                    androidx.activity.compose.BackHandler(enabled = LocalMainPageActive.current) {
                        returnedFrom = page
                    }
                    Text(page, Modifier.testTag("content-$page"))
                }
            }
        }
        compose.waitUntil(5_000) { mounts.size == 3 }
        repeat(12) { index ->
            val selected = pages[index % pages.size]
            compose.runOnIdle { current = selected }
            compose.onNodeWithTag("content-$selected").assertIsDisplayed()
            compose.runOnIdle {
                compose.activity.onBackPressedDispatcher.onBackPressed()
                assertEquals(selected, returnedFrom)
            }
        }
        compose.runOnIdle {
            assertEquals(mapOf("tasks" to 1, "matrix" to 1, "calendar" to 1), mounts)
            assertEquals(0, disposed)
        }
    }

    @Test
    fun monthExpansionDoesNotRemeasureTaskPanelEveryFrame() {
        var expanded by mutableStateOf<String?>(null)
        var panelMeasures = 0
        compose.setContent {
            TestTheme {
                QhCalendarMonthPage(
                    month = YearMonth.of(2026, 11), selectedDate = "2026-11-14",
                    tasksByDate = emptyMap(), categories = emptyList(), schedule = true,
                    expandedDate = expanded, anchorDate = "2026-11-14",
                    onDateSelect = { expanded = if (expanded == it) null else it },
                    dayPanel = {
                        Box(Modifier.fillMaxSize().layout { measurable, constraints ->
                            panelMeasures++
                            val placeable = measurable.measure(constraints)
                            layout(placeable.width, placeable.height) { placeable.place(0, 0) }
                        }.testTag("test-day-panel")) { Text("当天任务") }
                    },
                )
            }
        }
        compose.mainClock.autoAdvance = false
        compose.onNodeWithTag("month-day-2026-11-14").assertIsSelected()
        compose.onNodeWithTag("month-day-2026-11-14").performClick()
        compose.mainClock.advanceTimeBy(64)
        compose.waitForIdle()
        val initialMeasures = panelMeasures
        assertTrue(initialMeasures > 0)
        compose.mainClock.advanceTimeBy(160)
        compose.waitForIdle()
        assertEquals("The panel must keep fixed measurement constraints during expansion", initialMeasures, panelMeasures)
        compose.runOnIdle { expanded = null }
        compose.mainClock.advanceTimeBy(80)
        compose.runOnIdle { expanded = "2026-11-14" }
        compose.mainClock.advanceTimeBy(320)
        compose.waitForIdle()
        compose.onNodeWithTag("test-day-panel").assertIsDisplayed()
        assertTrue("Reversing may remeasure once per user action, not once per animation frame", panelMeasures <= initialMeasures + 2)
    }

    @Test
    fun fastMonthSwipesAdvanceExactlyOneMonthEach() {
        var selected by mutableStateOf("2026-11-14")
        val tasks = List(500) { index ->
            Task(id = "month-swipe-$index", title = "翻月任务 $index", dueDate = "2026-11-14")
        }
        compose.setContent {
            TestTheme {
                Box(Modifier.fillMaxSize()) {
                    QhCalendarMonthPager(
                        selectedDate = selected,
                        tasks = tasks,
                        categories = emptyList(),
                        projects = emptyList(),
                        kanbanStatuses = emptyList(),
                        monthStyle = CalendarMonthStyle.Schedule,
                        completedMode = CompletedTasksMode.Collapse,
                        onAddTask = { _, _ -> },
                        onExpansionChanged = {},
                        onSelect = { selected = it },
                        onTaskToggle = {},
                        onTaskEdit = {},
                        onTaskQuickActions = {},
                        onSkipOccurrence = {},
                    )
                }
            }
        }
        var expected = YearMonth.of(2026, 11)
        repeat(6) { index ->
            val direction = if (index < 3) 1 else -1
            compose.onNodeWithTag("calendar-month-pager").performTouchInput {
                if (direction > 0) swipeLeft(durationMillis = 120) else swipeRight(durationMillis = 120)
            }
            expected = expected.plusMonths(direction.toLong())
            compose.waitUntil(3_000) { YearMonth.parse(selected.take(7)) == expected }
            assertEquals(expected, YearMonth.parse(selected.take(7)))
        }
    }

    @Test
    fun calendarFilterSheetAppliesSourcesProjectAndTag() {
        var appliedCategories = emptySet<String>()
        var appliedProject = ""
        var appliedTag = ""
        val projects = listOf(
            TaskProject(
                id = "inbox",
                name = "收集箱",
                color = "#4D6EF5",
                tags = listOf(com.qinghui.tasks.data.ProjectTag("tag_week", "本周")),
            ),
            TaskProject(
                id = "release",
                name = "产品发布",
                color = "#E26966",
                tags = listOf(com.qinghui.tasks.data.ProjectTag("tag_design", "设计")),
            ),
        )
        compose.setContent {
            TestTheme {
                CalendarFilterSheet(
                    categories = listOf(
                        TaskCategory("work", "工作", "#E26966"),
                        TaskCategory("study", "学习", "#4D6EF5"),
                    ),
                    projects = projects,
                    selectedCategoryIds = emptySet(),
                    selectedProjectId = "全部",
                    selectedTagId = "全部",
                    onDismiss = {},
                    onApply = { categories, project, tag ->
                        appliedCategories = categories
                        appliedProject = project
                        appliedTag = tag
                    },
                )
            }
        }

        compose.onNodeWithTag("calendar-filter-sheet").assertIsDisplayed()
        compose.onNodeWithTag("calendar-filter-all").assertIsSelected()
        compose.onNodeWithTag("calendar-filter-category-work").performClick()
        compose.onNodeWithTag("calendar-filter-clear").performClick()
        compose.onNodeWithTag("calendar-filter-all").assertIsSelected()
        compose.onNodeWithTag("calendar-filter-category-work").performClick()
        compose.onNodeWithTag("calendar-filter-category-study").performClick()
        compose.onNodeWithTag("calendar-filter-all").assertIsSelected()
        compose.onNodeWithTag("calendar-filter-category-work").performClick()
        compose.onNodeWithTag("calendar-filter-project-release").performClick()
        compose.onNodeWithTag("calendar-filter-tag-tag_design").performClick()
        compose.onNodeWithTag("calendar-filter-apply").performClick()
        compose.runOnIdle {
            assertEquals(setOf("work"), appliedCategories)
            assertEquals("release", appliedProject)
            assertEquals("tag_design", appliedTag)
        }
    }

    @Test
    fun calendarFilterSheetScrollsLongContentAndKeepsApplyVisible() {
        val categories = (1..18).map { index ->
            TaskCategory("category-$index", "分类 $index", "#4D6EF5")
        }
        compose.setContent {
            TestTheme {
                CalendarFilterSheet(
                    categories = categories,
                    projects = TaskProject.defaultProjects,
                    selectedCategoryIds = emptySet(),
                    selectedProjectId = "全部",
                    selectedTagId = "全部",
                    onDismiss = {},
                    onApply = { _, _, _ -> },
                )
            }
        }

        compose.onNodeWithTag("calendar-filter-apply").assertIsDisplayed()
        compose.onNodeWithTag("calendar-filter-category-category-18")
            .performScrollTo()
            .performClick()
        compose.onNodeWithTag("calendar-filter-apply").assertIsDisplayed()
    }

    @Test
    fun calendarYearViewPreservesSelectedDayWhenOpeningMonth() {
        var openedMonth = ""
        compose.setContent {
            TestTheme {
                Box(Modifier.fillMaxSize()) {
                    QhCalendarYearView(
                        selectedDate = "2026-11-17",
                        displayedYear = "2026",
                        tasks = listOf(Task(id = "year-task", title = "年视图任务", dueDate = "2026-11-17")),
                        onSelectMonth = { openedMonth = it },
                        modifier = Modifier.fillMaxSize(),
                    )
                }
            }
        }

        compose.onNodeWithTag("calendar-year-view").assertIsDisplayed()
        compose.onNodeWithTag("calendar-year-month-1").assertIsDisplayed()
        compose.onNodeWithTag("calendar-year-month-11").performClick()
        compose.runOnIdle { assertEquals("2026-11-17", openedMonth) }
        compose.onNodeWithTag("calendar-year-month-12").performClick()
        compose.runOnIdle { assertEquals("2026-12-17", openedMonth) }
    }

    @Test
    fun calendarPageHeaderNavigatesAndChangesModeFromOverflow() {
        var previous = 0
        var next = 0
        var selectedMode by mutableStateOf(CalendarViewMode.Month)
        var monthStyle by mutableStateOf(CalendarMonthStyle.Schedule)
        var weekGrid by mutableStateOf(true)
        compose.setContent {
            TestTheme {
                Box(Modifier.fillMaxSize()) {
                    QhCalendarPageHeader(
                        selectedDate = "2026-11-17",
                        calendarViewMode = selectedMode,
                        calendarMonthStyle = monthStyle,
                        calendarWeekGrid = weekGrid,
                        pendingCount = 3,
                        searchOpen = false,
                        filterActive = false,
                        onPrevious = { previous++ },
                        onNext = { next++ },
                        onToday = {},
                        onPickDate = {},
                        onOpenFilter = {},
                        onSelectMode = { selectedMode = it },
                        onSelectMonthStyle = { monthStyle = it },
                        onToggleWeekGrid = { weekGrid = !weekGrid },
                        onOpenDrawer = {},
                        onToggleSearch = {},
                    )
                }
            }
        }

        val menu = compose.onNodeWithTag("calendar-overflow-menu")
        val display = compose.onNodeWithText("视图与显示")
        fun pressSystemBack() {
            InstrumentationRegistry.getInstrumentation().sendKeyDownUpSync(KeyEvent.KEYCODE_BACK)
        }
        fun openDisplay(value: String) {
            menu.performClick()
            display.assert(hasText(value)).performClick()
        }

        compose.onNodeWithText("2026年11月").assertIsDisplayed()
        compose.onNodeWithContentDescription("上一个时间段").performClick()
        compose.onNodeWithContentDescription("下一个时间段").performClick()
        compose.runOnIdle {
            assertEquals(1, previous)
            assertEquals(1, next)
        }
        InstrumentationRegistry.getInstrumentation().sendKeyDownUpSync(KeyEvent.KEYCODE_TAB)
        menu.performClick()
        compose.onNodeWithText("3日视图").assertDoesNotExist()
        display.assert(hasText("月视图")).performClick()
        compose.onNodeWithContentDescription("返回上一级，视图与显示").assertIsFocused()
        CalendarViewMode.entries.forEach { mode ->
            compose.onNodeWithText("${mode.title}视图").assertIsDisplayed()
        }
        compose.onNodeWithText("月视图").assertIsSelected()
        compose.onNodeWithText("日程月历").assertIsSelected()
        pressSystemBack()
        display.assertIsFocused()
        pressSystemBack()
        display.assertDoesNotExist()
        menu.assertIsFocused()

        openDisplay("月视图")
        // Send the touch through Android's window manager so the Popup receives the outside event.
        val decor = compose.activity.window.decorView
        val outside = compose.runOnUiThread {
            val location = IntArray(2).also(decor::getLocationOnScreen)
            Offset(location[0] + decor.width / 4f, location[1] + decor.height / 2f)
        }
        val instrumentation = InstrumentationRegistry.getInstrumentation()
        val downTime = SystemClock.uptimeMillis()
        for (action in listOf(MotionEvent.ACTION_DOWN, MotionEvent.ACTION_UP)) {
            val event = MotionEvent.obtain(downTime, SystemClock.uptimeMillis(), action, outside.x, outside.y, 0)
            event.source = InputDevice.SOURCE_TOUCHSCREEN
            try {
                instrumentation.sendPointerSync(event)
            } finally {
                event.recycle()
            }
        }
        display.assertDoesNotExist()
        menu.assertIsDisplayed()

        openDisplay("月视图")
        compose.onNodeWithText("简约月历").performClick()
        openDisplay("月视图")
        compose.onNodeWithText("简约月历").assertIsSelected()
        compose.onNodeWithText("周视图").performClick()
        openDisplay("周视图")
        compose.onNodeWithText("月历显示").assertDoesNotExist()
        compose.onNodeWithText("周网格").assertIsSelected()
        compose.onNodeWithText("周列表").performClick()
        openDisplay("周视图")
        compose.onNodeWithText("周列表").assertIsSelected()
        compose.onNodeWithText("3日视图").performClick()
        openDisplay("3日视图")
        compose.onNodeWithText("周显示").assertDoesNotExist()
        compose.onNodeWithText("月视图").performClick()
        openDisplay("月视图")
        compose.onNodeWithText("简约月历").assertIsSelected()
    }

    @Test
    fun calendarOverflowHidesFilterEntryDuringSearchAndMarksActiveFilters() {
        var searchOpen by mutableStateOf(false)
        var filterOpen = 0
        compose.setContent {
            TestTheme {
                QhCalendarPageHeader(
                    selectedDate = "2026-11-17",
                    calendarViewMode = CalendarViewMode.Month,
                    calendarMonthStyle = CalendarMonthStyle.Schedule,
                    calendarWeekGrid = true,
                    pendingCount = 3,
                    searchOpen = searchOpen,
                    filterActive = true,
                    onPrevious = {},
                    onNext = {},
                    onToday = {},
                    onPickDate = {},
                    onOpenFilter = { filterOpen++ },
                    onSelectMode = {},
                    onSelectMonthStyle = {},
                    onToggleWeekGrid = {},
                    onOpenDrawer = {},
                    onToggleSearch = { searchOpen = !searchOpen },
                )
            }
        }

        compose.onNodeWithTag("calendar-filter-active-indicator").assertExists()
        compose.onNodeWithTag("calendar-overflow-menu").performClick()
        compose.onNodeWithTag("calendar-filter-menu-item").performClick()
        compose.runOnIdle { assertEquals(1, filterOpen) }
        compose.onNodeWithTag("calendar-overflow-menu").performClick()
        compose.onNodeWithText("搜索任务").performClick()
        compose.onNodeWithTag("calendar-filter-active-indicator").assertDoesNotExist()
        compose.onNodeWithTag("calendar-overflow-menu").performClick()
        compose.onNodeWithTag("calendar-filter-menu-item").assertDoesNotExist()
        InstrumentationRegistry.getInstrumentation().sendKeyDownUpSync(KeyEvent.KEYCODE_TAB)
        compose.onNodeWithText("关闭搜索").performClick()
        compose.onNodeWithTag("calendar-filter-active-indicator").assertExists()
        compose.onNodeWithTag("calendar-overflow-menu").assertIsFocused()
    }

    @Test
    fun matrixFilterOpensDirectlyAndHidesDuringSearch() {
        var searchOpen by mutableStateOf(false)
        var filterOpen = 0
        compose.setContent {
            TestTheme {
                MatrixPageHeader(
                    query = "",
                    searchOpen = searchOpen,
                    filterActive = true,
                    onOpenDrawer = {},
                    onToggleSearch = { searchOpen = !searchOpen },
                    onQueryChange = {},
                    onOpenFilter = { filterOpen++ },
                )
            }
        }

        compose.onNodeWithTag("matrix-filter-active-indicator").assertExists()
        compose.onNodeWithContentDescription("矩阵筛选，已启用").performClick()
        compose.runOnIdle { assertEquals(1, filterOpen) }
        compose.runOnIdle { searchOpen = true }
        compose.onNodeWithTag("matrix-filter-button").assertDoesNotExist()
        compose.onNodeWithTag("header-search-input").assertIsDisplayed()
        compose.onNodeWithText("搜索当前范围").assertIsDisplayed()
    }

    @Test
    fun anchoredMenuWrapsLargeTextAndKeepsDisabledActionsDisabled() {
        val longLabel = "在当前清单选择需要一起整理的任务"
        compose.setContent {
            TestTheme {
                val density = LocalDensity.current.density
                CompositionLocalProvider(LocalDensity provides Density(density, 2f)) {
                    Box(Modifier.fillMaxSize(), contentAlignment = Alignment.TopEnd) {
                        QhMenu(
                            buttonDescription = "打开测试菜单",
                            sections = listOf(
                                QhMenuSection(
                                    listOf(
                                        QhMenuOption("不可用操作", enabled = false) { error("禁用操作被触发") },
                                        QhMenuOption(longLabel) {},
                                    ),
                                ),
                            ),
                        )
                    }
                }
            }
        }

        InstrumentationRegistry.getInstrumentation().sendKeyDownUpSync(KeyEvent.KEYCODE_TAB)
        compose.onNodeWithContentDescription("打开测试菜单").assertHeightIsAtLeast(48.dp).performClick()
        compose.onNodeWithText("不可用操作").assertIsNotEnabled().assertHeightIsAtLeast(48.dp)
        compose.onNodeWithText(longLabel).assertIsDisplayed().assertIsFocused().assertHeightIsAtLeast(60.dp)
    }

    @Test
    fun selectedDayTasksKeepEmptyAddEditCloseAndRepeatActions() {
        var tasks by mutableStateOf<List<Task>>(emptyList())
        var added = 0
        var closed = 0
        var edits = 0
        var skipped = 0
        val date = LocalDate.now()
        compose.setContent {
            TestTheme {
                QhCalendarSelectedDayTasks(
                    date = date,
                    tasks = tasks,
                    categories = emptyList(),
                    projects = TaskProject.defaultProjects,
                    kanbanStatuses = emptyList(),
                    completedMode = CompletedTasksMode.Collapse,
                    onAdd = { added++ },
                    onClose = { closed++ },
                    onTaskToggle = {},
                    onTaskEdit = { edits++ },
                    onTaskQuickActions = {},
                    onSkipOccurrence = { skipped++ },
                )
            }
        }

        compose.onNodeWithText("当天没有安排").assertIsDisplayed()
        compose.runOnIdle {
            tasks = listOf(
                Task(
                    id = "selected-day-task",
                    title = "选中日任务",
                    dueDate = date.toString(),
                    repeatInstanceDate = date.toString(),
                ),
            )
        }
        compose.onNodeWithText("选中日任务").performClick()
        compose.onNodeWithContentDescription("在当天添加任务").performClick()
        compose.onNodeWithContentDescription("收起当天日程").performClick()
        compose.onNodeWithContentDescription("重复任务操作").performClick()
        compose.onNodeWithText("跳过本次").performClick()
        compose.runOnIdle {
            assertEquals(1, edits)
            assertEquals(1, added)
            assertEquals(1, closed)
            assertEquals(1, skipped)
        }
    }

    @Test
    fun qhBottomBarSelectsAndEmitsNavigation() {
        var selected by mutableStateOf("tasks")
        var changes = 0
        compose.setContent {
            TestTheme {
                QhBottomBar(
                    items = listOf(
                        QhBottomBarItem("tasks", "任务", Icons.Filled.Checklist, "qh-nav-tasks"),
                        QhBottomBarItem("matrix", "矩阵", Icons.Filled.GridView, "qh-nav-matrix"),
                        QhBottomBarItem("calendar", "日历", Icons.Filled.CalendarMonth, "qh-nav-calendar"),
                    ),
                    selected = selected,
                    onSelect = {
                        selected = it
                        changes++
                    },
                )
            }
        }
        compose.onNodeWithTag("qh-nav-tasks").assertIsSelected()
        compose.onNodeWithTag("qh-nav-calendar").performClick()
        compose.runOnIdle {
            assertEquals("calendar", selected)
            assertEquals(1, changes)
        }
        compose.onNodeWithTag("qh-nav-tasks").assertIsNotSelected()
        compose.onNodeWithTag("qh-nav-calendar").assertIsSelected()
    }

    @Test
    fun qhTaskCheckboxExposesCheckboxStateAndToggles() {
        var checked by mutableStateOf(false)
        compose.setContent {
            TestTheme {
                QhTaskCheckbox(
                    checked = checked,
                    onCheckedChange = { checked = it },
                    contentDescription = "测试任务完成状态",
                )
            }
        }
        val checkbox = compose.onNodeWithContentDescription("测试任务完成状态")
        checkbox.assertIsOff()
        checkbox.performClick()
        compose.runOnIdle { assertTrue(checked) }
        compose.onNodeWithContentDescription("测试任务完成状态").assertIsOn()
    }

    @Test
    fun qhChipExposesSelectedState() {
        var selected by mutableStateOf(false)
        compose.setContent {
            TestTheme {
                QhChip(
                    label = "工作",
                    selected = selected,
                    onClick = { selected = !selected },
                )
            }
        }
        val chip = compose.onNodeWithText("工作")
        chip.assertIsNotSelected()
        chip.performClick()
        compose.runOnIdle { assertTrue(selected) }
        compose.onNodeWithText("工作").assertIsSelected()
    }

    @Test
    fun scheduleDateChildMovesSameDayEndAndBackRestoresEditorDraft() {
        val task = Task(
            id = "qh-parity-schedule-same-day",
            title = "验收同日排期",
            projectId = "qh-parity-schedule-project",
            dueDate = "2026-11-26",
            dueTime = "09:00",
            endDate = "2026-11-26",
            endTime = "10:00",
        )
        val arguments = InstrumentationRegistry.getArguments()
        val instrumentation = InstrumentationRegistry.getInstrumentation()
        val evidence = arguments.getString("qhEvidence")?.let { run ->
            require(run.matches(Regex("[A-Za-z0-9_-]+")))
            File(instrumentation.targetContext.filesDir, "qh-acceptance/$run").apply {
                check(mkdirs()) { "Evidence directory already exists: $this" }
            }
        }
        val observations = JSONObject()
        fun record(phase: String, value: String, vararg nodes: SemanticsNodeInteraction) {
            evidence?.let { directory ->
                val artifact = "$phase.txt"
                File(directory, artifact).writeText(nodes.joinToString("\n\n") { it.printToString() })
                observations.put(phase, JSONObject().put("value", value).put("artifact", artifact))
            }
        }

        compose.setContent {
            TestTheme {
                QhTaskEditor(
                    initialTask = task,
                    saving = false,
                    initialTitle = "",
                    initialNote = "",
                    categories = emptyList(),
                    kanbanStatuses = emptyList(),
                    projects = TaskProject.defaultProjects +
                        TaskProject(task.projectId, "验收同日排期清单", "#5479D4"),
                    taskOptions = emptyList(),
                    defaultProjectId = "inbox",
                    defaultCategoryId = "life",
                    defaultTagIdsJson = "",
                    defaultPriority = TaskPriority.NONE,
                    defaultDueDate = "",
                    defaultDueTime = "",
                    defaultReminderTimesJson = "",
                    onDismiss = { error("Editor should still be open") },
                    onProjectTagsChanged = { _, _ -> },
                    onSave = { error("The test cancels the schedule draft") },
                    onDelete = {},
                )
            }
        }
        val trigger = compose.onNodeWithTag("editor-schedule")
        val startCard = compose.onNodeWithTag("quick-range-date-card")
        val endRow = compose.onNodeWithTag("quick-range-end-date")
        val timeCard = compose.onNodeWithTag("quick-range-time-card")
        val panel = compose.onNodeWithTag("quick-date-time-sheet")
        val startPicker = compose.onNodeWithText("开始日期")
        val pickerGrid = compose.onNodeWithTag("date-picker-month-pager")
        fun assertRange(day: Int) {
            startCard.assertIsDisplayed().assertTextContains("11月${day}日", substring = true)
            endRow.assertIsDisplayed().assertTextContains("2026-11-$day")
            timeCard.assertIsDisplayed().assertTextContains("09:00", substring = true)
                .assertTextContains("10:00", substring = true)
        }
        fun systemBack() {
            instrumentation.sendKeyDownUpSync(KeyEvent.KEYCODE_BACK)
            compose.waitForIdle()
        }

        trigger.performClick()
        assertRange(26)
        record("source", "2026-11-26..2026-11-26", startCard, endRow, timeCard)
        startCard.performClick()
        startPicker.assertIsDisplayed()
        pickerGrid.assertIsDisplayed()
        record("firstFrame", "开始日期选择器", startPicker, pickerGrid)

        compose.onNodeWithTag("date-picker-day-2026-11-25").performClick()
        compose.onNodeWithText("完成").performClick()
        startPicker.assertDoesNotExist()
        assertRange(25)
        record("applied", "2026-11-25..2026-11-25", startCard, endRow, timeCard)

        endRow.performClick()
        pickerGrid.assertIsDisplayed()
        systemBack()
        pickerGrid.assertDoesNotExist()
        assertRange(25)
        record("endPickerBack", "只关闭结束日期选择器", panel, endRow)
        systemBack()
        panel.assertDoesNotExist()
        trigger.assertIsDisplayed()
        record("editorBack", "返回任务编辑", trigger)
        trigger.performClick()
        assertRange(26)
        record("returned", "取消后重新打开仍为2026-11-26..2026-11-26", startCard, endRow, timeCard)

        evidence?.let { directory ->
            fun required(name: String): String = requireNotNull(arguments.getString(name)).also {
                require(it.isNotBlank()) { "Missing evidence argument $name" }
            }
            val config = compose.activity.resources.configuration
            val report = JSONObject()
                .put("scene", "date")
                .put("platform", "android")
                .put("commit", required("qhCommit"))
                .put("build", required("qhBuild"))
                .put("device", required("qhDevice"))
                .put("fixture", "same-day-schedule-back-v1/standard/light")
                .put("windowDp", "${config.screenWidthDp}x${config.screenHeightDp}")
                .put("systemFontScale", config.fontScale.toDouble())
                .put("observations", observations)
            File(directory, "report.json").writeText(report.toString(2))
        }
    }

    @Test
    fun qhDatePickerReturnsInitialSelection() {
        val initial = LocalDate.of(2026, 11, 17)
        var selected: LocalDate? = null
        compose.setContent {
            TestTheme {
                QhDatePickerDialog(
                    initialDate = initial,
                    onSelect = { selected = it },
                    onDismiss = {},
                )
            }
        }
        compose.onNodeWithText("完成").performClick()
        compose.runOnIdle { assertEquals(initial, selected) }
    }

    @Test
    fun qhDatePickerSwipesOneMonthAndKeepsYearMonthNavigation() {
        val initial = LocalDate.of(2026, 11, 17)
        var selected: LocalDate? = null
        compose.setContent {
            TestTheme {
                QhDatePickerDialog(
                    initialDate = initial,
                    onSelect = { selected = it },
                    onDismiss = {},
                    shortcuts = listOf(QhDateShortcut("今天", LocalDate.now())),
                )
            }
        }

        compose.onNodeWithTag("date-shortcut-0").assertIsDisplayed()
        compose.onNodeWithTag("date-picker-month-pager").performTouchInput {
            swipeLeft(durationMillis = 80)
        }
        compose.onNodeWithTag("date-picker-month-title").assertTextContains("2026年12月")
        compose.onNodeWithTag("date-picker-month-title").performClick()
        compose.onNodeWithTag("date-picker-month-picker").assertIsDisplayed()
        compose.onNodeWithTag("date-picker-year-2027").performScrollTo().performClick()
        compose.onNodeWithTag("date-picker-month-3").performClick()
        compose.onNodeWithTag("date-picker-month-title").assertTextContains("2027年3月")
        compose.onNodeWithTag("date-picker-day-2027-03-17").performClick()
        compose.onNodeWithText("完成").performClick()
        compose.runOnIdle { assertEquals(LocalDate.of(2027, 3, 17), selected) }
    }

    @Test
    fun qhTimePickerReturnsInitialTime() {
        var selected: Pair<Int, Int>? = null
        compose.setContent {
            TestTheme {
                QhTimePickerDialog(
                    initialHour = 9,
                    initialMinute = 30,
                    onSelect = { hour, minute -> selected = hour to minute },
                    onDismiss = {},
                )
            }
        }
        compose.onNodeWithText("完成").performClick()
        compose.runOnIdle { assertEquals(9 to 30, selected) }
    }

    @Test
    fun qhTimeWheelFlingMovesMoreThanOneMinute() {
        val seenMinutes = mutableListOf<Int>()
        compose.setContent {
            TestTheme {
                QhWheelPicker(
                    values = (0..59).toList(),
                    initial = 0,
                    onValueChange = { seenMinutes += it },
                    modifier = Modifier.width(120.dp).testTag("time-wheel-minute"),
                )
            }
        }
        compose.onNodeWithTag("time-wheel-minute").performTouchInput {
            swipeUp(durationMillis = 32)
        }
        compose.waitForIdle()
        compose.mainClock.advanceTimeBy(2_000)
        compose.waitForIdle()
        compose.runOnIdle {
            assertTrue(
                "Fling should move through several minute pages, saw $seenMinutes",
                seenMinutes.any { it >= 12 },
            )
        }
    }

    @Test
    fun qhWheelPickerShowsWrappedNeighborsAtBothEnds() {
        compose.setContent {
            TestTheme {
                QhWheelPicker(
                    values = (0..59).toList(),
                    initial = 0,
                    onValueChange = {},
                    modifier = Modifier.width(120.dp).testTag("wheel-wrap"),
                )
            }
        }

        compose.onNodeWithText("59").assertExists()
        compose.onNodeWithText("58").assertExists()
        compose.onNodeWithText("01").assertExists()
    }

    @Test
    fun qhSwitchAndRadioExposeSelectionState() {
        var switchOn by mutableStateOf(false)
        var radioOn by mutableStateOf(false)
        compose.setContent {
            TestTheme {
                androidx.compose.foundation.layout.Column {
                    QhSwitch(checked = switchOn, onCheckedChange = { switchOn = it })
                    QhRadioButton(selected = radioOn, onClick = { radioOn = true })
                }
            }
        }
        compose.onNode(isToggleable()).assertIsOff().performClick()
        compose.runOnIdle { assertTrue(switchOn) }
        compose.onNode(isToggleable()).assertIsOn()
        compose.onNode(isSelectable()).assertIsNotSelected().performClick()
        compose.runOnIdle { assertTrue(radioOn) }
        compose.onNode(isSelectable()).assertIsSelected()
    }

    @Test
    fun qhOutlinedTextFieldAcceptsInput() {
        var value by mutableStateOf("")
        compose.setContent {
            TestTheme {
                QhOutlinedTextField(
                    value = value,
                    onValueChange = { value = it },
                    label = { Text("名称") },
                    singleLine = true,
                )
            }
        }
        compose.onNode(hasSetTextAction()).performTextInput("清辉")
        compose.runOnIdle { assertEquals("清辉", value) }
    }
}

@Composable
internal fun TestTheme(content: @Composable () -> Unit) {
    QinghuiTheme(ThemeMode.Light, ThemePalette.Qinghui, AppTextSize.Standard, false) {
        Surface(color = MaterialTheme.colorScheme.background, content = content)
    }
}

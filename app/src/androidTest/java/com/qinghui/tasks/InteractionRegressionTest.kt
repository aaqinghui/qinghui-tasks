package com.qinghui.tasks

import android.accessibilityservice.AccessibilityServiceInfo
import android.graphics.Rect
import android.view.accessibility.AccessibilityWindowInfo
import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.height
import androidx.compose.material3.Text
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.layout.layout
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskCategory
import com.qinghui.tasks.data.TaskChecklistItems
import com.qinghui.tasks.data.TaskPriority
import com.qinghui.tasks.data.TaskProject
import com.qinghui.tasks.data.TaskTagIds
import com.qinghui.tasks.design.QhBottomBar
import com.qinghui.tasks.design.QhBottomBarItem
import com.qinghui.tasks.design.QhButton
import com.qinghui.tasks.design.QhCalendarAgenda
import com.qinghui.tasks.design.QhCalendarFilterStrip
import com.qinghui.tasks.design.QhCalendarMonthPage
import com.qinghui.tasks.design.QhCalendarMonthPager
import com.qinghui.tasks.design.QhCalendarPageHeader
import com.qinghui.tasks.design.QhCalendarSelectedDayTasks
import com.qinghui.tasks.design.QhCalendarYearView
import com.qinghui.tasks.design.QhChip
import com.qinghui.tasks.design.QhDatePickerDialog
import com.qinghui.tasks.design.QhIcon
import com.qinghui.tasks.design.QhIconButton
import com.qinghui.tasks.design.QhIcons
import com.qinghui.tasks.design.QhMatrixQuadrant
import com.qinghui.tasks.design.QhMatrixSection
import com.qinghui.tasks.design.QhIcons as Icons
import com.qinghui.tasks.design.QhOutlinedTextField
import com.qinghui.tasks.design.QhRadioButton
import com.qinghui.tasks.design.QhSwitch
import com.qinghui.tasks.design.QhTaskCheckbox
import com.qinghui.tasks.design.QhTaskRow
import com.qinghui.tasks.design.QhTimePickerDialog
import org.junit.Assert.*
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import kotlin.math.abs
import java.time.YearMonth
import java.time.LocalDate
import androidx.compose.ui.unit.dp
import androidx.compose.ui.graphics.Color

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
        compose.onNodeWithContentDescription("待办").performClick()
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
                        section = QhMatrixSection("左象限", "独立滚动", Color.Red, Color(0xFFFFF1F0)),
                        tasks = leftTasks,
                        contentKey = "left",
                        onTaskClick = {},
                        modifier = Modifier.weight(1f),
                    )
                    QhMatrixQuadrant(
                        section = QhMatrixSection("右象限", "保持位置", Color.Blue, Color(0xFFEDF1FF)),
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
        compose.onNodeWithText("不重复").performClick()
        compose.onNodeWithText("按日期动态生成，不会提前创建未来任务").assertIsDisplayed()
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
        compose.onNodeWithTag("editor-title").performTextReplacement("修改后的任务")
        compose.onNodeWithContentDescription("返回编辑").performClick()
        compose.onNodeWithText("放弃未保存的修改？").assertIsDisplayed()
        compose.onNodeWithText("继续编辑").performClick()
        compose.runOnIdle { assertEquals(0, dismissed) }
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

        compose.onNodeWithText("时间轴任务").assertIsDisplayed().performClick()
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

        compose.onNodeWithContentDescription("保存任务").performClick()
        compose.runOnIdle {
            assertEquals("编辑器任务", saved?.title)
            assertEquals("固定描述", saved?.note)
            assertEquals(date, saved?.date)
        }

        compose.onNodeWithContentDescription("更多设置").performClick()
        compose.onNodeWithText("更多设置 · 本次").assertIsDisplayed()
        compose.onNodeWithText("跳过本次").performClick()
        compose.onNodeWithText("这只会跳过当前日期的一次重复任务，其他日期不受影响。").assertIsDisplayed()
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
                    onBack = {},
                    onAdd = {},
                    onDelete = {},
                    onRefresh = {},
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
    }

    @Test
    fun httpSettingsShowsAccountLoginAndRegistrationFields() {
        compose.setContent {
            TestTheme {
                HttpSettingsDialog(
                    initialUrl = "https://tasks.example.com",
                    accountEmail = "",
                    accountDisplayName = "",
                    workspaceName = "",
                    loggedIn = false,
                    initialAutoSync = true,
                    syncStatus = "",
                    syncing = false,
                    syncingMessage = "",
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
    fun calendarFilterStripTogglesSourcesAndMenus() {
        var selectedCategories by mutableStateOf(emptySet<String>())
        var selectedProject by mutableStateOf("全部")
        var selectedTag by mutableStateOf("全部")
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
                QhCalendarFilterStrip(
                    categories = listOf(
                        TaskCategory("work", "工作", "#E26966"),
                        TaskCategory("study", "学习", "#4D6EF5"),
                    ),
                    projects = projects,
                    selectedCategoryIds = selectedCategories,
                    selectedProjectId = selectedProject,
                    selectedTagId = selectedTag,
                    onToggleCategory = { id ->
                        selectedCategories = if (id in selectedCategories) {
                            selectedCategories - id
                        } else {
                            selectedCategories + id
                        }
                    },
                    onClearCategories = { selectedCategories = emptySet() },
                    onSelectProject = { selectedProject = it },
                    onSelectTag = { selectedTag = it },
                )
            }
        }

        compose.onNodeWithText("全部来源").assertIsSelected()
        compose.onNodeWithTag("calendar-filter-category-work").performClick()
        compose.runOnIdle { assertEquals(setOf("work"), selectedCategories) }
        compose.onNodeWithTag("calendar-filter-project").performClick()
        compose.onNodeWithText("产品发布").performClick()
        compose.runOnIdle { assertEquals("release", selectedProject) }
        compose.onNodeWithTag("calendar-filter-tag").performClick()
        compose.onNodeWithText("#设计").performClick()
        compose.runOnIdle { assertEquals("tag_design", selectedTag) }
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
        compose.onNodeWithTag("calendar-year-month-12").performScrollTo().performClick()
        compose.runOnIdle { assertEquals("2026-12-17", openedMonth) }
    }

    @Test
    fun calendarPageHeaderNavigatesAndChangesModeFromOverflow() {
        var previous = 0
        var next = 0
        var selectedMode: CalendarViewMode? = null
        compose.setContent {
            TestTheme {
                QhCalendarPageHeader(
                    selectedDate = "2026-11-17",
                    calendarViewMode = CalendarViewMode.Month,
                    calendarMonthStyle = CalendarMonthStyle.Schedule,
                    calendarWeekGrid = true,
                    pendingCount = 3,
                    searchOpen = false,
                    onPrevious = { previous++ },
                    onNext = { next++ },
                    onToday = {},
                    onPickDate = {},
                    onSelectMode = { selectedMode = it },
                    onSelectMonthStyle = {},
                    onToggleWeekGrid = {},
                    onOpenDrawer = {},
                    onToggleSearch = {},
                )
            }
        }

        compose.onNodeWithText("2026年11月").assertIsDisplayed()
        compose.onNodeWithContentDescription("上一个时间段").performClick()
        compose.onNodeWithContentDescription("下一个时间段").performClick()
        compose.runOnIdle {
            assertEquals(1, previous)
            assertEquals(1, next)
        }
        compose.onNodeWithTag("calendar-overflow-menu").performClick()
        compose.onNodeWithText("3日视图").performClick()
        compose.runOnIdle { assertEquals(CalendarViewMode.ThreeDay, selectedMode) }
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

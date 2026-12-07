package com.qinghui.tasks

import androidx.activity.BackEventCompat
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertIsSelected
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasSetTextAction
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.isDisplayed
import androidx.compose.ui.test.isDialog
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performScrollToNode
import androidx.compose.ui.test.performTextReplacement
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.swipeRight
import androidx.test.ext.junit.runners.AndroidJUnit4
import com.qinghui.tasks.data.OrganizerKey
import com.qinghui.tasks.data.OrganizerKind
import com.qinghui.tasks.data.ProjectTag
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskFilterCriteria
import com.qinghui.tasks.data.TaskDatabase
import com.qinghui.tasks.data.TaskEvents
import com.qinghui.tasks.data.TaskProject
import com.qinghui.tasks.data.dayPlanItems
import com.qinghui.tasks.data.dayPlanJson
import com.qinghui.tasks.interaction.QhInteractionRules
import com.qinghui.tasks.sync.TaskCategoryStore
import com.qinghui.tasks.sync.TaskProjectStore
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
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
        val key = OrganizerKey(OrganizerKind.DayPlan, Task.today())
        TaskDatabase(context).use { database ->
            try {
                database.upsertAll(listOf(first, second))
                TaskEvents.notifyChanged(context)
                today()
                compose.onNodeWithText("安排今天").performClick()
                compose.onNodeWithTag("day-plan-pick-${first.id}").performClick()
                compose.onNodeWithTag("day-plan-pick-${second.id}").performClick()
                compose.onNodeWithTag("day-plan-save").performClick()
                compose.waitUntil(8_000) { database.organizer().row(key)?.data?.dayPlanItems()?.any { it.taskId == first.id } == true }
                val taskPage = hasAnyAncestor(hasTestTag("main-page-Tasks"))
                compose.waitUntil(8_000) { compose.onAllNodes(taskPage and hasText(first.title)).fetchSemanticsNodes().size == 1 }
                compose.onAllNodes(taskPage and hasText(second.title)).assertCountEquals(1)
                compose.onNode(taskPage and hasText(first.title)).performClick()
                compose.onNodeWithContentDescription("更多设置").performClick()
                compose.onNodeWithText("更多属性").performClick()
                compose.onNodeWithText("截止日").performClick()
                compose.onNodeWithText("选择截止日").assertIsDisplayed()
                compose.onNodeWithText("完成").performClick()
                compose.onNodeWithTag("editor-save-task").performClick()
                compose.waitUntil(8_000) { database.byId(first.id)?.deadlineDate == LocalDate.now().toString() }
                assertEquals("", database.byId(first.id)?.dueDate)
            } finally {
                val store = database.organizer()
                store.row(key)?.data?.dayPlanItems()?.filterNot { it.taskId in setOf(first.id, second.id) }?.let {
                    store.edit(key, dayPlanJson(it))
                }
                database.delete(first.id)
                database.delete(second.id)
                TaskEvents.notifyChanged(context)
            }
        }
    }

    @Test
    fun globalSearchJumpsToTagAndTemplateCreatesTasksThatMoveOnBoard() {
        val context = compose.activity.applicationContext
        val projects = TaskProjectStore(context)
        val originalProjects = projects.all()
        val fixture = UUID.randomUUID().toString()
        val suffix = fixture.take(6)
        val label = "验收专用$suffix"
        val source = TaskProject(fixture, "模板验收清单$suffix", "#4772FA", tags = listOf(ProjectTag(name = label)))
        val original = Task(id = UUID.randomUUID().toString(), title = "模板验收任务", projectId = source.id)
        val copyName = "套用后的验收清单$suffix"
        TaskDatabase(context).use { database ->
            try {
                projects.save(originalProjects + source)
                database.save(original)
                TaskEvents.notifyChanged(context)
                today()
                compose.onNode(hasContentDescription("搜索任务") and hasAnyAncestor(hasTestTag("main-page-Tasks"))).performClick()
                compose.onNodeWithText("全部清单").assertIsSelected()
                compose.onNodeWithTag("header-search-input").performTextReplacement(label)
                val tag = "search-tag-${source.id}-${source.tags.single().id}"
                compose.waitUntil(8_000) { compose.onAllNodes(hasTestTag(tag)).fetchSemanticsNodes().isNotEmpty() }
                compose.onNodeWithTag(tag).performClick()
                compose.onNode(hasText(source.name) and hasAnyAncestor(hasTestTag("main-page-Tasks"))).assertIsDisplayed()
                compose.runOnUiThread { compose.activity.onBackPressedDispatcher.onBackPressed() }
                compose.waitUntil(8_000) { compose.onAllNodes(hasTestTag(tag)).fetchSemanticsNodes().isNotEmpty() }
                compose.runOnUiThread { compose.activity.onBackPressedDispatcher.onBackPressed() }

                openDrawer()
                compose.onNodeWithText(source.name).performClick()
                compose.onNodeWithText("保存为模板").assertDoesNotExist()
                compose.onNodeWithContentDescription("更多操作").performClick()
                compose.onNodeWithText("保存为模板").performClick()
                compose.onNodeWithText("确认").performClick()
                compose.waitUntil(8_000) { compose.onAllNodes(hasText("套用模板")).fetchSemanticsNodes().isNotEmpty() }
                val templates = compose.onAllNodesWithText("套用模板")
                templates[templates.fetchSemanticsNodes().lastIndex].performClick()
                compose.onNodeWithTag("template-name").performTextReplacement(copyName)
                compose.onNodeWithText("确认").performClick()
                compose.waitUntil(8_000) { projects.all().any { it.name == copyName } }
                val projectId = projects.all().single { it.name == copyName }.id
                val created = database.activeProjectTasks(projectId).single()
                val taskHome = hasAnyAncestor(hasTestTag("main-page-Tasks"))
                val destination = compose.onNode(hasText(copyName) and taskHome)
                val boardControl = compose.onNode(hasText("看板") and hasClickAction() and taskHome)
                compose.waitUntil(8_000) {
                    !compose.onNodeWithText("清单模板").isDisplayed() && destination.isDisplayed() && boardControl.isDisplayed()
                }
                boardControl.performClick()
                val moveCard = compose.onNode(hasText("移到…") and hasAnyAncestor(hasTestTag("board-card-${created.id}")))
                compose.waitUntil(8_000) { moveCard.isDisplayed() }
                moveCard.performClick()
                compose.onNodeWithTag("move-to-column-completed").performClick()
                compose.waitUntil(8_000) { database.byId(created.id)?.completed == true }
                assertNotNull(database.byId(created.id)?.completedAt)
            } finally {
                database.delete(original.id)
                val store = database.organizer()
                val copies = store.rows(OrganizerKind.Project).filter { it.label == copyName }
                copies.forEach { project ->
                    database.activeProjectTasks(project.key.id).forEach { database.delete(it.id) }
                    database.writableDatabase.delete("organizer", "kind = ? AND id = ?", arrayOf(project.key.kind.wire, project.key.id))
                }
                store.rows(OrganizerKind.ListTemplate).filter { it.label == source.name }.forEach {
                    database.writableDatabase.delete("organizer", "kind = ? AND id = ?", arrayOf(it.key.kind.wire, it.key.id))
                }
                projects.save(originalProjects)
                TaskEvents.notifyChanged(context)
            }
        }
    }

    @Test
    fun commonSearchDefaultsToWorkspaceAndRetainsQueryWhenNarrowing() {
        val context = compose.activity.applicationContext
        val today = LocalDate.now()
        val upcoming = Task(
            id = UUID.randomUUID().toString(),
            title = "跨日期验收合成任务",
            dueDate = today.plusDays(42).toString(),
        )
        val scheduled = Task(id = UUID.randomUUID().toString(), title = "今天验收合成任务", dueDate = today.toString())
        val overdue = Task(id = UUID.randomUUID().toString(), title = "逾期验收合成任务", dueDate = today.minusDays(2).toString())

        TaskDatabase(context).use { database ->
            try {
                database.upsertAll(listOf(upcoming, scheduled, overdue))
                TaskEvents.notifyChanged(context)
                today()
                compose.onNode(hasContentDescription("搜索任务") and hasAnyAncestor(hasTestTag("main-page-Tasks"))).performClick()
                compose.onNodeWithText("全部清单").assertIsSelected()
                val input = compose.onNodeWithTag("header-search-input")
                val entryBounds = input.fetchSemanticsNode().boundsInRoot
                input.performTextReplacement("  ${upcoming.title}  ")
                val distant = hasTestTag("search-task-${upcoming.id}")
                compose.waitUntil(8_000) { compose.onAllNodes(distant).fetchSemanticsNodes().size == 1 }
                compose.onNode(distant).performClick()
                compose.onNodeWithTag("editor-title").assertIsDisplayed()
                compose.onNode(hasContentDescription("关闭任务详情")).performClick()
                compose.onNodeWithText("全部清单").assertIsSelected()
                compose.onNode(distant).assertIsDisplayed()

                input.performClick()
                compose.onNodeWithText("当前范围").performClick()
                input.assertIsFocused()
                compose.onNodeWithText("当前范围").assertIsSelected()
                assertEquals(entryBounds, input.fetchSemanticsNode().boundsInRoot)
                compose.onNodeWithTag("nav-Tasks").assertIsDisplayed()
                compose.onNode(hasText("今天") and hasAnyAncestor(hasTestTag("main-page-Tasks"))).assertIsDisplayed()
                compose.onNodeWithText("没有找到匹配任务").assertIsDisplayed()
                input.performTextReplacement(" ${overdue.title} ")
                compose.onNode(hasText(overdue.title) and hasAnyAncestor(hasTestTag("main-page-Tasks"))).assertIsDisplayed()
                input.performTextReplacement(" ${scheduled.title} ")
                compose.onNode(hasText(scheduled.title) and hasAnyAncestor(hasTestTag("main-page-Tasks"))).assertIsDisplayed()
                compose.onNodeWithText("全部清单").performClick()
                val current = hasTestTag("search-task-${scheduled.id}")
                compose.waitUntil(8_000) { compose.onAllNodes(current).fetchSemanticsNodes().size == 1 }
                compose.runOnUiThread { compose.activity.onBackPressedDispatcher.onBackPressed() }
                compose.onNode(hasContentDescription("搜索任务") and hasAnyAncestor(hasTestTag("main-page-Tasks"))).performClick()
                compose.onNodeWithText("全部清单").assertIsSelected()
                compose.onNodeWithText("任务、清单或标签").assertIsDisplayed()
            } finally {
                listOf(upcoming, scheduled, overdue).forEach { database.delete(it.id) }
                TaskEvents.notifyChanged(context)
            }
        }
    }

    @Test
    fun returningFromListResultKeepsTheWorkspaceResultPosition() {
        val context = compose.activity.applicationContext
        val projects = TaskProjectStore(context)
        val originalProjects = projects.all()
        val keyword = "位置验收" + UUID.randomUUID().toString().take(6)
        val project = TaskProject(id = UUID.randomUUID().toString(), name = "${keyword}清单", color = "#4D6EF5")
        val filler = List(32) { index -> Task(title = "${keyword}任务$index") }

        TaskDatabase(context).use { database ->
            try {
                projects.save(originalProjects + project)
                database.upsertAll(filler)
                TaskEvents.notifyChanged(context)
                today()
                compose.onNode(hasContentDescription("搜索任务") and hasAnyAncestor(hasTestTag("main-page-Tasks"))).performClick()
                compose.onNodeWithTag("header-search-input").performTextReplacement(keyword)
                val results = hasTestTag("global-search-results")
                val projectResult = hasTestTag("search-project-${project.id}")
                compose.waitUntil(8_000) { compose.onAllNodes(results).fetchSemanticsNodes().size == 1 }
                compose.onNode(results).performScrollToNode(projectResult)
                compose.onNode(projectResult).performClick()
                compose.onAllNodes(hasText(project.name) and hasAnyAncestor(hasTestTag("main-page-Tasks")))[0].assertIsDisplayed()
                compose.runOnUiThread { compose.activity.onBackPressedDispatcher.onBackPressed() }
                compose.waitUntil(8_000) { compose.onAllNodes(projectResult).fetchSemanticsNodes().size == 1 }
                compose.onNode(projectResult).assertIsDisplayed()
            } finally {
                filler.forEach { database.delete(it.id) }
                projects.save(originalProjects)
                TaskEvents.notifyChanged(context)
            }
        }
    }

    @Test
    fun reviewAndRecentDeletionHaveWorkingRoutesAndRestoreKeepsSnapshot() {
        val context = compose.activity.applicationContext
        val task = Task(id = UUID.randomUUID().toString(), title = "回顾验收遗留", dueDate = Task.today(), deadlineDate = Task.today())
        val child = task.copy(id = UUID.randomUUID().toString(), title = "独立删除子项", parentId = task.id)
        TaskDatabase(context).use { database ->
            try {
                database.upsertAll(listOf(task, child))
                database.softDelete(child.id, preserveForBackup = false)
                TaskEvents.notifyChanged(context)
                today()
                compose.onNodeWithText("每周回顾").assertDoesNotExist()
                compose.onNode(hasContentDescription("更多操作") and hasAnyAncestor(hasTestTag("main-page-Tasks"))).performClick()
                compose.onNodeWithText("每周回顾").performClick()
                compose.waitUntil(8_000) { compose.onAllNodes(hasText("待跟进", substring = true)).fetchSemanticsNodes().isNotEmpty() }
                compose.onNodeWithTag("review-reschedule-${task.id}").performClick()
                compose.onNodeWithText("安排遗留任务").assertIsDisplayed()
                compose.onNodeWithText("完成").performClick()
                compose.waitUntil(8_000) { compose.onAllNodes(hasText("已安排到", substring = true)).fetchSemanticsNodes().isNotEmpty() }
                assertEquals(task.deadlineDate, database.byId(task.id)?.deadlineDate)
                compose.runOnUiThread { compose.activity.onBackPressedDispatcher.onBackPressed() }

                database.softDelete(task.id, preserveForBackup = false)
                TaskEvents.notifyChanged(context)
                openDrawer()
                compose.onNodeWithTag("drawer-route-最近删除").performScrollTo().performClick()
                compose.onNodeWithTag("restore-task-${task.id}").performClick()
                compose.waitUntil(8_000) { database.byId(task.id)?.deleted == false }
                assertEquals(task.id, database.byId(child.id)?.parentId)
                assertEquals(true, database.byId(child.id)?.deleted)
                assertEquals(task.deadlineDate, database.byId(task.id)?.deadlineDate)
            } finally {
                database.delete(task.id)
                database.delete(child.id)
                TaskEvents.notifyChanged(context)
            }
        }
    }

    @Test
    fun recentDeletionCanBePurgedAndUndoneFromItsRow() {
        val context = compose.activity.applicationContext
        val task = Task(id = UUID.randomUUID().toString(), title = "回收站直接删除")
        TaskDatabase(context).use { database ->
            try {
                database.upsertAll(listOf(task))
                database.softDelete(task.id, preserveForBackup = false)
                assertEquals(listOf(task.id), database.recentlyDeleted().map { it.id })
                TaskEvents.notifyChanged(context)
                openDrawer()
                compose.onNodeWithTag("drawer-route-最近删除").performScrollTo().performClick()
                compose.waitUntil(8_000) {
                    compose.onAllNodes(hasTestTag("delete-task-${task.id}")).fetchSemanticsNodes().size == 1
                }
                compose.onNodeWithTag("delete-task-${task.id}").performClick()
                compose.onNodeWithText("删除这条任务？").assertIsDisplayed()
                compose.onNode(
                    hasText("删除") and
                        hasClickAction() and
                        hasAnyAncestor(isDialog()),
                ).performClick()
                compose.waitUntil(8_000) { database.byId(task.id)?.purgedAt != null }
                compose.onNodeWithTag("delete-task-${task.id}").assertDoesNotExist()
                compose.onNodeWithText("撤销").performClick()
                compose.waitUntil(8_000) { database.byId(task.id)?.purgedAt == null }
                compose.onNodeWithTag("delete-task-${task.id}").assertIsDisplayed()
            } finally {
                database.delete(task.id)
                TaskEvents.notifyChanged(context)
            }
        }
    }

    @Test
    fun recentlyDeletedRetentionSettingHidesExpiredTasks() {
        val context = compose.activity.applicationContext
        val task = Task(
            id = UUID.randomUUID().toString(),
            title = "保留时间到期任务",
            deleted = true,
            deletedAt = System.currentTimeMillis() - 8L * 24L * 60L * 60L * 1000L,
            dirty = false,
        )
        TaskDatabase(context).use { database ->
            try {
                database.upsertAll(listOf(task))
                TaskEvents.notifyChanged(context)
                openDrawer()
                compose.onNodeWithText("设置").performScrollTo().performClick()
                compose.onNode(
                    hasText("最近删除") and hasAnyAncestor(hasTestTag("settings-list")),
                ).performScrollTo().performClick()
                compose.onNodeWithText("7 天").performClick()
                compose.waitUntil(8_000) { database.byId(task.id)?.purgedAt != null }
            } finally {
                database.delete(task.id)
                runBlocking {
                    AppPreferences(context).setTrashRetentionDays(QhInteractionRules.trashRetentionDefaultDays)
                }
                TaskEvents.notifyChanged(context)
            }
        }
    }

    @Test
    fun editingFromSavedFilterResultsKeepsItsIdAndNamedPage() {
        val store = TaskFilterStore(compose.activity)
        val name = "筛选验收" + UUID.randomUUID().toString().take(6)
        val original = requireNotNull(store.storeDefinition(null, name, TaskFilterCriteria(priority = "high")))
        val renamed = name + "改"
        try {
            compose.activityRule.scenario.recreate()
            compose.onNodeWithTag("nav-Tasks").performClick()
            openDrawer()
            compose.onNodeWithText(name).performScrollTo().performClick()
            val taskPage = hasAnyAncestor(hasTestTag("main-page-Tasks"))
            compose.onNode(taskPage and hasContentDescription("更多操作")).performClick()
            compose.onNodeWithText("编辑筛选器").performClick()
            compose.onNode(hasSetTextAction()).performTextReplacement(renamed)
            compose.onNodeWithText("低").performScrollTo().performClick()
            compose.onNodeWithText("保存筛选器").performClick()

            compose.onNode(taskPage and hasText(renamed)).assertIsDisplayed()
            val saved = store.all().single { it.id == original.id }
            assertEquals(renamed, saved.name)
            assertEquals("low", saved.criteria.priority)
            assertEquals(original.version + 1, saved.version)
            openDrawer()
            compose.onNodeWithTag("drawer-route-已完成").performScrollTo().performClick()
            compose.onNodeWithContentDescription("返回").assertIsDisplayed()
            compose.runOnIdle { compose.activity.onBackPressedDispatcher.onBackPressed() }
            compose.onNode(taskPage and hasText(renamed)).assertIsDisplayed()
            assertEquals(original.id, TaskUiStateStore(compose.activity).load().activeFilterId)
            today()
        } finally {
            store.delete(original)
        }
    }

    @Test
    fun returningFromDrawerToolsRestoresDrawerSwipe() {
        val context = compose.activity.applicationContext
        val database = TaskDatabase(context)
        val fixture = UUID.randomUUID().toString().take(6)
        val tasks = (1..30).map { index ->
            Task(
                id = UUID.randomUUID().toString(),
                title = "侧栏来源任务-$fixture-$index",
                dueDate = LocalDate.now().plusDays(
                    if (index == 30) 7L else ((index - 1) % 5 + 1).toLong(),
                ).toString(),
                dirty = false,
            )
        }
        try {
            database.upsertAll(tasks)
            TaskEvents.notifyChanged(context)
            today()
            openDrawer()
            compose.onNodeWithTag("drawer-route-未来 7 天").performScrollTo().performClick()

            val taskPage = hasAnyAncestor(hasTestTag("main-page-Tasks"))
            val marker = tasks.last().title
            compose.waitUntil(8_000) {
                compose.onAllNodes(hasTestTag("task-page-list")).fetchSemanticsNodes().isNotEmpty()
            }
            compose.onNodeWithTag("task-page-list").performScrollToNode(hasText(marker))
            compose.onNode(taskPage and hasText(marker)).assertIsDisplayed()

            val store = TaskUiStateStore(context)
            compose.waitUntil(8_000) { store.load().tab == TaskTab.Upcoming.name }
            val source = store.load()
            for (destination in listOf(
                "drawer-route-已完成",
                "drawer-route-最近删除",
                "drawer-route-管理",
                "drawer-route-设置",
            )) {
                openDrawer()
                compose.onNodeWithTag(destination).performScrollTo().performClick()
                compose.waitForIdle()

                predictiveBack()
                compose.waitForIdle()
                assertSourceRestored(source, marker)
                compose.onNodeWithTag("drawer-destination").performTouchInput {
                    swipeRight(startX = 1f, endX = width * 0.8f, durationMillis = 300)
                }
                compose.onNodeWithTag("drawer-route-今天").assertIsDisplayed()

                compose.runOnUiThread { compose.activity.onBackPressedDispatcher.onBackPressed() }
                compose.waitForIdle()
            }
        } finally {
            tasks.forEach { database.delete(it.id) }
            database.close()
            TaskEvents.notifyChanged(context)
        }
    }

    private fun assertSourceRestored(expected: TaskUiState, marker: String) {
        val taskPage = hasAnyAncestor(hasTestTag("main-page-Tasks"))
        compose.onNode(taskPage and hasText("未来 7 天")).assertIsDisplayed()
        compose.onNode(taskPage and hasText(marker)).assertIsDisplayed()
        val actual = TaskUiStateStore(compose.activity).load()
        assertEquals(expected.tab, actual.tab)
        assertEquals(expected.section, actual.section)
        assertEquals(expected.selectedCategory, actual.selectedCategory)
        assertEquals(expected.selectedTagId, actual.selectedTagId)
        assertEquals(expected.selectedProjectId, actual.selectedProjectId)
        assertEquals(expected.selectedFolderId, actual.selectedFolderId)
        assertEquals(expected.activeFilterId, actual.activeFilterId)
        assertEquals(expected.selectedPriority, actual.selectedPriority)
        assertEquals(expected.selectedDateScope, actual.selectedDateScope)
        assertEquals(expected.includeCompleted, actual.includeCompleted)
    }

    private fun predictiveBack() {
        compose.runOnUiThread {
            val dispatcher = compose.activity.onBackPressedDispatcher
            dispatcher.dispatchOnBackStarted(BackEventCompat(0f, 400f, 0f, BackEventCompat.EDGE_LEFT))
            dispatcher.dispatchOnBackProgressed(BackEventCompat(0f, 400f, 0.8f, BackEventCompat.EDGE_LEFT))
            dispatcher.onBackPressed()
        }
    }

    @Test
    fun creatingCategoryInManagementPreservesTaskHome() {
        val store = TaskCategoryStore(compose.activity)
        val name = "临时分类" + UUID.randomUUID().toString().take(6)
        try {
            today()
            openDrawer()
            compose.onNodeWithText("所有任务").performClick()
            openDrawer()
            compose.onNodeWithText("管理").performScrollTo().performClick()
            compose.onNodeWithText("分类").performClick()
            compose.onNodeWithText("新建").performClick()
            compose.onNodeWithTag("qh-new-category-name").performTextReplacement(name)
            compose.onNodeWithText("创建").performClick()
            compose.waitUntil(8_000) { store.active().any { it.name == name } }
            compose.onNodeWithContentDescription("返回").performClick()
            val page = hasAnyAncestor(hasTestTag("main-page-Tasks"))
            compose.onNode(page and hasText("所有任务")).assertIsDisplayed()
            assertEquals("全部", TaskUiStateStore(compose.activity).load().selectedCategory)
        } finally {
            store.save(store.all().filterNot { it.name == name })
        }
    }

    private fun openDrawer() {
        compose.onNode(hasContentDescription("打开清单导航") and hasAnyAncestor(hasTestTag("main-page-Tasks"))).performClick()
    }

    private fun today() {
        compose.onNodeWithTag("nav-Tasks").performClick()
        openDrawer()
        compose.onNodeWithTag("drawer-route-今天").performClick()
    }
}

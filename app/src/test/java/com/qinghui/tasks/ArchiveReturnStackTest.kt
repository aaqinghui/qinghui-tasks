package com.qinghui.tasks

import androidx.activity.BackEventCompat
import androidx.activity.ComponentActivity
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.Text
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollToIndex
import androidx.compose.ui.unit.dp
import androidx.test.ext.junit.runners.AndroidJUnit4
import com.qinghui.tasks.appearance.QhAppearanceScene
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskKanbanStatus
import com.qinghui.tasks.data.TaskPriority
import com.qinghui.tasks.data.TaskProject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.annotation.Config

@RunWith(AndroidJUnit4::class)
@Config(sdk = [35], qualifiers = "w390dp-h844dp")
// Covers the archive return stack, the production archive/editor back entry points and the
// shared PageTransition back mechanics. The generic layer test below proves host consumption
// and scroll retention, not QhTaskEditor internals; IME, window focus and real system gestures
// stay device checks.
class ArchiveReturnStackTest {
    @get:Rule
    val compose = createAndroidComposeRule<ComponentActivity>()

    @Test
    fun archiveReturnsToItsSettingsChildBeforeTheSettingsRoot() {
        val settings = SettingsNavigationState()
            .reduce(SettingsNavigationAction.OpenSettings)
            .reduce(
                SettingsNavigationAction.OpenHomeItem(
                    SettingsDestination.CompletedOptions,
                    fromProfile = false,
                ),
            )
        val withArchive = ShellBackState(
            showCompletedTasks = true,
            settingsNavigation = settings,
            showManagement = false,
            searchOpen = false,
            drawerVisible = false,
            mainSection = MainSection.Profile,
            rootMainSection = MainSection.Tasks,
        )

        assertEquals(ShellBackAction.CloseCompletedTasks, withArchive.backAction)
        val afterArchive = withArchive.copy(showCompletedTasks = false)
        assertEquals(ShellBackAction.NavigateSettingsBack, afterArchive.backAction)

        val afterChild = settings.reduce(SettingsNavigationAction.Back)
        assertEquals(listOf(SettingsDestination.Root), afterChild.stack)
        assertEquals(SettingsDestination.Root, afterChild.current)
        assertTrue(afterChild.isOpen)
        val afterRoot = afterChild.reduce(SettingsNavigationAction.Back)
        assertFalse(afterRoot.isOpen)
    }

    @Test
    fun productionArchiveConsumesSystemBackOnce() {
        var archiveVisible by mutableStateOf(false)
        var backs = 0
        val task = Task(
            id = "done",
            title = "已完成任务",
            completed = true,
            completedAt = System.currentTimeMillis(),
        )

        compose.setContent {
            QhAppearanceScene("archive") {
                PageTransition(
                    visible = archiveVisible,
                    onBack = {
                        backs += 1
                        archiveVisible = false
                    },
                ) {
                    CompletedTasksArchiveScreen(
                        tasks = listOf(task),
                        categories = emptyList(),
                        projects = TaskProject.defaultProjects,
                        kanbanStatuses = TaskKanbanStatus.defaultStatuses,
                        onBack = {
                            backs += 1
                            archiveVisible = false
                        },
                        onToggle = {},
                        onEdit = {},
                        onTaskQuickActions = {},
                        onSkipOccurrence = {},
                    )
                }
            }
        }
        compose.runOnIdle { archiveVisible = true }
        compose.waitForIdle()

        compose.runOnIdle { compose.activity.onBackPressedDispatcher.onBackPressed() }
        compose.waitForIdle()

        assertEquals(1, backs)
        assertFalse(archiveVisible)
    }

    @Test
    fun productionEditorTopBackClosesOnlyTheEditor() {
        var editorVisible by mutableStateOf(false)
        var dismissed = 0
        val task = Task(id = "edit", title = "编辑任务")

        compose.setContent {
            Box(Modifier.fillMaxSize()) {
                if (editorVisible) {
                    QhTaskEditor(
                        initialTask = task,
                        saving = false,
                        initialTitle = task.title,
                        initialNote = "",
                        categories = emptyList(),
                        kanbanStatuses = TaskKanbanStatus.defaultStatuses,
                        projects = TaskProject.defaultProjects,
                        taskOptions = listOf(task),
                        defaultProjectId = "inbox",
                        defaultCategoryId = "life",
                        defaultTagIdsJson = "[]",
                        defaultPriority = TaskPriority.NONE,
                        defaultDueDate = "",
                        defaultDueTime = "",
                        defaultReminderTimesJson = "",
                        onDismiss = {
                            dismissed += 1
                            editorVisible = false
                        },
                        onProjectTagsChanged = { _, _ -> },
                        onSave = {},
                        onDelete = {},
                    )
                }
            }
        }
        compose.runOnIdle { editorVisible = true }
        compose.waitForIdle()

        compose.onNodeWithContentDescription("关闭任务详情").performClick()
        compose.waitForIdle()

        assertEquals(1, dismissed)
        assertFalse(editorVisible)
    }

    @Test
    fun productionEditorAdvancedLayerClosesBeforeTheEditor() {
        var editorVisible by mutableStateOf(false)
        var dismissed = 0
        val task = Task(id = "edit", title = "编辑任务")

        compose.setContent {
            Box(Modifier.fillMaxSize()) {
                if (editorVisible) {
                    QhTaskEditor(
                        initialTask = task,
                        saving = false,
                        initialTitle = task.title,
                        initialNote = "",
                        categories = emptyList(),
                        kanbanStatuses = TaskKanbanStatus.defaultStatuses,
                        projects = TaskProject.defaultProjects,
                        taskOptions = listOf(task),
                        defaultProjectId = "inbox",
                        defaultCategoryId = "life",
                        defaultTagIdsJson = "[]",
                        defaultPriority = TaskPriority.NONE,
                        defaultDueDate = "",
                        defaultDueTime = "",
                        defaultReminderTimesJson = "",
                        onDismiss = {
                            dismissed += 1
                            editorVisible = false
                        },
                        onProjectTagsChanged = { _, _ -> },
                        onSave = {},
                        onDelete = {},
                    )
                }
            }
        }
        compose.runOnIdle { editorVisible = true }
        compose.waitForIdle()

        compose.onNodeWithContentDescription("更多设置").performClick()
        compose.waitForIdle()
        compose.onNodeWithText("更多属性").performClick()
        compose.waitForIdle()
        compose.onNodeWithContentDescription("返回编辑").performClick()
        compose.waitForIdle()

        assertEquals(0, dismissed)
        assertTrue(editorVisible)

        compose.onNodeWithContentDescription("关闭任务详情").performClick()
        compose.waitForIdle()
        assertEquals(1, dismissed)
        assertFalse(editorVisible)
    }

    @Test
    fun pageTransitionLayersConsumeOneBackAtATimeAndKeepScroll() {
        var archiveVisible by mutableStateOf(true)
        var editorVisible by mutableStateOf(false)
        var archiveBacks = 0
        var editorBacks = 0
        val listState = LazyListState()

        compose.setContent {
            Box(Modifier.fillMaxSize()) {
                PageTransition(
                    visible = archiveVisible,
                    onBack = {
                        archiveBacks += 1
                        archiveVisible = false
                    },
                ) {
                    LazyColumn(
                        state = listState,
                        modifier = Modifier.fillMaxSize().testTag("archive-list"),
                    ) {
                        items(20) { index ->
                            Text("归档任务 $index", Modifier.height(48.dp))
                        }
                    }
                }
                PageTransition(
                    visible = editorVisible,
                    onBack = {
                        editorBacks += 1
                        editorVisible = false
                    },
                ) {
                    Box(Modifier.fillMaxSize().background(Color.White).testTag("editor-page")) {
                        Box(
                            Modifier
                                .testTag("editor-top-back")
                                .height(48.dp)
                                .clickable {
                                    editorBacks += 1
                                    editorVisible = false
                                },
                        )
                    }
                }
            }
        }
        compose.waitForIdle()

        compose.onNodeWithTag("archive-list").performScrollToIndex(6)
        val anchor = compose.runOnIdle { listState.firstVisibleItemIndex }
        assertTrue(anchor > 0)

        compose.runOnIdle { editorVisible = true }
        compose.waitForIdle()
        compose.onNodeWithTag("editor-page").assertIsDisplayed()
        assertEquals(anchor, compose.runOnIdle { listState.firstVisibleItemIndex })

        // A cancelled system back gesture leaves the editor and the archive where they were.
        val dispatcher = compose.activity.onBackPressedDispatcher
        compose.runOnIdle {
            dispatcher.dispatchOnBackStarted(BackEventCompat(0f, 400f, 0f, BackEventCompat.EDGE_LEFT))
        }
        compose.runOnIdle {
            dispatcher.dispatchOnBackProgressed(BackEventCompat(0f, 400f, 0.4f, BackEventCompat.EDGE_LEFT))
        }
        compose.runOnIdle { dispatcher.dispatchOnBackCancelled() }
        compose.waitForIdle()
        compose.onNodeWithTag("editor-page").assertIsDisplayed()
        assertEquals(0, editorBacks)
        assertEquals(anchor, compose.runOnIdle { listState.firstVisibleItemIndex })

        // The editor's top back closes only the editor.
        compose.onNodeWithTag("editor-top-back").performClick()
        compose.waitForIdle()
        compose.onNodeWithTag("editor-page").assertDoesNotExist()
        assertEquals(1, editorBacks)
        compose.onNodeWithTag("archive-list").assertIsDisplayed()
        assertEquals(anchor, compose.runOnIdle { listState.firstVisibleItemIndex })

        // System back does the same, one layer per press.
        compose.runOnIdle { editorVisible = true }
        compose.waitForIdle()
        compose.runOnIdle { dispatcher.onBackPressed() }
        compose.waitForIdle()
        compose.onNodeWithTag("editor-page").assertDoesNotExist()
        assertEquals(2, editorBacks)
        compose.onNodeWithTag("archive-list").assertIsDisplayed()
        assertEquals(anchor, compose.runOnIdle { listState.firstVisibleItemIndex })

        compose.runOnIdle { dispatcher.onBackPressed() }
        compose.waitForIdle()
        compose.onNodeWithTag("archive-list").assertDoesNotExist()
        assertEquals(1, archiveBacks)
    }
}

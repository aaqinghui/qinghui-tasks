package com.qinghui.tasks

import android.accessibilityservice.AccessibilityServiceInfo
import android.graphics.Rect
import android.view.accessibility.AccessibilityWindowInfo
import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.Box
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
import com.qinghui.tasks.data.TaskPriority
import com.qinghui.tasks.data.TaskProject
import org.junit.Assert.*
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import kotlin.math.abs
import java.time.YearMonth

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

}

@Composable
internal fun TestTheme(content: @Composable () -> Unit) {
    QinghuiTheme(ThemeMode.Light, ThemePalette.Qinghui, AppTextSize.Standard, false) {
        Surface(color = MaterialTheme.colorScheme.background, content = content)
    }
}

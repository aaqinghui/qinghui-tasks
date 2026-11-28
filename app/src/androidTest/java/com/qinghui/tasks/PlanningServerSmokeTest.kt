package com.qinghui.tasks

import android.util.Log
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.longClick
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollToNode
import androidx.compose.ui.test.performTextReplacement
import androidx.compose.ui.test.performTouchInput
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.qinghui.tasks.data.OrganizerKey
import com.qinghui.tasks.data.OrganizerKind
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskDatabase
import com.qinghui.tasks.data.dayPlanItems
import com.qinghui.tasks.sync.HttpSettingsStore
import org.junit.Assert.assertEquals
import org.junit.Assume.assumeTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

@RunWith(AndroidJUnit4::class)
class PlanningServerSmokeTest {
    @get:Rule val compose = createAndroidComposeRule<MainActivity>()

    @Test
    fun signsInAndWritesAndroidMarkerAndOrderedPlanThroughProduct() {
        val arguments = InstrumentationRegistry.getArguments()
        val email = arguments.getString("fixtureEmail").orEmpty()
        val password = arguments.getString("fixturePassword").orEmpty()
        val url = arguments.getString("fixtureUrl").orEmpty()
        assumeTrue(email.isNotBlank() && password.isNotBlank() && url == "http://127.0.0.1:18436")
        val context = compose.activity.applicationContext
        val settings = HttpSettingsStore(context)
        require(settings.accountEmail().isBlank() || settings.accountEmail() == email) { "请使用隔离的合成联调用户" }

        compose.onNodeWithTag("nav-Tasks").performClick()
        if (!settings.isConfigured()) {
            openDrawer()
            compose.onNodeWithContentDescription("设置").performClick()
            compose.onNodeWithTag("settings-list").performScrollToNode(hasText("同步与备份"))
            compose.onNodeWithText("同步与备份").performClick()
            compose.onNodeWithTag("qh-sync-configure-http").performClick()
            compose.onNodeWithTag("qh-sync-url").performTextReplacement(url)
            compose.onNodeWithTag("qh-sync-email").performTextReplacement(email)
            compose.onNodeWithTag("qh-sync-password").performTextReplacement(password)
            compose.onNodeWithText("登录并同步").performClick()
            compose.waitUntil(20_000) { settings.isConfigured() }
            compose.waitUntil(12_000) { compose.onAllNodes(hasText("服务器已配置")).fetchSemanticsNodes().isNotEmpty() }
            back()
            back()
        }
        compose.onNodeWithTag("nav-Tasks").performClick()
        openDrawer()
        compose.onNodeWithTag("drawer-route-今天").performClick()

        val key = OrganizerKey(OrganizerKind.DayPlan, Task.today())
        TaskDatabase(context).use { db ->
            val marker = ensureCloudTask(db, "联调·安卓起点", setDeadline = true)
            val follower = ensureCloudTask(db, "联调·安卓排序样本")
            assertEquals(Task.today(), db.byId(marker.id)?.deadlineDate)
            compose.onNodeWithText("安排今天").performClick()
            val already = db.organizer().row(key)?.data?.dayPlanItems().orEmpty().map { it.taskId }
            if (marker.id !in already) compose.onNodeWithTag("day-plan-pick-${marker.id}").performClick()
            if (follower.id !in already) compose.onNodeWithTag("day-plan-pick-${follower.id}").performClick()
            compose.onNodeWithTag("day-plan-save").performClick()
            compose.waitUntil(25_000) {
                val day = db.organizer().row(key)
                day != null && day.snapshot.version > 0 && !day.dirty
            }
            val day = checkNotNull(db.organizer().row(key))
            val ids = day.data.dayPlanItems().map { it.taskId }
            check(ids.indexOf(marker.id) >= 0 && ids.indexOf(follower.id) > ids.indexOf(marker.id)) { "服务器回执未保留手选顺序" }
            val harmony = db.all().firstOrNull { it.title == "联调·鸿蒙起点" }
            Log.i("QinghuiPlanningQA",
                "androidMarkerVersion=${marker.serverVersion} deadline=${marker.deadlineDate} dayPlanVersion=${day.snapshot.version} " +
                    "dayPlanCount=${ids.size} organizerCursor=${db.organizer().cursor()} " +
                    "harmonyMarkerRead=${harmony != null} harmonyDeadline=${harmony?.deadlineDate.orEmpty()}")
            verifyRestore(db)
        }
    }

    private fun verifyRestore(db: TaskDatabase) {
        val task = ensureCloudTask(db, "联调·安卓恢复样本")
        compose.onNode(hasText(task.title) and hasAnyAncestor(hasTestTag("main-page-Tasks")))
            .performTouchInput { longClick() }
        compose.onNodeWithText("删除任务").performClick()
        compose.onNodeWithText("删除").performClick()
        compose.waitUntil(25_000) {
            db.byId(task.id)?.let { it.deleted && !it.dirty && it.serverVersion > task.serverVersion } == true
        }
        val deletedVersion = checkNotNull(db.byId(task.id)).serverVersion
        openDrawer()
        compose.onNodeWithTag("drawer-route-最近删除").performClick()
        compose.onNodeWithTag("restore-task-${task.id}").performClick()
        compose.waitUntil(25_000) {
            db.byId(task.id)?.let { !it.deleted && !it.dirty && it.serverVersion > deletedVersion } == true
        }
        Log.i("QinghuiPlanningQA", "remoteRestoreDeletedVersion=$deletedVersion restoredVersion=${db.byId(task.id)?.serverVersion}")
    }

    private fun ensureCloudTask(db: TaskDatabase, title: String, setDeadline: Boolean = false): Task {
        if (db.all().none { it.title == title }) {
            compose.onNodeWithContentDescription("添加任务").performClick()
            compose.onNodeWithTag("quick-add-title").performTextReplacement(title)
            compose.onNodeWithTag("quick-add-more").performClick()
            compose.onNodeWithText("详细设置").performClick()
            if (setDeadline) {
                compose.onNodeWithContentDescription("更多设置").performClick()
                compose.onNodeWithText("更多属性").performClick()
                compose.onNodeWithText("截止日").performClick()
                compose.onNodeWithText("完成").performClick()
            }
            compose.onNodeWithTag("editor-save-task").performClick()
        }
        compose.waitUntil(25_000) {
            db.all().any { it.title == title && it.serverVersion > 0 && !it.dirty }
        }
        return db.all().single { it.title == title }
    }

    private fun openDrawer() {
        compose.onNode(hasContentDescription("打开清单导航") and hasAnyAncestor(hasTestTag("main-page-Tasks"))).performClick()
    }

    private fun back() {
        compose.runOnUiThread { compose.activity.onBackPressedDispatcher.onBackPressed() }
    }
}

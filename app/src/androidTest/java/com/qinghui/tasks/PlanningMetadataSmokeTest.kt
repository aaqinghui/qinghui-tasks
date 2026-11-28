package com.qinghui.tasks

import android.util.Log
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.qinghui.tasks.data.OrganizerKey
import com.qinghui.tasks.data.OrganizerKind
import com.qinghui.tasks.data.OrganizerRepository
import com.qinghui.tasks.data.ProjectTag
import com.qinghui.tasks.data.TaskDatabase
import com.qinghui.tasks.data.TaskProject
import com.qinghui.tasks.data.TaskWorkspace
import com.qinghui.tasks.sync.HttpSettingsStore
import com.qinghui.tasks.sync.HttpSyncClient
import com.qinghui.tasks.sync.SyncCoordinator
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Test
import org.junit.runner.RunWith
import java.util.UUID

@RunWith(AndroidJUnit4::class)
class PlanningMetadataSmokeTest {
    @Test
    fun emptyProjectAndTagKeepStableIdsThroughRename(): Unit = runBlocking {
        val fixture = InstrumentationRegistry.getArguments().getString("fixtureUrl", "")
        assumeTrue(fixture == "http://127.0.0.1:18436")
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val settings = HttpSettingsStore(context)
        assumeTrue(settings.isConfigured() && settings.baseUrl() == fixture)
        val repository = OrganizerRepository(context)
        val generation = TaskWorkspace.generation.value
        val project = TaskProject(UUID.randomUUID().toString(), "联调·安卓空清单", "#4772FA")
        val tag = ProjectTag(name = "联调·安卓标签")
        val projectKey = OrganizerKey(OrganizerKind.Project, project.id)
        val tagKey = OrganizerKey(OrganizerKind.Tag, tag.id)
        suspend fun sync() = SyncCoordinator.withLock { HttpSyncClient(context).sync() }
        repository.saveProject(generation, project)
        repository.saveTags(generation, project.id, listOf(tag))
        sync()
        TaskDatabase(context).use { db ->
            assertTrue(db.activeProjectTasks(project.id).isEmpty())
            assertEquals(1L, db.organizer().row(projectKey)?.snapshot?.version)
            assertEquals(1L, db.organizer().row(tagKey)?.snapshot?.version)
            repository.saveProject(generation, project.copy(name = "联调·安卓清单改名"))
            repository.saveTags(generation, project.id, listOf(tag.copy(name = "联调·安卓标签改名")))
            sync()
            assertEquals(2L, db.organizer().row(projectKey)?.snapshot?.version)
            assertEquals(2L, db.organizer().row(tagKey)?.snapshot?.version)
            assertEquals("联调·安卓清单改名", db.organizer().row(projectKey)?.label)
            assertEquals("联调·安卓标签改名", db.organizer().row(tagKey)?.label)
            assertEquals(project.id, db.organizer().row(tagKey)?.data?.getString("projectId"))
            val harmony = db.all().firstOrNull { it.title == "联调·鸿蒙起点" }
            Log.i("QinghuiPlanningQA", "a4ProjectVersion=2 tagVersion=2 noTasksInProject=true " +
                "harmonyMarkerRead=${harmony != null} harmonyDeadline=${harmony?.deadlineDate.orEmpty()}")
        }
    }
}

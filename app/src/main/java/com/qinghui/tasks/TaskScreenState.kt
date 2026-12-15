// Local screen state for one workspace. Keep edits visible while an older read
// is in flight and never treat the initial empty lists as confirmed deletions.
// See docs/USER_SYSTEM.md §3 and HarmonyOS pages/Index.ets.
package com.qinghui.tasks

import android.database.sqlite.SQLiteException
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.qinghui.tasks.data.ProjectFolder
import com.qinghui.tasks.data.SavedTaskFilter
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskCategory
import com.qinghui.tasks.data.TaskKanbanStatus
import com.qinghui.tasks.data.TaskProject
import com.qinghui.tasks.data.TaskScreenData
import com.qinghui.tasks.data.TaskWorkspace

internal class TaskScreenState(private val generation: Long) {
    private val refresh = TaskScreenRefresh(generation)
    var tasks by mutableStateOf<List<Task>>(emptyList())
        private set
    var categories by mutableStateOf<List<TaskCategory>>(emptyList())
        private set
    var projects by mutableStateOf(TaskProject.defaultProjects)
        private set
    var loaded by mutableStateOf(false)
        private set
    var readFailed by mutableStateOf(false)
        private set
    var refreshing by mutableStateOf(false)
        private set
    private var refreshCalls = 0
    var folders by mutableStateOf<List<ProjectFolder>>(emptyList())
        private set
    var filters by mutableStateOf<List<SavedTaskFilter>>(emptyList())
        private set
    var hiddenKeys by mutableStateOf<Set<String>>(emptySet())
        private set
    var statuses by mutableStateOf(TaskKanbanStatus.defaultStatuses)
        private set
    var conflicts by mutableStateOf<List<Task>>(emptyList())
        private set

    fun updateCategories(value: List<TaskCategory>) {
        refresh.invalidate()
        categories = value
    }

    fun updateFilters(value: List<SavedTaskFilter> = filters, hidden: Set<String> = hiddenKeys) {
        refresh.invalidate()
        filters = value
        hiddenKeys = hidden
    }

    private var conflictRevision = 0L
    private var fullRevision = 0L

    // Opening conflicts must not wait on calendar caches. Never replace a more
    // recent full refresh with an earlier independent query.
    suspend fun reloadConflicts(read: suspend () -> List<Task>): Boolean {
        if (generation != TaskWorkspace.generation.value) return false
        // A full read that began before this request must not win just because
        // it finishes first. Its retry will read at least as recent a snapshot.
        refresh.invalidate()
        val revision = ++conflictRevision
        val priorFull = fullRevision
        val rows = read()
        if (generation != TaskWorkspace.generation.value) return false
        if (revision != conflictRevision) return false
        if (priorFull == fullRevision) conflicts = rows
        return true
    }

    suspend fun reload(read: suspend () -> TaskScreenData): Boolean {
        if (generation != TaskWorkspace.generation.value) return false
        refreshCalls++
        refreshing = true
        var succeeded = false
        try {
            refresh.refresh({ TaskWorkspace.generation.value }, {
                try {
                    read()
                } catch (_: SQLiteException) {
                    // A failed read is a result too; never publish it for an invalidated
                    // request or a different workspace. Keep the last successful snapshot.
                    null
                }
            }) { data ->
                readFailed = data == null
                if (data != null) {
                    tasks = data.tasks
                    fullRevision++
                    conflicts = data.conflicts
                    categories = data.categories
                    projects = data.projects
                    statuses = data.kanbanStatuses
                    folders = data.folders
                    filters = data.filters
                    hiddenKeys = data.hiddenKeys
                    loaded = true
                    succeeded = true
                }
            }
            return succeeded
        } finally {
            refreshCalls--
            refreshing = refreshCalls > 0
        }
    }
}

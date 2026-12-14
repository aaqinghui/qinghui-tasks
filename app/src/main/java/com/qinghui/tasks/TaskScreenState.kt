// Local screen state for one workspace. Keep edits visible while an older read
// is in flight and never treat the initial empty lists as confirmed deletions.
// See docs/USER_SYSTEM.md §3 and HarmonyOS pages/Index.ets.
package com.qinghui.tasks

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

internal class TaskScreenState(generation: Long) {
    private val refresh = TaskScreenRefresh(generation)
    var tasks by mutableStateOf<List<Task>>(emptyList())
        private set
    var categories by mutableStateOf<List<TaskCategory>>(emptyList())
        private set
    var projects by mutableStateOf(TaskProject.defaultProjects)
        private set
    var loaded by mutableStateOf(false)
        private set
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

    suspend fun reload(read: suspend () -> TaskScreenData): Boolean =
        refresh.refresh({ TaskWorkspace.generation.value }, read) { data ->
            tasks = data.tasks
            conflicts = data.conflicts
            categories = data.categories
            projects = data.projects
            statuses = data.kanbanStatuses
            folders = data.folders
            filters = data.filters
            hiddenKeys = data.hiddenKeys
            loaded = true
        }
}

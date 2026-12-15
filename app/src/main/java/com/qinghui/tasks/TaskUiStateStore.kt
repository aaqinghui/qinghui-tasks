package com.qinghui.tasks

import android.content.Context
import androidx.compose.runtime.Composable
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import com.qinghui.tasks.interaction.QhControlPolicy
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskFilterCriteria
import com.qinghui.tasks.data.TaskFilterDateScope
import java.time.LocalDate

// The store already restores filters on startup. Saved-instance state can outlive
// a cleared workspace and would then write the previous account's filters back.
internal class MatrixFilters(initial: TaskUiState) {
    val categories = mutableStateOf(initial.matrixCategoryFilter)
    val project = mutableStateOf(initial.matrixProjectId)
    val tag = mutableStateOf(initial.matrixTagId)
    val priority = mutableStateOf(initial.matrixPriority)
}

@Composable
internal fun rememberMatrixFilters(generation: Long, initial: TaskUiState) =
    remember(generation) { MatrixFilters(initial) }

internal data class TaskUiState(
    val tab: String,
    val section: String,
    val selectedDate: String,
    val calendarViewMode: String,
    val calendarMonthStyle: String,
    val calendarWeekGrid: Boolean,
    val taskSortMode: String,
    val selectedCategory: String,
    val selectedTagId: String,
    val selectedProjectId: String,
    val selectedFolderId: String,
    val calendarCategoryFilter: String,
    val calendarProjectId: String,
    val calendarTagId: String,
    val activeFilterId: String = "",
    val selectedPriority: String = "全部",
    val selectedDateScope: TaskFilterDateScope = TaskFilterDateScope.All,
    val includeCompleted: Boolean = false,
    val drawerHomeSelected: Boolean = false,
    val matrixCategoryFilter: String = "",
    val matrixProjectId: String = "全部",
    val matrixTagId: String = "全部",
    val matrixPriority: String = "全部",
) {
    fun navigationOrigin() = SearchOrigin(
        restoredMainSection(section), restoredTaskTab(tab),
        TaskFilterCriteria(selectedProjectId, selectedCategory, selectedTagId, selectedPriority, selectedDateScope, includeCompleted),
        selectedFolderId, activeFilterId,
    )
}

internal class TaskUiStateStore(context: Context) {
    private val preferences = context.applicationContext.getSharedPreferences("task_ui_state", Context.MODE_PRIVATE)

    fun load(): TaskUiState {
        val legacyTab = preferences.getString(KEY_TAB, "Today").orEmpty()
        val lastTaskTab = preferences.getString(KEY_LAST_TASK_TAB, "").orEmpty()
        val taskTab = sequenceOf(legacyTab, lastTaskTab)
            .firstOrNull { it in taskTabNames }
            ?: "Today"
        val section = if (!QhControlPolicy.stateRestoreMainSection) {
            "Tasks"
        } else {
            preferences.getString(KEY_MAIN_SECTION, "").orEmpty()
                .takeIf { it in mainSectionNames }
                ?: when (legacyTab) {
                    "Matrix" -> "Matrix"
                    "Calendar" -> "Calendar"
                    else -> "Tasks"
                }
        }
        val savedFilter = preferences.getString(KEY_ACTIVE_FILTER, "").orEmpty()
        // Older releases could persist a named list filter alongside a return to Today.
        val staleNamedFilter = taskTab != TaskTab.Lists.name && savedFilter.isNotEmpty()
        fun criterion(key: String) =
            if (staleNamedFilter) "全部" else preferences.getString(key, "全部").orEmpty()
        val dateScope = criterion(KEY_DATE_SCOPE)
        return TaskUiState(
            activeFilterId = if (staleNamedFilter) "" else savedFilter,
            selectedPriority = criterion(KEY_PRIORITY),
            selectedDateScope = TaskFilterDateScope.entries.firstOrNull { it.name == dateScope } ?: TaskFilterDateScope.All,
            includeCompleted = !staleNamedFilter && preferences.getBoolean(KEY_INCLUDE_COMPLETED, false),
            drawerHomeSelected = preferences.getBoolean(KEY_DRAWER_HOME, false),
            tab = taskTab,
            section = section,
            selectedDate = preferences.getString(KEY_DATE, Task.today()).orEmpty()
                .takeIf { runCatching { LocalDate.parse(it) }.isSuccess } ?: Task.today(),
            calendarViewMode = preferences.getString(KEY_CALENDAR_MODE, "Month").orEmpty(),
            calendarMonthStyle = preferences.getString(KEY_CALENDAR_MONTH_STYLE, "Schedule").orEmpty(),
            calendarWeekGrid = preferences.getBoolean(KEY_CALENDAR_WEEK_GRID, true),
            taskSortMode = preferences.getString(KEY_TASK_SORT_MODE, "Date").orEmpty(),
            selectedCategory = criterion(KEY_CATEGORY),
            selectedTagId = criterion(KEY_TAG),
            selectedProjectId = criterion(KEY_PROJECT),
            selectedFolderId = criterion(KEY_FOLDER),
            calendarCategoryFilter = preferences.getString(KEY_CALENDAR_CATEGORIES, "").orEmpty(),
            calendarProjectId = preferences.getString(KEY_CALENDAR_PROJECT, "全部").orEmpty(),
            calendarTagId = preferences.getString(KEY_CALENDAR_TAG, "全部").orEmpty(),
            matrixCategoryFilter = preferences.getString(KEY_MATRIX_CATEGORIES, "").orEmpty(),
            matrixProjectId = preferences.getString(KEY_MATRIX_PROJECT, "全部").orEmpty(),
            matrixTagId = preferences.getString(KEY_MATRIX_TAG, "全部").orEmpty(),
            matrixPriority = preferences.getString(KEY_MATRIX_PRIORITY, "全部").orEmpty(),
        )
    }

    fun manualSortProjects(): Set<String> =
        preferences.getStringSet(KEY_MANUAL_SORT_PROJECTS, emptySet()).orEmpty().toSet()

    fun rememberManualSort(projectId: String, enabled: Boolean): Set<String> {
        val previous = manualSortProjects()
        val updated = if (enabled) previous + projectId else previous - projectId
        if (updated != previous) preferences.edit().putStringSet(KEY_MANUAL_SORT_PROJECTS, updated).apply()
        return updated
    }

    fun save(state: TaskUiState) {
        preferences.edit()
            .putString(KEY_ACTIVE_FILTER, state.activeFilterId)
            .putString(KEY_PRIORITY, state.selectedPriority)
            .putString(KEY_DATE_SCOPE, state.selectedDateScope.name)
            .putBoolean(KEY_INCLUDE_COMPLETED, state.includeCompleted)
            .putBoolean(KEY_DRAWER_HOME, state.drawerHomeSelected)
            .putString(KEY_TAB, state.tab)
            .putString(KEY_MAIN_SECTION, state.section)
            .remove(KEY_LAST_TASK_TAB)
            .putString(KEY_DATE, state.selectedDate)
            .putString(KEY_CALENDAR_MODE, state.calendarViewMode)
            .putString(KEY_CALENDAR_MONTH_STYLE, state.calendarMonthStyle)
            .putBoolean(KEY_CALENDAR_WEEK_GRID, state.calendarWeekGrid)
            .putString(KEY_TASK_SORT_MODE, state.taskSortMode)
            .putString(KEY_CATEGORY, state.selectedCategory)
            .putString(KEY_TAG, state.selectedTagId)
            .putString(KEY_PROJECT, state.selectedProjectId)
            .putString(KEY_FOLDER, state.selectedFolderId)
            .putString(KEY_CALENDAR_CATEGORIES, state.calendarCategoryFilter)
            .putString(KEY_CALENDAR_PROJECT, state.calendarProjectId)
            .putString(KEY_CALENDAR_TAG, state.calendarTagId)
            .putString(KEY_MATRIX_CATEGORIES, state.matrixCategoryFilter)
            .putString(KEY_MATRIX_PROJECT, state.matrixProjectId)
            .putString(KEY_MATRIX_TAG, state.matrixTagId)
            .putString(KEY_MATRIX_PRIORITY, state.matrixPriority)
            .apply()
    }

    private companion object {
        const val KEY_PRIORITY = "selected_priority"
        const val KEY_DATE_SCOPE = "selected_date_scope"
        const val KEY_INCLUDE_COMPLETED = "include_completed_filter"
        const val KEY_DRAWER_HOME = "drawer_task_home"
        const val KEY_ACTIVE_FILTER = "active_filter_id"
        const val KEY_TAB = "tab"
        const val KEY_LAST_TASK_TAB = "last_task_tab"
        const val KEY_MAIN_SECTION = "main_section"
        const val KEY_DATE = "date"
        const val KEY_CALENDAR_MODE = "calendar_mode"
        const val KEY_CALENDAR_MONTH_STYLE = "calendar_month_style"
        const val KEY_CALENDAR_WEEK_GRID = "calendar_week_grid"
        const val KEY_TASK_SORT_MODE = "task_sort_mode"
        const val KEY_MANUAL_SORT_PROJECTS = "manual_sort_projects"
        const val KEY_CATEGORY = "category"
        const val KEY_TAG = "tag"
        const val KEY_PROJECT = "project"
        const val KEY_FOLDER = "folder"
        const val KEY_CALENDAR_CATEGORIES = "calendar_categories"
        const val KEY_CALENDAR_PROJECT = "calendar_project"
        const val KEY_CALENDAR_TAG = "calendar_tag"
        const val KEY_MATRIX_CATEGORIES = "matrix_categories"
        const val KEY_MATRIX_PROJECT = "matrix_project"
        const val KEY_MATRIX_TAG = "matrix_tag"
        const val KEY_MATRIX_PRIORITY = "matrix_priority"

        val taskTabNames = setOf("Inbox", "Today", "Upcoming", "Lists")
        val mainSectionNames = QhControlPolicy.stateRestorableSections.mapNotNull { section ->
            MainSection.entries.firstOrNull { it.name.equals(section, ignoreCase = true) }?.name
        }.toSet()
    }
}

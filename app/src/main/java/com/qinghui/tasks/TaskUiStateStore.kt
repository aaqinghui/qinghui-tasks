package com.qinghui.tasks

import android.content.Context
import com.qinghui.tasks.data.Task
import java.time.LocalDate

internal data class TaskUiState(
    val tab: String,
    val selectedDate: String,
    val calendarViewMode: String,
    val calendarWeekGrid: Boolean,
    val taskSortMode: String,
    val selectedCategory: String,
    val selectedTagId: String,
    val selectedProjectId: String,
    val selectedFolderId: String,
    val calendarCategoryFilter: String,
    val calendarProjectId: String,
    val calendarTagId: String,
)

internal class TaskUiStateStore(context: Context) {
    private val preferences = context.applicationContext.getSharedPreferences("task_ui_state", Context.MODE_PRIVATE)

    fun load(): TaskUiState = TaskUiState(
        tab = preferences.getString(KEY_TAB, "Today").orEmpty(),
        selectedDate = preferences.getString(KEY_DATE, Task.today()).orEmpty()
            .takeIf { runCatching { LocalDate.parse(it) }.isSuccess } ?: Task.today(),
        calendarViewMode = preferences.getString(KEY_CALENDAR_MODE, "Month").orEmpty(),
        calendarWeekGrid = preferences.getBoolean(KEY_CALENDAR_WEEK_GRID, true),
        taskSortMode = preferences.getString(KEY_TASK_SORT_MODE, "Date").orEmpty(),
        selectedCategory = preferences.getString(KEY_CATEGORY, "全部").orEmpty(),
        selectedTagId = preferences.getString(KEY_TAG, "全部").orEmpty(),
        selectedProjectId = preferences.getString(KEY_PROJECT, "全部").orEmpty(),
        selectedFolderId = preferences.getString(KEY_FOLDER, "全部").orEmpty(),
        calendarCategoryFilter = preferences.getString(KEY_CALENDAR_CATEGORIES, "").orEmpty(),
        calendarProjectId = preferences.getString(KEY_CALENDAR_PROJECT, "全部").orEmpty(),
        calendarTagId = preferences.getString(KEY_CALENDAR_TAG, "全部").orEmpty(),
    )

    fun save(state: TaskUiState) {
        preferences.edit()
            .putString(KEY_TAB, state.tab)
            .putString(KEY_DATE, state.selectedDate)
            .putString(KEY_CALENDAR_MODE, state.calendarViewMode)
            .putBoolean(KEY_CALENDAR_WEEK_GRID, state.calendarWeekGrid)
            .putString(KEY_TASK_SORT_MODE, state.taskSortMode)
            .putString(KEY_CATEGORY, state.selectedCategory)
            .putString(KEY_TAG, state.selectedTagId)
            .putString(KEY_PROJECT, state.selectedProjectId)
            .putString(KEY_FOLDER, state.selectedFolderId)
            .putString(KEY_CALENDAR_CATEGORIES, state.calendarCategoryFilter)
            .putString(KEY_CALENDAR_PROJECT, state.calendarProjectId)
            .putString(KEY_CALENDAR_TAG, state.calendarTagId)
            .apply()
    }

    private companion object {
        const val KEY_TAB = "tab"
        const val KEY_DATE = "date"
        const val KEY_CALENDAR_MODE = "calendar_mode"
        const val KEY_CALENDAR_WEEK_GRID = "calendar_week_grid"
        const val KEY_TASK_SORT_MODE = "task_sort_mode"
        const val KEY_CATEGORY = "category"
        const val KEY_TAG = "tag"
        const val KEY_PROJECT = "project"
        const val KEY_FOLDER = "folder"
        const val KEY_CALENDAR_CATEGORIES = "calendar_categories"
        const val KEY_CALENDAR_PROJECT = "calendar_project"
        const val KEY_CALENDAR_TAG = "calendar_tag"
    }
}

package com.qinghui.tasks

import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.test.junit4.v2.createComposeRule
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35])
class MatrixFiltersTest {
    @get:Rule val compose = createComposeRule()

    @Test fun switchClearsAllFiltersBeforeSavingNewWorkspace() {
        val store = TaskUiStateStore(RuntimeEnvironment.getApplication())
        val initial = store.load()
        val generation = mutableStateOf(1L)
        lateinit var filters: MatrixFilters
        compose.setContent { filters = rememberMatrixFilters(generation.value, initial) }
        compose.runOnIdle {
            filters.categories.value = "work"
            filters.project.value = "private"
            filters.tag.value = "urgent"
            filters.priority.value = "high"
            generation.value++
        }
        compose.runOnIdle {
            store.save(initial.copy(
                matrixCategoryFilter = filters.categories.value, matrixProjectId = filters.project.value,
                matrixTagId = filters.tag.value, matrixPriority = filters.priority.value,
            ))
            val restored = store.load()
            assertEquals("", restored.matrixCategoryFilter)
            assertEquals("全部", restored.matrixProjectId)
            assertEquals("全部", restored.matrixTagId)
            assertEquals("全部", restored.matrixPriority)
        }
    }
}

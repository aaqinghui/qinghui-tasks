package com.qinghui.tasks

import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.State
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.platform.LocalContext
import com.qinghui.tasks.data.OrganizerKey
import com.qinghui.tasks.data.OrganizerOverview
import com.qinghui.tasks.data.OrganizerRepository
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import java.time.Duration
import java.time.LocalDate
import java.time.ZonedDateTime

internal class PlanningUiState(
    val repository: OrganizerRepository,
    val generation: Long,
    val today: LocalDate,
    private val scope: CoroutineScope,
    private val onChanged: State<suspend () -> Unit>,
) {
    var overview by mutableStateOf<OrganizerOverview?>(null)
        private set
    var showTodayPlan by mutableStateOf(false)
    var showWeeklyReview by mutableStateOf(false)
    var showRecentlyDeleted by mutableStateOf(false)
    val hasOpenPage get() = showTodayPlan || showWeeklyReview || showRecentlyDeleted
    var saving by mutableStateOf(false)
        private set
    var error by mutableStateOf("")
        private set

    suspend fun refresh() {
        overview = repository.overview(today)
    }

    fun save(onSaved: () -> Unit = {}, action: suspend OrganizerRepository.() -> Unit) {
        if (saving) return
        saving = true
        error = ""
        scope.launch {
            try {
                repository.action()
                refresh()
                onChanged.value()
                onSaved()
            } catch (cancelled: CancellationException) {
                throw cancelled
            } catch (failure: Exception) {
                error = failure.message ?: "保存失败，请重试"
            } finally {
                saving = false
            }
        }
    }

    fun resolve(key: OrganizerKey, useServer: Boolean) = save {
        resolve(generation, key, useServer)
    }

    fun clearError() {
        error = ""
    }
}

@Composable
internal fun rememberPlanningUiState(generation: Long, resumeVersion: Int, onChanged: suspend () -> Unit): PlanningUiState {
    val context = LocalContext.current
    val repository = remember(context) { OrganizerRepository(context) }
    val scope = rememberCoroutineScope()
    val currentOnChanged = rememberUpdatedState(onChanged)
    var today by remember { mutableStateOf(LocalDate.now()) }
    LaunchedEffect(resumeVersion) {
        while (true) {
            val now = ZonedDateTime.now()
            today = now.toLocalDate()
            val tomorrow = today.plusDays(1).atStartOfDay(now.zone)
            delay(Duration.between(now, tomorrow).toMillis().coerceAtLeast(1))
        }
    }
    val state = remember(repository, generation, today) {
        PlanningUiState(repository, generation, today, scope, currentOnChanged)
    }
    return state
}

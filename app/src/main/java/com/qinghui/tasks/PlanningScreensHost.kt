package com.qinghui.tasks

import com.qinghui.tasks.appearance.QhAppearanceScene
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.hideFromAccessibility
import com.qinghui.tasks.commands.TaskCommandCoordinator
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskProject
import com.qinghui.tasks.data.TaskRepository
import com.qinghui.tasks.data.dayPlanItems
import kotlinx.coroutines.awaitCancellation
import org.json.JSONObject

internal fun Modifier.blockPlanningPageBackground(): Modifier = pointerInput(Unit) { awaitCancellation() }

internal fun Modifier.hidePlanningPageBackground(hidden: Boolean): Modifier =
    if (hidden) clearAndSetSemantics { hideFromAccessibility() } else this

@Composable
internal fun rememberTodayPlanTasks(state: PlanningUiState, tasks: List<Task>, enabled: Boolean): List<Task> {
    if (!enabled) return emptyList()
    val data = state.overview?.dayPlan?.snapshot?.data
    val items = remember(data) { data?.let { JSONObject(it).dayPlanItems() }.orEmpty() }
    return remember(tasks, items) {
        if (items.isEmpty()) emptyList() else {
            val tasksById = tasks.associateBy { it.id }
            items.mapNotNull { it.resolve(tasksById) }
        }
    }
}

@Composable
internal fun PlanningScreensHost(
    state: PlanningUiState,
    templateNavigation: TemplateNavigation,
    tasks: List<Task>,
    projects: List<TaskProject>,
    organizerRevision: Int,
    trashRetentionDays: Int,
    commands: TaskCommandCoordinator,
    repository: TaskRepository,
    onOpenProject: (String) -> Unit,
    onReminderAccess: (List<Task>) -> Unit,
    onSync: () -> Unit,
    onTaskChanged: suspend (List<Task>) -> Unit,
) {
    LaunchedEffect(trashRetentionDays, state.generation, repository) {
        if (repository.purgeExpiredTrash(trashRetentionDays) > 0) {
            onTaskChanged(emptyList())
        }
    }
    QhAppearanceScene("templates") { ListTemplateHost(templateNavigation, state, tasks, onOpenProject, onReminderAccess, onSync) }
    PageTransition(visible = state.showTodayPlan) { QhAppearanceScene("plan") { DayPlanScreen(state, tasks, projects) } }
    PageTransition(visible = state.showWeeklyReview) {
        QhAppearanceScene("review") { WeeklyReviewScreen(state, tasks, projects, organizerRevision, commands, onTaskChanged) }
    }
    PageTransition(visible = state.showRecentlyDeleted) {
        QhAppearanceScene("trash") {
            RecentlyDeletedScreen(
                state,
                repository,
                projects,
                organizerRevision,
                trashRetentionDays,
                commands,
                onTaskChanged,
                onSync,
            )
        }
    }
}

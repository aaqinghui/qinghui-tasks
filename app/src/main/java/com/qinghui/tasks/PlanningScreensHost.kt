package com.qinghui.tasks

import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.hideFromAccessibility
import com.qinghui.tasks.commands.TaskCommandCoordinator
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskProject
import com.qinghui.tasks.data.TaskRepository
import kotlinx.coroutines.awaitCancellation

internal fun Modifier.blockPlanningPageBackground(): Modifier = pointerInput(Unit) { awaitCancellation() }

internal fun Modifier.hidePlanningPageBackground(hidden: Boolean): Modifier =
    if (hidden) clearAndSetSemantics { hideFromAccessibility() } else this

@Composable
internal fun PlanningScreensHost(
    state: PlanningUiState,
    templateNavigation: TemplateNavigation,
    tasks: List<Task>,
    projects: List<TaskProject>,
    organizerRevision: Int,
    commands: TaskCommandCoordinator,
    repository: TaskRepository,
    onOpenProject: (String) -> Unit,
    onReminderAccess: (List<Task>) -> Unit,
    onSync: () -> Unit,
    onTaskChanged: suspend (List<Task>) -> Unit,
) {
    ListTemplateHost(templateNavigation, state, tasks, onOpenProject, onReminderAccess, onSync)
    PageTransition(visible = state.showTodayPlan) { DayPlanScreen(state, tasks, projects) }
    PageTransition(visible = state.showWeeklyReview) {
        WeeklyReviewScreen(state, tasks, projects, organizerRevision, commands, onTaskChanged)
    }
    PageTransition(visible = state.showRecentlyDeleted) {
        RecentlyDeletedScreen(state, repository, projects, organizerRevision, commands, onTaskChanged)
    }
}

package com.qinghui.tasks

import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.lifecycle.compose.collectAsStateWithLifecycle

@Composable
internal fun ExternalCalendarPageHost(
    controller: ExternalCalendarController,
    serverConfigured: Boolean,
    onBack: () -> Unit,
) {
    val state by controller.state.collectAsStateWithLifecycle()
    ExternalCalendarScreen(
        subscriptions = state.subscriptions,
        serverConfigured = serverConfigured,
        syncing = state.syncing,
        onBack = onBack,
        onAdd = controller::add,
        onDelete = controller::delete,
        onRefresh = controller::refreshSubscription,
        onUpdateColor = controller::updateColor,
    )
}

@Composable
internal fun ExternalCalendarEventHost(controller: ExternalCalendarController) {
    val state by controller.state.collectAsStateWithLifecycle()
    state.selectedEvent?.let { event ->
        ExternalEventDetailDialog(
            event = event,
            onDismiss = controller::dismissSelectedEvent,
        )
    }
}

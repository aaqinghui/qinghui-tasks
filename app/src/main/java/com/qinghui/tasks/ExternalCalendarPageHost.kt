package com.qinghui.tasks

import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.lifecycle.compose.collectAsStateWithLifecycle

@Composable
internal fun ExternalCalendarPageHost(
    visible: Boolean,
    controller: ExternalCalendarController,
    serverConfigured: Boolean,
    onBack: () -> Unit,
) {
    val state by controller.state.collectAsStateWithLifecycle()
    PageTransition(visible = visible) {
        ExternalCalendarScreen(
            subscriptions = state.subscriptions,
            serverConfigured = serverConfigured,
            syncing = state.syncing,
            onBack = onBack,
            onAdd = controller::add,
            onDelete = controller::delete,
            onRefresh = controller::refreshSubscription,
        )
    }
    state.selectedEvent?.let { event ->
        ExternalEventDetailDialog(
            event = event,
            onDismiss = controller::dismissSelectedEvent,
        )
    }
}

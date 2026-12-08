package com.qinghui.tasks

import androidx.compose.foundation.gestures.detectDragGesturesAfterLongPress
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.LayoutCoordinates
import androidx.compose.ui.layout.onGloballyPositioned
import com.qinghui.tasks.data.Task

internal class PlanningDrag {
    var point by mutableStateOf<Offset?>(null)
        private set
    var activeTaskId by mutableStateOf<String?>(null)
        private set
    fun start(task: Task) { activeTaskId = task.id }
    fun move(to: Offset) { point = to }
    fun cancel() {
        point = null
        activeTaskId = null
    }
}

@Composable
internal fun Modifier.planningDrag(
    task: Task,
    drag: PlanningDrag,
    onDrop: ((Task, Offset) -> Unit)?,
): Modifier {
    if (onDrop == null) return this
    val currentDrop by rememberUpdatedState(onDrop)
    val currentTask by rememberUpdatedState(task)
    val coordinates = remember(task.id) { DragSource() }
    return onGloballyPositioned { coordinates.value = it }.pointerInput(task.id, drag) {
        var moved = false
        detectDragGesturesAfterLongPress(
            onDragStart = { offset ->
                moved = false
                drag.start(task)
                coordinates.toRoot(offset)?.let(drag::move)
            },
            onDrag = { change, _ ->
                change.consume()
                moved = true
                coordinates.toRoot(change.position)?.let(drag::move)
            },
            onDragCancel = drag::cancel,
            onDragEnd = {
                val destination = drag.point
                drag.cancel()
                if (moved && destination != null) currentDrop(currentTask, destination)
            },
        )
    }
}

private class DragSource {
    var value: LayoutCoordinates? = null
    fun toRoot(offset: Offset): Offset? = value?.takeIf { it.isAttached }?.localToRoot(offset)
}

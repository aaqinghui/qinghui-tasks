package com.qinghui.tasks

import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.scrollBy
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyListItemInfo
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.interaction.QhControlPolicy
import com.qinghui.tasks.data.TaskReorder
import com.qinghui.tasks.data.isExternalCalendarTask
import com.qinghui.tasks.data.manualGroup
import com.qinghui.tasks.design.QhControl
import com.qinghui.tasks.design.QhIcon
import com.qinghui.tasks.design.QhIcons
import com.qinghui.tasks.design.QhRadius
import com.qinghui.tasks.design.QhSpacing
import kotlinx.coroutines.isActive
import kotlinx.coroutines.flow.collectLatest
import kotlin.math.abs
import kotlin.math.roundToInt

internal val taskListHorizontalPadding = 14.dp

@Composable
internal fun rememberTaskManualDrag(
    tasks: List<Task>,
    list: LazyListState,
    onReorder: (TaskReorder) -> Unit,
): TaskManualDragState {
    val latestOnReorder by rememberUpdatedState(onReorder)
    val drag = remember(tasks, list) { TaskManualDragState(tasks, list) { latestOnReorder(it) } }
    val density = LocalDensity.current
    val edge = with(density) { QhControlPolicy.listEdge.dp.toPx() }
    val maxStep = with(density) { QhControlPolicy.listStep.dp.toPx() }
    LaunchedEffect(drag, drag.dragging?.id, edge, maxStep) {
        if (drag.dragging == null) return@LaunchedEffect
        snapshotFlow {
            val height = list.layoutInfo.viewportSize.height
            when {
                drag.pointerY < edge -> -maxStep * ((edge - drag.pointerY) / edge).coerceIn(0f, 1f)
                drag.pointerY > height - edge -> maxStep * ((drag.pointerY - height + edge) / edge).coerceIn(0f, 1f)
                else -> 0f
            }
        }.collectLatest { dy ->
            if (dy == 0f) return@collectLatest
            while (isActive) {
                withFrameNanos { }
                if (list.scrollBy(dy) == 0f) break
                drag.track(drag.pointerY)
            }
        }
    }
    return drag
}

@Stable
internal class TaskManualDragState(
    tasks: List<Task>,
    private val list: LazyListState,
    private val onReorder: (TaskReorder) -> Unit,
) {
    private val byId = tasks.filterNot { it.repeatSeriesId != null || isExternalCalendarTask(it) }.associateBy { it.id }
    private val neighbors = buildMap {
        for (group in byId.values.groupBy(Task::manualGroup).values) {
            if (group.size < 2) continue
            group.forEachIndexed { index, task ->
                put(task.id, group.getOrNull(index - 1)?.id to group.getOrNull(index + 1)?.id)
            }
        }
    }

    var dragging by mutableStateOf<Task?>(null)
        private set
    var pointerY by mutableFloatStateOf(0f)
        private set
    var target by mutableStateOf<TaskReorder?>(null)
        private set

    fun canMove(id: String): Boolean = id in neighbors

    fun actions(task: Task): List<CustomAccessibilityAction> = buildList {
        val (previous, next) = neighbors[task.id] ?: return@buildList
        if (previous != null) add(accessibleMove(task, previous, true, "上移"))
        if (next != null) add(accessibleMove(task, next, false, "下移"))
    }

    fun sourceAt(y: Float, handleSize: Float): Task? {
        val item = itemAt(y) ?: return null
        val task = taskFor(item) ?: return null
        val center = item.offset + item.size / 2f
        if (abs(itemOffset(y) - center) > handleSize / 2 || !canMove(task.id)) return null
        return task
    }

    private fun taskFor(item: LazyListItemInfo): Task? {
        // Active rows are keyed "active-<taskId>" in TaskPage; the prefix keeps sections unique.
        val key = item.key as? String ?: return null
        return byId[key] ?: byId[key.removePrefix("active-")]
    }

    fun start(task: Task, y: Float) {
        dragging = task
        track(y)
    }

    fun track(y: Float) {
        pointerY = y
        val task = dragging ?: return
        val item = itemAt(y)
        val anchor = item?.let(::taskFor)
        target = if (item != null && anchor != null && anchor.id != task.id && anchor.manualGroup() == task.manualGroup()) {
            TaskReorder(task.id, anchor.id, task.manualGroup(), itemOffset(y) < item.offset + item.size / 2f)
        } else null
    }

    fun stop(commit: Boolean) {
        val request = target
        target = null
        dragging = null
        if (commit && request != null) onReorder(request)
    }

    private fun itemAt(y: Float): LazyListItemInfo? {
        val local = itemOffset(y)
        return list.layoutInfo.visibleItemsInfo.firstOrNull { local >= it.offset && local < it.offset + it.size }
    }

    private fun itemOffset(y: Float): Float = y + list.layoutInfo.viewportStartOffset

    private fun accessibleMove(
        task: Task,
        anchorId: String,
        beforeAnchor: Boolean,
        label: String,
    ) = CustomAccessibilityAction(label) {
        onReorder(TaskReorder(task.id, anchorId, task.manualGroup(), beforeAnchor))
        true
    }
}

internal fun Modifier.captureTaskDrag(drag: TaskManualDragState, direction: LayoutDirection): Modifier =
    pointerInput(drag, direction) {
        val padding = taskListHorizontalPadding.toPx()
        val touch = QhControl.minTouch.toPx()
        try {
            awaitEachGesture {
                val down = awaitFirstDown(requireUnconsumed = false, pass = PointerEventPass.Initial)
                val fromEnd = if (direction == LayoutDirection.Ltr) size.width - down.position.x else down.position.x
                if (fromEnd < padding || fromEnd > padding + touch) return@awaitEachGesture
                val task = drag.sourceAt(down.position.y, touch) ?: return@awaitEachGesture
                down.consume()
                while (true) {
                    val change = awaitPointerEvent(PointerEventPass.Initial).changes.firstOrNull { it.id == down.id }
                    if (change == null || !change.pressed) {
                        if (change != null && drag.dragging != null) drag.track(change.position.y)
                        drag.stop(commit = change != null && !change.isConsumed)
                        break
                    }
                    val y = change.position.y
                    if (drag.dragging != null) {
                        drag.track(y)
                    } else if (abs(y - down.position.y) >= viewConfiguration.touchSlop) {
                        drag.start(task, y)
                    }
                    change.consume()
                }
            }
        } finally {
            drag.stop(commit = false)
        }
    }

@Composable
internal fun TaskManualDragHandle(task: Task, drag: TaskManualDragState) {
    val enabled = drag.canMove(task.id)
    Box(
        modifier = Modifier.size(QhControl.minTouch).then(
            if (enabled) {
                Modifier.semantics {
                    contentDescription = "拖动排序：${task.title}"
                    customActions = drag.actions(task)
                }
            } else Modifier,
        ),
        contentAlignment = Alignment.Center,
    ) {
        if (enabled) QhIcon(QhIcons.Filled.Menu, contentDescription = null, tint = MutedStrong)
    }
}

@Composable
internal fun TaskManualDropMarker(modifier: Modifier, task: Task, drag: TaskManualDragState?): Modifier {
    if (drag == null) return modifier
    val color = Blue
    return modifier.drawWithContent {
        drawContent()
        val target = drag.target
        if (target?.anchorId == task.id) {
            val thickness = 2.dp.toPx()
            val edge = if (target.beforeAnchor) thickness / 2 else size.height - thickness / 2
            drawLine(color, start = Offset(0f, edge), end = Offset(size.width, edge), strokeWidth = thickness)
        }
    }
}

@Composable
internal fun TaskManualDragPreview(drag: TaskManualDragState?) {
    val task = drag?.dragging ?: return
    Surface(
        modifier = Modifier
            .offset { IntOffset(0, (drag.pointerY - 40.dp.toPx()).coerceAtLeast(0f).roundToInt()) }
            .padding(horizontal = taskListHorizontalPadding)
            .widthIn(max = 240.dp),
        color = BlueSoft,
        shape = RoundedCornerShape(QhRadius.input),
        shadowElevation = QhSpacing.xxs,
    ) {
        Text(
            task.title,
            Modifier.padding(horizontal = QhSpacing.md, vertical = QhSpacing.xs),
            color = Ink,
            style = MaterialTheme.typography.bodyLarge,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
    }
}

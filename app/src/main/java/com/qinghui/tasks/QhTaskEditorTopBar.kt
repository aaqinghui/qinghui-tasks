package com.qinghui.tasks

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.input.InputMode
import androidx.compose.ui.platform.LocalInputModeManager
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.layout.boundsInWindow
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.qinghui.tasks.appearance.QhRole
import com.qinghui.tasks.appearance.qhStyle
import com.qinghui.tasks.data.TaskPriority
import com.qinghui.tasks.data.TaskProject
import com.qinghui.tasks.design.*

internal enum class EditorMenu { Project, Priority, More }

@Composable
internal fun QhTaskEditorHeader(
    selectedProjectLabel: String,
    priority: TaskPriority,
    saving: Boolean,
    menu: EditorMenu?,
    anchorFocus: Map<EditorMenu, FocusRequester>,
    onBoundsChange: (Rect) -> Unit,
    onMenuChange: (EditorMenu?) -> Unit,
    onClose: () -> Unit,
    closeLabel: String = "返回编辑",
) {
    fun toggle(item: EditorMenu) = onMenuChange(item.takeUnless { it == menu })
    fun Modifier.menuState(item: EditorMenu) = focusRequester(anchorFocus.getValue(item)).semantics {
        stateDescription = if (menu == item) "已展开" else "已收起"
    }
    Row(
        Modifier.fillMaxWidth().padding(horizontal = QhSpacing.xxs)
            .onGloballyPositioned { onBoundsChange(it.boundsInWindow()) },
        verticalAlignment = Alignment.CenterVertically,
    ) {
        QhIconButton(onClick = onClose, enabled = !saving) {
            QhIcon(QhIcons.AutoMirrored.Filled.ArrowBack, closeLabel, tint = MutedStrong)
        }
        Row(
            Modifier.weight(1f).heightIn(min = QhControl.minTouch).menuState(EditorMenu.Project).testTag("editor-list-anchor")
                .clickable(enabled = !saving, role = Role.Button) { toggle(EditorMenu.Project) }
                .padding(horizontal = QhSpacing.xs),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(QhSpacing.xs),
        ) {
            QhIcon(QhIcons.Filled.FolderOpen, null, tint = MutedStrong, size = QhIconSize.sm)
            Text(selectedProjectLabel, color = Ink, style = MaterialTheme.typography.titleMedium,
                modifier = Modifier.weight(1f, fill = false), maxLines = 1, overflow = TextOverflow.Ellipsis)
            QhIcon(if (menu == EditorMenu.Project) QhIcons.Filled.KeyboardArrowUp else QhIcons.Filled.KeyboardArrowDown,
                null, tint = Muted, size = QhIconSize.sm)
        }
        QhIconButton(onClick = { toggle(EditorMenu.Priority) }, enabled = !saving,
            modifier = Modifier.menuState(EditorMenu.Priority).testTag("editor-priority-anchor")) {
            QhIcon(QhIcons.Filled.Flag, "优先级 ${priority.label}", tint = priorityTint(priority))
        }
        QhIconButton(onClick = { toggle(EditorMenu.More) }, enabled = !saving, modifier = Modifier.menuState(EditorMenu.More)) {
            QhIcon(QhIcons.Filled.MoreVert, "更多设置", tint = Ink)
        }
    }
}

@Composable
internal fun BoxScope.EditorMenuOverlay(
    menu: EditorMenu,
    header: Rect,
    rootTop: Float,
    projects: List<TaskProject>,
    projectId: String,
    priority: TaskPriority,
    destructiveLabel: String?,
    onClose: () -> Unit,
    onProject: (TaskProject) -> Unit,
    onPriority: (TaskPriority) -> Unit,
    onAdvanced: () -> Unit,
    onDelete: () -> Unit,
) {
    val firstItem = remember { FocusRequester() }
    val inputMode = LocalInputModeManager.current
    LaunchedEffect(menu) {
        if (inputMode.inputMode == InputMode.Keyboard) firstItem.requestFocus()
    }
    val density = LocalDensity.current
    val above = with(density) { (header.top - rootTop).coerceAtLeast(0f).toDp() }
    val height = with(density) { header.height.toDp() }
    val dismissArea = Modifier.clickable(
        interactionSource = remember { MutableInteractionSource() }, indication = null,
        onClickLabel = "收起选项", onClick = onClose,
    )
    // The trigger row stays in the original window and outside both dismissal regions.
    Column(Modifier.matchParentSize()) {
        Box(Modifier.fillMaxWidth().height(above).then(dismissArea))
        Spacer(Modifier.height(height))
        Box(Modifier.fillMaxWidth().weight(1f)) {
            Box(Modifier.matchParentSize().then(dismissArea))
            val align = if (menu == EditorMenu.Project) Alignment.TopStart else Alignment.TopEnd
            Surface(
                modifier = Modifier.align(align).padding(horizontal = QhSpacing.md).widthIn(min = 156.dp, max = 280.dp)
                    .heightIn(max = 300.dp).testTag("editor-header-menu"),
                shape = qhStyle(QhRole.Menu).shape(QhRadius.md), color = ControlSurface,
                shadowElevation = QhSpacing.xxs,
            ) {
                Column(Modifier.verticalScroll(rememberScrollState()).padding(vertical = QhSpacing.xs)) {
                    when (menu) {
                        EditorMenu.Project -> projects.forEachIndexed { index, p ->
                            EditorMenuItem(projectDisplayName(p), p.id == projectId, focus = firstItem.takeIf { index == 0 }) { onProject(p); onClose() }
                        }
                        EditorMenu.Priority -> TaskPriority.entries.forEachIndexed { index, p ->
                            EditorMenuItem(p.label, p == priority, focus = firstItem.takeIf { index == 0 }) { onPriority(p); onClose() }
                        }
                        EditorMenu.More -> {
                            EditorMenuItem("更多属性", focus = firstItem) { onClose(); onAdvanced() }
                            if (destructiveLabel != null) EditorMenuItem(destructiveLabel, danger = true) { onClose(); onDelete() }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun EditorMenuItem(text: String, selected: Boolean = false, danger: Boolean = false, focus: FocusRequester? = null, onClick: () -> Unit) {
    Row(
        Modifier.fillMaxWidth().heightIn(min = QhControl.minTouch).then(if (focus != null) Modifier.focusRequester(focus) else Modifier).semantics {
            if (selected) stateDescription = "已选中"
        }.clickable(role = Role.Button, onClick = onClick).padding(horizontal = QhSpacing.md),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(QhSpacing.sm),
    ) {
        Text(text, Modifier.weight(1f), color = if (danger) HighRed else Ink, style = MaterialTheme.typography.bodyLarge)
        if (selected) QhIcon(QhIcons.Filled.Check, null, tint = Blue, size = QhIconSize.sm)
    }
}

@Composable
internal fun QhTaskEditorAdvancedHeader(isSingleOccurrence: Boolean, saving: Boolean, onBack: () -> Unit) {
    Row(Modifier.fillMaxWidth().padding(horizontal = QhSpacing.xxs), verticalAlignment = Alignment.CenterVertically) {
        QhIconButton(onClick = onBack, enabled = !saving) {
            QhIcon(QhIcons.AutoMirrored.Filled.ArrowBack, "返回编辑", tint = Ink)
        }
        Text(if (isSingleOccurrence) "本次任务属性" else "任务属性", color = Ink,
            style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold)
    }
}

@Composable
private fun priorityTint(priority: TaskPriority) = when (priority) {
    TaskPriority.HIGH -> HighRed
    TaskPriority.MEDIUM -> Amber
    TaskPriority.LOW -> Blue
    TaskPriority.NONE -> MutedStrong
}

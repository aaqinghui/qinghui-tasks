package com.qinghui.tasks.design

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.qinghui.tasks.Blue
import com.qinghui.tasks.CategoryIconPicker
import com.qinghui.tasks.Green
import com.qinghui.tasks.HighRed
import com.qinghui.tasks.Ink
import com.qinghui.tasks.Muted
import com.qinghui.tasks.data.TaskCategory
import com.qinghui.tasks.data.TaskProject
import com.qinghui.tasks.projectDisplayName
import kotlinx.coroutines.launch

@Composable
internal fun QhNewProjectDialog(
    onDismiss: () -> Unit,
    onCreate: (String) -> Unit,
) {
    var name by rememberSaveable { mutableStateOf("") }
    QhAlertDialog(
        onDismissRequest = onDismiss,
        title = { Text("新建清单", fontWeight = FontWeight.Bold) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                QhOutlinedTextField(
                    value = name,
                    onValueChange = { name = it.take(60) },
                    label = { Text("清单名称") },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth().testTag("qh-new-project-name"),
                )
            }
        },
        confirmButton = {
            QhTextButton(enabled = name.isNotBlank(), onClick = { onCreate(name.trim()) }) {
                Text("创建")
            }
        },
        dismissButton = { QhTextButton(onClick = onDismiss) { Text("取消") } },
    )
}

@Composable
internal fun QhNewCategoryDialog(
    onDismiss: () -> Unit,
    onCreate: (String, String, String) -> Unit,
) {
    var name by rememberSaveable { mutableStateOf("") }
    var color by rememberSaveable { mutableStateOf("#27AE60") }
    var icon by rememberSaveable { mutableStateOf("🏷️") }
    QhAlertDialog(
        onDismissRequest = onDismiss,
        title = { Text("新建分类", fontWeight = FontWeight.Bold) },
        text = {
            Column(
                modifier = Modifier.fillMaxWidth().heightIn(max = 520.dp)
                    .verticalScroll(rememberScrollState()),
                verticalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                QhOutlinedTextField(
                    value = name,
                    onValueChange = { name = it.take(40) },
                    label = { Text("分类名称") },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth().testTag("qh-new-category-name"),
                )
                Text("颜色", color = Muted, fontSize = 12.sp)
                QhColorSwatches(
                    colors = listOf("#E26D68", "#E3A645", "#5479D4", "#61B69E", "#8A6FD1", "#27AE60"),
                    selected = color,
                    fallback = Green,
                    onSelect = { color = it },
                )
                Text("图标", color = Muted, fontSize = 12.sp)
                CategoryIconPicker(
                    selectedIcon = icon,
                    onSelect = { icon = it },
                )
            }
        },
        confirmButton = {
            QhTextButton(enabled = name.isNotBlank(), onClick = { onCreate(name.trim(), color, icon) }) {
                Text("创建")
            }
        },
        dismissButton = { QhTextButton(onClick = onDismiss) { Text("取消") } },
    )
}

@Composable
internal fun QhEditProjectDialog(
    project: TaskProject,
    onDismiss: () -> Unit,
    onSave: (String, String) -> Unit,
) {
    var name by rememberSaveable(project.id) { mutableStateOf(project.name) }
    var color by rememberSaveable(project.id) { mutableStateOf(project.color) }
    QhAlertDialog(
        onDismissRequest = onDismiss,
        title = { Text("编辑清单", fontWeight = FontWeight.Bold) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                QhOutlinedTextField(
                    value = name,
                    onValueChange = { name = it.take(60) },
                    label = { Text("清单名称") },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth().testTag("qh-edit-project-name"),
                )
                Text("颜色", color = Muted, fontSize = 12.sp)
                QhColorSwatches(
                    colors = listOf("#5479D4", "#61B69E", "#E26D68", "#E3A645", "#8A6FD1", "#3A9C8E"),
                    selected = color,
                    fallback = Blue,
                    onSelect = { color = it },
                )
            }
        },
        confirmButton = {
            QhTextButton(enabled = name.isNotBlank(), onClick = { onSave(name.trim(), color) }) {
                Text("保存")
            }
        },
        dismissButton = { QhTextButton(onClick = onDismiss) { Text("取消") } },
    )
}

@Composable
internal fun QhEditCategoryDialog(
    category: TaskCategory,
    onDismiss: () -> Unit,
    onSave: (String, String, String) -> Unit,
) {
    var name by rememberSaveable(category.id) { mutableStateOf(category.name) }
    var color by rememberSaveable(category.id) { mutableStateOf(category.color) }
    var icon by rememberSaveable(category.id) { mutableStateOf(category.icon) }
    QhAlertDialog(
        onDismissRequest = onDismiss,
        title = { Text("编辑分类", fontWeight = FontWeight.Bold) },
        text = {
            Column(
                modifier = Modifier.fillMaxWidth().heightIn(max = 520.dp)
                    .verticalScroll(rememberScrollState()),
                verticalArrangement = Arrangement.spacedBy(10.dp),
            ) {
                QhOutlinedTextField(
                    value = name,
                    onValueChange = { name = it.take(40) },
                    label = { Text("分类名称") },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth().testTag("qh-edit-category-name"),
                )
                Text("颜色", color = Muted, fontSize = 12.sp)
                QhColorSwatches(
                    colors = listOf("#E26D68", "#E3A645", "#5479D4", "#61B69E", "#8A6FD1", "#27AE60"),
                    selected = color,
                    fallback = Green,
                    ignoreCase = true,
                    onSelect = { color = it },
                )
                Text("图标", color = Muted, fontSize = 12.sp)
                CategoryIconPicker(
                    selectedIcon = icon,
                    onSelect = { icon = it },
                )
            }
        },
        confirmButton = {
            QhTextButton(enabled = name.isNotBlank(), onClick = { onSave(name.trim(), color, icon) }) {
                Text("保存")
            }
        },
        dismissButton = { QhTextButton(onClick = onDismiss) { Text("取消") } },
    )
}

@Composable
internal fun QhTagNameDialog(
    title: String,
    projects: List<TaskProject>,
    initialProjectId: String,
    initialName: String = "",
    allowProjectChange: Boolean = true,
    onDismiss: () -> Unit,
    onConfirm: suspend (String, String) -> String?,
) {
    var name by rememberSaveable(initialName) { mutableStateOf(initialName) }
    var projectId by rememberSaveable(initialProjectId) { mutableStateOf(initialProjectId) }
    var projectMenu by remember { mutableStateOf(false) }
    var saveError by remember { mutableStateOf<String?>(null) }
    var saving by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()
    val targetProjectId = if (allowProjectChange) projectId else initialProjectId
    val projectLabel = projects.firstOrNull { it.id == targetProjectId }?.let(::projectDisplayName) ?: "原清单已不可用"
    val displayedError = saveError
    QhAlertDialog(
        onDismissRequest = { if (!saving) onDismiss() },
        title = { Text(title) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                if (allowProjectChange) {
                    Box {
                        QhTextButton(enabled = !saving, onClick = { projectMenu = true }) {
                            Text("清单：$projectLabel")
                        }
                        QhDropdownMenu(expanded = projectMenu, onDismissRequest = { projectMenu = false }) {
                            projects.forEach { project ->
                                QhDropdownMenuItem(
                                    text = { Text(projectDisplayName(project)) },
                                    onClick = {
                                        projectId = project.id
                                        projectMenu = false
                                        saveError = null
                                    },
                                )
                            }
                        }
                    }
                } else {
                    Text("清单：$projectLabel", color = Muted)
                }
                QhOutlinedTextField(
                    value = name,
                    onValueChange = { name = it.take(40); saveError = null },
                    enabled = !saving,
                    isError = displayedError != null,
                    supportingText = if (displayedError == null) null else ({ Text(displayedError) }),
                    label = { Text("标签名称") },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth().testTag("qh-tag-name"),
                )
            }
        },
        confirmButton = {
            QhButton(enabled = name.isNotBlank(), loading = saving, onClick = {
                if (!saving) {
                    saving = true
                    saveError = null
                    scope.launch {
                        try {
                            val error = onConfirm(targetProjectId, name.trim())
                            if (error == null) onDismiss() else saveError = error
                        } finally {
                            saving = false
                        }
                    }
                }
            }) {
                Text("保存")
            }
        },
        dismissButton = { QhTextButton(enabled = !saving, onClick = onDismiss) { Text("取消") } },
    )
}

@Composable
internal fun QhConfirmDialog(
    title: String,
    message: String,
    confirmLabel: String,
    onConfirm: () -> Unit,
    onDismiss: () -> Unit,
    dismissLabel: String? = "取消",
    destructive: Boolean = false,
) {
    QhAlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(title) },
        text = { Text(message, color = Muted) },
        confirmButton = {
            QhTextButton(onClick = onConfirm) {
                Text(confirmLabel, color = if (destructive) HighRed else Ink)
            }
        },
        dismissButton = dismissLabel?.let {
            { QhTextButton(onClick = onDismiss) { Text(it) } }
        },
    )
}

@Composable
private fun QhColorSwatches(
    colors: List<String>,
    selected: String,
    fallback: Color,
    ignoreCase: Boolean = false,
    onSelect: (String) -> Unit,
) {
    fun isSelected(option: String): Boolean =
        if (ignoreCase) selected.equals(option, ignoreCase = true) else selected == option

    Row(
        horizontalArrangement = Arrangement.spacedBy(10.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        colors.forEach { option ->
            val active = isSelected(option)
            val tint = runCatching { Color(android.graphics.Color.parseColor(option)) }.getOrDefault(fallback)
            Box(
                Modifier.size(if (active) 30.dp else 24.dp)
                    .clip(CircleShape)
                    .background(tint)
                    .border(if (active) 2.dp else 0.dp, if (active) Ink else Color.Transparent, CircleShape)
                    .clickable { onSelect(option) },
            )
        }
    }
}

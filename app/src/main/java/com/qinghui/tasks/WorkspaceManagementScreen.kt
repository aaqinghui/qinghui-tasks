package com.qinghui.tasks

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.DeleteOutline
import androidx.compose.material.icons.filled.Edit
import androidx.compose.material.icons.filled.FilterAlt
import androidx.compose.material.icons.filled.FolderOpen
import androidx.compose.material.icons.filled.Sell
import com.qinghui.tasks.design.QhAlertDialog as AlertDialog
import com.qinghui.tasks.design.QhButton as Button
import com.qinghui.tasks.design.QhDropdownMenu as DropdownMenu
import com.qinghui.tasks.design.QhDropdownMenuItem as DropdownMenuItem
import com.qinghui.tasks.design.QhFilterChip as FilterChip
import com.qinghui.tasks.design.QhHorizontalDivider as HorizontalDivider
import com.qinghui.tasks.design.QhIcon as Icon
import com.qinghui.tasks.design.QhIconButton as IconButton
import androidx.compose.material3.MaterialTheme
import com.qinghui.tasks.design.QhOutlinedTextField as OutlinedTextField
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import com.qinghui.tasks.design.QhTextButton as TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.qinghui.tasks.data.ProjectTag
import com.qinghui.tasks.data.SavedTaskFilter
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskCategory
import com.qinghui.tasks.data.TaskProject

internal enum class ManagementSection(val title: String) {
    Lists("清单"),
    Filters("筛选器"),
    Categories("分类"),
    Tags("标签"),
}

@Composable
internal fun WorkspaceManagementScreen(
    projects: List<TaskProject>,
    categories: List<TaskCategory>,
    filters: List<SavedTaskFilter>,
    tasks: List<Task>,
    onBack: () -> Unit,
    onCreateProject: () -> Unit,
    onEditProject: (TaskProject) -> Unit,
    onArchiveProject: (TaskProject) -> Unit,
    onCreateFilter: () -> Unit,
    onEditFilter: (SavedTaskFilter) -> Unit,
    onDeleteFilter: (SavedTaskFilter) -> Unit,
    onCreateCategory: () -> Unit,
    onEditCategory: (TaskCategory) -> Unit,
    onDeleteCategory: (TaskCategory) -> Unit,
    onAddTag: (String, String) -> Unit,
    onRenameTag: (String, String, String) -> Unit,
    onDeleteTag: (String, String) -> Unit,
) {
    var section by rememberSaveable { mutableStateOf(ManagementSection.Lists) }
    var editingTag by remember { mutableStateOf<Pair<TaskProject, ProjectTag>?>(null) }
    var addingTagProject by remember { mutableStateOf<TaskProject?>(null) }
    var pendingArchive by remember { mutableStateOf<TaskProject?>(null) }
    var pendingFilterDelete by remember { mutableStateOf<SavedTaskFilter?>(null) }
    var pendingCategoryDelete by remember { mutableStateOf<TaskCategory?>(null) }
    var pendingTagDelete by remember { mutableStateOf<Triple<TaskProject, ProjectTag, Int>?>(null) }
    val tagOptions = remember(projects) {
        projects.flatMap { it.tags }.map { it.id to it.name }
    }

    Column(Modifier.fillMaxSize().background(Canvas)) {
        Row(
            Modifier.fillMaxWidth().background(Surface).statusBarsPadding().padding(horizontal = 4.dp, vertical = 4.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            IconButton(onClick = onBack) {
                Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "返回", tint = Ink)
            }
            Text("管理", modifier = Modifier.weight(1f), color = Ink, style = MaterialTheme.typography.titleLarge)
            TextButton(onClick = {
                when (section) {
                    ManagementSection.Lists -> onCreateProject()
                    ManagementSection.Filters -> onCreateFilter()
                    ManagementSection.Categories -> onCreateCategory()
                    ManagementSection.Tags -> addingTagProject = projects.firstOrNull { it.id != "inbox" } ?: projects.firstOrNull()
                }
            }) {
                Icon(Icons.Filled.Add, contentDescription = null, modifier = Modifier.size(18.dp))
                Spacer(Modifier.width(4.dp))
                Text("新建")
            }
        }
        HorizontalDivider(color = Line)
        LazyRow(
            modifier = Modifier.fillMaxWidth().background(Surface),
            contentPadding = androidx.compose.foundation.layout.PaddingValues(horizontal = 14.dp, vertical = 7.dp),
            horizontalArrangement = Arrangement.spacedBy(7.dp),
        ) {
            items(ManagementSection.entries, key = { it.name }) { item ->
                FilterChip(
                    selected = section == item,
                    onClick = { section = item },
                    label = { Text(item.title) },
                )
            }
        }
        HorizontalDivider(color = Line)
        when (section) {
            ManagementSection.Lists -> ManagementListSection(
                projects = projects,
                onEdit = onEditProject,
                onArchiveToggle = { project ->
                    if (project.archived) onArchiveProject(project) else pendingArchive = project
                },
            )
            ManagementSection.Filters -> ManagementFilterSection(
                filters = filters,
                projects = projects,
                categories = categories,
                tagOptions = tagOptions,
                onEdit = onEditFilter,
                onDelete = { pendingFilterDelete = it },
            )
            ManagementSection.Categories -> ManagementCategorySection(
                categories = categories,
                onEdit = onEditCategory,
                onDelete = { pendingCategoryDelete = it },
            )
            ManagementSection.Tags -> ManagementTagSection(
                projects = projects,
                tasks = tasks,
                onAdd = { addingTagProject = it },
                onRename = { project, tag -> editingTag = project to tag },
                onDelete = { project, tag ->
                    pendingTagDelete = Triple(project, tag, tasks.count { !it.deleted && tag.id in it.tagIds })
                },
            )
        }
    }

    addingTagProject?.let { project ->
        TagNameDialog(
            title = "新建标签",
            projects = projects,
            initialProjectId = project.id,
            onDismiss = { addingTagProject = null },
            onConfirm = { projectId, name ->
                onAddTag(projectId, name)
                addingTagProject = null
            },
        )
    }
    editingTag?.let { (project, tag) ->
        TagNameDialog(
            title = "重命名标签",
            projects = projects,
            initialProjectId = project.id,
            initialName = tag.name,
            onDismiss = { editingTag = null },
            onConfirm = { _, name ->
                onRenameTag(project.id, tag.id, name)
                editingTag = null
            },
        )
    }

    pendingArchive?.let { project ->
        AlertDialog(
            onDismissRequest = { pendingArchive = null },
            title = { Text("归档清单？") },
            text = { Text("“${projectDisplayName(project)}”会从侧栏隐藏，任务仍会保留，之后可以恢复。") },
            confirmButton = {
                TextButton(onClick = {
                    onArchiveProject(project)
                    pendingArchive = null
                }) { Text("归档", color = HighRed) }
            },
            dismissButton = { TextButton(onClick = { pendingArchive = null }) { Text("取消") } },
        )
    }
    pendingFilterDelete?.let { filter ->
        AlertDialog(
            onDismissRequest = { pendingFilterDelete = null },
            title = { Text("删除筛选器？") },
            text = { Text("将删除“${filter.name}”，并把删除同步到其他设备。任务不会被删除。") },
            confirmButton = {
                TextButton(onClick = {
                    onDeleteFilter(filter)
                    pendingFilterDelete = null
                }) { Text("删除", color = HighRed) }
            },
            dismissButton = { TextButton(onClick = { pendingFilterDelete = null }) { Text("取消") } },
        )
    }
    pendingCategoryDelete?.let { category ->
        val usage = tasks.count { !it.deleted && it.categoryId == category.id }
        AlertDialog(
            onDismissRequest = { pendingCategoryDelete = null },
            title = { Text("删除分类？") },
            text = {
                Text(
                    if (usage > 0) {
                        "还有 $usage 个任务使用“${category.name}”，请先把它们改到其他分类。"
                    } else {
                        "将删除“${category.name}”，并同步到其他设备。"
                    },
                )
            },
            confirmButton = {
                if (usage == 0) {
                    TextButton(onClick = {
                        onDeleteCategory(category)
                        pendingCategoryDelete = null
                    }) { Text("删除", color = HighRed) }
                } else {
                    TextButton(onClick = { pendingCategoryDelete = null }) { Text("知道了") }
                }
            },
            dismissButton = if (usage == 0) {
                { TextButton(onClick = { pendingCategoryDelete = null }) { Text("取消") } }
            } else null,
        )
    }
    pendingTagDelete?.let { (project, tag, count) ->
        AlertDialog(
            onDismissRequest = { pendingTagDelete = null },
            title = { Text("删除标签？") },
            text = {
                Text(
                    "将从 $count 个任务上移除 #${tag.name}，任务本身不会被删除。",
                )
            },
            confirmButton = {
                TextButton(onClick = {
                    onDeleteTag(project.id, tag.id)
                    pendingTagDelete = null
                }) { Text("删除", color = HighRed) }
            },
            dismissButton = { TextButton(onClick = { pendingTagDelete = null }) { Text("取消") } },
        )
    }
}

@Composable
private fun ManagementListSection(
    projects: List<TaskProject>,
    onEdit: (TaskProject) -> Unit,
    onArchiveToggle: (TaskProject) -> Unit,
) {
    LazyColumn(
        modifier = Modifier.fillMaxSize(),
        contentPadding = androidx.compose.foundation.layout.PaddingValues(14.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        item {
            Text("清单", color = Muted, style = MaterialTheme.typography.labelMedium)
        }
        items(projects.filter { it.id != "inbox" }, key = { it.id }) { project ->
            ManagementRow(
                title = projectDisplayName(project),
                subtitle = if (project.archived) "已归档" else "清单",
                color = runCatching { Color(android.graphics.Color.parseColor(project.color)) }.getOrDefault(Blue),
                icon = Icons.Filled.FolderOpen,
            ) {
                TextButton(onClick = { onEdit(project) }) { Text("编辑") }
                TextButton(onClick = { onArchiveToggle(project) }) {
                    Text(if (project.archived) "恢复" else "归档", color = if (project.archived) Blue else Muted)
                }
            }
        }
        if (projects.none { it.id != "inbox" }) {
            item { EmptyManagementHint("还没有自定义清单，点右上角新建。") }
        }
    }
}

@Composable
private fun ManagementFilterSection(
    filters: List<SavedTaskFilter>,
    projects: List<TaskProject>,
    categories: List<TaskCategory>,
    tagOptions: List<Pair<String, String>>,
    onEdit: (SavedTaskFilter) -> Unit,
    onDelete: (SavedTaskFilter) -> Unit,
) {
    LazyColumn(
        modifier = Modifier.fillMaxSize(),
        contentPadding = androidx.compose.foundation.layout.PaddingValues(14.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        item { Text("筛选器", color = Muted, style = MaterialTheme.typography.labelMedium) }
        items(filters, key = { it.id }) { filter ->
            ManagementRow(
                title = filter.name,
                subtitle = filter.criteria.summary(projects, categories, tagOptions),
                color = Blue,
                icon = Icons.Filled.FilterAlt,
            ) {
                IconButton(onClick = { onEdit(filter) }) {
                    Icon(Icons.Filled.Edit, contentDescription = "编辑筛选器", tint = Muted)
                }
                IconButton(onClick = { onDelete(filter) }) {
                    Icon(Icons.Filled.DeleteOutline, contentDescription = "删除筛选器", tint = HighRed)
                }
            }
        }
        if (filters.isEmpty()) item { EmptyManagementHint("还没有筛选器，点右上角新建。") }
    }
}

@Composable
internal fun ManagementCategorySection(
    categories: List<TaskCategory>,
    onEdit: (TaskCategory) -> Unit,
    onDelete: (TaskCategory) -> Unit,
) {
    LazyColumn(
        modifier = Modifier.fillMaxSize(),
        contentPadding = androidx.compose.foundation.layout.PaddingValues(14.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        item { Text("分类", color = Muted, style = MaterialTheme.typography.labelMedium) }
        items(categories, key = { it.id }) { category ->
            ManagementRow(
                title = category.name,
                subtitle = "跨清单的领域标记",
                color = runCatching { Color(android.graphics.Color.parseColor(category.color)) }.getOrDefault(Blue),
                icon = Icons.Filled.Sell,
                emoji = category.icon,
            ) {
                IconButton(onClick = { onEdit(category) }) {
                    Icon(Icons.Filled.Edit, contentDescription = "编辑分类", tint = Muted)
                }
                IconButton(onClick = { onDelete(category) }) {
                    Icon(Icons.Filled.DeleteOutline, contentDescription = "删除分类", tint = HighRed)
                }
            }
        }
        if (categories.isEmpty()) item { EmptyManagementHint("还没有分类。") }
    }
}

@Composable
private fun ManagementTagSection(
    projects: List<TaskProject>,
    tasks: List<Task>,
    onAdd: (TaskProject) -> Unit,
    onRename: (TaskProject, ProjectTag) -> Unit,
    onDelete: (TaskProject, ProjectTag) -> Unit,
) {
    LazyColumn(
        modifier = Modifier.fillMaxSize(),
        contentPadding = androidx.compose.foundation.layout.PaddingValues(14.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        item { Text("标签按清单分组", color = Muted, style = MaterialTheme.typography.labelMedium) }
        items(projects, key = { it.id }) { project ->
            Surface(
                modifier = Modifier.fillMaxWidth(),
                color = Surface,
                shape = RoundedCornerShape(18.dp),
            ) {
                Column(Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text(projectDisplayName(project), modifier = Modifier.weight(1f), color = Ink, style = MaterialTheme.typography.titleSmall)
                        TextButton(onClick = { onAdd(project) }) { Text("新建标签") }
                    }
                    project.tags.sortedBy { it.name.lowercase() }.forEach { tag ->
                        val count = tasks.count { tag.id in it.tagIds }
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Box(Modifier.size(8.dp).clip(CircleShape).background(Blue))
                            Spacer(Modifier.width(8.dp))
                            Text("#${tag.name}", modifier = Modifier.weight(1f), color = Ink)
                            Text("$count 项", color = Muted, style = MaterialTheme.typography.labelMedium)
                            IconButton(onClick = { onRename(project, tag) }) {
                                Icon(Icons.Filled.Edit, contentDescription = "重命名标签", tint = Muted, modifier = Modifier.size(18.dp))
                            }
                            IconButton(onClick = { onDelete(project, tag) }) {
                                Icon(Icons.Filled.Close, contentDescription = "删除标签", tint = Muted, modifier = Modifier.size(18.dp))
                            }
                        }
                    }
                    if (project.tags.isEmpty()) {
                        Text("暂无标签", color = Muted, style = MaterialTheme.typography.bodySmall)
                    }
                }
            }
        }
    }
}

@Composable
private fun ManagementRow(
    title: String,
    subtitle: String,
    color: Color,
    icon: androidx.compose.ui.graphics.vector.ImageVector,
    emoji: String? = null,
    actions: @Composable () -> Unit,
) {
    Surface(
        modifier = Modifier.fillMaxWidth(),
        color = Surface,
        shape = RoundedCornerShape(18.dp),
    ) {
        Row(
            Modifier.padding(start = 14.dp, end = 4.dp, top = 8.dp, bottom = 8.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Box(Modifier.size(34.dp).clip(CircleShape).background(color.copy(alpha = 0.13f)), contentAlignment = Alignment.Center) {
                if (!emoji.isNullOrBlank()) {
                    Text(emoji, fontSize = 19.sp, maxLines = 1)
                } else {
                    Icon(icon, contentDescription = null, tint = color, modifier = Modifier.size(18.dp))
                }
            }
            Spacer(Modifier.width(10.dp))
            Column(Modifier.weight(1f)) {
                Text(title, color = Ink, style = MaterialTheme.typography.titleSmall, maxLines = 1, overflow = TextOverflow.Ellipsis)
                Text(subtitle, color = Muted, style = MaterialTheme.typography.bodySmall, maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
            actions()
        }
    }
}

@Composable
private fun EmptyManagementHint(text: String) {
    Surface(Modifier.fillMaxWidth(), color = Surface, shape = RoundedCornerShape(18.dp)) {
        Text(text, modifier = Modifier.padding(18.dp), color = Muted, style = MaterialTheme.typography.bodyMedium)
    }
}

@Composable
private fun TagNameDialog(
    title: String,
    projects: List<TaskProject>,
    initialProjectId: String,
    initialName: String = "",
    onDismiss: () -> Unit,
    onConfirm: (String, String) -> Unit,
) {
    var name by rememberSaveable(initialName) { mutableStateOf(initialName) }
    var projectId by rememberSaveable(initialProjectId) { mutableStateOf(initialProjectId) }
    var projectMenu by remember { mutableStateOf(false) }
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(title) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                Box {
                    TextButton(onClick = { projectMenu = true }) {
                        Text("清单：${projects.firstOrNull { it.id == projectId }?.let(::projectDisplayName) ?: "收集箱"}")
                    }
                    DropdownMenu(expanded = projectMenu, onDismissRequest = { projectMenu = false }) {
                        projects.forEach { project ->
                            DropdownMenuItem(
                                text = { Text(projectDisplayName(project)) },
                                onClick = { projectId = project.id; projectMenu = false },
                            )
                        }
                    }
                }
                OutlinedTextField(
                    value = name,
                    onValueChange = { name = it.take(40) },
                    label = { Text("标签名称") },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth(),
                )
            }
        },
        confirmButton = {
            Button(enabled = name.isNotBlank(), onClick = { onConfirm(projectId, name.trim()) }) { Text("保存") }
        },
        dismissButton = { TextButton(onClick = onDismiss) { Text("取消") } },
    )
}

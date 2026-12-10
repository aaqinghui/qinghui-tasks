// Manages lists, saved filters, categories and tags in one tabbed page. The tab is remembered;
// "新建" targets the active tab and defaults tags to the first non-inbox list.
// Destructive actions confirm first: categories with tasks cannot be deleted, archiving hides a
// list without touching its tasks, and filter/tag deletion is synced like other edits.
// Harmony counterpart: pages/TaskManagementPage.ets.
package com.qinghui.tasks

import com.qinghui.tasks.appearance.qhOrder
import com.qinghui.tasks.appearance.QhRole
import com.qinghui.tasks.appearance.qhStyle
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import com.qinghui.tasks.design.QhIcons as Icons
import com.qinghui.tasks.design.QhConfirmDialog
import com.qinghui.tasks.design.QhFilterChip as FilterChip
import com.qinghui.tasks.design.QhHorizontalDivider as HorizontalDivider
import com.qinghui.tasks.design.QhIcon as Icon
import com.qinghui.tasks.design.QhIconButton as IconButton
import androidx.compose.material3.MaterialTheme
import com.qinghui.tasks.design.QhTagNameDialog
import com.qinghui.tasks.design.QhSettingsSectionTitle as SettingsSectionTitle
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
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import com.qinghui.tasks.design.QhSwitch
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.qinghui.tasks.data.OrganizerKey
import com.qinghui.tasks.data.OrganizerKind
import com.qinghui.tasks.data.OrganizerRow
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
    organizerEdits: List<OrganizerRow> = emptyList(),
    organizerError: String = "",
    onResolveOrganizer: (OrganizerKey, Boolean) -> Unit = { _, _ -> },
    onRetryOrganizer: () -> Unit = {},
    initialSection: ManagementSection = ManagementSection.Lists,
    onViewFilter: (SavedTaskFilter) -> Unit,
    hiddenFilterKeys: Set<String> = emptySet(),
    onFilterVisibility: (String, Boolean) -> Unit = { _, _ -> },
) {
    // The active tab survives re-entry; initialSection only seeds the first visit.
    var section by rememberSaveable { mutableStateOf(initialSection) }
    var editingTag by remember { mutableStateOf<Pair<TaskProject, ProjectTag>?>(null) }
    var addingTagProject by remember { mutableStateOf<TaskProject?>(null) }
    var pendingArchive by remember { mutableStateOf<TaskProject?>(null) }
    var pendingFilterDelete by remember { mutableStateOf<SavedTaskFilter?>(null) }
    var pendingCategoryDelete by remember { mutableStateOf<TaskCategory?>(null) }
    var pendingTagDelete by remember { mutableStateOf<Triple<TaskProject, ProjectTag, Int>?>(null) }
    val tagOptions = remember(projects) {
        projects.flatMap { it.tags }.map { it.id to it.name }
    }

    Column(Modifier.fillMaxSize().background(Canvas).navigationBarsPadding()) {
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
                    // Tags belong to a list; prefer the first user list over the inbox.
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
        if (organizerError.isNotBlank()) {
            Text(organizerError, color = HighRed, modifier = Modifier.padding(12.dp))
        }
        // Organizer edits are keyed by kind+id and rendered next to the row they affect.
        val editsByKey = remember(organizerEdits) { organizerEdits.associateBy { it.key } }
        val showEdits: @Composable (OrganizerKind, String) -> Unit = { kind, id ->
            editsByKey[OrganizerKey(kind, id)]?.let { edit ->
                OrganizerEditStatus(edit, { onResolveOrganizer(edit.key, it) }, showName = false, onSync = onRetryOrganizer)
            }
        }
        when (section) {
            ManagementSection.Lists -> ManagementListSection(
                projects = projects,
                onEdit = onEditProject,
                editStatus = { showEdits(OrganizerKind.Project, it) },
                onArchiveToggle = { project ->
                    if (project.archived) onArchiveProject(project) else pendingArchive = project
                },
            )
            ManagementSection.Filters -> ManagementFilterSection(
                filters = filters,
                projects = projects,
                categories = categories,
                tagOptions = tagOptions, hidden = hiddenFilterKeys, onVisibility = onFilterVisibility,
                onEdit = onEditFilter, onView = onViewFilter,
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
                editStatus = { showEdits(OrganizerKind.Tag, it) },
                onAdd = { addingTagProject = it },
                onRename = { project, tag -> editingTag = project to tag },
                onDelete = { project, tag ->
                    pendingTagDelete = Triple(project, tag, tasks.count { !it.deleted && tag.id in it.tagIds })
                },
            )
        }
    }

    addingTagProject?.let { project ->
        QhTagNameDialog(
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
        QhTagNameDialog(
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
        QhConfirmDialog(
            title = "归档清单？",
            message = "“${projectDisplayName(project)}”会从侧栏隐藏，任务仍会保留，之后可以恢复。",
            confirmLabel = "归档",
            onConfirm = {
                onArchiveProject(project)
                pendingArchive = null
            },
            onDismiss = { pendingArchive = null },
        )
    }
    pendingFilterDelete?.let { filter ->
        QhConfirmDialog(
            title = "删除筛选器？",
            message = "将删除“${filter.name}”，并把删除同步到其他设备。任务不会被删除。",
            confirmLabel = "删除",
            destructive = true,
            onConfirm = {
                onDeleteFilter(filter)
                pendingFilterDelete = null
            },
            onDismiss = { pendingFilterDelete = null },
        )
    }
    pendingCategoryDelete?.let { category ->
        // Categories are referenced by tasks, so deletion is blocked until they are reassigned.
        val usage = tasks.count { !it.deleted && it.categoryId == category.id }
        QhConfirmDialog(
            title = "删除分类？",
            message = if (usage > 0) {
                "还有 $usage 个任务使用“${category.name}”，请先把它们改到其他分类。"
            } else {
                "将删除“${category.name}”，并同步到其他设备。"
            },
            confirmLabel = if (usage == 0) "删除" else "知道了",
            destructive = usage == 0,
            dismissLabel = if (usage == 0) "取消" else null,
            onConfirm = {
                if (usage == 0) onDeleteCategory(category)
                pendingCategoryDelete = null
            },
            onDismiss = { pendingCategoryDelete = null },
        )
    }
    pendingTagDelete?.let { (project, tag, count) ->
        QhConfirmDialog(
            title = "删除标签？",
            message = "将从 $count 个任务上移除 #${tag.name}，任务本身不会被删除。",
            confirmLabel = "删除",
            destructive = true,
            onConfirm = {
                onDeleteTag(project.id, tag.id)
                pendingTagDelete = null
            },
            onDismiss = { pendingTagDelete = null },
        )
    }
}

@Composable
private fun ManagementListSection(
    projects: List<TaskProject>,
    onEdit: (TaskProject) -> Unit,
    onArchiveToggle: (TaskProject) -> Unit,
    editStatus: @Composable (String) -> Unit,
) {
    val order = qhOrder("manage", listOf("group1", "group2"))
    val (active, archived) = remember(projects) { projects.filter { it.id != "inbox" }.partition { !it.archived } }
    LazyColumn(
        modifier = Modifier.fillMaxSize(),
        contentPadding = androidx.compose.foundation.layout.PaddingValues(14.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        for (slot in order) {
            val rows = if (slot == "group1") active else archived
            if (rows.isNotEmpty()) item("manage-$slot") {
                Text(if (slot == "group1") "我的清单" else "归档", color = Muted, style = MaterialTheme.typography.labelMedium)
            }
            items(rows, key = { it.id }) { project ->
                editStatus(project.id)
                ManagementRow(
                    title = projectDisplayName(project),
                    color = runCatching { Color(android.graphics.Color.parseColor(project.color)) }.getOrDefault(Blue),
                    icon = Icons.Filled.FolderOpen,
                ) {
                    TextButton(onClick = { onEdit(project) }) { Text("编辑") }
                    TextButton(onClick = { onArchiveToggle(project) }) {
                        Text(if (project.archived) "恢复" else "归档", color = if (project.archived) Blue else Muted)
                    }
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
    hidden: Set<String>,
    onVisibility: (String, Boolean) -> Unit,
    onView: (SavedTaskFilter) -> Unit,
    onEdit: (SavedTaskFilter) -> Unit,
    onDelete: (SavedTaskFilter) -> Unit,
) {
    val system = remember(categories) { systemTaskFilters(categories) }
    @Composable fun visibility(key: String, title: String) {
        QhSwitch(checked = key !in hidden, onCheckedChange = { onVisibility(key, it) },
            modifier = Modifier.semantics { contentDescription = "在侧栏显示$title" })
    }
    LazyColumn(
        modifier = Modifier.fillMaxSize(),
        contentPadding = androidx.compose.foundation.layout.PaddingValues(14.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        item("visibility-caption") {
            Text("开关控制侧栏显示，关闭后可在这里重新打开。", color = Muted, style = MaterialTheme.typography.bodySmall)
        }
        item("custom-heading") { SettingsSectionTitle("自定义筛选器") }
        if (filters.isEmpty()) item { EmptyManagementHint("还没有自定义筛选器，点「新建」试试。") }
        items(filters, key = { customTaskFilterKey(it.id) }) { filter ->
            ManagementRow(
                title = filter.name,
                subtitle = filter.criteria.summary(projects, categories, tagOptions),
                color = Blue,
                icon = Icons.Filled.FilterAlt,
                open = { onView(filter) },
            ) {
                IconButton(onClick = { onEdit(filter) }) {
                    Icon(Icons.Filled.Edit, contentDescription = "编辑筛选器", tint = Muted)
                }
                visibility(customTaskFilterKey(filter.id), filter.name)
                IconButton(onClick = { onDelete(filter) }) {
                    Icon(Icons.Filled.DeleteOutline, contentDescription = "删除筛选器", tint = HighRed)
                }
            }
        }
        for ((heading, rows) in listOf(
            "系统筛选器" to system.filterNot { it.kind == SystemFilterKind.Completed },
            "历史记录" to system.filter { it.kind == SystemFilterKind.Completed },
        )) {
            item(heading) { SettingsSectionTitle(heading) }
            items(rows, key = { it.key }) { filter ->
                ManagementRow(title = filter.title, color = Blue, icon = filter.kind.icon, emoji = filter.category?.icon) {
                    visibility(filter.key, filter.title)
                }
            }
        }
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
        items(categories, key = { it.id }) { category ->
            ManagementRow(
                title = category.name,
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
    editStatus: @Composable (String) -> Unit,
    onAdd: (TaskProject) -> Unit,
    onRename: (TaskProject, ProjectTag) -> Unit,
    onDelete: (TaskProject, ProjectTag) -> Unit,
) {
    LazyColumn(
        modifier = Modifier.fillMaxSize(),
        contentPadding = androidx.compose.foundation.layout.PaddingValues(14.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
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
                        editStatus(tag.id)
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
                }
            }
        }
    }
}

@Composable
private fun ManagementRow(
    title: String,
    subtitle: String? = null,
    color: Color,
    icon: androidx.compose.ui.graphics.vector.ImageVector,
    emoji: String? = null,
    open: (() -> Unit)? = null,
    actions: @Composable () -> Unit,
) {
    val style = qhStyle(QhRole.Row)
    Surface(
        modifier = Modifier.fillMaxWidth(),
        color = style.accent?.soft ?: Surface,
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
            Column(Modifier.weight(1f).then(if (open != null) Modifier.clickable(onClickLabel = "查看任务", onClick = open)
                .heightIn(min = com.qinghui.tasks.design.QhControl.minTouch) else Modifier),
                verticalArrangement = Arrangement.Center) {
                Text(title, color = Ink, style = MaterialTheme.typography.titleSmall, maxLines = 2, overflow = TextOverflow.Ellipsis)
                if (!subtitle.isNullOrBlank()) {
                    Text(subtitle, color = Muted, style = MaterialTheme.typography.bodySmall, maxLines = 2, overflow = TextOverflow.Ellipsis)
                }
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

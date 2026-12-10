package com.qinghui.tasks

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.ModalDrawerSheet
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import com.qinghui.tasks.appearance.QhAppearanceScene
import com.qinghui.tasks.appearance.QhRole
import com.qinghui.tasks.appearance.qhStyle
import com.qinghui.tasks.data.SavedTaskFilter
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskCategory
import com.qinghui.tasks.data.TaskProject
import com.qinghui.tasks.design.QhDrawer
import com.qinghui.tasks.interaction.QhControlPolicy

@Composable
internal fun QinghuiDrawerSheet(
    tasks: List<Task>,
    categories: List<TaskCategory>,
    projects: List<TaskProject>,
    selectedCategory: String,
    selectedProjectId: String,
    selectedTab: TaskTab,
    savedFilters: List<SavedTaskFilter>,
    hiddenFilterKeys: Set<String>,
    activeFilterId: String,
    taskRoutesActive: Boolean,
    onNavigate: (TaskTab) -> Unit,
    onSelectCategory: (String) -> Unit,
    onSelectProject: (String) -> Unit,
    onSearch: () -> Unit,
    onManage: () -> Unit,
    onSelectFilter: (SavedTaskFilter) -> Unit,
    onShowCompleted: () -> Unit,
    onShowRecentlyDeleted: () -> Unit,
    onSettings: () -> Unit,
) {
    QhAppearanceScene("drawer") {
        val style = qhStyle(QhRole.Drawer)
        val corner = style.corner(24.dp)
        ModalDrawerSheet(
            modifier = Modifier
                .width(QhControlPolicy.drawerWidth.dp)
                .fillMaxHeight(),
            windowInsets = WindowInsets(0, 0, 0, 0),
            drawerContainerColor = style.accent?.soft ?: Surface,
            drawerContentColor = Ink,
            drawerTonalElevation = 0.dp,
            drawerShape = RoundedCornerShape(topEnd = corner, bottomEnd = corner),
        ) {
            Column(
                Modifier.fillMaxSize().statusBarsPadding().navigationBarsPadding(),
            ) {
                QhDrawer(
                    tasks = tasks,
                    categories = categories,
                    projects = projects,
                    selectedCategory = selectedCategory,
                    selectedProjectId = selectedProjectId,
                    selectedTab = selectedTab,
                    savedFilters = savedFilters,
                    hiddenFilterKeys = hiddenFilterKeys,
                    activeFilterId = activeFilterId,
                    taskRoutesActive = taskRoutesActive,
                    onNavigate = onNavigate,
                    onSelectCategory = onSelectCategory,
                    onSelectProject = onSelectProject,
                    onSearch = onSearch,
                    onManage = onManage,
                    onSelectFilter = onSelectFilter,
                    onShowCompleted = onShowCompleted,
                    onShowRecentlyDeleted = onShowRecentlyDeleted,
                    onSettings = onSettings,
                )
            }
        }
    }
}
